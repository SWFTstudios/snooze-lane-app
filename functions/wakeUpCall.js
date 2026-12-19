const { HttpsError } = require("firebase-functions/v1").https;
const { FieldValue } = require("firebase-admin/firestore");
const uuid =
  /^[a-f0-9]{8}-[a-f0-9]{4}-4[a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$/i;
const millis = (date) => date?.toMillis?.() ?? date?.getTime?.() ?? 0;
const day = (date, timeZone) =>
  new Intl.DateTimeFormat("en-CA", { timeZone }).format(date);
function fail(code, message) {
  throw new HttpsError(code, message);
}

function allowance(sub, now, zone, admin) {
  const type = sub.subscriptionType || "free";
  const delta = { totalTripsCompleted: FieldValue.increment(1) };
  if (type === "free") {
    const last = millis(sub.lastFreeTripDate);
    if (last && day(last, zone) === day(now, zone))
      fail("resource-exhausted", "Free trip used.");
    return {
      ...delta,
      lastFreeTripDate: now,
      freeTripsUsed: 1,
      timeZone: zone,
    };
  }
  if (type === "admin" && admin === true) return delta;
  // Existing client-written paid plans must be reconciled before migration.
  if (!["apple", "stripe", "migration", "grant"].includes(sub.verifiedBy))
    fail("permission-denied", "Restore your purchase.");
  if (type === "lightPack" && sub.lightPackTripsRemaining > 0) {
    return { ...delta, lightPackTripsRemaining: FieldValue.increment(-1) };
  }
  if (
    type !== "lightPack" &&
    millis(sub.expiryDate) &&
    millis(sub.expiryDate) <= now.getTime()
  ) {
    return {
      ...allowance({ ...sub, subscriptionType: "free" }, now, zone, admin),
      subscriptionType: "free",
    };
  }
  if (!millis(sub.expiryDate)) fail("failed-precondition", "Plan expired.");
  if (["workWarriorAnnual", "workWarriorMonthly"].includes(type)) return delta;
  if (["commuterAnnual", "commuterMonthly"].includes(type)) {
    const reset = millis(sub.monthlyTripsResetDate);
    const used =
      reset && reset <= now.getTime() ? 0 : sub.monthlyTripsUsed || 0;
    if (used >= 30) fail("resource-exhausted", "Monthly allowance used.");
    const next = new Date(now);
    // Clamp month end (January 31 resets in February).
    next.setUTCMonth(next.getUTCMonth() + 1, 1);
    const last = new Date(
      Date.UTC(next.getUTCFullYear(), next.getUTCMonth() + 1, 0),
    ).getUTCDate();
    next.setUTCDate(Math.min(now.getUTCDate(), last));
    return {
      ...delta,
      monthlyTripsUsed: used + 1,
      monthlyTripsResetDate:
        reset > now.getTime() ? sub.monthlyTripsResetDate : next,
    };
  }
  fail("permission-denied", "No eligible plan.");
}

function freePlan(userId, now) {
  return {
    userId,
    startDate: now,
    subscriptionType: "free",
    freeTripsUsed: 0,
    totalTripsCompleted: 0,
    monthlyTripsUsed: 0,
    lightPackTripsRemaining: 0,
    overageCharges: 0,
  };
}

function createService({
  db,
  auth,
  calls,
  from,
  callbackURL,
  clock = () => new Date(),
}) {
  const rider = (uid) => db.collection("Users").doc(uid);
  const job = (uid, trip) => rider(uid).collection("wakeCalls").doc(trip);
  const gate = (uid) => rider(uid).collection("private").doc("callGate");
  const plan = (uid) => rider(uid).collection("Subscription").doc("current");
  function identify(data, context) {
    if (!context.auth?.uid) fail("unauthenticated", "Sign in first.");
    if (typeof data?.tripID !== "string" || !uuid.test(data.tripID))
      fail("invalid-argument", "Invalid trip.");
    return [context.auth.uid, data.tripID.toLowerCase()];
  }

  // A signed status event can arrive before the REST response, or be the
  // only proof of acceptance when the transport timed out. Settle once.
  async function settle(tx, uid, ref, current) {
    if (current.counted) return;
    const sub = (await tx.get(plan(uid))).data();
    const usage = current.usage || {};
    const delta = { totalTripsCompleted: FieldValue.increment(1) };
    if (usage.free) {
      const last = millis(sub?.lastFreeTripDate);
      if (last < millis(current.created))
        Object.assign(delta, {
          lastFreeTripDate: current.created,
          freeTripsUsed: 1,
          timeZone: usage.zone,
        });
    }
    if (
      usage.pack &&
      sub?.subscriptionType === "lightPack" &&
      sub.lightPackTripsRemaining > 0
    )
      delta.lightPackTripsRemaining = FieldValue.increment(-1);
    if (
      usage.reset &&
      sub?.subscriptionType === usage.plan &&
      millis(sub.monthlyTripsResetDate) <= millis(usage.reset)
    ) {
      delta.monthlyTripsResetDate = usage.reset;
      delta.monthlyTripsUsed = Math.max(
        usage.used,
        millis(sub.monthlyTripsResetDate) === millis(usage.reset)
          ? sub.monthlyTripsUsed || 0
          : 0,
      );
    }
    if (!sub) tx.set(plan(uid), freePlan(uid, clock()));
    tx.set(plan(uid), delta, { merge: true });
    tx.set(rider(uid), { CallCount: FieldValue.increment(1) }, { merge: true });
    tx.update(ref, { counted: true });
  }

  async function send(uid, trip, attempt, phone) {
    const ref = job(uid, trip);
    const url =
      callbackURL +
      "?" +
      new URLSearchParams({ uid, trip, attempt: String(attempt) });
    let call;
    try {
      call = await calls.create({
        from,
        to: phone,
        timeout: 20,
        machineDetection: "Enable",
        url,
        method: "POST",
        statusCallback: url,
        statusCallbackMethod: "POST",
        statusCallbackEvent: ["completed"],
      });
    } catch (error) {
      // A transport timeout may have occurred AFTER acceptance. Never blindly redial.
      const state =
        error.status >= 400 && error.status < 500 ? "rejected" : "unknown";
      await db.runTransaction(async (tx) => {
        const current = (await tx.get(ref)).data();
        if (
          current?.attempt === attempt &&
          current.state === "sending" &&
          !current.sid
        )
          tx.update(ref, { state });
      });
      fail("unavailable", "Call could not be confirmed.");
    }
    await db.runTransaction(async (tx) => {
      const current = (await tx.get(ref)).data();
      if (!current || current.attempt !== attempt) return;
      await settle(tx, uid, ref, current);
      tx.update(ref, {
        sid: call.sid,
        counted: true,
        state: current.state === "sending" ? "requested" : current.state,
      });
    });
    return { state: "requested" };
  }

  async function trigger(data, context) {
    const [uid, trip] = identify(data, context);
    const ref = job(uid, trip);
    const user = await auth.getUser(uid);
    if (!user.phoneNumber || user.disabled)
      fail("failed-precondition", "Verified phone required.");
    const now = clock();
    const result = await db.runTransaction(async (tx) => {
      const previous = (await tx.get(ref)).data();
      if (previous) return { state: previous.state };
      if (
        !Number.isFinite(data.arrivedAt) ||
        data.arrivedAt > +now + 15000 ||
        data.arrivedAt < +now - 90000
      )
        fail("failed-precondition", "Arrival expired.");
      const lock = (await tx.get(gate(uid))).data();
      if (millis(lock?.until) > +now)
        fail("resource-exhausted", "Please wait before another call.");
      const sub = (await tx.get(plan(uid))).data() || {};
      const zone = sub.timeZone || data.timeZone || "UTC";
      if (typeof zone !== "string" || zone.length > 100)
        fail("invalid-argument", "Invalid time zone.");
      try {
        day(now, zone);
      } catch {
        fail("invalid-argument", "Invalid time zone.");
      }
      const delta = allowance(sub, now, zone, context.auth.token?.admin);
      const usage = {
        free: !!delta.lastFreeTripDate,
        zone,
        pack: !!delta.lightPackTripsRemaining,
      };
      if (delta.monthlyTripsResetDate)
        Object.assign(usage, {
          plan: sub.subscriptionType,
          reset: delta.monthlyTripsResetDate,
          used: delta.monthlyTripsUsed,
        });
      tx.set(ref, {
        usage,
        state: "sending",
        attempt: 1,
        created: now,
        expiresAt: new Date(+now + 86400000),
      });
      tx.set(gate(uid), { until: new Date(+now + 120000), trip });
      return {};
    });
    if (result.state) return result;
    return send(uid, trip, 1, user.phoneNumber);
  }

  async function stop(data, context) {
    const [uid, trip] = identify(data, context);
    const ref = job(uid, trip);
    await db.runTransaction(async (tx) => {
      if ((await tx.get(ref)).exists) tx.update(ref, { acknowledged: true });
      else
        tx.set(ref, {
          state: "cancelled",
          acknowledged: true,
          expiresAt: new Date(+clock() + 86400000),
        });
    });
    return { state: "acknowledged" };
  }

  async function callback({ uid, trip, attempt }, body) {
    const ref = job(uid, trip);
    const machine = /^(machine|fax)/.test(body.AnsweredBy || "");
    const final = [
      "completed",
      "busy",
      "no-answer",
      "failed",
      "canceled",
    ].includes(body.CallStatus);
    const result = await db.runTransaction(async (tx) => {
      const current = (await tx.get(ref)).data();
      if (
        !current ||
        current.attempt !== Number(attempt) ||
        current.finished ||
        (current.sid && current.sid !== body.CallSid)
      )
        return "ignore";
      if (!body.CallSid || (!final && body.CallStatus !== "in-progress"))
        return "ignore";
      await settle(tx, uid, ref, current);
      if (!final) {
        tx.update(ref, { machine, sid: body.CallSid, state: "requested" });
        return current.acknowledged || machine ? "ignore" : "speak";
      }
      const missed =
        current.machine ||
        machine ||
        ["busy", "no-answer"].includes(body.CallStatus);
      if (
        missed &&
        current.attempt === 1 &&
        !current.acknowledged &&
        +clock() - millis(current.created) < 90000
      ) {
        tx.update(ref, {
          state: "sending",
          attempt: 2,
          sid: null,
          machine: false,
        });
        return "retry";
      }
      tx.update(ref, {
        finished: true,
        state: missed ? "missed" : body.CallStatus,
      });
      return "ignore";
    });
    if (result === "retry") {
      const user = await auth.getUser(uid);
      const retry = (await ref.get()).data();
      if (!retry) return "ignore";
      if (
        !user.disabled &&
        user.phoneNumber &&
        (!body.To || body.To === user.phoneNumber) &&
        retry.attempt === 2 &&
        !retry.acknowledged
      )
        await send(uid, trip, 2, user.phoneNumber);
      else await ref.update({ state: "missed", finished: true });
    }
    return result;
  }
  return { trigger, stop, callback };
}
module.exports = { createService, allowance, freePlan };

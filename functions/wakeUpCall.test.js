const { test, after } = require("node:test");
const assert = require("node:assert/strict");
const { randomUUID } = require("node:crypto");
const { createService, allowance } = require("./wakeUpCall");
const admin = require("firebase-admin");
const {
  initializeTestEnvironment,
  assertFails,
  assertSucceeds,
} = require("@firebase/rules-unit-testing");
const { doc, setDoc, getDoc } = require("firebase/firestore");
const now = new Date();
const emulator = process.env.FIRESTORE_EMULATOR_HOST;
const integration = emulator ? test : test.skip;
const projectId = "demo-snooze";
const app = admin.initializeApp({ projectId });
const db = app.firestore();
after(async () => app.delete());

function fixture() {
  const uid = randomUUID();
  const context = { auth: { uid, token: {} } };
  const data = { tripID: randomUUID(), arrivedAt: +now, timeZone: "UTC" };
  const requests = [];
  const deps = {
    db,
    clock: () => now,
    from: "service",
    callbackURL: "https://example.com/status",
    auth: { getUser: async () => ({ phoneNumber: "verified" }) },
    calls: {
      create: async (request) => {
        requests.push(request);
        return { sid: "call" + requests.length };
      },
    },
  };
  const service = createService(deps);
  const query = { uid, trip: data.tripID, attempt: "1" };
  const status = (CallStatus, extra = {}) =>
    service.callback(query, { CallStatus, CallSid: "call1", ...extra });
  return {
    deps,
    context,
    data,
    requests,
    service,
    status,
    query,
    ref: db.doc("Users/" + uid + "/Subscription/current"),
  };
}

test("authentication, verified phone and UUID required", async () => {
  const { context, data, service, deps } = fixture();
  await assert.rejects(service.trigger(data, {}), { code: "unauthenticated" });
  await assert.rejects(service.trigger({}, context), {
    code: "invalid-argument",
  });
  deps.auth.getUser = async () => ({});
  await assert.rejects(service.trigger(data, context), {
    code: "failed-precondition",
  });
});
test("expired, unverified, exhausted and fake admin plans fail closed", () => {
  for (const sub of [
    { subscriptionType: "admin" },
    {
      subscriptionType: "workWarriorAnnual",
      expiryDate: new Date(+now + 10000),
    },
    {
      subscriptionType: "commuterMonthly",
      verifiedBy: "migration",
      monthlyTripsUsed: 30,
      expiryDate: new Date(+now + 10000),
    },
    {
      subscriptionType: "workWarriorAnnual",
      verifiedBy: "apple",
      expiryDate: new Date(+now - 1000),
      lastFreeTripDate: now,
    },
    {
      subscriptionType: "lightPack",
      verifiedBy: "migration",
      lightPackTripsRemaining: 0,
    },
    { lastFreeTripDate: now },
  ])
    assert.throws(() => allowance(sub, now, "UTC", false));
  assert.ok(
    allowance(
      { lastFreeTripDate: new Date(+now - 86400000) },
      now,
      "UTC",
      false,
    ),
  );
});
integration(
  "concurrent instances and sequential retries place one call and count once",
  async () => {
    const { context, data, service, deps, requests, ref } = fixture();
    await Promise.all([
      service.trigger({ ...data, to: "untrusted" }, context),
      createService(deps).trigger(data, context),
    ]);
    assert.equal((await service.trigger(data, context)).state, "requested");
    assert.equal(requests.length, 1);
    assert.equal(requests[0].to, "verified");
    assert.equal((await ref.get()).data().totalTripsCompleted, 1);
    await assert.rejects(
      service.trigger({ ...data, tripID: randomUUID() }, context),
      { code: "resource-exhausted" },
    );
  },
);
integration("independent riders can arrive together", async () => {
  const a = fixture(),
    b = fixture();
  await Promise.all([a, b].map((x) => x.service.trigger(x.data, x.context)));
  assert.equal(a.requests.length + b.requests.length, 2);
});
integration("stale and acknowledged trips cannot start a call", async () => {
  const { context, data, service, requests } = fixture();
  await assert.rejects(
    service.trigger({ ...data, arrivedAt: +now - 91000 }, context),
    { code: "failed-precondition" },
  );
  await service.stop(data, context);
  await service.trigger(data, context);
  assert.equal(requests.length, 0);
});
integration(
  "provider timeout is not retried or counted on replay",
  async () => {
    const { deps, service, context, data, ref } = fixture();
    let count = 0;
    deps.calls.create = async () => {
      count++;
      throw Error("timeout");
    };
    await assert.rejects(service.trigger(data, context), {
      code: "unavailable",
    });
    assert.equal((await service.trigger(data, context)).state, "unknown");
    assert.equal(count, 1);
    assert.equal((await ref.get()).exists, false);
  },
);
for (const reason of ["busy", "no-answer", "machine"])
  integration(
    reason + " retries only once including duplicate callbacks",
    async () => {
      const { service, context, data, status, requests, query, ref } =
        fixture();
      await service.trigger(data, context);
      if (reason === "machine")
        assert.equal(
          await status("in-progress", { AnsweredBy: "machine_start" }),
          "ignore",
        );
      const event = reason === "machine" ? "completed" : reason;
      await Promise.all([status(event), status(event)]);
      await service.callback(
        { ...query, attempt: "2" },
        { CallSid: "call2", CallStatus: "no-answer" },
      );
      assert.equal(requests.length, 2);
      assert.equal((await ref.get()).data().totalTripsCompleted, 1);
    },
  );
integration(
  "human answer plays message, acknowledgment suppresses retries",
  async () => {
    const { service, context, data, status, requests } = fixture();
    await service.trigger(data, context);
    assert.equal(await status("in-progress", { AnsweredBy: "human" }), "speak");
    await service.stop(data, context);
    await status("busy");
    assert.equal(requests.length, 1);
  },
);
integration(
  "rules enforce trip privacy and server-only usage, subscriptions and calls",
  async () => {
    const env = await initializeTestEnvironment({
      projectId,
      firestore: {
        rules: require("fs").readFileSync("../firestore.rules", "utf8"),
      },
    });
    try {
      const mine = env.authenticatedContext("me").firestore();
      const other = env.authenticatedContext("other").firestore();
      for (const path of [
        "Users/me/Trips/one",
        "users/me/quickDestinations/one",
        "users/me/favorites/one",
      ]) {
        await assertSucceeds(setDoc(doc(mine, path), { item: 1 }));
        await assertFails(getDoc(doc(other, path)));
      }
      for (const path of [
        "Users/me",
        "Users/me/Subscription/current",
        "Users/me/wakeCalls/one",
        "Users/me/private/store",
        "PremiumAccessCodes/one",
      ]) {
        await assertFails(
          setDoc(doc(mine, path), { subscriptionType: "admin", CallCount: 77 }),
        );
        await assertFails(getDoc(doc(other, path)));
      }
    } finally {
      await env.cleanup();
    }
  },
);

test("verified expired plan falls back to one free trip", () => {
  const delta = allowance(
    {
      subscriptionType: "workWarriorAnnual",
      verifiedBy: "apple",
      expiryDate: new Date(+now - 1000),
    },
    now,
    "UTC",
    false,
  );
  assert.equal(delta.subscriptionType, "free");
  assert.equal(delta.freeTripsUsed, 1);
});
integration(
  "provider rejection does not consume allowance or redial",
  async () => {
    const { deps, service, context, data, ref } = fixture();
    let count = 0;
    deps.calls.create = async () => {
      count++;
      throw Object.assign(Error("rejected"), { status: 400 });
    };
    await assert.rejects(service.trigger(data, context), {
      code: "unavailable",
    });
    assert.equal((await service.trigger(data, context)).state, "rejected");
    assert.equal(count, 1);
    assert.equal((await ref.get()).exists, false);
  },
);
integration(
  "late, wrong SID and failed events never initiate a retry",
  async () => {
    const { deps, service, context, data, requests, query, status } = fixture();
    await service.trigger(data, context);
    await status("busy", { CallSid: "unrelated" });
    const later = createService({
      ...deps,
      clock: () => new Date(+now + 91000),
    });
    await later.callback(query, { CallStatus: "busy", CallSid: "call1" });
    await status("failed");
    assert.equal(requests.length, 1);
  },
);
integration("invalid time zone and future arrival make no call", async () => {
  const { service, context, data, requests } = fixture();
  await assert.rejects(
    service.trigger({ ...data, timeZone: "No/Zone" }, context),
    { code: "invalid-argument" },
  );
  await assert.rejects(
    service.trigger({ ...data, arrivedAt: +now + 30000 }, context),
    { code: "failed-precondition" },
  );
  assert.equal(requests.length, 0);
});

integration(
  "signed completion after timeout counts once without a blind redial",
  async () => {
    const { deps, service, context, data, status, ref } = fixture();
    let count = 0;
    deps.calls.create = async () => {
      count++;
      throw Error("timeout");
    };
    await assert.rejects(service.trigger(data, context), {
      code: "unavailable",
    });
    await status("completed");
    await status("completed");
    assert.equal(count, 1);
    assert.equal((await ref.get()).data().totalTripsCompleted, 1);
  },
);
integration(
  "a new phone number never receives the previous number's retry",
  async () => {
    const { service, context, data, status, requests } = fixture();
    await service.trigger(data, context);
    await status("busy", { To: "old-number" });
    assert.equal(requests.length, 1);
  },
);
test("January month-end allowance resets on the last day of February", () => {
  const date = new Date("2027-01-31T12:00:00Z");
  const allowanceDelta = allowance(
    {
      subscriptionType: "commuterAnnual",
      verifiedBy: "migration",
      expiryDate: new Date("2028-01-01"),
    },
    date,
    "UTC",
    false,
  );
  assert.equal(
    allowanceDelta.monthlyTripsResetDate.toISOString(),
    "2027-02-28T12:00:00.000Z",
  );
});

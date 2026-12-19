const { test, after } = require("node:test");
const assert = require("node:assert/strict");
const { randomUUID } = require("node:crypto");
process.env.GCLOUD_PROJECT = "demo-snooze";
process.env.TWILIO_ACCOUNT_SID = "AC" + "1".repeat(32);
process.env.TWILIO_AUTH_TOKEN = randomUUID();
process.env.TWILIO_CALLBACK_URL = "https://example.invalid/wakeUpStatus";
const api = require("./index");
const admin = require("firebase-admin");
const twilio = require("twilio");
const integration = process.env.FIRESTORE_EMULATOR_HOST ? test : test.skip;
const uid = randomUUID();
const context = { auth: { uid, token: {} } };
after(async () => admin.app().delete());

test("account deletion requires explicit confirmation and recent authentication", async () => {
  await assert.rejects(api.deleteSnoozeAccount.run({ confirm: true }, {}), {
    code: "unauthenticated",
  });
  await assert.rejects(
    api.deleteSnoozeAccount.run({ confirm: true }, context),
    { code: "failed-precondition" },
  );
  await assert.rejects(
    api.deleteSnoozeAccount.run(
      { confirm: false },
      { auth: { uid, token: { auth_time: Date.now() / 1000 } } },
    ),
    { code: "failed-precondition" },
  );
});

test("reject anonymous purchase, missing transaction, non-admin grant and unlisted web price", async () => {
  await assert.rejects(api.purchaseAccount.run({}, {}), {
    code: "unauthenticated",
  });
  await assert.rejects(api.verifyPurchase.run({}, context), {
    code: "invalid-argument",
  });
  await assert.rejects(api.generatePremiumAccessCode.run({}, context), {
    code: "permission-denied",
  });
  await assert.rejects(
    api.createCheckoutSession.run({ priceId: "unknown" }, context),
    { code: "invalid-argument" },
  );
});

integration(
  "purchase account binding persists across concurrent requests",
  async () => {
    const [a, b] = await Promise.all([
      api.purchaseAccount.run({}, context),
      api.purchaseAccount.run({}, context),
    ]);
    assert.ok(a.token);
    assert.equal(a.token, b.token);
  },
);

integration("only a signed voice request can play the message", async () => {
  const trip = randomUUID();
  const query = { uid, trip, attempt: "1" };
  const suffix = "?" + new URLSearchParams(query);
  const body = {
    CallSid: "test",
    CallStatus: "in-progress",
    AnsweredBy: "human",
  };
  const ref = admin.firestore().doc("Users/" + uid + "/wakeCalls/" + trip);
  await ref.create({ attempt: 1, sid: "test", state: "requested" });
  let result;
  const res = {
    sendStatus(code) {
      result = code;
    },
    type() {
      return this;
    },
    send(xml) {
      result = xml;
    },
  };
  const req = {
    method: "POST",
    originalUrl: "/wakeUpStatus" + suffix,
    query,
    body,
    get: () => "invalid",
  };
  await api.wakeUpStatus(req, res);
  assert.equal(result, 403);
  req.get = () =>
    twilio.getExpectedTwilioSignature(
      process.env.TWILIO_AUTH_TOKEN,
      process.env.TWILIO_CALLBACK_URL + suffix,
      body,
    );
  await api.wakeUpStatus(req, res);
  assert.match(result, /<Say loop="2">/);
  await ref.update({ acknowledged: true });
  await api.wakeUpStatus(req, res);
  assert.match(result, /<Hangup/);
});

integration(
  "existing verified subscriptions block duplicate cross-platform checkout",
  async () => {
    const id = randomUUID();
    const rider = { auth: { uid: id, token: {} } };
    const ref = admin.firestore().doc("Users/" + id + "/Subscription/current");
    await ref.set({
      subscriptionType: "workWarriorAnnual",
      verifiedBy: "stripe",
      expiryDate: new Date(Date.now() + 60000),
    });
    await assert.rejects(api.purchaseAccount.run({}, rider), {
      code: "failed-precondition",
    });
    await ref.update({ verifiedBy: "apple" });
    process.env.STRIPE_PRICE_MONTHLY = "staging";
    await assert.rejects(
      api.createCheckoutSession.run({ priceId: "staging" }, rider),
      { code: "failed-precondition" },
    );
  },
);

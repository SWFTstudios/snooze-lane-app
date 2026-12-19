const functions = require("firebase-functions/v1");
const admin = require("firebase-admin");
const twilio = require("twilio");
const { randomUUID } = require("node:crypto");
const { createService } = require("./wakeUpCall");
const { HttpsError } = functions.https;
admin.initializeApp();
const db = admin.firestore();
const auth = admin.auth();

function uid(context) {
  if (!context.auth?.uid)
    throw new HttpsError("unauthenticated", "Sign in first.");
  return context.auth.uid;
}

const voice = functions.runWith({
  secrets: ["TWILIO_ACCOUNT_SID", "TWILIO_AUTH_TOKEN", "TWILIO_FROM"],
});
function service() {
  const callbackURL = process.env.TWILIO_CALLBACK_URL;
  if (!callbackURL || !/^https:\/\/[^?#]+$/.test(callbackURL))
    throw new HttpsError(
      "failed-precondition",
      "Missing voice callback configuration.",
    );
  const client = twilio(
    process.env.TWILIO_ACCOUNT_SID,
    process.env.TWILIO_AUTH_TOKEN,
    { timeout: 10000, autoRetry: false },
  );
  return createService({
    db,
    auth,
    calls: client.calls,
    from: process.env.TWILIO_FROM,
    callbackURL,
  });
}
exports.makeCallOnTrigger = voice.https.onCall((data, context) =>
  service().trigger(data, context),
);
exports.acknowledgeWakeUp = voice.https.onCall((data, context) =>
  service().stop(data, context),
);
exports.wakeUpStatus = voice.https.onRequest(async (req, res) => {
  const query = req.originalUrl.split("?")[1];
  if (
    req.method !== "POST" ||
    !query ||
    !req.get("X-Twilio-Signature") ||
    !twilio.validateRequest(
      process.env.TWILIO_AUTH_TOKEN,
      req.get("X-Twilio-Signature"),
      process.env.TWILIO_CALLBACK_URL + "?" + query,
      req.body,
    )
  )
    return res.sendStatus(403);
  const action = await service().callback(req.query, req.body);
  const response = new twilio.twiml.VoiceResponse();
  if (action === "speak")
    response.say(
      { loop: 2 },
      "This is Snoozelane. You are approaching your stop.",
    );
  else response.hangup();
  res.type("text/xml").send(response.toString());
});

exports.purchaseAccount = functions.https.onCall(async (_, context) => {
  const ref = db.doc("Users/" + uid(context) + "/private/store");
  return db.runTransaction(async (tx) => {
    const plan = (
      await tx.get(db.doc("Users/" + uid(context) + "/Subscription/current"))
    ).data();
    if (
      plan &&
      plan.subscriptionType !== "free" &&
      plan.verifiedBy !== "apple" &&
      plan.expiryDate?.toMillis() > Date.now()
    )
      throw new HttpsError(
        "failed-precondition",
        "You already have an active plan.",
      );
    const current = (await tx.get(ref)).data();
    if (current) return current;
    const record = { token: randomUUID() };
    tx.create(ref, record);
    return record;
  });
});

exports.verifyPurchase = functions.https.onCall(async (data, context) => {
  const user = uid(context);
  const { verifyPurchase } = require("./purchases");
  return verifyPurchase(db, user, data?.transaction);
});

exports.deleteSnoozeAccount = functions
  .runWith({ timeoutSeconds: 300, secrets: ["STRIPE_SECRET_KEY"] })
  .https.onCall(async (data, context) => {
    const user = uid(context);
    if (
      data?.confirm !== true ||
      !(context.auth.token.auth_time >= Date.now() / 1000 - 300)
    )
      throw new HttpsError(
        "failed-precondition",
        "Sign in again before deleting your account.",
      );
    const sub = (
      await db.doc("Users/" + user + "/Subscription/current").get()
    ).data();
    if (sub?.stripeSubscriptionId) {
      const stripe = require("stripe")(process.env.STRIPE_SECRET_KEY);
      const web = await stripe.subscriptions.retrieve(sub.stripeSubscriptionId);
      if (web.metadata.userId !== user)
        throw new HttpsError(
          "failed-precondition",
          "Contact support to unlink web billing.",
        );
      if (!["canceled", "incomplete_expired"].includes(web.status))
        await stripe.subscriptions.cancel(web.id);
    }
    await admin
      .storage()
      .bucket()
      .deleteFiles({ prefix: "trip-logs/" + user + "/" });
    const reviews = await db
      .collection("Reviews")
      .where("userId", "==", user)
      .get();
    await Promise.all(reviews.docs.map((doc) => doc.ref.delete()));
    await db.recursiveDelete(db.doc("Users/" + user));
    await db.recursiveDelete(db.doc("users/" + user));
    await auth.deleteUser(user);
    return { deleted: true };
  });

Object.assign(exports, require("./webBilling"));

// Existing website clients remain separate from iOS App Store purchases.
const functions = require("firebase-functions/v1");
const { HttpsError } = functions.https;
const admin = require("firebase-admin");
const { randomBytes } = require("node:crypto");
const { freePlan } = require("./wakeUpCall");
const db = admin.firestore();
const stripe = () => require("stripe")(process.env.STRIPE_SECRET_KEY);
const subscription = (id) => db.doc("Users/" + id + "/Subscription/current");
function user(context) {
  if (!context.auth?.uid)
    throw new HttpsError("unauthenticated", "Sign in first.");
  return context.auth.uid;
}
function tier(price) {
  if (price && price === process.env.STRIPE_PRICE_MONTHLY)
    return "workWarriorMonthly";
  if (price && price === process.env.STRIPE_PRICE_ANNUAL)
    return "workWarriorAnnual";
  throw new HttpsError("invalid-argument", "Unknown price.");
}
exports.createCheckoutSession = functions
  .runWith({ secrets: ["STRIPE_SECRET_KEY"] })
  .https.onCall(async (data, context) => {
    const userId = user(context);
    tier(data?.priceId);
    const plan = (await subscription(userId).get()).data();
    if (
      plan &&
      plan.subscriptionType !== "free" &&
      plan.expiryDate?.toMillis() > Date.now()
    )
      throw new HttpsError(
        "failed-precondition",
        "You already have an active plan.",
      );
    const session = await stripe().checkout.sessions.create({
      line_items: [{ price: data.priceId, quantity: 1 }],
      mode: "subscription",
      success_url: process.env.STRIPE_SUCCESS_URL,
      cancel_url: process.env.STRIPE_CANCEL_URL,
      metadata: { userId },
      subscription_data: { metadata: { userId } },
    });
    return { sessionId: session.id, sessionUrl: session.url };
  });

exports.stripeWebhook = functions
  .runWith({ secrets: ["STRIPE_SECRET_KEY", "STRIPE_WEBHOOK_SECRET"] })
  .https.onRequest(async (req, res) => {
    const api = stripe();
    let event;
    try {
      event = api.webhooks.constructEvent(
        req.rawBody,
        req.get("stripe-signature"),
        process.env.STRIPE_WEBHOOK_SECRET,
      );
    } catch {
      return res.sendStatus(400);
    }
    const payload = event.data.object;
    const id =
      payload.object === "subscription" ? payload.id : payload.subscription;
    if (!id) return res.sendStatus(200);
    const sub = await api.subscriptions.retrieve(id);
    const uid = sub.metadata.userId;
    if (!uid) return res.sendStatus(200);
    const plan = tier(sub.items.data[0].price.id);
    const ref = subscription(uid);
    try {
      await admin.auth().getUser(uid);
    } catch (error) {
      if (error.code === "auth/user-not-found") return res.sendStatus(200);
      throw error;
    }
    await db.runTransaction(async (tx) => {
      const previous = (await tx.get(ref)).data() || freePlan(uid, new Date());
      if (
        previous.verifiedBy === "apple" &&
        previous.expiryDate?.toMillis() > Date.now()
      )
        return;
      if (previous.stripeCreated > sub.created) return;
      const active = ["active", "trialing"].includes(sub.status);
      tx.set(ref, {
        ...previous,
        userId: uid,
        verifiedBy: "stripe",
        stripeSubscriptionId: sub.id,
        stripeCreated: sub.created,
        stripeCustomerId: sub.customer,
        subscriptionType: active ? plan : "free",
        expiryDate: new Date(sub.current_period_end * 1000),
      });
    });
    res.sendStatus(200);
  });

exports.generatePremiumAccessCode = functions.https.onCall(
  async (data, context) => {
    const uid = user(context);
    if (context.auth.token.admin !== true)
      throw new HttpsError("permission-denied", "Admin required.");
    const duration = data?.duration ?? 365;
    if (!Number.isInteger(duration) || duration < 1 || duration > 3650)
      throw new HttpsError("invalid-argument", "Invalid duration.");
    const accessCode =
      "SNOOZE-" + randomBytes(12).toString("hex").toUpperCase();
    const expiresAt = new Date(Date.now() + duration * 86400000);
    await db
      .collection("PremiumAccessCodes")
      .doc(accessCode)
      .create({
        code: accessCode,
        isUsed: false,
        createdBy: uid,
        createdAt: new Date(),
        expiresAt,
        subscriptionDuration: duration,
        description: String(data.description || "Premium").slice(0, 200),
        subscriptionType: "premium",
        verified: true,
      });
    return { accessCode, expiresAt: expiresAt.toISOString(), duration };
  },
);

exports.validatePremiumAccessCode = functions.https.onCall(
  async (data, context) => {
    const uid = user(context);
    const code = String(data?.accessCode || "")
      .trim()
      .toUpperCase();
    if (!/^SNOOZE-[A-Z0-9]{8,32}$/.test(code))
      throw new HttpsError("invalid-argument", "Invalid code.");
    const ref = db.collection("PremiumAccessCodes").doc(code);
    return db.runTransaction(async (tx) => {
      const grant = (await tx.get(ref)).data();
      if (
        !grant?.verified ||
        grant.isUsed ||
        !(grant.expiresAt?.toMillis() > Date.now())
      )
        throw new HttpsError("not-found", "Code not available.");
      const current =
        (await tx.get(subscription(uid))).data() || freePlan(uid, new Date());
      if (
        current.subscriptionType !== "free" &&
        current.expiryDate?.toMillis() > Date.now()
      )
        throw new HttpsError("failed-precondition", "Plan already active.");
      const expiryDate = new Date(
        Date.now() + grant.subscriptionDuration * 86400000,
      );
      tx.update(ref, { isUsed: true, usedAt: new Date() });
      tx.set(subscription(uid), {
        ...current,
        verifiedBy: "grant",
        subscriptionType: "workWarriorAnnual",
        expiryDate,
      });
      return { success: true, expiryDate: expiryDate.toISOString() };
    });
  },
);

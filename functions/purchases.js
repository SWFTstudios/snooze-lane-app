const {
  SignedDataVerifier,
  Environment,
} = require("@apple/app-store-server-library");
const { HttpsError } = require("firebase-functions/v1").https;
const { readFileSync } = require("node:fs");
const { freePlan } = require("./wakeUpCall");
const products = new Map([
  ["com.swftstudios.snoozelane.workwarrior.monthly", "workWarriorMonthly"],
  ["com.swftstudios.snoozelane.workwarrior.annual", "workWarriorAnnual"],
  ["com.swftstudios.snoozelane.premium.monthly", "workWarriorMonthly"],
  ["com.swftstudios.snoozelane.premium.yearly", "workWarriorAnnual"],
]);
exports.verifyPurchase = async (db, uid, signed) => {
  if (typeof signed !== "string" || signed.length > 65536)
    throw new HttpsError("invalid-argument", "Missing transaction.");
  const appID = Number(process.env.APPLE_APP_ID);
  if (!Number.isSafeInteger(appID) || appID < 1)
    throw new HttpsError("failed-precondition", "Store unavailable.");
  const environment =
    process.env.APPLE_ENVIRONMENT === "Sandbox"
      ? Environment.SANDBOX
      : Environment.PRODUCTION;
  const verifier = new SignedDataVerifier(
    [readFileSync(__dirname + "/apple/AppleRootCA-G3.cer")],
    true,
    environment,
    "com.swftstudios.SnoozeLane",
    appID,
  );
  const purchase = await verifier.verifyAndDecodeTransaction(signed);
  const type = products.get(purchase.productId);
  if (
    !type ||
    !purchase.appAccountToken ||
    !purchase.originalTransactionId ||
    !purchase.expiresDate
  )
    throw new HttpsError("permission-denied", "Unknown purchase.");
  const ref = db.doc("Users/" + uid + "/Subscription/current");
  return db.runTransaction(async (tx) => {
    const account = (
      await tx.get(db.doc("Users/" + uid + "/private/store"))
    ).data();
    if (purchase.appAccountToken.toLowerCase() !== account?.token)
      throw new HttpsError(
        "permission-denied",
        "This purchase is associated with another account.",
      );
    const sub = (await tx.get(ref)).data() || freePlan(uid, new Date());
    if (sub.appleSignedDate >= purchase.signedDate) return { updated: false };
    const valid =
      !purchase.revocationDate &&
      !purchase.isUpgraded &&
      purchase.expiresDate > Date.now();
    if (!valid && sub.appleOriginalID !== purchase.originalTransactionId)
      return { updated: false };
    tx.set(ref, {
      ...sub,
      verifiedBy: "apple",
      appleSignedDate: purchase.signedDate,
      appleOriginalID: purchase.originalTransactionId,
      subscriptionType: valid ? type : "free",
      expiryDate: new Date(purchase.expiresDate),
    });
    return { updated: true };
  });
};

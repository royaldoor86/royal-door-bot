import * as functions from "firebase-functions";
import * as admin from "firebase-admin";
import {grantRoyalXP} from "./xpGrant";

export const purchaseVerification = functions.region("us-central1").https.onCall(async (data, context) => {
  if (!context.auth) {
    throw new functions.https.HttpsError("unauthenticated", "يجب تسجيل الدخول أولاً");
  }

  const verificationId = typeof data?.verificationId === "string" ? data.verificationId.trim() : "";
  if (!verificationId) {
    throw new functions.https.HttpsError("invalid-argument", "معرف حزمة التوثيق غير صالح");
  }

  const db = admin.firestore();
  const verificationRef = db.collection("verifications").doc(verificationId);
  const userRef = db.collection("users").doc(context.auth.uid);

  const result = await db.runTransaction(async (transaction) => {
    const verificationSnapshot = await transaction.get(verificationRef);
    const userSnapshot = await transaction.get(userRef);

    if (!verificationSnapshot.exists) {
      throw new functions.https.HttpsError("not-found", "حزمة التوثيق غير موجودة");
    }
    const packageData = verificationSnapshot.data() || {};
    if (packageData.isActive !== true) {
      throw new functions.https.HttpsError("failed-precondition", "حزمة التوثيق غير متاحة");
    }

    const price = Number(packageData.price ?? 0);
    const stars = Number(userSnapshot.data()?.stars ?? 0);
    if (!Number.isFinite(price) || price < 0 || !Number.isFinite(stars) || stars < price) {
      throw new functions.https.HttpsError("failed-precondition", "رصيد النجوم غير كافٍ");
    }

    transaction.update(userRef, {
      stars: admin.firestore.FieldValue.increment(-price),
      verificationColor: packageData.color ?? "#2196F3",
      isVerified: true,
      activeVerificationId: verificationId,
      verificationName: packageData.name ?? "توثيق حساب",
      verificationPurchasedAt: admin.firestore.FieldValue.serverTimestamp(),
    });

    const logRef = db.collection("purchase_logs").doc();
    transaction.set(logRef, {
      userId: context.auth.uid,
      type: "account_verification",
      verificationId,
      packageName: packageData.name ?? "توثيق حساب",
      cost: price,
      currency: "stars",
      timestamp: admin.firestore.FieldValue.serverTimestamp(),
    });

    return {success: true, price};
  });
  await grantRoyalXP(context.auth.uid, "verification");
  return result;
});

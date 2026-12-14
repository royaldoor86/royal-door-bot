import * as functions from "firebase-functions";
import * as admin from "firebase-admin";

const REWARD_POINTS = 10;
const PROVIDER_IDS: Record<string, string> = {
  phone: "phone",
  google: "google.com",
  facebook: "facebook.com",
};

export const claimVerificationReward = functions.region("us-central1").https.onCall(async (data, context) => {
  if (!context.auth) {
    throw new functions.https.HttpsError("unauthenticated", "يجب تسجيل الدخول أولاً");
  }

  const provider = typeof data?.provider === "string" ? data.provider : "";
  const providerId = PROVIDER_IDS[provider];
  if (!providerId) {
    throw new functions.https.HttpsError("invalid-argument", "طريقة التوثيق غير مدعومة");
  }

  const authUser = await admin.auth().getUser(context.auth.uid);
  const isVerified = provider === "phone"
    ? Boolean(authUser.phoneNumber)
    : authUser.providerData.some((item) => item.providerId === providerId);
  if (!isVerified) {
    throw new functions.https.HttpsError("failed-precondition", "طريقة التوثيق غير مكتملة");
  }

  const db = admin.firestore();
  const userRef = db.collection("users").doc(context.auth.uid);
  let awarded = false;

  await db.runTransaction(async (transaction) => {
    const userSnapshot = await transaction.get(userRef);
    if (!userSnapshot.exists) {
      throw new functions.https.HttpsError("not-found", "المستخدم غير موجود");
    }

    const userData = userSnapshot.data() || {};
    const rewards = (userData.verificationRewards || {}) as Record<string, unknown>;
    if (rewards[provider] === true) return;

    transaction.update(userRef, {
      points: admin.firestore.FieldValue.increment(REWARD_POINTS),
      [`verificationRewards.${provider}`]: true,
    });
    awarded = true;
  });

  return {success: true, awarded, points: awarded ? REWARD_POINTS : 0};
});

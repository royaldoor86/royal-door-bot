import * as functions from "firebase-functions";
import * as admin from "firebase-admin";

const db = admin.firestore();
const REWARD_POINTS = 5;
const REWARD_STARS = 5;
const INVITEE_WELCOME_STARS = 50;

export const processReferral = functions.region("us-central1").https.onCall(async (data, context) => {
  if (!context.auth) {
    throw new functions.https.HttpsError("unauthenticated", "يجب تسجيل الدخول أولاً");
  }

  const inviteCode = typeof data?.inviteCode === "string" ? data.inviteCode.trim() : "";
  const uid = context.auth.uid;
  if (!inviteCode) return {success: false, reason: "empty_code"};

  const userRef = db.collection("users").doc(uid);
  const ambassadorQuery = await db.collection("users")
    .where("royalId", "==", inviteCode)
    .limit(1)
    .get();

  if (ambassadorQuery.empty) {
    return {success: false, reason: "invalid_code"};
  }

  const ambassadorRef = ambassadorQuery.docs[0].ref;
  if (ambassadorRef.id === uid) {
    return {success: false, reason: "self_referral"};
  }

  const referralRef = ambassadorRef.collection("referrals").doc(uid);
  const referralSnap = await referralRef.get();
  if (referralSnap.exists) {
    return {success: false, reason: "already_processed"};
  }

  const userSnap = await userRef.get();
  if (!userSnap.exists) {
    throw new functions.https.HttpsError("failed-precondition", "بيانات المستخدم غير جاهزة");
  }

  const userData = userSnap.data() || {};
  const existingReferrer = userData.referredByUid;
  if (existingReferrer) {
    return {success: false, reason: "already_referred"};
  }

  await db.runTransaction(async (tx) => {
    const freshReferral = await tx.get(referralRef);
    if (freshReferral.exists) return;

    const freshAmbassador = await tx.get(ambassadorRef);
    if (!freshAmbassador.exists) {
      throw new functions.https.HttpsError("not-found", "السفير غير موجود");
    }

    tx.update(ambassadorRef, {
      "points": admin.firestore.FieldValue.increment(REWARD_POINTS),
      "stars": admin.firestore.FieldValue.increment(REWARD_STARS),
      "agentData.invitedCount": admin.firestore.FieldValue.increment(1),
      "agentData.referralPoints": admin.firestore.FieldValue.increment(REWARD_POINTS),
      "agentData.referralStars": admin.firestore.FieldValue.increment(REWARD_STARS),
      "agentData.referralEarnings": admin.firestore.FieldValue.increment(REWARD_POINTS),
    });

    tx.set(referralRef, {
      uid,
      name: userData.name || context.auth?.token.name || "مستخدم جديد",
      joinedAt: admin.firestore.FieldValue.serverTimestamp(),
      rewardPoints: REWARD_POINTS,
      rewardStars: REWARD_STARS,
      reward: REWARD_POINTS,
      inviteCode,
    });

    tx.update(userRef, {
      referredByUid: ambassadorRef.id,
      referredByCode: inviteCode,
      referralProcessedAt: admin.firestore.FieldValue.serverTimestamp(),
      stars: admin.firestore.FieldValue.increment(INVITEE_WELCOME_STARS),
    });
  });

  return {success: true, rewardPoints: REWARD_POINTS, rewardStars: REWARD_STARS};
});

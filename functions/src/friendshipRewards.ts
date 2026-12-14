import * as functions from "firebase-functions";
import * as admin from "firebase-admin";

const db = admin.firestore();

export const convertFriendshipReward = functions.region("us-central1").https.onCall(async (data, context) => {
  if (!context.auth) {
    throw new functions.https.HttpsError("unauthenticated", "يجب تسجيل الدخول أولاً");
  }

  const uid = context.auth.uid;
  const userRef = db.collection("users").doc(uid);
  const logRef = userRef.collection("friendly_logs").doc();
  const result = await db.runTransaction(async (tx) => {
    const userSnap = await tx.get(userRef);
    if (!userSnap.exists) {
      throw new functions.https.HttpsError("not-found", "المستخدم غير موجود");
    }

    const userData = userSnap.data() || {};
    const agentData = (userData.agentData || {}) as Record<string, unknown>;
    const friendlyCoins = Number(agentData.friendlyCoins || 0);
    if (!Number.isFinite(friendlyCoins) || friendlyCoins < 50) {
      throw new functions.https.HttpsError("failed-precondition", "رصيد مكافأة الصداقة غير كافٍ");
    }

    const starsToReceive = Math.floor(friendlyCoins);
    const xpToReceive = Math.floor(starsToReceive / 20);
    tx.update(userRef, {
      stars: admin.firestore.FieldValue.increment(starsToReceive),
      royalXP: admin.firestore.FieldValue.increment(xpToReceive),
      "agentData.friendlyCoins": 0,
    });
    tx.set(logRef, {
      action: "friendship_reward_conversion",
      points: 0,
      stars: starsToReceive,
      xp: xpToReceive,
      timestamp: admin.firestore.FieldValue.serverTimestamp(),
      message: `تم تحويل ${starsToReceive} من نجوم مكافأة الصداقة`,
    });
    return {starsToReceive, xpToReceive};
  });

  return {success: true, ...result};
});

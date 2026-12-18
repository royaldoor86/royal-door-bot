import * as functions from "firebase-functions";
import * as admin from "firebase-admin";

export const applyRoomPenalty = functions.https.onCall(async (data, context) => {
  if (!context.auth) {
    throw new functions.https.HttpsError("unauthenticated", "يجب تسجيل الدخول");
  }

  const roomId = String(data?.roomId ?? "");
  const userId = String(data?.userId ?? "");
  const field = data?.field === "stars" ? "stars" : "points";
  const amount = Number(data?.amount ?? 0);
  if (!roomId || !userId || ![10, 100, 500].includes(amount)) {
    throw new functions.https.HttpsError("invalid-argument", "بيانات العقوبة غير صحيحة");
  }
  if (userId === context.auth.uid) {
    throw new functions.https.HttpsError("permission-denied", "لا يمكنك معاقبة نفسك");
  }

  const db = admin.firestore();
  const roomRef = db.collection("rooms").doc(roomId);
  const userRef = db.collection("users").doc(userId);
  const callerRef = db.collection("users").doc(context.auth.uid);
  const logRef = roomRef.collection("penalty_logs").doc();

  await db.runTransaction(async (transaction) => {
    const roomSnap = await transaction.get(roomRef);
    if (!roomSnap.exists) {
      throw new functions.https.HttpsError("not-found", "الغرفة غير موجودة");
    }
    const room = roomSnap.data() ?? {};
    const admins = Array.isArray(room.admins) ? room.admins : [];
    const moderators = Array.isArray(room.moderators) ? room.moderators : [];
    const isOwnerOrAdmin = room.ownerId === context.auth!.uid ||
      admins.includes(context.auth!.uid);
    const isModerator = moderators.includes(context.auth!.uid);
    if (!isOwnerOrAdmin && !isModerator) {
      throw new functions.https.HttpsError("permission-denied", "لا تملك صلاحية العقوبة");
    }
    // المشرفون يحتاجون صلاحية العقوبة المحددة من المالك
    if (isModerator && !isOwnerOrAdmin) {
      const perms = (room.moderatorPermissions ?? {}) as Record<string, unknown>;
      if (perms["canPenalty"] !== true) {
        throw new functions.https.HttpsError("permission-denied", "لا تملك صلاحية العقوبة");
      }
    }

    const userSnap = await transaction.get(userRef);
    const callerSnap = await transaction.get(callerRef);
    if (!userSnap.exists) {
      throw new functions.https.HttpsError("not-found", "المستخدم غير موجود");
    }

    const balanceField = field === "stars" ? "stars" : "points";
    const auditField = field === "stars" ? "rewardStars" : "rewardGems";
    const current = Number(userSnap.data()?.[balanceField] ?? 0);
    const deducted = Math.min(Math.max(current, 0), amount);
    if (deducted <= 0) {
      throw new functions.https.HttpsError("failed-precondition", "رصيد المستخدم غير كافٍ");
    }

    transaction.update(userRef, {
      [balanceField]: admin.firestore.FieldValue.increment(-deducted),
      [auditField]: admin.firestore.FieldValue.increment(-deducted),
    });
    if (room.ownerId) {
      transaction.update(db.collection("users").doc(room.ownerId), {
        [balanceField]: admin.firestore.FieldValue.increment(deducted),
        [auditField]: admin.firestore.FieldValue.increment(deducted),
      });
    }
    transaction.set(logRef, {
      userId,
      userName: userSnap.data()?.name ?? "مستخدم",
      moderatorId: context.auth.uid,
      moderatorName: callerSnap.data()?.name ?? "مشرف",
      penaltyType: field,
      amount: deducted,
      reason: "عقوبة من إدارة الغرفة",
      timestamp: admin.firestore.FieldValue.serverTimestamp(),
    });
  });

  return {success: true};
});

// Cloud Function: إدارة النقاط والخبرة
import * as functions from "firebase-functions";
import * as admin from "firebase-admin";
import {levelFromXp, numberValue, xpForLevel} from "../levels";

// Placeholder: تحديث نقاط/خبرة المستخدم
export const updateUserPointsXP = functions.region("us-central1").https.onCall(async (data, context) => {
  if (!context.auth) throw new functions.https.HttpsError("unauthenticated", "يجب تسجيل الدخول");
  const adminDoc = await admin.firestore().collection("users").doc(context.auth.uid).get();
  const adminData = adminDoc.data() || {};
  const isPrivileged = adminData.role === "admin" ||
    adminData.role === "owner" ||
    adminData.isAdmin === true ||
    adminData.isOwner === true ||
    adminData.role === "developer";
  if (!adminDoc.exists || !isPrivileged) {
    throw new functions.https.HttpsError("permission-denied", "غير مصرح");
  }
  const {uid, stars, xp, level} = data;
  if (!uid) throw new functions.https.HttpsError("invalid-argument", "uid مطلوب");
  const userRef = admin.firestore().collection("users").doc(uid);
  const update: Record<string, number> = {};
  if (stars !== undefined) {
    update.stars = stars;
    update.stars = stars; // مزامنة مع النجوم للإصدارات القديمة
  }
  if (xp !== undefined) {
    const safeXp = Math.max(0, Math.floor(numberValue(xp)));
    const calculatedLevel = levelFromXp(safeXp);
    update.royalXP = safeXp;
    update.xp = safeXp; // مزامنة مع الحقل القديم
    update.userLevel = calculatedLevel;
    update.level = calculatedLevel;
  }
  if (level !== undefined && xp === undefined) {
    const safeLevel = Math.min(Math.max(Math.floor(numberValue(level, 1)), 1), 20);
    const levelXp = xpForLevel(safeLevel);
    update.royalXP = levelXp;
    update.xp = levelXp;
    update.userLevel = safeLevel;
    update.level = safeLevel;
  }
  if (Object.keys(update).length === 0) throw new functions.https.HttpsError("invalid-argument", "لا يوجد بيانات للتحديث");
  await userRef.set(update, {merge: true});
  return {success: true};
});

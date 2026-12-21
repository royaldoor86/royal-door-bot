import * as functions from "firebase-functions";
import * as admin from "firebase-admin";

const db = admin.firestore();
const ALLOWED_FIELDS = new Set([
  "downloadCount",
  "playCount",
  "failedCount",
  "lastPlayedAt",
]);

export const recordEffectStat = functions
  .region("us-central1")
  .https.onCall(async (data, context) => {
    if (!context.auth) {
      throw new functions.https.HttpsError(
        "unauthenticated",
        "يجب تسجيل الدخول",
      );
    }
    const effectId = String(data?.effectId ?? "").trim();
    const field = String(data?.field ?? "").trim();
    if (!effectId || effectId.length > 200 || !ALLOWED_FIELDS.has(field)) {
      throw new functions.https.HttpsError(
        "invalid-argument",
        "بيانات الإحصائية غير صالحة",
      );
    }
    const update: Record<string, unknown> = {
      updatedAt: admin.firestore.FieldValue.serverTimestamp(),
    };
    update[field] = field === "lastPlayedAt"
      ? admin.firestore.FieldValue.serverTimestamp()
      : admin.firestore.FieldValue.increment(1);
    await db.collection("effect_stats").doc(effectId).set(update, {
      merge: true,
    });
    return { success: true };
  });

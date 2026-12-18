import * as admin from "firebase-admin";
import {onCall, HttpsError} from "firebase-functions/v2/https";
import {CallableRequest} from "firebase-functions/v2/https";
import {grantRoyalXP} from "../xpGrant";
import {royalIdKey} from "../royalIdKey";

export const activateAgencyMember = onCall(
  {region: "us-central1", timeoutSeconds: 120},
  async (request: CallableRequest) => {
    if (!request.auth) {
      throw new HttpsError("unauthenticated", "يجب تسجيل الدخول");
    }

    const targetRoyalId = String(request.data?.targetRoyalId ?? "").trim();
    const currency = request.data?.currency;
    const amount = Number(request.data?.amount);
    const balanceField = currency === "points" ? "agencyGems" :
      currency === "stars" ? "agencyCoins" : null;
    const targetField = currency === "points" ? "points" :
      currency === "stars" ? "stars" : null;

    if (!targetRoyalId || !balanceField || !targetField ||
        !Number.isInteger(amount) || amount <= 0 || amount > 1000000) {
      throw new HttpsError("invalid-argument", "بيانات التفعيل غير صحيحة");
    }

    const db = admin.firestore();
    const leaderRef = db.collection("users").doc(request.auth.uid);
    let targetRef: admin.firestore.DocumentReference | null = null;
    // بحث غير حساس لحالة الأحرف عبر المفتاح المطبّع —
    // ثم النص الخام للحسابات القديمة التي لا تملك royalIdKey
    const idKey = royalIdKey(targetRoyalId);
    const targetByKey = await db.collection("users")
      .where("royalIdKey", "==", idKey).limit(1).get();
    if (!targetByKey.empty) {
      targetRef = targetByKey.docs[0].ref;
    }

    if (!targetRef) {
      const targetByRoyalId = await db.collection("users")
        .where("royalId", "==", targetRoyalId).limit(1).get();
      if (!targetByRoyalId.empty) {
        targetRef = targetByRoyalId.docs[0].ref;
      }
    }

    if (!targetRef) {
      const targetByShortId = await db.collection("users")
        .where("shortId", "==", targetRoyalId.toUpperCase()).limit(1).get();
      if (!targetByShortId.empty) {
        targetRef = targetByShortId.docs[0].ref;
      }
    }

    if (!targetRef) {
      const targetByShortKey = await db.collection("users")
        .where("shortIdKey", "==", idKey).limit(1).get();
      if (!targetByShortKey.empty) {
        targetRef = targetByShortKey.docs[0].ref;
      }
    }

    if (!targetRef) {
      const targetByUid = await db.collection("users").doc(targetRoyalId).get();
      if (targetByUid.exists) {
        targetRef = targetByUid.ref;
      }
    }

    if (!targetRef) {
      throw new HttpsError("not-found", "لم يتم العثور على عضو بهذا الآيدي الملكي");
    }

    if (targetRef.id === request.auth.uid) {
      throw new HttpsError("failed-precondition", "لا يمكن تفعيل حسابك بنفسك");
    }

    await db.runTransaction(async (transaction) => {
      const leaderSnap = await transaction.get(leaderRef);
      const targetSnap = await transaction.get(targetRef);
      const leaderData = leaderSnap.data() ?? {};
      const targetData = targetSnap.data() ?? {};
      const isAgent = leaderData.isAgent === true || leaderData.agentData != null;
      const balance = Number(leaderData[balanceField] ?? 0);

      if (!isAgent) {
        throw new HttpsError("permission-denied", "هذا الحساب ليس قائد بيت تفعيل");
      }
      if (!Number.isFinite(balance) || balance < amount) {
        throw new HttpsError("failed-precondition", "رصيد بيت التفعيل غير كافٍ");
      }

      transaction.update(leaderRef, {
        [balanceField]: balance - amount,
        "agentData.totalSupported": admin.firestore.FieldValue.increment(amount),
      });
      transaction.update(targetRef, {
        [targetField]: admin.firestore.FieldValue.increment(amount),
      });
      transaction.create(db.collection("guild_support_logs").doc(), {
        leaderId: request.auth.uid,
        targetId: targetRef.id,
        amount,
        currency,
        type: "growth_activation",
        timestamp: admin.firestore.FieldValue.serverTimestamp(),
        guildName: leaderData.agentData?.agencyName ?? "بيت تفعيل رويال",
        targetRoyalId,
        targetName: targetData.name ?? "",
      });
    });
    await grantRoyalXP(request.auth.uid, "agency");

    return {success: true, amount, currency};
  },
);
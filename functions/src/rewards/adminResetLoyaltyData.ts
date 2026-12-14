import * as admin from "firebase-admin";
import * as functions from "firebase-functions";
import {queueLoyaltyInboxNotification, sendLoyaltyPush} from "./loyaltyNotifications";

export const adminResetLoyaltyData = functions.region("us-central1").https.onCall(async (data, context) => {
  if (!context.auth) {
    throw new functions.https.HttpsError("unauthenticated", "يجب تسجيل الدخول أولاً");
  }

  const db = admin.firestore();
  const callerSnapshot = await db.collection("users").doc(context.auth.uid).get();
  const caller = callerSnapshot.data() || {};
  const allowedRoles = ["admin", "owner", "developer", "manager", "super_admin"];
  const allowedEmails = new Set([
    "royaldoor86@gmail.com",
    "doorty86@gmail.com",
    "amjidhadi96@gmail.com",
    "shahadhadi.h@gmail.com",
  ]);
  const callerEmail = String(context.auth.token.email || "").toLowerCase();
  const isPrivileged = caller.isAdmin === true || caller.isOwner === true ||
    allowedRoles.includes(String(caller.role || "")) ||
    allowedEmails.has(callerEmail);
  if (!callerSnapshot.exists || !isPrivileged) {
    throw new functions.https.HttpsError("permission-denied", "تصفير الولاء متاح لمدراء المحفظة فقط");
  }

  const userId = typeof data?.userId === "string" ? data.userId.trim() : "";
  if (!userId) {
    throw new functions.https.HttpsError("invalid-argument", "معرف المستخدم مطلوب");
  }
  const reason = typeof data?.reason === "string" ? data.reason.trim().slice(0, 250) : "";
  const targetRef = db.collection("users").doc(userId);
  const activeRewardsRef = targetRef.collection("active_rewards");
  const auditRef = db.collection("loyalty_wallet_logs").doc();
  let pushNotificationId = "";

  const result = await db.runTransaction(async (transaction) => {
    const [targetSnapshot, activeSnapshot] = await Promise.all([
      transaction.get(targetRef),
      transaction.get(activeRewardsRef.where("status", "==", "active")),
    ]);
    if (!targetSnapshot.exists) {
      throw new functions.https.HttpsError("not-found", "المستخدم غير موجود");
    }

    const target = targetSnapshot.data() || {};
    const beforeGems = Number(target.loyaltyGems ?? 0);
    const beforeDinar = Number(target.loyaltyDinarBalance ?? 0);
    const loyaltyPackages = activeSnapshot.docs.filter((reward) => {
      const metadata = reward.get("metadata") as Record<string, unknown> | undefined;
      return typeof metadata?.loyaltyPackageId === "string";
    });
    if (!Number.isFinite(beforeGems) || !Number.isFinite(beforeDinar)) {
      throw new functions.https.HttpsError("failed-precondition", "أرصدة الولاء الحالية غير صالحة");
    }

    for (const reward of loyaltyPackages) {
      transaction.set(targetRef.collection("completed_rewards").doc(reward.id), {
        ...reward.data(),
        status: "completed",
        completedAt: admin.firestore.FieldValue.serverTimestamp(),
        finalizationReason: "admin_reset",
        resetBy: context.auth!.uid,
      });
      transaction.delete(reward.ref);
    }

    transaction.update(targetRef, {
      loyaltyGems: 0,
      loyaltyDinarBalance: 0,
      loyalty_gems: admin.firestore.FieldValue.delete(),
      loyalty_dinar_balance: admin.firestore.FieldValue.delete(),
      rewardGems: admin.firestore.FieldValue.delete(),
      rewardPoints: admin.firestore.FieldValue.delete(),
      rewardStars: admin.firestore.FieldValue.delete(),
      rewards_wallet_points: admin.firestore.FieldValue.delete(),
      rewards_wallet_stars: admin.firestore.FieldValue.delete(),
      harvest_wallet: admin.firestore.FieldValue.delete(),
      harvestWallet: admin.firestore.FieldValue.delete(),
      harvest_stars_wallet: admin.firestore.FieldValue.delete(),
      harvestStarsWallet: admin.firestore.FieldValue.delete(),
      updatedAt: admin.firestore.FieldValue.serverTimestamp(),
    });
    transaction.delete(targetRef.collection("loyalty_status").doc("status"));

    const notification = {
      type: "loyalty_wallet_reset",
      title: "إعادة ضبط محفظة الولاء",
      message: "تمت إعادة ضبط محفظة الولاء وإنهاء الباقات النشطة بواسطة الديوان الملكي.",
      data: {reason},
    };
    pushNotificationId = queueLoyaltyInboxNotification(transaction, userId, notification);
    transaction.set(auditRef, {
      id: auditRef.id,
      userId,
      adminId: context.auth!.uid,
      wallet: "all_loyalty",
      operation: "reset",
      before: {gems: beforeGems, dinar: beforeDinar},
      after: {gems: 0, dinar: 0},
      archivedLoyaltyPackages: loyaltyPackages.length,
      reason: reason || "تصفير يدوي من المالك",
      timestamp: admin.firestore.FieldValue.serverTimestamp(),
    });

    return {
      beforeGems,
      beforeDinar,
      deletedPackages: loyaltyPackages.length,
      notification,
    };
  });

  await sendLoyaltyPush(userId, result.notification, pushNotificationId);
  return {
    success: true,
    previousGems: result.beforeGems,
    previousDinar: result.beforeDinar,
    deletedPackages: result.deletedPackages,
  };
});
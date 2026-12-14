import * as functions from "firebase-functions";
import * as admin from "firebase-admin";
import {assertRewardsAvailable} from "./maintenance";
import {calculateLoyaltyClaim} from "./loyaltyMath";
import {queueLoyaltyInboxNotification, sendLoyaltyPush} from "./loyaltyNotifications";

export const activateLoyaltyGift = functions.region("us-central1").https.onCall(async (data, context) => {
  if (!context.auth) {
    throw new functions.https.HttpsError("unauthenticated", "يجب تسجيل الدخول أولاً");
  }
  await assertRewardsAvailable();

  const rewardId = typeof data?.rewardId === "string" ? data.rewardId.trim() : "";
  if (!rewardId) {
    throw new functions.https.HttpsError("invalid-argument", "معرف باقة الولاء مطلوب");
  }

  const db = admin.firestore();
  const userId = context.auth.uid;
  const userRef = db.collection("users").doc(userId);
  const rewardRef = userRef.collection("active_rewards").doc(rewardId);
  const now = new Date();

  const result = await db.runTransaction(async (transaction) => {
    const rewardSnapshot = await transaction.get(rewardRef);
    if (!rewardSnapshot.exists) {
      throw new functions.https.HttpsError("not-found", "باقة الولاء غير موجودة");
    }

    const reward = rewardSnapshot.data() || {};
    if (reward.status !== "active") {
      throw new functions.https.HttpsError("failed-precondition", "باقة الولاء غير نشطة");
    }

    const endTime = reward.endTime?.toDate?.() as Date | undefined;
    if (endTime && now >= endTime) {
      transaction.set(userRef.collection("completed_rewards").doc(rewardId), {
        ...reward,
        status: "completed",
        completedAt: admin.firestore.FieldValue.serverTimestamp(),
        finalizationReason: "endTime_reached",
      });
      transaction.delete(rewardRef);
      return {success: false, expired: true, amount: 0};
    }

    const lastRewardDate = reward.lastRewardDate?.toDate?.() as Date | undefined;
    if (lastRewardDate) {
      const nextAvailable = new Date(lastRewardDate.getTime() + 24 * 60 * 60 * 1000);
      if (now < nextAvailable) {
        const remainingMinutes = Math.ceil((nextAvailable.getTime() - now.getTime()) / 60000);
        throw new functions.https.HttpsError(
          "failed-precondition",
          `الهدية التالية متاحة بعد ${Math.floor(remainingMinutes / 60)} ساعة و ${remainingMinutes % 60} دقيقة`,
        );
      }
    }

    const dailyReward = Number(reward.dailyReward ?? 0);
    const totalReward = Number(reward.totalReward ?? 0);
    const claimedDays = Number(reward.claimedDays ?? 0);
    const maxClaims = Number(reward.maxClaims ?? 30);

    if (!Number.isFinite(dailyReward) || dailyReward <= 0) {
      throw new functions.https.HttpsError("failed-precondition", "قيمة هدية الباقة غير صحيحة");
    }
    if (claimedDays >= maxClaims) {
      transaction.set(userRef.collection("completed_rewards").doc(rewardId), {
        ...reward,
        status: "completed",
        completedAt: admin.firestore.FieldValue.serverTimestamp(),
        finalizationReason: "claims_limit_reached",
      });
      transaction.delete(rewardRef);
      return {success: false, expired: true, amount: 0};
    }

    const claim = calculateLoyaltyClaim(
      totalReward,
      dailyReward,
      claimedDays,
      maxClaims,
    );
    if (!claim) {
      transaction.set(userRef.collection("completed_rewards").doc(rewardId), {
        ...reward,
        status: "completed",
        completedAt: admin.firestore.FieldValue.serverTimestamp(),
        finalizationReason: "total_reward_reached",
      });
      transaction.delete(rewardRef);
      return {success: false, expired: true, amount: 0};
    }

    const nextClaimedDays = claim.nextClaimedDays;
    if (claim.completesPackage) {
      transaction.set(userRef.collection("completed_rewards").doc(rewardId), {
        ...reward,
        claimedDays: nextClaimedDays,
        lastRewardDate: admin.firestore.FieldValue.serverTimestamp(),
        status: "completed",
        completedAt: admin.firestore.FieldValue.serverTimestamp(),
        finalizationReason: claim.nextClaimedDays >= maxClaims
          ? "claims_limit_reached"
          : "total_reward_reached",
      });
      transaction.delete(rewardRef);
    } else {
      transaction.update(rewardRef, {
        lastRewardDate: admin.firestore.FieldValue.serverTimestamp(),
        claimedDays: nextClaimedDays,
        updatedAt: admin.firestore.FieldValue.serverTimestamp(),
        status: "active",
      });
    }
    transaction.update(userRef, {
      loyaltyDinarBalance: admin.firestore.FieldValue.increment(claim.amount),
    });

    const logRef = userRef.collection("loyalty_daily_claim_logs").doc();
    transaction.set(logRef, {
      id: logRef.id,
      rewardId,
      packageName: reward.packageName || "باقة الولاء",
      amount: claim.amount,
      currency: "dinar",
      claimIndex: nextClaimedDays,
      timestamp: admin.firestore.FieldValue.serverTimestamp(),
      type: "daily_claim",
    });

    const notification = {
      type: "reward_claimed",
      title: "تم استلام هدية الولاء",
      message: `وصلت هدية ${reward.packageName || "باقة الولاء"}: ${claim.amount} د.ع ولاء.`,
      data: {rewardId, claimIndex: nextClaimedDays},
    };
    const notificationId = queueLoyaltyInboxNotification(
      transaction,
      userId,
      notification,
    );
    return {success: true, amount: claim.amount, notification, notificationId};
  });

  if (result.success && result.notification) {
    await sendLoyaltyPush(userId, result.notification, result.notificationId);
    return {success: true, amount: result.amount};
  }
  return result;
});
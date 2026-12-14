import * as functions from "firebase-functions";
import * as admin from "firebase-admin";
import {assertRewardsAvailable} from "./maintenance";
import {resolveLoyaltyPackageTotal} from "./loyaltyMath";
import {queueLoyaltyInboxNotification, sendLoyaltyPush} from "./loyaltyNotifications";
import {grantRoyalXP} from "../xpGrant";

export const purchaseLoyaltyPackage = functions.region("us-central1").https.onCall(async (data, context) => {
  if (!context.auth) {
    throw new functions.https.HttpsError("unauthenticated", "يجب تسجيل الدخول أولاً");
  }
  await assertRewardsAvailable();

  const packageId = typeof data?.packageId === "string" ? data.packageId.trim() : "";
  if (!packageId) {
    throw new functions.https.HttpsError("invalid-argument", "معرف باقة الولاء مطلوب");
  }

  const db = admin.firestore();
  const userRef = db.collection("users").doc(context.auth.uid);
  const packageRef = db.collection("loyalty_packages").doc(packageId);
  const rewardRef = userRef.collection("active_rewards").doc();
  let purchaseNotification = {
    type: "reward_claimed",
    title: "تم تفعيل باقة الولاء",
    message: "تم تفعيل باقة الولاء وإضافة هداياها إلى حسابك.",
    data: {packageId},
  };

  const notificationId = await db.runTransaction(async (transaction) => {
    const [packageSnapshot, userSnapshot] = await Promise.all([
      transaction.get(packageRef),
      transaction.get(userRef),
    ]);

    if (!packageSnapshot.exists) {
      throw new functions.https.HttpsError("not-found", "باقة الولاء غير موجودة");
    }
    const packageData = packageSnapshot.data() || {};
    if (packageData.isActive !== true) {
      throw new functions.https.HttpsError("failed-precondition", "باقة الولاء غير متاحة");
    }
    if (!userSnapshot.exists) {
      throw new functions.https.HttpsError("not-found", "حساب المستخدم غير موجود");
    }

    const gems = Number(packageData.gems ?? 0);
    const dailyReward = Number(packageData.dailyReward ?? 0);
    const configuredTotal = Number(packageData.totalReward ?? 0);
    const percentage = Number(packageData.percentage ?? 0);
    const durationDays = 30;
    const totalReward = resolveLoyaltyPackageTotal(
      dailyReward,
      configuredTotal,
      durationDays,
    );
    const userData = userSnapshot.data() || {};
    const balance = Number(userData.loyaltyGems ?? 0);

    if (typeof packageData.name !== "string" || !packageData.name.trim() ||
      !Number.isFinite(percentage) || percentage < 0 ||
      !Number.isSafeInteger(gems) || gems <= 0 ||
      !Number.isSafeInteger(dailyReward) || dailyReward <= 0 ||
      !Number.isFinite(balance) || balance < 0 ||
        totalReward == null) {
      throw new functions.https.HttpsError("failed-precondition", "بيانات الباقة غير صحيحة");
    }
    if (balance < gems) {
      throw new functions.https.HttpsError("failed-precondition", "رصيد النقاط غير كافٍ");
    }

    const activeSnapshot = await transaction.get(
      userRef.collection("active_rewards").where("status", "==", "active")
    );

    if (activeSnapshot.docs.length >= 5) {
      throw new functions.https.HttpsError("failed-precondition", "وصلت إلى الحد الأقصى من الباقات النشطة (5)");
    }

    const duplicatedPackage = activeSnapshot.docs.find((doc) => {
      const data = doc.data() || {};
      const metadata = data.metadata as Record<string, unknown> | undefined;
      return metadata?.loyaltyPackageId === packageId;
    });
    if (duplicatedPackage) {
      throw new functions.https.HttpsError("failed-precondition", "الباقة مفعلة بالفعل ولا يمكن تكرارها");
    }

    purchaseNotification = {
      ...purchaseNotification,
      message: `تم تفعيل باقة ${String(packageData.name)}. ستصل هداياها اليومية إلى بريد المكافآت.`,
    };

    const startTime = admin.firestore.Timestamp.now();
    const endTime = admin.firestore.Timestamp.fromMillis(Date.now() + durationDays * 24 * 60 * 60 * 1000);
    transaction.update(userRef, {
      loyaltyGems: admin.firestore.FieldValue.increment(-gems),
    });
    transaction.set(rewardRef, {
      userId: context.auth.uid,
      packageName: packageData.name || "باقة ولاء",
      totalReward,
      dailyReward,
      rewardAmount: gems,
      durationDays,
      activatedAt: startTime,
      startTime,
      endTime,
      lastRewardDate: null,
      claimedDays: 0,
      maxClaims: 30,
      status: "active",
      paymentMethod: "points",
      metadata: {
        loyaltyPackageId: packageId,
        percentage,
        durationDays,
      },
      lastUpdated: admin.firestore.FieldValue.serverTimestamp(),
    });
    return queueLoyaltyInboxNotification(
      transaction,
      context.auth!.uid,
      purchaseNotification,
    );
  });

  await sendLoyaltyPush(context.auth.uid, purchaseNotification, notificationId);
  await grantRoyalXP(context.auth!.uid, "loyalty_package");

  return {success: true, message: "تم تفعيل باقة الولاء"};
});

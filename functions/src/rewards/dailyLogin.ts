import * as admin from "firebase-admin";
import { onCall, HttpsError } from "firebase-functions/v2/https";
import { CallableRequest } from "firebase-functions/v2/https";
import {queueLoyaltyInboxNotification, sendLoyaltyPush} from "./loyaltyNotifications";

// Cloud Function: claimDailyLogin
export const claimDailyLogin = onCall(
  { region: "us-central1", enforceAppCheck: false },
  async (request: CallableRequest) => {
  // تحقق من تسجيل الدخول
  if (!request.auth) {
    throw new HttpsError("unauthenticated", "يجب تسجيل الدخول");
  }
  const uid = request.auth.uid;

  // مراجع Firestore
  const dailyLoginRef = admin.firestore().collection("daily_logins").doc(uid);
  const userRef = admin.firestore().collection("users").doc(uid);

  const db = admin.firestore();
  let notificationId = "";
  const result = await db.runTransaction(async (transaction) => {
    const dailyLoginSnap = await transaction.get(dailyLoginRef);
    const now = new Date();
    const today = new Date(now);
    today.setHours(0, 0, 0, 0);

    // المصدر الأساسي للسلسلة هو daily_logins، مع الرجوع إلى حقول
    // المستخدم القديمة (lastClaimedAt / lastDailyLogin / rewardStreak)
    // حتى لا تُفقد السلسلة أو يحدث خطأ already-exists لمستخدم قديم.
    let prevStreak = 0;
    let lastLogin: Date | null = null;
    if (dailyLoginSnap.exists) {
      const data = dailyLoginSnap.data();
      lastLogin = data?.lastLogin?.toDate?.() || null;
      prevStreak = data?.streak ?? 0;
    } else {
      const userData = (await transaction.get(userRef)).data() ?? {};
      const lastTs = userData.lastClaimedAt ?? userData.lastDailyLogin;
      lastLogin = lastTs?.toDate?.() ?? null;
      prevStreak = userData.rewardStreak ?? userData.dailyStreak ?? 0;
    }

    let nextStreak = 1;
    if (lastLogin) {
      const elapsedMs = now.getTime() - lastLogin.getTime();
      if (elapsedMs < 24 * 60 * 60 * 1000) {
        throw new HttpsError("already-exists", "يجب الانتظار 24 ساعة بين المكافآت");
      }
      const last = new Date(lastLogin);
      last.setHours(0, 0, 0, 0);
      const diff = (today.getTime() - last.getTime()) / (1000 * 60 * 60 * 24);
      nextStreak = diff === 1 ? prevStreak + 1 : 1;
    } else if (prevStreak > 0) {
      nextStreak = prevStreak + 1;
    }

    // حساب الجائزة بناءً على اليوم (دوري أسبوعي - كل 7 أيام)
    const dayIndex = (nextStreak - 1) % 7;
    let starReward = 0;
    let gemReward = 0;
    let xpReward = 0;
    let paperReward = 1; // قصاصة ورق واحدة يومياً

    switch (dayIndex) {
      case 0: // اليوم الأول: 10 نجوم
        starReward = 10;
        break;
      case 1: // الثاني: 5 نقاط
        gemReward = 5;
        break;
      case 2: // الثالث: 15 نجمة
        starReward = 15;
        break;
      case 3: // الرابع: 10 نقاط
        gemReward = 10;
        break;
      case 4: // الخامس: 20 نجمة
        starReward = 20;
        break;
      case 5: // السادس: 15 نقطة
        gemReward = 15;
        break;
      case 6: // السابع: 10 نقاط و10 نجوم و1 XP
        starReward = 10;
        gemReward = 10;
        xpReward = 1;
        break;
    }

    const claimedAt = admin.firestore.Timestamp.fromDate(now);
    transaction.set(dailyLoginRef, {
      lastLogin: claimedAt,
      streak: nextStreak,
    }, {merge: true});
    transaction.update(userRef, {
      stars: admin.firestore.FieldValue.increment(starReward),
      points: admin.firestore.FieldValue.increment(gemReward),
      royalXP: admin.firestore.FieldValue.increment(xpReward),
      xp: admin.firestore.FieldValue.increment(xpReward),
      paperCoupons: admin.firestore.FieldValue.increment(paperReward),
      rewardStreak: nextStreak,
      dailyStreak: nextStreak,
      lastDailyLogin: claimedAt,
      lastClaimedAt: claimedAt,
    });

    const rewardMessage = `مكافأة اليوم ${nextStreak}: ${starReward} نجمة و${gemReward} نقطة${xpReward > 0 ? ` و${xpReward} XP` : ''}.`;
    const notification = {
      type: "reward_claimed",
      title: "تم استلام مكافأة الدخول",
      message: rewardMessage,
      data: {streak: nextStreak},
    };
    notificationId = queueLoyaltyInboxNotification(transaction, uid, notification);

    return {
      streak: nextStreak,
      stars: starReward,
      points: gemReward,
      xp: xpReward,
      paperCoupons: paperReward,
    };
  });

  await sendLoyaltyPush(uid, {
    type: "reward_claimed",
    title: "تم استلام مكافأة الدخول",
    message: `مكافأة اليوم ${result.streak}: ${result.stars} نجمة و${result.points} نقطة${result.xp > 0 ? ` و${result.xp} XP` : ''}.`,
    data: {streak: result.streak},
  }, notificationId);

  // إرجاع النتيجة مع تفاصيل الجوائز
  return {
    message: "تم استلام الكنز الملكي بنجاح! 👑",
    streak: result.streak,
    stars: result.stars,
    points: result.points,
    xp: result.xp,
    paperCoupons: result.paperCoupons,
  };
});

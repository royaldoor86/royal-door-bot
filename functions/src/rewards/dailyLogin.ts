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

    let nextStreak = 1;
    if (dailyLoginSnap.exists) {
      const data = dailyLoginSnap.data();
      const lastLogin = data?.lastLogin?.toDate?.() || null;
      nextStreak = data?.streak || 1;
      if (lastLogin) {
        const elapsedMs = now.getTime() - lastLogin.getTime();
        if (elapsedMs < 24 * 60 * 60 * 1000) {
          throw new HttpsError("already-exists", "يجب الانتظار 24 ساعة بين المكافآت");
        }
        const last = new Date(lastLogin);
        last.setHours(0, 0, 0, 0);
        const diff = (today.getTime() - last.getTime()) / (1000 * 60 * 60 * 24);
        if (diff === 1) {
          nextStreak += 1;
        } else if (diff > 1) {
          nextStreak = 1;
        }
      }
    }

    // حساب الجائزة بناءً على اليوم (دوري أسبوعي - كل 7 أيام)
    const dayIndex = (nextStreak - 1) % 7;
    let starReward = 0;
    let gemReward = 0;
    let paperReward = 1; // قصاصة ورق واحدة يومياً

    switch (dayIndex) {
      case 0: // اليوم الأول: 500 نجوم
        starReward = 500;
        break;
      case 1: // الثاني: 800 نجوم
        starReward = 800;
        break;
      case 2: // الثالث: 5 نقاط
        gemReward = 5;
        break;
      case 3: // الرابع: 1000 نجوم
        starReward = 1000;
        break;
      case 4: // الخامس: 1500 نجوم
        starReward = 1500;
        break;
      case 5: // السادس: 2000 نجوم
        starReward = 2000;
        break;
      case 6: // السابع: 2000 نجوم و 10 نقطة
        starReward = 2000;
        gemReward = 10;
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
      paperCoupons: admin.firestore.FieldValue.increment(paperReward),
      rewardStreak: nextStreak,
      dailyStreak: nextStreak,
      lastDailyLogin: claimedAt,
      lastClaimedAt: claimedAt,
    });

    const notification = {
      type: "reward_claimed",
      title: "تم استلام مكافأة الدخول",
      message: `مكافأة اليوم ${nextStreak}: ${starReward} نجمة و${gemReward} نقطة.`,
      data: {streak: nextStreak},
    };
    notificationId = queueLoyaltyInboxNotification(transaction, uid, notification);

    return {
      streak: nextStreak,
      stars: starReward,
      points: gemReward,
      paperCoupons: paperReward,
    };
  });

  await sendLoyaltyPush(uid, {
    type: "reward_claimed",
    title: "تم استلام مكافأة الدخول",
    message: `مكافأة اليوم ${result.streak}: ${result.stars} نجمة و${result.points} نقطة.`,
    data: {streak: result.streak},
  }, notificationId);

  // إرجاع النتيجة مع تفاصيل الجوائز
  return {
    message: "تم استلام الكنز الملكي بنجاح! 👑",
    streak: result.streak,
    stars: result.stars,
    points: result.points,
    paperCoupons: result.paperCoupons,
  };
});

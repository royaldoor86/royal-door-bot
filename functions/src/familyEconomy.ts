import * as functions from "firebase-functions";
import * as admin from "firebase-admin";
import {grantRoyalXP} from "./xpGrant";

const db = admin.firestore();

function requireAuth(
  context: functions.https.CallableContext,
): string {
  if (!context.auth) {
    throw new functions.https.HttpsError(
      "unauthenticated", "يجب تسجيل الدخول أولاً");
  }
  return context.auth.uid;
}

function todayId(): string {
  const now = new Date();
  const m = `${now.getMonth() + 1}`.padStart(2, "0");
  const d = `${now.getDate()}`.padStart(2, "0");
  return `${now.getFullYear()}-${m}-${d}`;
}

// رتب أعضاء العائلة — مطابقة لـ MemberRankModel.getDefaultRanks()
const FAMILY_RANKS: Record<
  string, {level: number; nameAr: string; requiredPoints: number;
    perks: string[]; bonusMultiplier: number}
> = {
  bronze: {level: 1, nameAr: "برونزي", requiredPoints: 0,
    perks: [], bonusMultiplier: 1.0},
  silver: {level: 2, nameAr: "فضي", requiredPoints: 500,
    perks: ["daily_bonus"], bonusMultiplier: 1.1},
  gold: {level: 3, nameAr: "ذهبي", requiredPoints: 1500,
    perks: ["daily_bonus"], bonusMultiplier: 1.2},
  platinum: {level: 4, nameAr: "بلاتيني", requiredPoints: 3000,
    perks: ["daily_bonus", "war_bonus"], bonusMultiplier: 1.3},
  diamond: {level: 5, nameAr: "ماسي", requiredPoints: 5000,
    perks: ["daily_bonus", "war_bonus"], bonusMultiplier: 1.5},
  royal: {level: 6, nameAr: "ملكي", requiredPoints: 10000,
    perks: ["daily_bonus", "war_bonus"], bonusMultiplier: 2.0},
};
const RANK_ORDER = ["bronze", "silver", "gold", "platinum", "diamond", "royal"];

function rankForPoints(points: number):
  {id: string; nameAr: string; level: number} {
  let current = FAMILY_RANKS.bronze;
  let currentId = "bronze";
  for (const id of RANK_ORDER) {
    if (points >= FAMILY_RANKS[id].requiredPoints) {
      current = FAMILY_RANKS[id];
      currentId = id;
    } else {
      break;
    }
  }
  return {id: currentId, nameAr: current.nameAr, level: current.level};
}

// ---------------------------------------------------------------------------
// 1) مكافآت مستويات العائلة المعلقة — نفس منطق claimPendingLevelRewards
// ---------------------------------------------------------------------------
export const familyClaimLevelRewards = functions
  .region("us-central1")
  .https.onCall(async (data, context) => {
    const uid = requireAuth(context);
    const familyId = String(data?.familyId ?? "").trim();
    if (!familyId) {
      throw new functions.https.HttpsError(
        "invalid-argument", "معرف العائلة مطلوب");
    }
    const userRef = db.collection("users").doc(uid);
    const familyRef = db.collection("families").doc(familyId);
    const memberRef = familyRef.collection("members").doc(uid);

    const result = await db.runTransaction(async (tx) => {
      const [familySnap, memberSnap] = await Promise.all([
        tx.get(familyRef), tx.get(memberRef),
      ]);
      if (!familySnap.exists || !memberSnap.exists) {
        return {success: false, reward: null};
      }
      const family = familySnap.data()!;
      const member = memberSnap.data()!;
      const currentFamilyLevel = Number(family.level ?? 1);
      const lastClaimedLevel = Number(member.lastClaimedLevel ?? 1);
      if (currentFamilyLevel <= lastClaimedLevel) {
        return {success: true, reward: null};
      }

      let totalStarsReward = 0;
      let totalGemsReward = 0;
      for (let i = lastClaimedLevel + 1; i <= currentFamilyLevel; i++) {
        totalStarsReward += i * 100;
        if (i % 5 === 0) totalGemsReward += Math.floor(i / 5) * 10;
      }

      tx.update(userRef, {
        stars: admin.firestore.FieldValue.increment(totalStarsReward),
        points: admin.firestore.FieldValue.increment(totalGemsReward),
      });
      tx.update(memberRef, {lastClaimedLevel: currentFamilyLevel});
      tx.set(memberRef
        .collection("reward_history").doc(`level_${currentFamilyLevel}`), {
        level: currentFamilyLevel,
        stars: totalStarsReward,
        points: totalGemsReward,
        claimedAt: admin.firestore.FieldValue.serverTimestamp(),
      });
      return {
        success: true,
        reward: {
          stars: totalStarsReward,
          points: totalGemsReward,
          level: currentFamilyLevel,
        },
      };
    });
    if (result.reward) {
      await grantRoyalXP(uid, "family_level");
    }
    return result;
  });

// ---------------------------------------------------------------------------
// 2) المساهمة في نقاط حرب العائلة — نفس منطق addWarPoints
//    النقاط = 1:1 | النجوم = amount/5 نقطة حرب
// ---------------------------------------------------------------------------
export const familyWarContribute = functions
  .region("us-central1")
  .https.onCall(async (data, context) => {
    const uid = requireAuth(context);
    const warId = String(data?.warId ?? "").trim();
    const familyId = String(data?.familyId ?? "").trim();
    const amount = Math.floor(Number(data?.amount ?? 0));
    const currency = String(data?.currency ?? "stars") === "points"
      ? "points" : "stars";
    if (!warId || !familyId || !Number.isFinite(amount) ||
        amount <= 0 || amount > 1000000) {
      throw new functions.https.HttpsError(
        "invalid-argument", "بيانات المساهمة غير صالحة");
    }

    const warPoints = currency === "points" ? amount : Math.floor(amount / 5);
    if (warPoints <= 0) {
      throw new functions.https.HttpsError(
        "invalid-argument", "المبلغ صغير جداً");
    }

    const userRef = db.collection("users").doc(uid);
    const warRef = db.collection("family_wars").doc(warId);
    const memberRef = db.collection("families").doc(familyId)
      .collection("members").doc(uid);

    await db.runTransaction(async (tx) => {
      const [warSnap, userSnap, memberSnap] = await Promise.all([
        tx.get(warRef), tx.get(userRef), tx.get(memberRef),
      ]);
      if (!warSnap.exists || warSnap.data()?.status !== "active") {
        throw new functions.https.HttpsError(
          "failed-precondition", "الحرب غير موجودة أو منتهية");
      }
      if (!userSnap.exists) {
        throw new functions.https.HttpsError("not-found", "المستخدم غير موجود");
      }
      const balance = Number(userSnap.data()?.[currency] ?? 0);
      if (balance < amount) {
        throw new functions.https.HttpsError(
          "failed-precondition",
          `رصيدك غير كافٍ (${currency === "points" ? "نقاط" : "نجوم"})`);
      }

      tx.update(userRef, {
        [currency]: admin.firestore.FieldValue.increment(-amount),
      });

      const war = warSnap.data()!;
      const field = war.challengerId === familyId
        ? "challengerPoints" : "targetPoints";
      tx.update(warRef, {[field]: admin.firestore.FieldValue.increment(warPoints)});

      if (memberSnap.exists) {
        const contributions =
          {...(war.contributionPoints as Record<string, number> ?? {})};
        contributions[uid] =
          (Number(contributions[uid] ?? 0)) + warPoints;
        tx.update(warRef, {contributionPoints: contributions});

        const member = memberSnap.data()!;
        const newPoints =
          Number(member.contributionPoints ?? 0) + warPoints;
        const newRank = rankForPoints(newPoints);
        const memberUpdates: Record<string, unknown> = {
          contributionPoints: newPoints,
          lastContributionAt: admin.firestore.FieldValue.serverTimestamp(),
        };
        if (newRank.id !== (member.rankId ?? "bronze")) {
          memberUpdates.rankId = newRank.id;
          memberUpdates.rankName = newRank.nameAr;
          memberUpdates.rankLevel = newRank.level;
          memberUpdates.rankUpdatedAt =
            admin.firestore.FieldValue.serverTimestamp();
        }
        tx.update(memberRef, memberUpdates);
      }
    });
    await grantRoyalXP(uid, "family_war");
    return {success: true};
  });

// ---------------------------------------------------------------------------
// 3) التبرع لخزينة العائلة — نفس منطق donateToFamily
// ---------------------------------------------------------------------------
export const familyDonate = functions
  .region("us-central1")
  .https.onCall(async (data, context) => {
    const uid = requireAuth(context);
    const familyId = String(data?.familyId ?? "").trim();
    const amount = Math.floor(Number(data?.amount ?? 0));
    const currency = String(data?.currency ?? "") === "points"
      ? "points" : "stars";
    if (!familyId || !Number.isFinite(amount) || amount <= 0 ||
        amount > 10000000) {
      throw new functions.https.HttpsError(
        "invalid-argument", "بيانات التبرع غير صالحة");
    }

    const userRef = db.collection("users").doc(uid);
    const familyRef = db.collection("families").doc(familyId);
    const memberRef = familyRef.collection("members").doc(uid);

    await db.runTransaction(async (tx) => {
      const [userSnap, memberSnap] = await Promise.all([
        tx.get(userRef), tx.get(memberRef),
      ]);
      if (!memberSnap.exists) {
        throw new functions.https.HttpsError(
          "failed-precondition", "لست عضواً في هذه العائلة");
      }
      if (!userSnap.exists) {
        throw new functions.https.HttpsError("not-found", "المستخدم غير موجود");
      }
      const balance = Number(userSnap.data()?.[currency] ?? 0);
      if (balance < amount) {
        throw new functions.https.HttpsError(
          "failed-precondition", "رصيدك غير كافٍ");
      }
      tx.update(userRef, {
        [currency]: admin.firestore.FieldValue.increment(-amount),
      });
      tx.update(familyRef, {
        [currency === "points" ? "familyGems" : "familyCoins"]:
          admin.firestore.FieldValue.increment(amount),
        totalExp: admin.firestore.FieldValue.increment(Math.floor(amount / 10)),
        totalPoints: admin.firestore.FieldValue.increment(Math.floor(amount / 10)),
      });
      tx.update(memberRef, {
        totalContribution: admin.firestore.FieldValue.increment(amount),
      });
    });
    await grantRoyalXP(uid, "family_donate");
    return {success: true};
  });

// ---------------------------------------------------------------------------
// 4) المكافأة اليومية لرتبة العضو — نفس منطق claimDailyRankBonus
// ---------------------------------------------------------------------------
export const familyClaimDailyBonus = functions
  .region("us-central1")
  .https.onCall(async (data, context) => {
    const uid = requireAuth(context);
    const familyId = String(data?.familyId ?? "").trim();
    if (!familyId) {
      throw new functions.https.HttpsError(
        "invalid-argument", "معرف العائلة مطلوب");
    }
    const memberRef = db.collection("families").doc(familyId)
      .collection("members").doc(uid);
    const userRef = db.collection("users").doc(uid);
    const today = todayId();

    await db.runTransaction(async (tx) => {
      const memberSnap = await tx.get(memberRef);
      if (!memberSnap.exists) {
        throw new functions.https.HttpsError(
          "failed-precondition", "لست عضواً في هذه العائلة");
      }
      const member = memberSnap.data()!;
      const rankId = String(member.rankId ?? "bronze");
      const rank = FAMILY_RANKS[rankId] ?? FAMILY_RANKS.bronze;
      if (!rank.perks.includes("daily_bonus")) {
        throw new functions.https.HttpsError(
          "failed-precondition", "رتبتك لا تملك ميزة المكافأة اليومية");
      }
      if (member.lastDailyBonusClaim === today) {
        throw new functions.https.HttpsError(
          "failed-precondition", "لقد استلمت مكافأة اليوم بالفعل");
      }
      const bonus = Math.round(10 * rank.bonusMultiplier);
      tx.update(userRef, {
        points: admin.firestore.FieldValue.increment(bonus),
        stars: admin.firestore.FieldValue.increment(bonus * 2),
      });
      tx.update(memberRef, {
        lastDailyBonusClaim: today,
        totalDailyBonusClaimed:
          admin.firestore.FieldValue.increment(bonus),
      });
    });
    return {success: true};
  });

// ---------------------------------------------------------------------------
// 5) مكافأة تسجيل الدخول اليومية — +1 نقطة +2 نجمة، مرة يومياً
// ---------------------------------------------------------------------------
export const familyClaimDailyLogin = functions
  .region("us-central1")
  .https.onCall(async (data, context) => {
    const uid = requireAuth(context);
    const familyId = String(data?.familyId ?? "").trim();
    if (!familyId) {
      throw new functions.https.HttpsError(
        "invalid-argument", "معرف العائلة مطلوب");
    }
    const userRef = db.collection("users").doc(uid);
    const rewardRef = db.collection("families").doc(familyId)
      .collection("daily_rewards").doc(`${uid}_${todayId()}`);

    return db.runTransaction(async (tx) => {
      const rewardSnap = await tx.get(rewardRef);
      if (rewardSnap.exists) {
        throw new functions.https.HttpsError(
          "failed-precondition", "لقد استلمت مكافأة اليوم بالفعل");
      }
      tx.update(userRef, {
        points: admin.firestore.FieldValue.increment(1),
        stars: admin.firestore.FieldValue.increment(2),
      });
      tx.set(rewardRef, {
        userId: uid,
        date: admin.firestore.FieldValue.serverTimestamp(),
        gemsReward: 1,
        coinsReward: 2,
        isLoginReward: true,
        claimedAt: admin.firestore.FieldValue.serverTimestamp(),
      });
      return {success: true};
    });
  });

// ---------------------------------------------------------------------------
// 6) مكافأة النشاط اليومي — يتطلب 30+ دقيقة، مرة يومياً
// ---------------------------------------------------------------------------
export const familyClaimActivityReward = functions
  .region("us-central1")
  .https.onCall(async (data, context) => {
    const uid = requireAuth(context);
    const familyId = String(data?.familyId ?? "").trim();
    const activityMinutes = Math.floor(Number(data?.activityMinutes ?? 0));
    if (!familyId) {
      throw new functions.https.HttpsError(
        "invalid-argument", "معرف العائلة مطلوب");
    }
    if (activityMinutes < 30) {
      throw new functions.https.HttpsError(
        "failed-precondition", "يجب أن يكون النشاط 30 دقيقة على الأقل");
    }
    const userRef = db.collection("users").doc(uid);
    const rewardRef = db.collection("families").doc(familyId)
      .collection("daily_rewards")
      .doc(`${uid}_activity_${todayId()}`);

    return db.runTransaction(async (tx) => {
      const rewardSnap = await tx.get(rewardRef);
      if (rewardSnap.exists) {
        throw new functions.https.HttpsError(
          "failed-precondition", "لقد استلمت مكافأة النشاط اليوم بالفعل");
      }
      tx.update(userRef, {
        points: admin.firestore.FieldValue.increment(1),
        stars: admin.firestore.FieldValue.increment(2),
      });
      tx.set(rewardRef, {
        userId: uid,
        date: admin.firestore.FieldValue.serverTimestamp(),
        gemsReward: 1,
        coinsReward: 2,
        isActivityReward: true,
        activityMinutes,
        claimedAt: admin.firestore.FieldValue.serverTimestamp(),
      });
      return {success: true};
    });
  });

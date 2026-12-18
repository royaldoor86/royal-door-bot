import * as functions from "firebase-functions";
import {onSchedule} from "firebase-functions/v2/scheduler";
import * as admin from "firebase-admin";
import {grantRoyalXP} from "./xpGrant";
import {royalIdKey} from "./royalIdKey";

/**
 * شراء باقة VIP من السيرفر — يتجاوز قيود Firestore Rules على حقول VIP
 * ويمنح امتيازات royal (privilegeSettings) المرتبطة بالباقة.
 */

interface VipPackage {
  price: number;
  level: number;
  royalId: string;
  mics: number;
  friends: number;
  boost: number;
  rankLevel: string; // مستوى vip_status
  privileges: string[]; // معرفات امتيازات royal الممنوحة
}

const SILVER_PRIVS = [
  "account_verify", "entry_effect", "vip_welcome",
  "anti_kick", "elite_frame", "animated_profile", "hide_rank",
];
const GOLD_PRIVS = [
  ...SILVER_PRIVS,
  "game_exp", "extra_exp", "military_frame", "profile_deco", "crowned_title",
];
const VIP4_PRIVS = [
  ...GOLD_PRIVS,
  "mic_frame", "exclusive_badge", "status_badge", "chat_bubble",
  "exclusive_seat", "glowing_name", "hide_last_seen", "hide_country",
];
const ALL_PRIVS = [
  ...VIP4_PRIVS,
  "mystery_man", "exclusive_car", "custom_car", "special_id",
  "global_promo_notif", "admin_gifts", "monthly_gift", "store_coupons",
  "stream_banner", "freeze_charm", "anti_mute", "anti_remove",
  "follow_limit", "friends_limit",
];

const VIP_PACKAGES: Record<string, VipPackage> = {
  "الفيروز": {
    price: 300000, level: 5, royalId: "555555", mics: 15, friends: 200,
    boost: 1.05, rankLevel: "bronze",
    privileges: ["account_verify", "entry_effect", "vip_welcome"],
  },
  "الزمرد": {
    price: 400000, level: 8, royalId: "444444", mics: 20, friends: 400,
    boost: 1.08, rankLevel: "silver",
    privileges: SILVER_PRIVS,
  },
  "اللؤلؤ": {
    price: 500000, level: 10, royalId: "333333", mics: 25, friends: 700,
    boost: 1.10, rankLevel: "gold",
    privileges: GOLD_PRIVS,
  },
  "الياقوت": {
    price: 750000, level: 15, royalId: "222222", mics: 30, friends: 800,
    boost: 1.15, rankLevel: "gold",
    privileges: VIP4_PRIVS,
  },
  "Royal Door": {
    price: 1000000, level: 20, royalId: "111111", mics: 40, friends: 1000,
    boost: 1.25, rankLevel: "platinum",
    privileges: ALL_PRIVS,
  },
};

const VIP_DURATION_DAYS = 90;

function toDate(value: any): Date | null {
  if (!value) return null;
  if (value instanceof admin.firestore.Timestamp) return value.toDate();
  if (value instanceof Date) return value;
  const d = new Date(value);
  return isNaN(d.getTime()) ? null : d;
}

export const purchaseVipPackage = functions
  .region("us-central1")
  .https.onCall(async (data, context) => {
    if (!context.auth) {
      throw new functions.https.HttpsError(
        "unauthenticated", "يجب تسجيل الدخول أولاً");
    }
    const packageName = typeof data?.packageName === "string"
      ? data.packageName.trim() : "";
    const pkg = VIP_PACKAGES[packageName];
    if (!pkg) {
      throw new functions.https.HttpsError(
        "invalid-argument", "الباقة غير موجودة");
    }

    const db = admin.firestore();
    const userRef = db.collection("users").doc(context.auth.uid);

    const result = await db.runTransaction(async (tx) => {
      const snap = await tx.get(userRef);
      if (!snap.exists) {
        throw new functions.https.HttpsError("not-found", "المستخدم غير موجود");
      }
      const u = snap.data()!;
      const points = Number(u.points ?? 0);
      const stars = Number(u.stars ?? 0);
      if (points < pkg.price || stars < pkg.price) {
        throw new functions.https.HttpsError(
          "failed-precondition", "الرصيد غير كافٍ");
      }

      // التمديد: إذا كان الاشتراك الحالي ساريًا نضيف 90 يوماً من تاريخ انتهائه
      const now = new Date();
      let base = now;
      const currentExpiry = toDate(
        u.vipExpiryDate ?? u.vip_status?.expiresAt);
      if (currentExpiry && currentExpiry > now) base = currentExpiry;
      const expiry = new Date(
        base.getTime() + VIP_DURATION_DAYS * 24 * 3600 * 1000);

      // دمج الامتيازات الممنوحة مع أي إعدادات يدوية موجودة
      const settings: Record<string, any> = {
        ...(u.privilegeSettings ?? {}),
      };
      for (const p of pkg.privileges) settings[p] = true;
      const grantedSet = new Set<string>([
        ...(Array.isArray(u.vipGrantedPrivileges)
          ? u.vipGrantedPrivileges : []),
        ...pkg.privileges,
      ]);

      tx.update(userRef, {
        points: admin.firestore.FieldValue.increment(-pkg.price),
        stars: admin.firestore.FieldValue.increment(-pkg.price),
        vipRank: packageName,
        royalId: pkg.royalId,
        royalIdKey: royalIdKey(pkg.royalId),
        accountLevel: pkg.level,
        isVerified: true,
        maxFriends: pkg.friends,
        maxMics: pkg.mics,
        harvestBoost: pkg.boost,
        hasAntiKick: pkg.privileges.includes("anti_kick"),
        canBypassLocks: packageName === "Royal Door",
        hasGlobalArrival: true,
        canSeeInvisible: ["Royal Door", "الزمرد"].includes(packageName),
        hasGlowingName: ["Royal Door", "الزمرد"].includes(packageName),
        isVIP: true,
        vipExpiryDate: admin.firestore.Timestamp.fromDate(expiry),
        vipActivatedAt: admin.firestore.FieldValue.serverTimestamp(),
        vip_status: {
          level: pkg.rankLevel,
          activatedAt: admin.firestore.FieldValue.serverTimestamp(),
          expiresAt: admin.firestore.Timestamp.fromDate(expiry),
          totalSpent: admin.firestore.FieldValue.increment(pkg.price * 2),
        },
        privilegeSettings: settings,
        vipGrantedPrivileges: [...grantedSet],
      });

      tx.set(userRef.collection("vip_logs").doc(), {
        packageName,
        priceGems: pkg.price,
        priceStars: pkg.price,
        level: pkg.level,
        activatedAt: admin.firestore.FieldValue.serverTimestamp(),
        expiresAt: admin.firestore.Timestamp.fromDate(expiry),
        royalId: pkg.royalId,
        privilegesGranted: pkg.privileges,
      });

      return {success: true, expiry: expiry.toISOString()};
    });
    await grantRoyalXP(context.auth.uid, "vip_package");
    return result;
  });

/**
 * مهمة يومية: سحب امتيازات VIP من انتهت صلاحيتهم
 */
export const revokeExpiredVipPrivileges = onSchedule(
  {schedule: "every 24 hours", timeZone: "Asia/Baghdad",
    region: "us-central1"},
  async () => {
    const db = admin.firestore();
    const now = admin.firestore.Timestamp.now();
    const snap = await db.collection("users")
      .where("vipExpiryDate", "<", now)
      .get();

    let revoked = 0;
    for (const doc of snap.docs) {
      const u = doc.data();
      const granted = Array.isArray(u.vipGrantedPrivileges)
        ? u.vipGrantedPrivileges as string[] : [];
      if (granted.length === 0) continue;

      const settings: Record<string, any> = {
        ...(u.privilegeSettings ?? {}),
      };
      for (const p of granted) {
        if (settings[p] === true) delete settings[p];
      }
      await doc.ref.update({
        privilegeSettings: settings,
        vipGrantedPrivileges: [],
        isVIP: false,
        vipIncognito: false,
      });
      revoked++;
    }
    console.log(`revokeExpiredVipPrivileges: revoked ${revoked} users`);
  });

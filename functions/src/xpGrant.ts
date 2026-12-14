import * as admin from "firebase-admin";

/**
 * منح royalXP من السيرفر — يُستدعى داخل Cloud Functions بعد نجاح العملية.
 *
 * - مبالغ ثابتة لكل مصدر (لا يقبل العميل تحديد القيمة).
 * - نفس منطق awardRoyalXP: مضاعف game_exp/extra_exp + سقف يومي 20,000.
 * - غير مُصدَّر كـ callable — لا يمكن استدعاؤه من الكلاينت مباشرة.
 */

const XP_AMOUNTS: Record<string, number> = {
  // مشتريات المتجر
  store_item: 10,        // شارات + مؤثرات دخول + عناصر store_items
  catalog_purchase: 10, // ألقاب/إطارات/أغلفة/فقاعات بروفايل
  vehicle_purchase: 15, // مركبات
  royal_id: 20,         // معرفات مميزة
  verification: 25,     // توثيق الحساب
  vip_package: 50,      // اشتراك VIP
  loyalty_package: 30,  // شحن/باقات الولاء
  voice_item: 10,       // مايك/فقاعة/مقعد صوتي
  room_theme: 5,        // ثيم الغرفة
  mic_mode: 5,          // نمط مايك مدفوع
  room_pin: 5,          // تثبيت غرفة
  room_create: 10,      // إنشاء غرفة صوتية
  // نشاط
  gift_sent: 5,         // لكل هدية مرسلة (×الكمية)
  fan_club: 2,          // انضمام نادي المعجبين
  agency: 20,           // الوكالة
  family_donate: 10,    // تبرع عائلي
  family_war: 10,       // مساهمة حرب عائلية
  family_level: 15,     // مكافأة مستوى عائلة
  game_play: 5,         // دخول لعبة Unity
  profile_complete: 30, // إكمال الملف الشخصي
  battle_setup: 5,      // إنشاء معركة فريق
};

const XP_DAILY_CAP = 20000;

function hasXpPrivilege(
  data: admin.firestore.DocumentData,
  id: string,
  unlockLevel: number,
): boolean {
  const settings =
    (data.privilegeSettings as Record<string, unknown>) ?? {};
  const manual = settings[id];
  if (manual === true) return true;
  if (manual === false) return false;
  const level = Number(data.userLevel ?? data.level ?? 1);
  if (level >= unlockLevel) return true;
  const privileges = data.privileges;
  return Array.isArray(privileges) && privileges.includes(id);
}

const GAME_SOURCES = new Set(["game_play"]);

/**
 * منح XP لمستخدم — تُستدعى بعد نجاح المعاملة الرئيسية.
 * [units] يضاعف المبلغ (مثل كمية الهدايا) بسقف 50.
 * الأخطاء تُبتلع ولا تُفشل العملية الأصلية.
 */
export async function grantRoyalXP(
  uid: string,
  source: string,
  units = 1,
): Promise<void> {
  const base = XP_AMOUNTS[source];
  if (!base || base <= 0) return;
  const amount = Math.min(base * Math.max(1, Math.floor(units)), 250);

  const db = admin.firestore();
  const userRef = db.collection("users").doc(uid);
  const today = new Date().toISOString().slice(0, 10);
  const counterRef = userRef.collection("xp_awards").doc(today);

  try {
    await db.runTransaction(async (tx) => {
      const [userSnap, counterSnap] = await Promise.all([
        tx.get(userRef), tx.get(counterRef),
      ]);
      if (!userSnap.exists) return;
      const d = userSnap.data()!;
      const earned = Number(counterSnap.data()?.total ?? 0);
      if (earned + amount > XP_DAILY_CAP) return;
      const privilegeId = GAME_SOURCES.has(source) ? "game_exp" : "extra_exp";
      const unlockLevel = GAME_SOURCES.has(source) ? 6 : 9;
      const mult = hasXpPrivilege(d, privilegeId, unlockLevel) ? 2 : 1;
      const awarded = amount * mult;
      tx.update(userRef, {
        royalXP: admin.firestore.FieldValue.increment(awarded),
        xp: admin.firestore.FieldValue.increment(awarded),
      });
      tx.set(counterRef, {
        total: admin.firestore.FieldValue.increment(awarded),
        lastSource: source,
        updatedAt: admin.firestore.FieldValue.serverTimestamp(),
      }, {merge: true});
    });
  } catch (e) {
    console.error(`grantRoyalXP failed for ${uid} (${source}):`, e);
  }
}

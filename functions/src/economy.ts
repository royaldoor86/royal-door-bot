import * as functions from "firebase-functions";
import * as admin from "firebase-admin";
import {grantRoyalXP} from "./xpGrant";
import {royalIdKey} from "./royalIdKey";

/**
 * دوال الاقتصاد السيرفرية — المرحلة 2 من هجرة points/stars.
 * كل دالة تتحقق من الرصيد والسعر من السيرفر وتنفذ المعاملة ذرياً.
 */

const db = admin.firestore();

function requireAuth(context: functions.https.CallableContext) {
  if (!context.auth) {
    throw new functions.https.HttpsError(
      "unauthenticated", "يجب تسجيل الدخول أولاً");
  }
  return context.auth.uid;
}

function currencyField(currency: string): "points" | "stars" {
  if (currency !== "points" && currency !== "stars") {
    throw new functions.https.HttpsError(
      "invalid-argument", "عملة غير صالحة");
  }
  return currency;
}

// عملة الهدية في وثيقة gifts قديمة: gems → points و coins → stars
// (نفس منطق store_page.dart: gems=points, coins=stars)
function giftCurrencyField(currency: string): "points" | "stars" {
  if (currency === "coins" || currency === "stars") return "stars";
  if (currency === "gems" || currency === "points") return "points";
  throw new functions.https.HttpsError(
    "invalid-argument", "عملة غير صالحة");
}

// ---------------------------------------------------------------------------
// 1) خصم عام آمن — الخصم فقط لا يمكن أن يضخ الرصيد
// ---------------------------------------------------------------------------
export const debitUserCurrency = functions
  .region("us-central1")
  .https.onCall(async (data, context) => {
    const uid = requireAuth(context);
    const currency = currencyField(String(data?.currency ?? ""));
    const amount = Math.floor(Number(data?.amount ?? 0));
    const reason = String(data?.reason ?? "debit").slice(0, 100);
    if (!Number.isFinite(amount) || amount <= 0 || amount > 10000000) {
      throw new functions.https.HttpsError(
        "invalid-argument", "مبلغ الخصم غير صالح");
    }

    const userRef = db.collection("users").doc(uid);
    return db.runTransaction(async (tx) => {
      const snap = await tx.get(userRef);
      if (!snap.exists) {
        throw new functions.https.HttpsError("not-found", "المستخدم غير موجود");
      }
      const balance = Number(snap.data()?.[currency] ?? 0);
      if (balance < amount) {
        throw new functions.https.HttpsError(
          "failed-precondition", "الرصيد غير كافٍ");
      }
      tx.update(userRef, {
        [currency]: admin.firestore.FieldValue.increment(-amount),
      });
      tx.set(userRef.collection("economy_logs").doc(), {
        type: "debit",
        currency,
        amount,
        reason,
        balanceAfter: balance - amount,
        timestamp: admin.firestore.FieldValue.serverTimestamp(),
      });
      return {success: true, balanceAfter: balance - amount};
    });
  });

// ---------------------------------------------------------------------------
// 2) هدية الغرفة — بديل كامل لمعاملة gift_shop_sheet
// ---------------------------------------------------------------------------
export const sendRoomGift = functions
  .region("us-central1")
  .https.onCall(async (data, context) => {
    const uid = requireAuth(context);
    const roomId = String(data?.roomId ?? "").trim();
    const giftId = String(data?.giftId ?? "").trim();
    const receiverId = data?.receiverId == null
      ? null : String(data.receiverId);
    const receiverName = String(data?.receiverName ?? "").slice(0, 100);
    const count = Math.floor(Number(data?.count ?? 1));
    const currency = giftCurrencyField(String(data?.currency ?? "points"));
    if (!roomId || !giftId || count < 1 || count > 99) {
      throw new functions.https.HttpsError(
        "invalid-argument", "بيانات الهدية غير صالحة");
    }

    const userRef = db.collection("users").doc(uid);
    const roomRef = db.collection("rooms").doc(roomId);
    const giftRef = db.collection("gifts").doc(giftId);

    const result = await db.runTransaction(async (tx) => {
      // --- كل القراءات أولاً (Firestore يشترط أن تسبق كل الكتابات) ---
      const userSnap = await tx.get(userRef);
      const roomSnap = await tx.get(roomRef);
      const giftSnap = await tx.get(giftRef);
      if (!userSnap.exists || !roomSnap.exists || !giftSnap.exists) {
        throw new functions.https.HttpsError("not-found", "بيانات غير موجودة");
      }
      const userData = userSnap.data()!;
      const giftData = giftSnap.data()!;
      const roomData = roomSnap.data()!;
      const price = Number(giftData[currency] ?? giftData.price ?? 0);
      if (!Number.isFinite(price) || price < 0) {
        throw new functions.https.HttpsError(
          "failed-precondition", "سعر الهدية غير صالح");
      }
      const totalCost = price * count;
      const balance = Number(userData[currency] ?? 0);
      if (balance < totalCost) {
        throw new functions.https.HttpsError(
          "failed-precondition", "رصيدك غير كافٍ");
      }

      const senderName = String(userData.name ?? "مستخدم ملكي");

      // قراءات العائلة والحرب (تعتمد على بيانات المستخدم)
      const familyId = userData.familyId as string | undefined;
      const familySnap = familyId
        ? await tx.get(db.collection("families").doc(familyId))
        : null;
      const familyData =
        familySnap != null && familySnap.exists ? familySnap.data()! : null;
      const warId = familyData?.currentWarId as string | undefined;
      const warSnap = warId
        ? await tx.get(db.collection("family_wars").doc(warId))
        : null;
      const warData =
        warSnap != null && warSnap.exists ? warSnap.data()! : null;

      // قراءات المعركة (مقاعد المايك)
      const battle = roomData.battle as
        Record<string, unknown> | undefined;
      const battlePoints = Number(battlePointsOr(giftData, price));
      const pointsToAdd = battlePoints * count;
      const battleActive = battle?.active === true && pointsToAdd > 0;
      const seatByUid = new Map<string, number>();
      let redOnMic = 0;
      let blueOnMic = 0;
      if (battleActive) {
        const seatsSnap = await tx.get(roomRef.collection("mic_seats"));
        seatsSnap.forEach((d) => {
          const u = d.data().userId as string | undefined;
          if (u) seatByUid.set(u, Number(d.id));
        });
        redOnMic = [...seatByUid.values()]
          .filter((s) => s % 2 !== 0).length;
        blueOnMic = [...seatByUid.values()]
          .filter((s) => s % 2 === 0).length;
      }

      // --- كل الكتابات بعد اكتمال القراءات ---
      tx.update(userRef, {
        [currency]: admin.firestore.FieldValue.increment(-totalCost),
        totalGiftsSent: admin.firestore.FieldValue.increment(count),
      });

      if (receiverId && receiverId !== "all") {
        tx.set(
          db.collection("users").doc(receiverId),
          {totalGiftsReceived: admin.firestore.FieldValue.increment(count)},
          {merge: true},
        );
      }

      const storedVideo = String(
        giftData.videoUrl ?? giftData.giftVideoUrl ?? "");
      const giftImageUrl = String(giftData.imageUrl ?? "");
      const giftVideoUrl = storedVideo.length > 0
        ? storedVideo
        : (giftData.giftType === "video" ? giftImageUrl : "");
      const giftType = String(giftData.giftType ?? giftData.type ??
        (giftVideoUrl.length > 0 ? "video"
          : (giftImageUrl.toLowerCase().endsWith(".gif") ? "gif" : "image")));

      tx.set(db.collection("sent_gifts").doc(), {
        giftId,
        giftName: giftData.name,
        giftImage: giftData.imageUrl,
        receiverId,
        receiverName,
        count,
        sentAt: admin.firestore.FieldValue.serverTimestamp(),
        senderId: uid,
        senderName,
        currencyType: currency,
        totalCost,
        roomId,
      });

      const giftEventRef = roomRef.collection("gift_events").doc();
      const effectId = String(giftData.effectId ?? giftId);
      const effectVersion = Number(giftData.effectVersion ?? giftData.version ?? 1);
      tx.set(giftEventRef, {
        eventId: giftEventRef.id,
        effectId,
        effectVersion,
        playAt: admin.firestore.Timestamp.fromMillis(Date.now() + 900),
        giftName: giftData.name,
        giftImageUrl,
        giftVideoUrl,
        senderName,
        receiverName,
        count,
        timestamp: admin.firestore.FieldValue.serverTimestamp(),
        giftType,
        soundUrl: giftData.soundUrl ?? null,
        fallbackImageUrl: giftImageUrl,
      });

      // --- خبرة العائلة + حرب العائلات ---
      if (familyId && familyData != null) {
        const familyRef = db.collection("families").doc(familyId);
        const currentExp = Number(
          familyData.totalExp ?? familyData.totalPoints ?? 0);
        const newExp = currentExp + totalCost;
        let level = Number(familyData.level ?? 1);
        const updates: Record<string, unknown> = {
          totalExp: newExp,
          totalPoints: newExp,
        };
        if (newExp >= level * level * 10000) {
          level += 1;
          updates.level = level;
          updates.maxMembers = Math.min(50, 5 + level * 5);
        }
        tx.update(familyRef, updates);
        tx.set(
          familyRef.collection("members").doc(uid),
          {totalContribution: admin.firestore.FieldValue.increment(totalCost)},
          {merge: true},
        );

        if (warId && warData != null && warData.status === "active") {
          const warRef = db.collection("family_wars").doc(warId);
          const field = warData.challengerId === familyId
            ? "challengerExp" : "targetExp";
          tx.update(warRef, {
            [field]: admin.firestore.FieldValue.increment(totalCost),
            [field.replace("Exp", "Points")]:
              admin.firestore.FieldValue.increment(totalCost),
          });
        }
      }

      // --- نقاط المعركة ---
      if (battleActive) {
        const mode = String(battle!.mode ?? "team");
        const apply = (team: string) => {
          tx.update(roomRef, {
            [`battle.${team}Points`]:
              admin.firestore.FieldValue.increment(pointsToAdd),
            [`battle.${team}Stars`]:
              admin.firestore.FieldValue.increment(pointsToAdd),
            [`battle.${team}Pool`]:
              admin.firestore.FieldValue.increment(pointsToAdd),
          });
        };

        if (mode === "individual") {
          if (receiverId === battle!.redId) apply("red");
          else if (receiverId === battle!.blueId) apply("blue");
        } else if (receiverId === "all" || receiverId == null) {
          if (redOnMic > 0) apply("red");
          if (blueOnMic > 0) apply("blue");
        } else {
          const seat = seatByUid.get(receiverId);
          if (seat != null) apply(seat % 2 !== 0 ? "red" : "blue");
        }
      }

      // --- خبرة الغرفة ---
      const currentExp = Number(roomData.exp ?? roomData.points ?? 0);
      const currentLevel = Number(roomData.level ?? 1);
      const roomGain = count >= 5 ? 30 : 5 * count;
      const newExp = currentExp + roomGain;
      if (newExp >= currentLevel * 10000) {
        tx.update(roomRef, {
          exp: newExp - currentLevel * 10000,
          points: newExp - currentLevel * 10000,
          level: currentLevel + 1,
        });
      } else {
        tx.update(roomRef, {exp: newExp, points: newExp});
      }

      // تحديث الإعلان العالمي
      tx.set(db.collection("global_announcements").doc(), {
        senderName,
        giftName: giftData.name,
        receiverName: receiverName || "الجميع",
        roomId,
        roomName: String(roomData.name ?? "غرفة ملكية"),
        timestamp: admin.firestore.FieldValue.serverTimestamp(),
      });

      return {success: true, totalCost};
    });
    await grantRoyalXP(uid, "gift_sent", count);
    return result;
  });

function battlePointsOr(
    giftData: Record<string, unknown>, price: number): number {
  const bp = giftData.battlePoints;
  return bp != null ? Number(bp) : price;
}

// ---------------------------------------------------------------------------
// 3) هدية VIP اليومية — مرة واحدة يومياً لرتبة gold+
// ---------------------------------------------------------------------------
const VIP_RANK_ORDER: Record<string, number> = {
  bronze: 0, silver: 1, gold: 2, platinum: 3, diamond: 4, royal: 5,
};

export const claimVipDailyGift = functions
  .region("us-central1")
  .https.onCall(async (_data, context) => {
    const uid = requireAuth(context);
    const userRef = db.collection("users").doc(uid);
    return db.runTransaction(async (tx) => {
      const snap = await tx.get(userRef);
      if (!snap.exists) {
        throw new functions.https.HttpsError("not-found", "المستخدم غير موجود");
      }
      const d = snap.data()!;
      const expiry = d.vipExpiryDate as admin.firestore.Timestamp | undefined;
      const active = expiry != null && expiry.toDate() > new Date();
      const rank = VIP_RANK_ORDER[String(d.vipRank ?? "")] ?? -1;
      if (!active || rank < VIP_RANK_ORDER.gold) {
        throw new functions.https.HttpsError(
          "failed-precondition", "غير مؤهل لهذه الهدية");
      }
      const last = d.vipLastGiftClaim as admin.firestore.Timestamp | undefined;
      const now = new Date();
      if (last && last.toDate().toDateString() === now.toDateString()) {
        throw new functions.https.HttpsError(
          "already-exists", "تم استلام الهدية اليوم");
      }
      tx.update(userRef, {
        points: admin.firestore.FieldValue.increment(100),
        stars: admin.firestore.FieldValue.increment(100),
        vipDailyGiftsClaimed:
          admin.firestore.FieldValue.increment(1),
        vipLastGiftClaim: admin.firestore.FieldValue.serverTimestamp(),
      });
      return {success: true};
    });
  });

// ---------------------------------------------------------------------------
// 4) تثبيت الغرفة — أسعار من السيرفر
// ---------------------------------------------------------------------------
const PIN_PACKAGES: Record<string, {duration: number; price: number; title: string}> = {
  pin_1d: {duration: 1, price: 10000, title: "تثبيت يوم واحد"},
  pin_3d: {duration: 3, price: 15000, title: "تثبيت 3 أيام"},
  pin_7d: {duration: 7, price: 250000, title: "تثبيت أسبوع"},
  pin_1m: {duration: 30, price: 500000, title: "تثبيت شهر"},
  pin_3m: {duration: 90, price: 1000000, title: "تثبيت 3 أشهر"},
  pin_6m: {duration: 180, price: 2000000, title: "تثبيت 6 أشهر"},
  pin_9m: {duration: 270, price: 2500000, title: "تثبيت 9 أشهر"},
  pin_1y: {duration: 365, price: 3000000, title: "تثبيت سنة كاملة"},
};

export const purchaseRoomPin = functions
  .region("us-central1")
  .https.onCall(async (data, context) => {
    const uid = requireAuth(context);
    const roomId = String(data?.roomId ?? "").trim();
    const packageId = String(data?.packageId ?? "").trim();
    if (!roomId || !packageId) {
      throw new functions.https.HttpsError(
        "invalid-argument", "باقة تثبيت غير صالحة");
    }

    // الباقات المدمجة أو عروض pin_offers من Firestore
    let duration = 0;
    let title = packageId;
    let gemsPrice = 0;   // → points
    let coinsPrice = 0;  // → stars
    const builtin = PIN_PACKAGES[packageId];
    if (builtin) {
      duration = builtin.duration;
      title = builtin.title;
      gemsPrice = builtin.price;
    } else {
      const offerSnap = await db.collection("pin_offers").doc(packageId).get();
      if (!offerSnap.exists || offerSnap.data()?.isActive === false) {
        throw new functions.https.HttpsError(
          "not-found", "عرض التثبيت غير موجود");
      }
      const o = offerSnap.data()!;
      duration = Number(o.duration ?? o.durationDays ?? 1);
      title = String(o.title ?? o.name ?? packageId);
      gemsPrice = Number(o.price ?? o.priceGems ?? 0);
      coinsPrice = Number(o.priceCoins ?? 0);
    }
    if (duration <= 0) {
      throw new functions.https.HttpsError(
        "invalid-argument", "مدة الباقة غير صالحة");
    }

    const userRef = db.collection("users").doc(uid);
    const roomRef = db.collection("rooms").doc(roomId);
    const result = await db.runTransaction(async (tx) => {
      const [userSnap, roomSnap] = await Promise.all([
        tx.get(userRef), tx.get(roomRef),
      ]);
      if (!userSnap.exists || !roomSnap.exists) {
        throw new functions.https.HttpsError("not-found", "غير موجود");
      }
      const room = roomSnap.data()!;
      if (room.ownerId !== uid) {
        throw new functions.https.HttpsError(
          "permission-denied", "فقط مالك الغرفة يمكنه التثبيت");
      }
      const expiryTs = room.pinExpiry as admin.firestore.Timestamp | undefined;
      if (room.isPinned === true && room.pinOfferId === packageId &&
          expiryTs && expiryTs.toDate() > new Date()) {
        throw new functions.https.HttpsError(
          "failed-precondition", "هذه الغرفة مثبتة بنفس العرض حالياً");
      }
      const userData = userSnap.data()!;
      // نفس منطق الكلاينت: تفضيل الكوينز (stars) عند كفايته
      const stars = Number(userData.stars ?? 0);
      const points = Number(userData.points ?? 0);
      const useCoins = coinsPrice > 0 && stars >= coinsPrice;
      const currency: "points" | "stars" = useCoins ? "stars" : "points";
      const cost = useCoins ? coinsPrice : gemsPrice;
      const balance = Number(userData[currency] ?? 0);
      if (cost <= 0 || balance < cost) {
        throw new functions.https.HttpsError(
          "failed-precondition", "رصيدك غير كافٍ");
      }
      const expiry = new Date(Date.now() + duration * 86400000);
      tx.update(userRef, {
        [currency]: admin.firestore.FieldValue.increment(-cost),
      });
      tx.update(roomRef, {
        isPinned: true,
        pinExpiry: admin.firestore.Timestamp.fromDate(expiry),
        pinLevel: duration,
        lastPinnedAt: admin.firestore.FieldValue.serverTimestamp(),
        pinOfferId: packageId,
      });
      tx.set(db.collection("purchase_logs").doc(), {
        userId: uid,
        type: "room_pin",
        roomId,
        packageName: title,
        cost,
        currency,
        offerId: packageId,
        timestamp: admin.firestore.FieldValue.serverTimestamp(),
      });
      return {success: true};
    });
    await grantRoyalXP(uid, "room_pin");
    return result;
  });

// ---------------------------------------------------------------------------
// 5) انضمام لنادي المعجبين — الدخول من room.entryPoints
// ---------------------------------------------------------------------------
export const joinFanClub = functions
  .region("us-central1")
  .https.onCall(async (data, context) => {
    const uid = requireAuth(context);
    const roomId = String(data?.roomId ?? "").trim();
    if (!roomId) {
      throw new functions.https.HttpsError("invalid-argument", "roomId مطلوب");
    }
    const userRef = db.collection("users").doc(uid);
    const roomRef = db.collection("rooms").doc(roomId);
    const fanRef = roomRef.collection("fan_club").doc(uid);
    const result = await db.runTransaction(async (tx) => {
      const [userSnap, roomSnap, fanSnap] = await Promise.all([
        tx.get(userRef), tx.get(roomRef), tx.get(fanRef),
      ]);
      if (!userSnap.exists || !roomSnap.exists) {
        throw new functions.https.HttpsError("not-found", "غير موجود");
      }
      const alreadyFan = fanSnap.exists;
      const entryPoints = Number(roomSnap.data()?.entryPoints ?? 0);
      // رسوم الدخول لمرة واحدة فقط — لا تُخصم عند إعادة الانضمام
      if (entryPoints > 0 && !alreadyFan) {
        const balance = Number(userSnap.data()?.points ?? 0);
        if (balance < entryPoints) {
          throw new functions.https.HttpsError(
            "failed-precondition", "رصيد النقاط غير كافٍ");
        }
        tx.update(userRef, {
          points: admin.firestore.FieldValue.increment(-entryPoints),
        });
      }
      tx.set(fanRef, {
        joinedAt: admin.firestore.FieldValue.serverTimestamp(),
        uid,
      });
      tx.set(roomRef.collection("members").doc(uid), {
        joinedAt: admin.firestore.FieldValue.serverTimestamp(),
        lastVisited: admin.firestore.FieldValue.serverTimestamp(),
        uid,
      });
      const roomData = roomSnap.data()!;
      const currentExp = Number(roomData.exp ?? 0);
      const currentLevel = Number(roomData.level ?? 1);
      const newExp = currentExp + 100;
      if (newExp >= currentLevel * 10000) {
        tx.update(roomRef, {
          exp: newExp - currentLevel * 10000,
          level: currentLevel + 1,
        });
      } else {
        tx.update(roomRef, {exp: newExp});
      }
      return {success: true};
    });
    await grantRoyalXP(uid, "fan_club");
    return result;
  });

// ---------------------------------------------------------------------------
// 5ب) قفل الغرفة — شراء لمرة واحدة مقابل 25000 نقطة
// ---------------------------------------------------------------------------
const ROOM_LOCK_PRICE = 25000;

export const purchaseRoomLock = functions
  .region("us-central1")
  .https.onCall(async (data, context) => {
    const uid = requireAuth(context);
    const roomId = String(data?.roomId ?? "").trim();
    const password = String(data?.password ?? "").slice(0, 20);
    if (!roomId || !password) {
      throw new functions.https.HttpsError(
        "invalid-argument", "رمز القفل مطلوب");
    }
    const userRef = db.collection("users").doc(uid);
    const roomRef = db.collection("rooms").doc(roomId);
    const result = await db.runTransaction(async (tx) => {
      const [userSnap, roomSnap] = await Promise.all([
        tx.get(userRef), tx.get(roomRef),
      ]);
      if (!userSnap.exists || !roomSnap.exists) {
        throw new functions.https.HttpsError("not-found", "غير موجود");
      }
      const room = roomSnap.data()!;
      const admins = Array.isArray(room.admins) ? room.admins : [];
      const perms = room.moderatorPermissions ?? {};
      const canLock = room.ownerId === uid ||
        admins.includes(uid) ||
        (perms as Record<string, unknown>).canLockRoom === true;
      if (!canLock) {
        throw new functions.https.HttpsError(
          "permission-denied", "لا تملك صلاحية قفل الغرفة");
      }
      const roomUpdate: Record<string, unknown> = {password};
      if (room.isLockPurchased !== true) {
        const points = Number(userSnap.data()?.points ?? 0);
        if (points < ROOM_LOCK_PRICE) {
          throw new functions.https.HttpsError(
            "failed-precondition", "رصيد النقاط غير كافٍ");
        }
        tx.update(userRef, {
          points: admin.firestore.FieldValue.increment(-ROOM_LOCK_PRICE),
        });
        tx.set(userRef.collection("economy_logs").doc(), {
          type: "debit",
          currency: "points",
          amount: ROOM_LOCK_PRICE,
          reason: "room_lock_purchase",
          balanceAfter: points - ROOM_LOCK_PRICE,
          roomId,
          timestamp: admin.firestore.FieldValue.serverTimestamp(),
        });
        roomUpdate.isLockPurchased = true;
      }
      tx.update(roomRef, roomUpdate);
      return {success: true};
    });
    return result;
  });

// ---------------------------------------------------------------------------
// 5ج) Royal Watch — تفعيل ميزة المشاهدة الجماعية لمرة واحدة مقابل 50000 نقطة
// ---------------------------------------------------------------------------
const ROYAL_WATCH_PRICE = 50000;

export const purchaseRoyalWatch = functions
  .region("us-central1")
  .https.onCall(async (data, context) => {
    const uid = requireAuth(context);
    const roomId = String(data?.roomId ?? "").trim();
    if (!roomId) {
      throw new functions.https.HttpsError("invalid-argument", "roomId مطلوب");
    }
    const userRef = db.collection("users").doc(uid);
    const roomRef = db.collection("rooms").doc(roomId);
    const result = await db.runTransaction(async (tx) => {
      const [userSnap, roomSnap] = await Promise.all([
        tx.get(userRef), tx.get(roomRef),
      ]);
      if (!userSnap.exists || !roomSnap.exists) {
        throw new functions.https.HttpsError("not-found", "غير موجود");
      }
      const room = roomSnap.data()!;
      const admins = Array.isArray(room.admins) ? room.admins : [];
      const moderators = Array.isArray(room.moderators) ? room.moderators : [];
      const perms = (room.moderatorPermissions ??
        {}) as Record<string, unknown>;
      const canPurchase =
        room.ownerId === uid ||
        admins.includes(uid) ||
        (moderators.includes(uid) &&
          (perms.canManageActivities === true ||
            perms.canControlWatch === true));
      if (!canPurchase) {
        throw new functions.https.HttpsError(
          "permission-denied", "لا تملك صلاحية تفعيل Royal Watch");
      }
      if (room.isRoyalWatchPurchased === true) {
        return {success: true, alreadyPurchased: true};
      }
      const points = Number(userSnap.data()?.points ?? 0);
      if (points < ROYAL_WATCH_PRICE) {
        throw new functions.https.HttpsError(
          "failed-precondition", "رصيد النقاط غير كافٍ");
      }
      tx.update(userRef, {
        points: admin.firestore.FieldValue.increment(-ROYAL_WATCH_PRICE),
      });
      tx.set(userRef.collection("economy_logs").doc(), {
        type: "debit",
        currency: "points",
        amount: ROYAL_WATCH_PRICE,
        reason: "royal_watch_purchase",
        balanceAfter: points - ROYAL_WATCH_PRICE,
        roomId,
        timestamp: admin.firestore.FieldValue.serverTimestamp(),
      });
      tx.update(roomRef, {isRoyalWatchPurchased: true});
      return {success: true};
    });
    return result;
  });

// ---------------------------------------------------------------------------
// 6) صندوق الحظ — الأسعار والهدية من السيرفر
// ---------------------------------------------------------------------------
const LUCKY_BOX_COSTS: Record<string, number> = {
  "صندوق برونزي": 100,
  "صندوق فضي": 500,
  "صندوق ذهبي": 1000,
};

export const openLuckyBox = functions
  .region("us-central1")
  .https.onCall(async (data, context) => {
    const uid = requireAuth(context);
    const roomId = String(data?.roomId ?? "").trim();
    const boxType = String(data?.boxType ?? "").trim();
    const cost = LUCKY_BOX_COSTS[boxType];
    if (!roomId || cost == null) {
      throw new functions.https.HttpsError(
        "invalid-argument", "نوع صندوق غير صالح");
    }
    const userRef = db.collection("users").doc(uid);
    const roomRef = db.collection("rooms").doc(roomId);

    // اختيار الهدية عشوائياً من السيرفر (يمنع التلاعب بالنتيجة)
    const giftsSnap = await db.collection("gifts")
      .where("showInStore", "==", true).get();
    if (giftsSnap.empty) {
      throw new functions.https.HttpsError(
        "failed-precondition", "لا توجد هدايا متاحة حالياً");
    }
    const docs = giftsSnap.docs;
    const won = docs[Math.floor(Math.random() * docs.length)].data();

    return db.runTransaction(async (tx) => {
      const [userSnap, roomSnap] = await Promise.all([
        tx.get(userRef), tx.get(roomRef),
      ]);
      if (!userSnap.exists || !roomSnap.exists) {
        throw new functions.https.HttpsError("not-found", "غير موجود");
      }
      const balance = Number(userSnap.data()?.points ?? 0);
      if (balance < cost) {
        throw new functions.https.HttpsError(
          "failed-precondition", "رصيد النقاط غير كافٍ");
      }
      tx.update(userRef, {
        points: admin.firestore.FieldValue.increment(-cost),
      });
      const roomData = roomSnap.data()!;
      const currentExp = Number(roomData.exp ?? 0);
      const currentLevel = Number(roomData.level ?? 1);
      const newExp = currentExp + 10;
      if (newExp >= currentLevel * 10000) {
        tx.update(roomRef, {
          exp: newExp - currentLevel * 10000,
          level: currentLevel + 1,
        });
      } else {
        tx.update(roomRef, {exp: newExp});
      }
      const wonImage = String(won.imageUrl ?? "");
      const wonVideo = String(
        won.videoUrl ?? won.giftVideoUrl ?? "") ||
        (won.giftType === "video" ? wonImage : "");
      const wonType = String(won.giftType ?? won.type ??
        (wonVideo.length > 0 ? "video"
          : (wonImage.toLowerCase().endsWith(".gif") ? "gif" : "image")));
      const senderName = String(
        context.auth?.token.name ?? "لاعب محظوظ");
      tx.set(roomRef.collection("gift_events").doc(), {
        giftName: `جائزة صندوق الحظ: ${won.name}`,
        giftImageUrl: wonImage,
        giftVideoUrl: wonVideo,
        senderName: "صندوق الحظ 🎁",
        receiverName: senderName,
        count: 1,
        timestamp: admin.firestore.FieldValue.serverTimestamp(),
        giftType: wonType,
        soundUrl: won.soundUrl ?? null,
      });
      tx.set(db.collection("global_announcements").doc(), {
        senderName,
        giftName: won.name,
        roomName: String(data?.roomName ?? "غرفة ملكية"),
        roomId,
        receiverName: senderName,
        timestamp: admin.firestore.FieldValue.serverTimestamp(),
      });
      return {
        success: true,
        wonGift: {
          name: won.name,
          imageUrl: wonImage,
          videoUrl: wonVideo,
          giftVideoUrl: won.videoUrl ?? won.giftVideoUrl ?? "",
          giftType: wonType,
          soundUrl: won.soundUrl ?? null,
        },
      };
    });
  });

// ---------------------------------------------------------------------------
// 7) رسوم دخول الغرفة — القراءة من room.entryPoints
// ---------------------------------------------------------------------------
export const payRoomEntryFee = functions
  .region("us-central1")
  .https.onCall(async (data, context) => {
    const uid = requireAuth(context);
    const roomId = String(data?.roomId ?? "").trim();
    if (!roomId) {
      throw new functions.https.HttpsError("invalid-argument", "roomId مطلوب");
    }
    const userRef = db.collection("users").doc(uid);
    const roomRef = db.collection("rooms").doc(roomId);
    return db.runTransaction(async (tx) => {
      const [userSnap, roomSnap] = await Promise.all([
        tx.get(userRef), tx.get(roomRef),
      ]);
      if (!userSnap.exists || !roomSnap.exists) {
        throw new functions.https.HttpsError("not-found", "غير موجود");
      }
      const fee = Number(roomSnap.data()?.entryPoints ?? 0);
      if (fee > 0) {
        const balance = Number(userSnap.data()?.points ?? 0);
        if (balance < fee) {
          throw new functions.https.HttpsError(
            "failed-precondition", "رصيد النقاط غير كافٍ");
        }
        tx.update(userRef, {
          points: admin.firestore.FieldValue.increment(-fee),
        });
      }
      tx.set(roomRef.collection("members").doc(uid), {
        joinedAt: admin.firestore.FieldValue.serverTimestamp(),
        role: "member",
      });
      return {success: true};
    });
  });

// ---------------------------------------------------------------------------
// 8) تفعيل نمط ميكروفون مدفوع — الأسعار من السيرفر
// ---------------------------------------------------------------------------
const MIC_MODE_PRICES: Record<string, number> = {
  "chat-5": 0, "broadcast-5": 0, "4-4": 0,
  "normal": 10000, "2-4-4": 10000,
  "broadcast-11": 15000, "chat-15": 50000,
};
const MIC_MODE_SEATS: Record<string, number> = {
  "chat-5": 5, "broadcast-5": 5, "4-4": 8, "normal": 10, "2-4-4": 10,
  "broadcast-11": 11, "chat-15": 15,
};

export const purchaseMicMode = functions
  .region("us-central1")
.https.onCall(async (data, context) => {
    const uid = requireAuth(context);
    const roomId = String(data?.roomId ?? "").trim();
    const mode = String(data?.mode ?? "").trim();
    const cost = MIC_MODE_PRICES[mode];
    if (!roomId || cost == null) {
      throw new functions.https.HttpsError(
        "invalid-argument", "نمط غير صالح");
    }
    const userRef = db.collection("users").doc(uid);
    const roomRef = db.collection("rooms").doc(roomId);
    const result = await db.runTransaction(async (tx) => {
      const [userSnap, roomSnap] = await Promise.all([
        tx.get(userRef), tx.get(roomRef),
      ]);
      if (!userSnap.exists || !roomSnap.exists) {
        throw new functions.https.HttpsError("not-found", "غير موجود");
      }
      const roomData = roomSnap.data()!;
      // فقط مالك الغرفة أو المسؤولون أو المشرفون يمكنهم تغيير نمط المايكات
      const isManager = roomData.ownerId === uid ||
        (Array.isArray(roomData.admins) && roomData.admins.includes(uid)) ||
        (Array.isArray(roomData.moderators) && roomData.moderators.includes(uid));
      if (!isManager) {
        throw new functions.https.HttpsError(
          "permission-denied", "لا تملك صلاحية إدارة نمط المايكات");
      }
      const purchased = Array.isArray(roomData.purchasedMicModes)
        ? roomData.purchasedMicModes : [];
      const alreadyOwned = purchased.includes(mode) ||
        roomData.micMode === mode;
      if (cost > 0 && !alreadyOwned) {
        const balance = Number(userSnap.data()?.points ?? 0);
        if (balance < cost) {
          throw new functions.https.HttpsError(
            "failed-precondition", "رصيد النقاط غير كافٍ");
        }
        tx.update(userRef, {
          points: admin.firestore.FieldValue.increment(-cost),
        });
      }
      tx.update(roomRef, {
        micMode: mode,
        maxSeats: MIC_MODE_SEATS[mode] ?? 8,
        purchasedMicModes: admin.firestore.FieldValue.arrayUnion(mode),
      });
      return {success: true};
    });
    await grantRoyalXP(uid, "mic_mode");
    return result;
  });

// ---------------------------------------------------------------------------
// 9) بدء معركة الفريق — خصم 100 نقطة + كتابة حالة المعركة
// ---------------------------------------------------------------------------
export const startTeamBattle = functions
  .region("us-central1")
  .https.onCall(async (data, context) => {
    const uid = requireAuth(context);
    const roomId = String(data?.roomId ?? "").trim();
    const mode = String(data?.mode ?? "team");
    const duration = Math.floor(Number(data?.duration ?? 5));
    const rounds = Math.floor(Number(data?.rounds ?? 3));
    const redColor = Math.floor(Number(data?.redColor ?? 0));
    const blueColor = Math.floor(Number(data?.blueColor ?? 0));
    const rivalId = data?.rivalId == null ? null : String(data.rivalId);
    const rivalName = String(data?.rivalName ?? "");
    const rivalImage = String(data?.rivalImage ?? "");
    const userName = String(data?.userName ?? "مستخدم");
    const userImage = String(data?.userImage ?? "");
    if (!roomId || !["team", "individual"].includes(mode)) {
      throw new functions.https.HttpsError(
        "invalid-argument", "بيانات المعركة غير صالحة");
    }

    const userRef = db.collection("users").doc(uid);
    const roomRef = db.collection("rooms").doc(roomId);
    const cost = mode === "team" ? 100 : 0;
    const result = await db.runTransaction(async (tx) => {
      const [userSnap, roomSnap] = await Promise.all([
        tx.get(userRef), tx.get(roomRef),
      ]);
      if (!userSnap.exists || !roomSnap.exists) {
        throw new functions.https.HttpsError("not-found", "غير موجود");
      }
      if (cost > 0) {
        const balance = Number(userSnap.data()?.points ?? 0);
        if (balance < cost) {
          throw new functions.https.HttpsError(
            "failed-precondition", "رصيد النقاط غير كافٍ");
        }
        tx.update(userRef, {
          points: admin.firestore.FieldValue.increment(-cost),
        });
      }
      const now = admin.firestore.Timestamp.now();
      const end = new Date(Date.now() + duration * 60000);
      tx.update(roomRef, {
        battle: {
          active: true,
          mode,
          startTime: now,
          endTime: admin.firestore.Timestamp.fromDate(end),
          redPoints: 0,
          bluePoints: 0,
          redPool: 0,
          bluePool: 0,
          redColor,
          blueColor,
          duration,
          rounds,
          currentRound: 1,
          starterId: uid,
          redId: uid,
          blueId: mode === "individual" ? rivalId : null,
          redName: userName,
          blueName: mode === "individual" ? rivalName : "الفريق الأزرق",
          redImage: userImage,
          blueImage: mode === "individual" ? rivalImage : "",
        },
      });
      return {success: true};
    });
    if (cost > 0) await grantRoyalXP(uid, "battle_setup");
    return result;
  });

// ---------------------------------------------------------------------------
// 11) وسائط الشات — شحن points + استرداد مشروط بوجود شحنة غير مستردة
// ---------------------------------------------------------------------------
export const chargeChatMedia = functions
  .region("us-central1")
  .https.onCall(async (data, context) => {
    const uid = requireAuth(context);
    const cost = Math.floor(Number(data?.cost ?? 0));
    if (!Number.isFinite(cost) || cost <= 0 || cost > 100000) {
      throw new functions.https.HttpsError(
        "invalid-argument", "تكلفة غير صالحة");
    }
    const userRef = db.collection("users").doc(uid);
    return db.runTransaction(async (tx) => {
      const snap = await tx.get(userRef);
      if (!snap.exists) {
        throw new functions.https.HttpsError("not-found", "المستخدم غير موجود");
      }
      const balance = Number(snap.data()?.points ?? 0);
      if (balance < cost) {
        throw new functions.https.HttpsError(
          "failed-precondition", "رصيد النقاط غير كافٍ");
      }
      tx.update(userRef, {
        points: admin.firestore.FieldValue.increment(-cost),
      });
      const chargeRef = userRef.collection("chat_media_charges").doc();
      tx.set(chargeRef, {
        cost,
        refunded: false,
        createdAt: admin.firestore.FieldValue.serverTimestamp(),
      });
      return {success: true, chargeId: chargeRef.id};
    });
  });

export const refundChatMedia = functions
  .region("us-central1")
  .https.onCall(async (data, context) => {
    const uid = requireAuth(context);
    const chargeId = String(data?.chargeId ?? "").trim();
    const userRef = db.collection("users").doc(uid);
    const chargesCol = userRef.collection("chat_media_charges");
    return db.runTransaction(async (tx) => {
      let chargeRef: admin.firestore.DocumentReference;
      if (chargeId) {
        chargeRef = chargesCol.doc(chargeId);
      } else {
        // استرداد أحدث شحنة غير مسترددة
        const q = await tx.get(
          chargesCol.where("refunded", "==", false)
            .orderBy("createdAt", "desc").limit(1));
        if (q.empty) {
          throw new functions.https.HttpsError(
            "failed-precondition", "لا توجد شحنة قابلة للاسترداد");
        }
        chargeRef = q.docs[0].ref;
      }
      const chargeSnap = await tx.get(chargeRef);
      if (!chargeSnap.exists || chargeSnap.data()?.refunded === true) {
        throw new functions.https.HttpsError(
          "failed-precondition", "لا توجد شحنة قابلة للاسترداد");
      }
      const cost = Number(chargeSnap.data()?.cost ?? 0);
      tx.update(chargeRef, {refunded: true});
      tx.update(userRef, {
        points: admin.firestore.FieldValue.increment(cost),
      });
      return {success: true};
    });
  });

// ---------------------------------------------------------------------------
// 12) مكافأة مستوى رويال — تستحق مرة واحدة لكل مستوى
// ---------------------------------------------------------------------------
export const claimLevelReward = functions
  .region("us-central1")
  .https.onCall(async (data, context) => {
    const uid = requireAuth(context);
    const level = Math.floor(Number(data?.level ?? 0));
    if (level <= 0) {
      throw new functions.https.HttpsError(
        "invalid-argument", "مستوى غير صالح");
    }
    const userRef = db.collection("users").doc(uid);
    return db.runTransaction(async (tx) => {
      const snap = await tx.get(userRef);
      if (!snap.exists) {
        throw new functions.https.HttpsError("not-found", "المستخدم غير موجود");
      }
      const d = snap.data()!;
      const claimed: Record<string, unknown> =
        { ...(d.levelRewardsClaimed as Record<string, unknown> ?? {}) };
      const key = level.toString();
      if (claimed[key] === true) {
        return {success: false, reason: "already_claimed"};
      }
      // يجب أن يكون مستوى المستخدم الحالي >= المستوى المطلوب
      const userLevel = Number(d.userLevel ?? d.level ?? 0);
      if (userLevel < level) {
        throw new functions.https.HttpsError(
          "failed-precondition", "لم تصل لهذا المستوى بعد");
      }
      claimed[key] = true;
      tx.update(userRef, {
        points: admin.firestore.FieldValue.increment(10),
        levelRewardsClaimed: claimed,
      });
      return {success: true};
    });
  });

// ---------------------------------------------------------------------------
// 10) إنشاء غرفة صوتية — 10000 نقطة
// ---------------------------------------------------------------------------
export const createVoiceRoom = functions
  .region("us-central1")
  .https.onCall(async (data, context) => {
    const uid = requireAuth(context);
    const name = String(data?.name ?? "").trim();
    if (!name || name.length > 60) {
      throw new functions.https.HttpsError(
        "invalid-argument", "اسم الغرفة غير صالح");
    }
    const imageUrl = String(data?.imageUrl ?? "").slice(0, 500);
    const cost = 10000;
    const userRef = db.collection("users").doc(uid);
    const result = await db.runTransaction(async (tx) => {
      const snap = await tx.get(userRef);
      if (!snap.exists) {
        throw new functions.https.HttpsError("not-found", "المستخدم غير موجود");
      }
      const balance = Number(snap.data()?.points ?? 0);
      if (balance < cost) {
        throw new functions.https.HttpsError(
          "failed-precondition", "رصيد النقاط غير كافٍ");
      }
      tx.update(userRef, {
        points: admin.firestore.FieldValue.increment(-cost),
      });
      const roomRef = db.collection("rooms").doc();
      tx.set(roomRef, {
        ownerId: uid,
        name,
        image: imageUrl.length > 0
          ? imageUrl : "assets/images/room_party.jpg",
        backgroundImage: "assets/images/room_love.jpg",
        createdAt: admin.firestore.FieldValue.serverTimestamp(),
        maxSeats: 8,
        level: 1,
        exp: 0,
        micMode: "4-4",
        requireMicApproval: true,
        muteChat: false,
        mutePublic: false,
        adminOnlyMic: false,
        lockedSeats: [],
        moderators: [],
      });
      return {success: true, roomId: roomRef.id};
    });
    await grantRoyalXP(uid, "room_create");
    return result;
  });

// ---------------------------------------------------------------------------
// 13) تحويلات الوكالة — النقاط/النجوم من رصيد الوكالة إلى المستخدم
// ---------------------------------------------------------------------------
export const agencyTransfer = functions
  .region("us-central1")
  .https.onCall(async (data, context) => {
    const uid = requireAuth(context);
    const targetShortId = String(data?.targetShortId ?? "")
      .trim().toUpperCase();
    const amount = Math.floor(Number(data?.amount ?? 0));
    const currency = currencyField(String(data?.currency ?? ""));
    if (!targetShortId || !Number.isFinite(amount) || amount <= 0 ||
        amount > 10000000) {
      throw new functions.https.HttpsError(
        "invalid-argument", "بيانات التحويل غير صالحة");
    }

    const callerRef = db.collection("users").doc(uid);
    const callerSnap = await callerRef.get();
    if (!callerSnap.exists) {
      throw new functions.https.HttpsError("not-found", "المستخدم غير موجود");
    }
    const agencyId = callerSnap.data()?.agencyId as string | undefined;
    if (!agencyId) {
      throw new functions.https.HttpsError(
        "permission-denied", "ليس لديك وكالة مفعل");
    }
    // بحث غير حساس لحالة الأحرف عبر المفتاح المطبّع + النص الخام
    // للحسابات التي لا تملك shortIdKey بعد
    const transferKey = royalIdKey(targetShortId);
    let targetSnap = transferKey
      ? await db.collection("users")
        .where("shortIdKey", "==", transferKey).limit(1).get()
      : null;
    if (!targetSnap || targetSnap.empty) {
      targetSnap = await db.collection("users")
        .where("royalIdKey", "==", transferKey || targetShortId)
        .limit(1).get();
    }
    if (!targetSnap || targetSnap.empty) {
      targetSnap = await db.collection("users")
        .where("shortId", "==", targetShortId).limit(1).get();
    }
    if (!targetSnap || targetSnap.empty) {
      targetSnap = await db.collection("users")
        .where("royalId", "==", targetShortId).limit(1).get();
    }
    if (!targetSnap || targetSnap.empty) {
      throw new functions.https.HttpsError(
        "not-found", "لم يتم العثور على المستخدم");
    }
    const targetRef = targetSnap.docs[0].ref;
    const agencyRef = db.collection("agencies").doc(agencyId);
    const agentName = String(
      callerSnap.data()?.displayName ?? "وكيل رويال");
    const agentAvatar = String(
      callerSnap.data()?.photoUrl ??
      callerSnap.data()?.photoURL ?? "");

    const transferResult = await db.runTransaction(async (tx) => {
      const [agencySnap, targetDoc] = await Promise.all([
        tx.get(agencyRef), tx.get(targetRef),
      ]);
      if (!agencySnap.exists || !targetDoc.exists) {
        throw new functions.https.HttpsError("not-found", "غير موجود");
      }
      const agency = agencySnap.data()!;
      if (currency === "stars") {
        const bal = Number(agency.agencyStars ?? 0);
        if (bal < amount) {
          throw new functions.https.HttpsError(
            "failed-precondition", "رصيد نجوم بيت الدعم غير كافٍ");
        }
        tx.update(agencyRef, {
          agencyStars: admin.firestore.FieldValue.increment(-amount),
        });
        tx.update(targetRef, {
          stars: admin.firestore.FieldValue.increment(amount),
        });
        tx.set(db.collection("guild_support_logs").doc(), {
          guildId: agencyId,
          leaderUid: uid,
          targetUid: targetRef.id,
          targetName: targetDoc.data()?.displayName ?? "عضو",
          amount,
          currency: "stars",
          type: "growth_support",
          createdAt: admin.firestore.FieldValue.serverTimestamp(),
        });
        tx.set(targetRef.collection("notifications").doc(), {
          title: "دعم ملكي جديد",
          body: `قام قائد بيت الدعم ${agentName} بمنحك ${amount} نجوم كدعم لنمو حسابك.`,
          type: "guild_support",
          senderId: uid,
          senderName: agentName,
          senderAvatar: agentAvatar,
          isRead: false,
          createdAt: admin.firestore.FieldValue.serverTimestamp(),
        });
      } else {
        const bal = Number(agency.balance ?? 0);
        if (bal < amount) {
          throw new functions.https.HttpsError(
            "failed-precondition", "رصيد الوكالة غير كافٍ");
        }
        tx.update(agencyRef, {
          balance: admin.firestore.FieldValue.increment(-amount),
        });
        tx.update(targetRef, {
          points: admin.firestore.FieldValue.increment(amount),
        });
        tx.set(db.collection("agent_sales").doc(), {
          agencyId,
          agentUid: uid,
          targetUid: targetRef.id,
          targetName: targetDoc.data()?.displayName ?? "مستخدم",
          amount,
          currency: "points",
          createdAt: admin.firestore.FieldValue.serverTimestamp(),
        });
        tx.set(targetRef.collection("notifications").doc(), {
          title: "تم استلام نقاط",
          body: `قام الوكيل ${agentName} بتحويل ${amount} نقاط إليك.`,
          type: "agency_charge",
          senderId: uid,
          senderName: agentName,
          senderAvatar: agentAvatar,
          isRead: false,
          createdAt: admin.firestore.FieldValue.serverTimestamp(),
        });
      }
      return {success: true};
    });
    await grantRoyalXP(uid, "agency");
    return transferResult;
  });

// ---------------------------------------------------------------------------
// 14) ألعاب Unity —  سيرفرية كاملة
//    entry: خصم تكلفة الدخول من جدول السيرفر + تسجيل دخول معلق
//    win/refund/loss: تتطلب دخولاً معلقاً — prevents free rewards/refunds
// ---------------------------------------------------------------------------
const UNITY_GAMES: Record<string, {entry: number; win: number}> = {
  lara_card: {entry: 100, win: 200},
  ludo_royal: {entry: 100, win: 200},
  royal_snake: {entry: 100, win: 200},
  xo_royal: {entry: 50, win: 100},
  royal_backgammon: {entry: 150, win: 300},
  domino_royal: {entry: 100, win: 200},
  royal_war: {entry: 200, win: 400},
  royal_mahjong: {entry: 150, win: 300},
  royal_pool: {entry: 100, win: 200},
  royal_fruit: {entry: 50, win: 100},
};

export const unityGameAction = functions
  .region("us-central1")
  .https.onCall(async (data, context) => {
    const uid = requireAuth(context);
    const gameId = String(data?.gameId ?? "").trim();
    const action = String(data?.action ?? "").trim();
    const matchId = data?.matchId == null
      ? "" : String(data.matchId).trim();
    const config = UNITY_GAMES[gameId];
    if (!config || !["entry", "win", "refund", "loss", "refundLaunch"]
      .includes(action)) {
      throw new functions.https.HttpsError(
        "invalid-argument", "إجراء لعبة غير صالح");
    }
    const effectiveMatchId = matchId ||
      (action === "win" ? `auto_${gameId}` : "");
    if (["win", "refund", "loss"].includes(action) &&
        !/^[A-Za-z0-9_-]{1,128}$/.test(effectiveMatchId)) {
      throw new functions.https.HttpsError(
        "invalid-argument", "معرف المباراة غير صالح");
    }
    const matchKey = effectiveMatchId;

    const userRef = db.collection("users").doc(uid);
    const unityResult = await db.runTransaction(async (tx) => {
      const snap = await tx.get(userRef);
      if (!snap.exists) {
        throw new functions.https.HttpsError("not-found", "المستخدم غير موجود");
      }
      const d = snap.data()!;
      const results =
        (d.unityGameResults as Record<string, unknown>) ?? {};

      if (action === "entry") {
        const balance = Number(d.points ?? 0);
        if (balance < config.entry) {
          throw new functions.https.HttpsError(
            "failed-precondition", "رصيد النقاط غير كافٍ");
        }
        tx.update(userRef, {
          points: admin.firestore.FieldValue.increment(-config.entry),
          pendingGameEntry: {
            gameId,
            cost: config.entry,
            at: admin.firestore.FieldValue.serverTimestamp(),
          },
          lastGameEntry: {
            gameId,
            entryCost: config.entry,
            timestamp: admin.firestore.FieldValue.serverTimestamp(),
          },
        });
        return {success: true, balance: balance - config.entry};
      }

      // إجراءات ما بعد الدخول — تتطلب دخولاً معلقاً للعبة نفسها
      const pending = d.pendingGameEntry as
        Record<string, unknown> | undefined;
      if (!pending || pending.gameId !== gameId) {
        throw new functions.https.HttpsError(
          "failed-precondition", "لا يوجد دخول لعبة معلق");
      }
      const pendingCost = Number(pending.cost ?? config.entry);

      if (action === "refundLaunch") {
        // استرداد فشل تشغيل اللعبة — مرة واحدة لكل دخول معلق
        tx.update(userRef, {
          points: admin.firestore.FieldValue.increment(pendingCost),
          pendingGameEntry: admin.firestore.FieldValue.delete(),
        });
        return {success: true, balance: Number(d.points ?? 0) + pendingCost};
      }

      if (results[matchKey] != null) {
        // النتيجة مسجلة مسبقاً — أعد الرصيد الحالي فقط
        return {success: true, balance: Number(d.points ?? 0), duplicate: true};
      }

      const resultDoc: Record<string, unknown> = {
        gameId,
        action,
        timestamp: admin.firestore.FieldValue.serverTimestamp(),
      };
      let newBalance = Number(d.points ?? 0);

      if (action === "win") {
        newBalance += config.win;
        resultDoc.reward = config.win;
        tx.update(userRef, {
          points: admin.firestore.FieldValue.increment(config.win),
          [`unityGameResults.${matchKey}`]: resultDoc,
          lastGameWin: {
            gameId,
            reward: config.win,
            timestamp: admin.firestore.FieldValue.serverTimestamp(),
          },
          pendingGameEntry: admin.firestore.FieldValue.delete(),
        });
      } else if (action === "refund") {
        newBalance += pendingCost;
        resultDoc.amount = pendingCost;
        tx.update(userRef, {
          points: admin.firestore.FieldValue.increment(pendingCost),
          [`unityGameResults.${matchKey}`]: resultDoc,
          pendingGameEntry: admin.firestore.FieldValue.delete(),
        });
      } else {
        // loss — تسجيل فقط
        tx.update(userRef, {
          [`unityGameResults.${matchKey}`]: resultDoc,
          pendingGameEntry: admin.firestore.FieldValue.delete(),
        });
      }
      return {success: true, balance: newBalance};
    });
    if (action === "entry") {
      await grantRoyalXP(uid, "game_play");
    }
    return unityResult;
  });

// ---------------------------------------------------------------------------
// 15) مكافآت ألعاب Quest — بسقف يومي لمنع الاستغلال (تحقق كامل لاحقاً)
// ---------------------------------------------------------------------------
const QUEST_DAILY_CAP = 20000;

export const awardGameCurrency = functions
  .region("us-central1")
  .https.onCall(async (data, context) => {
    const uid = requireAuth(context);
    const currency = currencyField(String(data?.currency ?? ""));
    const amount = Math.floor(Number(data?.amount ?? 0));
    const source = String(data?.source ?? "game").slice(0, 50);
    if (!Number.isFinite(amount) || amount <= 0 || amount > QUEST_DAILY_CAP) {
      throw new functions.https.HttpsError(
        "invalid-argument", "مبلغ غير صالح");
    }
    const userRef = db.collection("users").doc(uid);
    const today = new Date().toISOString().slice(0, 10);
    const counterRef = userRef.collection("game_awards").doc(today);
    return db.runTransaction(async (tx) => {
      const [userSnap, counterSnap] = await Promise.all([
        tx.get(userRef), tx.get(counterRef),
      ]);
      if (!userSnap.exists) {
        throw new functions.https.HttpsError("not-found", "المستخدم غير موجود");
      }
      const earned = Number(
        (counterSnap.data()?.[currency] as number | undefined) ?? 0);
      if (earned + amount > QUEST_DAILY_CAP) {
        throw new functions.https.HttpsError(
          "failed-precondition", "تجاوزت الحد اليومي للمكافآت");
      }
      tx.update(userRef, {
        [currency]: admin.firestore.FieldValue.increment(amount),
      });
      tx.set(counterRef, {
        [currency]: admin.firestore.FieldValue.increment(amount),
        lastSource: source,
        updatedAt: admin.firestore.FieldValue.serverTimestamp(),
      }, {merge: true});
      return {success: true};
    });
  });

// ---------------------------------------------------------------------------
// 16) التحديات اليومية — تقدم + مكافأة (نفس منطق challenges_service)
// ---------------------------------------------------------------------------
const DAILY_CHALLENGE_THRESHOLDS: Record<
  string, {goal: number; reward: number; rewardType: string; title: string}
> = {
  send_messages: {goal: 50, reward: 20, rewardType: "stars", title: "متحدث لبق"},
  send_gifts: {goal: 3, reward: 100, rewardType: "stars", title: "كريم النفس"},
  room_time: {goal: 30, reward: 50, rewardType: "xp", title: "مواطن وفي"},
  new_follows: {goal: 5, reward: 15, rewardType: "stars", title: "اجتماعي نشط"},
  give_likes: {goal: 10, reward: 10, rewardType: "stars", title: "ناشر السعادة"},
};

export const claimDailyChallengeProgress = functions
  .region("us-central1")
  .https.onCall(async (data, context) => {
    const uid = requireAuth(context);
    const type = String(data?.type ?? "").trim();
    const increment = Math.max(1, Math.floor(Number(data?.increment ?? 1)));
    const config = DAILY_CHALLENGE_THRESHOLDS[type];
    if (!config) {
      throw new functions.https.HttpsError(
        "invalid-argument", "نوع تحدي غير صالح");
    }
    const userRef = db.collection("users").doc(uid);
    const now = new Date();
    const dateId = `${now.getFullYear()}-${now.getMonth() + 1}-${now.getDate()}`;
    const progressRef = userRef
      .collection("daily_challenges_progress").doc(dateId);
    const claimRef = db.collection("daily_rewards_claims")
      .doc(`${uid}_${type}_${dateId}`);

    return db.runTransaction(async (tx) => {
      const [progressSnap, claimSnap] = await Promise.all([
        tx.get(progressRef), tx.get(claimRef),
      ]);
      const progress = progressSnap.exists
        ? (progressSnap.data() ?? {}) : {};
      const current = Number(progress[type] ?? 0);
      const newProgress = current + increment;
      tx.set(progressRef, {
        ...progress,
        [type]: newProgress,
        last_updated: admin.firestore.FieldValue.serverTimestamp(),
      }, {merge: true});

      if (newProgress === config.goal && !claimSnap.exists) {
        if (config.rewardType === "stars") {
          tx.update(userRef, {
            stars: admin.firestore.FieldValue.increment(config.reward),
          });
        } else {
          tx.update(userRef, {
            royalXP: admin.firestore.FieldValue.increment(config.reward),
          });
        }
        const rewardName = config.rewardType === "stars"
          ? "نجوم" : "نقطة خبرة";
        tx.set(db.collection("notifications").doc(uid)
          .collection("items").doc(), {
          title: "تحدي مكتمل!",
          body: `لقد أكملت تحدي "${config.title}" وحصلت على ${config.reward} ${rewardName}`,
          type: "challenge_complete",
          timestamp: admin.firestore.FieldValue.serverTimestamp(),
          isRead: false,
        });
        tx.set(claimRef, {
          userId: uid,
          type,
          reward: config.reward,
          rewardType: config.rewardType,
          claimedAt: admin.firestore.FieldValue.serverTimestamp(),
        });
        return {success: true, rewarded: true};
      }
      return {success: true, rewarded: false, progress: newProgress};
    });
  });

// ---------------------------------------------------------------------------
// 17) المكافآت الاجتماعية — مثل/صداقة/متابعة (مبالغ ثابتة + حد يومي)
// ---------------------------------------------------------------------------
const SOCIAL_REWARDS: Record<
  string, {points: number; stars: number; social: number; message: string}
> = {
  like: {points: 5, stars: 0, social: 10, message: "حصلت على 5 نقاط لتفاعلك الملكي!"},
  friend_request: {points: 0, stars: 5, social: 30, message: "حصلت على 5 نجوم لطلب الصداقة!"},
  follow: {points: 2, stars: 2, social: 20, message: "حصلت على مكافأة متابعة ملكية!"},
};
const SOCIAL_DAILY_CAP = 30;

export const awardSocialReward = functions
  .region("us-central1")
  .https.onCall(async (data, context) => {
    const uid = requireAuth(context);
    const actionType = String(data?.actionType ?? "").trim();
    const targetId = data?.targetId == null
      ? "" : String(data.targetId).trim();
    const reward = SOCIAL_REWARDS[actionType];
    if (!reward) {
      throw new functions.https.HttpsError(
        "invalid-argument", "نوع مكافأة غير صالح");
    }
    const userRef = db.collection("users").doc(uid);
    const today = new Date().toISOString().slice(0, 10);
    const counterRef = userRef.collection("social_rewards").doc(today);
    return db.runTransaction(async (tx) => {
      const [userSnap, counterSnap] = await Promise.all([
        tx.get(userRef), tx.get(counterRef),
      ]);
      if (!userSnap.exists) {
        throw new functions.https.HttpsError("not-found", "المستخدم غير موجود");
      }
      const count = Number(counterSnap.data()?.count ?? 0);
      if (count >= SOCIAL_DAILY_CAP) {
        return {success: false, capped: true};
      }
      const updates: Record<string, unknown> = {
        "agentData.friendlyCoins":
          admin.firestore.FieldValue.increment(reward.social),
      };
      if (reward.points > 0) {
        updates.points = admin.firestore.FieldValue.increment(reward.points);
      }
      if (reward.stars > 0) {
        updates.stars = admin.firestore.FieldValue.increment(reward.stars);
      }
      tx.update(userRef, updates);
      const logRef = userRef.collection("friendly_logs").doc();
      tx.set(logRef, {
        action: actionType,
        targetId,
        points: reward.points,
        stars: reward.stars,
        socialPoints: reward.social,
        timestamp: admin.firestore.FieldValue.serverTimestamp(),
        message: reward.message,
      });
      if (targetId && targetId !== uid) {
        const targetRef = db.collection("users").doc(targetId);
        tx.set(targetRef, {
          "agentData.friendlyCoins":
            admin.firestore.FieldValue.increment(reward.social),
        }, {merge: true});
      }
      tx.set(counterRef, {
        count: admin.firestore.FieldValue.increment(1),
        updatedAt: admin.firestore.FieldValue.serverTimestamp(),
      }, {merge: true});
      return {success: true, message: reward.message};
    });
  });

// ---------------------------------------------------------------------------
// 18) كنز المهام الملكية — +5 نقاط أو نجوم كل 12 ساعة (متناوب)
// ---------------------------------------------------------------------------
export const claimRoyalChest = functions
  .region("us-central1")
  .https.onCall(async (data, context) => {
    const uid = requireAuth(context);
    const userRef = db.collection("users").doc(uid);
    const TWELVE_HOURS = 12 * 60 * 60 * 1000;

    return db.runTransaction(async (tx) => {
      const snap = await tx.get(userRef);
      if (!snap.exists) {
        throw new functions.https.HttpsError("not-found", "المستخدم غير موجود");
      }
      const d = snap.data()!;
      const lastOpen = d.last_chest_open_time?.toDate?.() as
        Date | undefined;
      if (lastOpen && Date.now() - lastOpen.getTime() < TWELVE_HOURS) {
        const remaining =
          Math.ceil((TWELVE_HOURS - (Date.now() - lastOpen.getTime())) / 60000);
        throw new functions.https.HttpsError(
          "failed-precondition",
          `يجب الانتظار ${Math.floor(remaining / 60)} ساعة و ${remaining % 60} دقيقة`);
      }
      const lastWasStar = d.last_chest_reward_was_star === true;
      const rewardType = lastWasStar ? "points" : "stars";
      tx.update(userRef, {
        [rewardType]: admin.firestore.FieldValue.increment(5),
        last_chest_reward_was_star: !lastWasStar,
        last_chest_open_time: admin.firestore.FieldValue.serverTimestamp(),
      });
      return {success: true, rewardType};
    });
  });

// ---------------------------------------------------------------------------
// 19) خبرة رويال (royalXP/xp) — مكافآت ثابتة لكل مصدر + مضاعف امتياز سيرفري
//     + سقف يومي —_levels تتزامن تلقائياً عبر syncUserLevelFromXp
// ---------------------------------------------------------------------------
const XP_SOURCE_BASE: Record<string, number> = {
  mic_chat: 5,
  message: 1,
  join_share: 1,
  fan_club: 2,
  theme_purchase: 5,
  battle_win: 5,
  profile_complete: 30,
};
const XP_DAILY_CAP = 20000;
const XP_GIFT_PER_COUNT = 5;
const XP_CUSTOM_MAX = 100;

// امتيازات مضاعفة XP — تطابق RoyalPrivilegeService (game_exp: مستوى 6، extra_exp: مستوى 9)
function hasXpPrivilege(
  data: FirebaseFirestore.DocumentData,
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

export const awardRoyalXP = functions
  .region("us-central1")
  .https.onCall(async (data, context) => {
    const uid = requireAuth(context);
    const source = String(data?.source ?? "").trim();
    const isGame = data?.isGame === true;
    let base = 0;
    if (source === "gem_gift" || source === "coin_gift") {
      const count = Math.min(50, Math.max(0, Math.floor(Number(data?.count ?? 0))));
      base = XP_GIFT_PER_COUNT * count;
    } else if (source === "custom") {
      base = Math.min(XP_CUSTOM_MAX, Math.max(0, Math.floor(Number(data?.amount ?? 0))));
    } else {
      base = XP_SOURCE_BASE[source] ?? 0;
    }
    if (base <= 0) {
      throw new functions.https.HttpsError(
        "invalid-argument", "مصدر خبرة غير صالح");
    }

    const userRef = db.collection("users").doc(uid);
    const today = new Date().toISOString().slice(0, 10);
    const counterRef = userRef.collection("xp_awards").doc(today);
    return db.runTransaction(async (tx) => {
      const [userSnap, counterSnap] = await Promise.all([
        tx.get(userRef), tx.get(counterRef),
      ]);
      if (!userSnap.exists) {
        throw new functions.https.HttpsError("not-found", "المستخدم غير موجود");
      }
      const d = userSnap.data()!;
      const earned = Number(counterSnap.data()?.total ?? 0);
      if (earned + base > XP_DAILY_CAP) {
        throw new functions.https.HttpsError(
          "failed-precondition", "تجاوزت الحد اليومي للخبرة");
      }
      const privilegeId = isGame ? "game_exp" : "extra_exp";
      const unlockLevel = isGame ? 6 : 9;
      const mult = hasXpPrivilege(d, privilegeId, unlockLevel) ? 2 : 1;
      const awarded = base * mult;
      const updates: Record<string, unknown> = {
        royalXP: admin.firestore.FieldValue.increment(awarded),
        xp: admin.firestore.FieldValue.increment(awarded),
      };
      // profile_complete يُمنح مرة واحدة فقط — العلم يمنع التكرار
      if (source === "profile_complete" && d.profileXpClaimed === true) {
        throw new functions.https.HttpsError(
          "failed-precondition", "تم استلام مكافأة الملف مسبقاً");
      }
      if (source === "profile_complete") {
        updates.profileXpClaimed = true;
      }
      tx.update(userRef, updates);
      tx.set(counterRef, {
        total: admin.firestore.FieldValue.increment(awarded),
        lastSource: source,
        updatedAt: admin.firestore.FieldValue.serverTimestamp(),
      }, {merge: true});
      return {success: true, awarded};
    });
  });

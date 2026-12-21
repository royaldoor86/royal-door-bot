import * as functions from "firebase-functions";
import * as admin from "firebase-admin";
import {grantRoyalXP} from "./xpGrant";

const db = admin.firestore();

// عملة الهدية في وثيقة gifts قديمة: gems → points و coins → stars
function giftCurrency(currency: unknown): "points" | "stars" | null {
  if (currency === "coins" || currency === "stars") return "stars";
  if (currency === "gems" || currency === "points") return "points";
  return null;
}

/**
 * إرسال هدية في الغرفة
 * يتحقق من الرصيد، يخصم النقاط، ويسجل الهدية داخل الغرفة
 */
export const sendGift = functions.region("us-central1").https.onCall(async (data, context) => {
  if (!context.auth) {
    throw new functions.https.HttpsError("unauthenticated", "يجب تسجيل الدخول");
  }

  const senderId = context.auth.uid;
  const { roomId, giftId, receiverId, count = 1, currency: rawCurrency = "points" } = data;
  const currency = giftCurrency(rawCurrency);

  if (currency === null) {
    throw new functions.https.HttpsError(
      "invalid-argument",
      "الهدايا تستخدم النقاط أو النجوم المكتسبة داخل التطبيق فقط",
    );
  }

  if (!roomId || !giftId || !receiverId) {
    throw new functions.https.HttpsError("invalid-argument", "بيانات غير مكتملة");
  }

  if (count < 1 || count > 99) {
    throw new functions.https.HttpsError("invalid-argument", "عدد الهدايا يجب أن يكون بين 1 و 99");
  }

  try {
    await db.runTransaction(async (transaction) => {
      // 1. جلب بيانات المرسل
      const senderRef = db.collection("users").doc(senderId);
      const senderDoc = await transaction.get(senderRef);
      if (!senderDoc.exists) {
        throw new functions.https.HttpsError("not-found", "المستخدم غير موجود");
      }

      const senderData = senderDoc.data();
      const currentBalance = senderData?.[currency] || 0;

      // 2. جلب بيانات الهدية
      const giftRef = db.collection("gifts").doc(giftId);
      const giftDoc = await transaction.get(giftRef);
      if (!giftDoc.exists) {
        throw new functions.https.HttpsError("not-found", "الهدية غير موجودة");
      }

      const giftData = giftDoc.data();
      const giftCost = Number(giftData?.[currency] ?? giftData?.price ?? 0);
      const totalCost = giftCost * count;

      // 3. التحقق من الرصيد
      if (currentBalance < totalCost) {
        throw new functions.https.HttpsError("failed-precondition", "رصيدك غير كافٍ");
      }

      // 4. خصم الرصيد من المرسل
      transaction.update(senderRef, {
        [currency]: admin.firestore.FieldValue.increment(-totalCost),
      });

      // 5. إضافة سجل المعاملة
      const transactionRef = senderRef.collection("gift_transactions").doc();
      transaction.set(transactionRef, {
        giftId,
        giftName: giftData?.name || "Unknown",
        receiverId,
        roomId,
        count,
        currency,
        totalCost,
        timestamp: admin.firestore.FieldValue.serverTimestamp(),
      });

      // 6. تسجيل حدث الهدية فقط؛ لا توجد أرباح أو نسبة للغرفة
      const roomRef = db.collection("rooms").doc(roomId);

      // 7. تسجيل حدث الهدية في الغرفة
      const giftEventRef = roomRef.collection("gift_events").doc();
      const effectId = String(giftData?.effectId ?? giftId);
      const effectVersion = Number(giftData?.effectVersion ?? giftData?.version ?? 1);
      transaction.set(giftEventRef, {
        eventId: giftEventRef.id,
        effectId,
        effectVersion,
        playAt: admin.firestore.Timestamp.fromMillis(Date.now() + 900),
        giftName: giftData?.name || "Unknown",
        giftImageUrl: giftData?.imageUrl || "",
        giftVideoUrl: giftData?.videoUrl || "",
        senderName: senderData?.name || "Unknown",
        senderId,
        receiverId,
        receiverName: data.receiverName || "Unknown",
        count,
        timestamp: admin.firestore.FieldValue.serverTimestamp(),
        giftType: giftData?.giftType || giftData?.type || "image",
        soundUrl: giftData?.soundUrl || "",
        fallbackImageUrl: giftData?.imageUrl || "",
      });
    });

    return { success: true, message: "تم إرسال الهدية بنجاح" };
  } catch (error: any) {
    console.error("Error sending gift:", error);
    if (error instanceof functions.https.HttpsError) {
      throw error;
    }
    throw new functions.https.HttpsError("internal", "فشل في إرسال الهدية");
  }
});

/**
 * هدية داخل المحادثات الخاصة — تحوّل الرصيد فعلياً من المرسل إلى المستلم.
 * (على عكس sendRoomGift الذي يخصم فقط ويسجل الحدث داخل الغرفة)
 */
export const sendChatGift = functions.region("us-central1").https.onCall(async (data, context) => {
  if (!context.auth) {
    throw new functions.https.HttpsError("unauthenticated", "يجب تسجيل الدخول");
  }

  const senderId = context.auth.uid;
  const { giftId, receiverId, chatRoomId, count = 1, currency: rawCurrency = "points" } = data;
  const currency = giftCurrency(rawCurrency);

  if (currency === null) {
    throw new functions.https.HttpsError(
      "invalid-argument",
      "الهدايا تستخدم النقاط أو النجوم المكتسبة داخل التطبيق فقط",
    );
  }

  if (!giftId || !receiverId || receiverId === senderId) {
    throw new functions.https.HttpsError(
      "invalid-argument", "بيانات الهدية غير مكتملة");
  }

  if (count < 1 || count > 99) {
    throw new functions.https.HttpsError(
      "invalid-argument", "عدد الهدايا يجب أن يكون بين 1 و 99");
  }

  try {
    await db.runTransaction(async (transaction) => {
      const senderRef = db.collection("users").doc(senderId);
      const receiverRef = db.collection("users").doc(String(receiverId));
      const giftRef = db.collection("gifts").doc(giftId);

      const [senderDoc, receiverDoc, giftDoc] = await Promise.all([
        transaction.get(senderRef),
        transaction.get(receiverRef),
        transaction.get(giftRef),
      ]);

      if (!senderDoc.exists || !receiverDoc.exists) {
        throw new functions.https.HttpsError("not-found", "المستخدم غير موجود");
      }
      if (!giftDoc.exists) {
        throw new functions.https.HttpsError("not-found", "الهدية غير موجودة");
      }

      const senderData = senderDoc.data()!;
      const giftData = giftDoc.data()!;
      const price = Number(giftData[currency] ?? giftData.price ?? 0);
      if (!Number.isFinite(price) || price < 0) {
        throw new functions.https.HttpsError(
          "failed-precondition", "سعر الهدية غير صالح");
      }

      const totalCost = price * count;
      const balance = Number(senderData[currency] ?? 0);
      if (balance < totalCost) {
        throw new functions.https.HttpsError("failed-precondition", "رصيدك غير كافٍ");
      }

      // تحويل الرصيد: خصم من المرسل + إضافة للمستلم
      transaction.update(senderRef, {
        [currency]: admin.firestore.FieldValue.increment(-totalCost),
        totalGiftsSent: admin.firestore.FieldValue.increment(count),
      });
      transaction.set(receiverRef, {
        [currency]: admin.firestore.FieldValue.increment(totalCost),
        totalGiftsReceived: admin.firestore.FieldValue.increment(count),
      }, { merge: true });

      transaction.set(senderRef.collection("gift_transactions").doc(), {
        giftId,
        giftName: giftData?.name || "Unknown",
        receiverId: String(receiverId),
        chatRoomId: chatRoomId || null,
        count,
        currency,
        totalCost,
        timestamp: admin.firestore.FieldValue.serverTimestamp(),
      });
    });

    // XP للمرسل بعد نجاح التحويل
    await grantRoyalXP(senderId, "gift_sent", count);

    return { success: true, message: "تم إرسال الهدية بنجاح" };
  } catch (error: any) {
    console.error("Error sending chat gift:", error);
    if (error instanceof functions.https.HttpsError) {
      throw error;
    }
    throw new functions.https.HttpsError("internal", "فشل في إرسال الهدية");
  }
});


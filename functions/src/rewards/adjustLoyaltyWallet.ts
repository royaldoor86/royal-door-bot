import * as functions from "firebase-functions";
import * as admin from "firebase-admin";

export const adjustLoyaltyWallet = functions.region("us-central1").https.onCall(async (data, context) => {
  if (!context.auth) {
    throw new functions.https.HttpsError("unauthenticated", "يجب تسجيل الدخول أولاً");
  }

  const db = admin.firestore();
  const caller = await db.collection("users").doc(context.auth.uid).get();
  const callerData = caller.data() || {};
  const allowedRoles = ["admin", "owner", "developer", "manager", "super_admin"];
  const allowedEmails = new Set([
    "royaldoor86@gmail.com",
    "doorty86@gmail.com",
    "amjidhadi96@gmail.com",
    "shahadhadi.h@gmail.com",
  ]);
  const callerEmail = String(context.auth.token.email || "").toLowerCase();
  const isPrivileged = callerData.isAdmin === true || callerData.isOwner === true ||
    allowedRoles.includes(String(callerData.role || "")) ||
    allowedEmails.has(callerEmail);
  if (!caller.exists || !isPrivileged) {
    throw new functions.https.HttpsError("permission-denied", "صلاحيات الإدارة المطلوبة غير متوفرة");
  }

  const userId = typeof data?.userId === "string" ? data.userId.trim() : "";
  const wallet = data?.wallet === "gems" ? "gems" : data?.wallet === "dinar" ? "dinar" : "";
  const operation = data?.operation === "decrease" ? "decrease" : data?.operation === "increase" ? "increase" : "";
  const amount = Number(data?.amount);
  const reason = typeof data?.reason === "string" ? data.reason.trim() : "تعديل إداري";

  if (!userId) throw new functions.https.HttpsError("invalid-argument", "معرف المستخدم مطلوب");
  if (!wallet) throw new functions.https.HttpsError("invalid-argument", "محفظة الولاء غير صحيحة");
  if (!operation) throw new functions.https.HttpsError("invalid-argument", "نوع العملية غير صحيح");
  if (!Number.isSafeInteger(amount) || amount <= 0) {
    throw new functions.https.HttpsError("invalid-argument", "المبلغ يجب أن يكون عدداً صحيحاً أكبر من صفر");
  }

  const userRef = db.collection("users").doc(userId);
  const result = await db.runTransaction(async (transaction) => {
    const snapshot = await transaction.get(userRef);
    if (!snapshot.exists) throw new functions.https.HttpsError("not-found", "المستخدم غير موجود");

    const user = snapshot.data() || {};
    const before = wallet === "gems"
      ? Number(user.loyaltyGems ?? 0)
      : Number(user.loyaltyDinarBalance ?? 0);
    if (!Number.isFinite(before) || before < 0) {
      throw new functions.https.HttpsError("failed-precondition", "رصيد الولاء الحالي غير صالح");
    }

    const delta = operation === "increase" ? amount : -amount;
    const after = before + delta;
    if (after < 0) {
      throw new functions.https.HttpsError("failed-precondition", "الرصيد غير كافٍ للخصم");
    }

    const field = wallet === "gems" ? "loyaltyGems" : "loyaltyDinarBalance";
    transaction.update(userRef, {
      [field]: after,
      updatedAt: admin.firestore.FieldValue.serverTimestamp(),
    });

    const logRef = db.collection("loyalty_wallet_logs").doc();
    transaction.set(logRef, {
      id: logRef.id,
      userId,
      adminId: context.auth?.uid,
      wallet,
      operation,
      amount,
      before,
      after,
      reason,
      timestamp: admin.firestore.FieldValue.serverTimestamp(),
    });

    return {success: true, wallet, before, after};
  });

  // إشعار المستخدم بالعملية — لا يُفشل الطلب عند الخطأ
  try {
    const walletLabel = wallet === "gems" ? "جواهر الولاء" : "دينار الولاء";
    const opLabel = operation === "increase" ? "تم شحن" : "تم خصم";
    const userSnap = await userRef.get();
    const fcmToken = userSnap.data()?.fcmToken;
    const title = `${opLabel} ${amount} ${walletLabel} 💰`;
    const body = `قام الديوان الملكي بـ${operation === "increase" ? "شحن" : "خصم"} ${amount} ${walletLabel} من محفظتك. السبب: ${reason}. الرصيد الجديد: ${result.after}`;
    if (typeof fcmToken === "string" && fcmToken.trim()) {
      try {
        await admin.messaging().send({
          token: fcmToken.trim(),
          notification: {title, body},
          data: {type: "system", kind: "royal_grant", wallet, operation},
          android: {priority: "high"},
        });
      } catch (error: unknown) {
        const code = (error as {code?: string})?.code;
        if (code === "messaging/registration-token-not-registered" ||
            code === "messaging/invalid-registration-token") {
          await userRef.update({fcmToken: admin.firestore.FieldValue.delete()});
        }
      }
    }
    await db.collection("notifications").doc(userId).collection("items").add({
      title,
      body,
      message: body,
      type: "system",
      data: {wallet, operation, amount: amount, reason},
      isRead: false,
      read: false,
      senderId: context.auth?.uid || "royal_court",
      timestamp: admin.firestore.FieldValue.serverTimestamp(),
    });
  } catch (error) {
    console.error("adjustLoyaltyWallet notify failed:", error);
  }

  return result;
});

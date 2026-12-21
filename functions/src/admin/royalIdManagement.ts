import * as functions from "firebase-functions";
import * as admin from "firebase-admin";
import {onCall} from "firebase-functions/v2/https";
import {grantRoyalXP} from "../xpGrant";
import {royalIdKey} from "../royalIdKey";

const db = admin.firestore();

/**
 * Checks if a user has super admin or owner role.
 * @param {string} uid User ID to check.
 * @return {Promise<boolean>} True if super admin or owner.
 */
async function isSuperAdmin(uid: string): Promise<boolean> {
  const adminDoc = await db.collection("users").doc(uid).get();
  const role = adminDoc.data()?.role;
  return role === "super_admin" || role === "owner";
}

/**
 * Ensures that a Royal ID is not already in use by another user.
 * @param {string} royalId The Royal ID to check.
 * @return {Promise<void>}
 */
async function ensureRoyalIdFree(
  royalId: string,
  excludeStoreDocId?: string,
  skipStoreCheck = false,
): Promise<void> {
  const key = royalIdKey(royalId);
  // فحص غير حساس لحالة الأحرف عبر المفتاح المطبّع + فحص النص الخام
  // للحسابات القديمة التي لا تملك royalIdKey بعد
  const [byKeyRoyal, byKeyShort, byRawRoyal, byRawShort, inStore, inStoreVal] =
    await Promise.all([
      key ? db.collection("users")
        .where("royalIdKey", "==", key).limit(1).get() : null,
      key ? db.collection("users")
        .where("shortIdKey", "==", key).limit(1).get() : null,
      db.collection("users").where("royalId", "==", royalId).limit(1).get(),
      db.collection("users").where("shortId", "==", royalId).limit(1).get(),
      db.collection("special_ids")
        .where("royalId", "==", royalId).limit(5).get(),
      db.collection("special_ids")
        .where("value", "==", royalId).limit(5).get(),
    ]);
  const taken = [byKeyRoyal, byKeyShort, byRawRoyal, byRawShort]
    .some((q) => q !== null && !q.empty);
  if (taken) {
    throw new functions.https.HttpsError("already-exists", "هذا المعرف مستخدم بالفعل");
  }
  // منع منح آيدي معروض للبيع في المتجر — وإلا باع لاحقاً لمستخدم آخر
  // (مع استثناء وثيقة المتجر التي يتم شراؤها حالياً)
  if (skipStoreCheck) return;
  const storeDocs = [...(inStore?.docs ?? []), ...(inStoreVal?.docs ?? [])];
  const conflict = storeDocs.find(
    (d) => d.id !== excludeStoreDocId &&
      (d.data() as Record<string, any>)["isSold"] !== true);
  if (conflict) {
    throw new functions.https.HttpsError(
      "already-exists", "هذا المعرف معروض للبيع في المتجر");
  }
}

/**
 * Creates an audit entry for a Royal ID change.
 * @param {string} uid The user ID.
 * @param {string | null} oldRoyalId The previous Royal ID.
 * @param {string} newRoyalId The new Royal ID.
 * @param {string} changedBy The ID of the user who made the change.
 * @param {string} changeType The type of change (e.g., "purchase").
 * @param {string} reason The reason for the change.
 * @return {object} The audit entry object.
 */
function royalIdAuditEntry(uid: string, oldRoyalId: string | null, newRoyalId: string, changedBy: string, changeType: string, reason: string) {
  return {
    oldRoyalId,
    newRoyalId,
    changedBy,
    changeType,
    reason,
    timestamp: admin.firestore.FieldValue.serverTimestamp(),
  };
}

export const purchaseRoyalId = onCall(
  {region: "us-central1", enforceAppCheck: false},
  async (request) => {
  try {
  const data = request.data;
  let uid = request.auth?.uid;
  
  // Enhanced authentication check with better error logging
  if (!uid) {
    console.log('No uid in context.auth, trying authorization header');
    const headers = request.rawRequest?.headers;
    const authorization = headers?.authorization ?? headers?.Authorization;
    const authorizationValue = Array.isArray(authorization) ? authorization[0] : authorization;
    const token = typeof authorizationValue === "string" &&
      authorizationValue.trimStart().startsWith("Bearer ") ?
      authorizationValue.trimStart().substring(7).trim() : "";
    
    if (token) {
      try {
        console.log('Attempting to verify ID token from authorization header');
        const decoded = await admin.auth().verifyIdToken(token, false);
        uid = decoded.uid;
        console.log('Successfully verified ID token for uid:', uid);
      } catch (error) {
        console.error('Failed to verify ID token:', error);
        uid = undefined;
      }
    }
  }
  
  if (!uid) {
    console.error('Authentication failed: No valid uid found');
    throw new functions.https.HttpsError("unauthenticated", "المستخدم غير مسجل");
  }
  const specialIdDocId = data?.specialIdDocId;

  if (!specialIdDocId || typeof specialIdDocId !== "string") {
    throw new functions.https.HttpsError("invalid-argument", "معرف المعرف المميز مطلوب");
  }

  const specialDocRef = db.collection("special_ids").doc(specialIdDocId);
  const specialDoc = await specialDocRef.get();
  if (!specialDoc.exists) {
    throw new functions.https.HttpsError("not-found", "المعرف المميز غير موجود");
  }

  const specialData = specialDoc.data() as Record<string, any>;
  const isSold = specialData["isSold"] === true;
  const showInStore = specialData["showInStore"] !== false;
  const royalIdValue = (specialData["royalId"] || specialData["value"] || "").toString();
  // currencyType في وثائق special_ids قد تكون gems/coins أو points/stars —
  // الحقل الفعلي في users هو points أو stars فقط
  const currencyType = (specialData["currencyType"] || "stars").toString();
  const currency =
    currencyType === "gems" || currencyType === "points" ? "points" : "stars";
  const price = Number(specialData["price"] ?? 0) || 0;

  if (isSold) {
    throw new functions.https.HttpsError("failed-precondition", "هذا المعرف المميز تم بيعه سابقاً");
  }
  if (!showInStore) {
    throw new functions.https.HttpsError("failed-precondition", "هذا المعرف غير متاح للبيع حالياً");
  }
  if (royalIdValue.trim().length === 0) {
    throw new functions.https.HttpsError("invalid-argument", "قيمة المعرف المميز غير صالحة");
  }

  const userRef = db.collection("users").doc(uid);
  const userDoc = await userRef.get();
  if (!userDoc.exists) {
    throw new functions.https.HttpsError("not-found", "المستخدم غير موجود");
  }

  const userData = userDoc.data() as Record<string, any>;
  const balance = Number(userData[currency] ?? 0) || 0;
  console.log("purchaseRoyalId check:", {
    uid, specialIdDocId, royalIdValue, currencyType, currency, price, balance,
  });
  if (balance < price) {
    throw new functions.https.HttpsError("failed-precondition", "الرصيد غير كافٍ لشراء هذا المعرف");
  }

  // الشراء يعلّم كل وثائق المتجر التي تحمل نفس الآيدي كمباعة —
  // لذا لا نرفض هنا عند وجود نسخ مكررة (سيتم إغلاقها داخل المعاملة)
  await ensureRoyalIdFree(royalIdValue, specialIdDocId, true);

  const purchaseResult = await db.runTransaction(async (tx) => {
    // كل القراءات يجب أن تسبق كل الكتابات داخل المعاملة
    const freshUserDoc = await tx.get(userRef);
    if (!freshUserDoc.exists) {
      throw new functions.https.HttpsError("not-found", "المستخدم غير موجود");
    }

    const idKey = royalIdKey(royalIdValue);
    const [sibRoyal, sibVal] = await Promise.all([
      tx.get(db.collection("special_ids")
        .where("royalId", "==", royalIdValue)),
      tx.get(db.collection("special_ids")
        .where("value", "==", royalIdValue)),
    ]);

    const freshUserData = freshUserDoc.data() as Record<string, any>;
    const oldRoyalId = freshUserData["royalId"]?.toString() ?? null;
    const currentBalance = Number(freshUserData[currency] ?? 0) || 0;

    if (currentBalance < price) {
      throw new functions.https.HttpsError("failed-precondition", "الرصيد غير كافٍ");
    }

    tx.update(userRef, {
      royalId: royalIdValue,
      shortId: royalIdValue,
      royalIdKey: idKey,
      shortIdKey: idKey,
      hasCustomId: true,
      royalIdAssignedAt: admin.firestore.FieldValue.serverTimestamp(),
      royalIdAssignmentType: "purchase",
      royalIdAssignmentSource: `special_ids/${specialIdDocId}`,
      [currency]: currentBalance - price,
    });

    tx.update(specialDocRef, {
      isSold: true,
      showInStore: false,
      ownerUid: uid,
      soldAt: admin.firestore.FieldValue.serverTimestamp(),
    });

    // إخفاء أي نسخ أخرى من نفس الآيدي من المتجر (royalId أو value)
    // حتى لا يحاول مشترٍ آخر شراء معرف لم يعد متاحاً
    const siblings = new Map<string, admin.firestore.QueryDocumentSnapshot>();
    for (const d of [...sibRoyal.docs, ...sibVal.docs]) {
      if (d.id !== specialIdDocId &&
          (d.data() as Record<string, any>)["isSold"] !== true) {
        siblings.set(d.id, d);
      }
    }
    for (const d of siblings.values()) {
      tx.update(d.ref, {
        isSold: true,
        showInStore: false,
        ownerUid: uid,
        soldAt: admin.firestore.FieldValue.serverTimestamp(),
        soldViaDuplicateOf: specialIdDocId,
      });
    }

    // If user had a previous Royal ID from special_ids, restore it to the store
    if (oldRoyalId && freshUserData["royalIdAssignmentSource"]?.toString().startsWith("special_ids/")) {
      const oldSource = freshUserData["royalIdAssignmentSource"] as string;
      const oldDocId = oldSource.split("/")[1];
      const oldSpecialRef = db.collection("special_ids").doc(oldDocId);
      tx.update(oldSpecialRef, {
        isSold: false,
        ownerUid: admin.firestore.FieldValue.delete(),
        soldAt: admin.firestore.FieldValue.delete(),
      });
    }

    const historyRef = userRef.collection("royalIdHistory").doc();
    tx.set(historyRef, royalIdAuditEntry(uid, oldRoyalId, royalIdValue, uid, "purchase", "شراء معرف من المتجر"));

    return {success: true, royalId: royalIdValue};
  });
  await grantRoyalXP(uid, "royal_id");
  return purchaseResult;
  } catch (e) {
    console.error("purchaseRoyalId failed:", {
      uid: request.auth?.uid,
      data: request.data,
      error: e instanceof Error ? {message: e.message, stack: e.stack} : e,
    });
    throw e;
  }
});

export const assignRoyalIdToUser = functions.region("us-central1").https.onCall(async (data, context) => {
  if (!context.auth) {
    throw new functions.https.HttpsError("unauthenticated", "المستخدم غير مسجل");
  }

  const adminUid = context.auth.uid;
  if (!(await isSuperAdmin(adminUid))) {
    throw new functions.https.HttpsError("permission-denied", "ليس لديك صلاحية لتعيين معرف. هذه الصلاحية للمالك فقط.");
  }

  const targetUid = data?.targetUid;
  const newRoyalId = data?.newRoyalId;
  const reason = data?.reason ?? "منح يدوي من لوحة التحكم";

  if (!targetUid || !newRoyalId || typeof targetUid !== "string" || typeof newRoyalId !== "string") {
    throw new functions.https.HttpsError("invalid-argument", "المعرف الجديد ومعرف المستخدم مطلوبان");
  }

  // التأكد من أن الآيدي متاح قبل إرسال الطلب
  await ensureRoyalIdFree(newRoyalId);

  const targetRef = db.collection("users").doc(targetUid);
  const targetDoc = await targetRef.get();
  if (!targetDoc.exists) {
    throw new functions.https.HttpsError("not-found", "المستخدم المستهدف غير موجود");
  }

  // بدلاً من التحديث المباشر، نرسل طلباً للمستخدم للموافقة
  const notificationRef = db.collection("notifications").doc(targetUid).collection("items").doc();
  await notificationRef.set({
    title: "طلب تغيير المعرف الملكي 👑",
    message: `المدير يطلب منحك معرفاً ملكياً جديداً: (${newRoyalId}). هل توافق على التغيير؟`,
    type: "royal_id_request",
    data: {
      newRoyalId,
      adminUid,
      reason,
      requestId: notificationRef.id,
    },
    read: false,
    timestamp: admin.firestore.FieldValue.serverTimestamp(),
  });

  return {success: true, message: "تم إرسال طلب التغيير للمستخدم للموافقة"};
});

/**
 * استجابة المستخدم لطلب تغيير الآيدي
 */
export const respondToRoyalIdRequest = functions.region("us-central1").https.onCall(async (data, context) => {
  if (!context.auth) {
    throw new functions.https.HttpsError("unauthenticated", "غير مصرح");
  }

  const uid = context.auth.uid;
  const requestId = data?.requestId;
  const action = data?.action; // "accept" or "reject"

  if (!requestId || !action) {
    throw new functions.https.HttpsError("invalid-argument", "المعرف والإجراء مطلوبان");
  }

  const notificationRef = db.collection("notifications").doc(uid).collection("items").doc(requestId);
  const notificationDoc = await notificationRef.get();

  if (!notificationDoc.exists || notificationDoc.data()?.type !== "royal_id_request") {
    throw new functions.https.HttpsError("not-found", "الطلب غير موجود أو غير صالح");
  }

  const requestData = notificationDoc.data()?.data;
  const newRoyalId = requestData.newRoyalId;

  if (action === "accept") {
    // التحقق مرة أخرى من توفر الآيدي
    await ensureRoyalIdFree(newRoyalId);

    const userRef = db.collection("users").doc(uid);
    const userDoc = await userRef.get();
    const oldRoyalId = userDoc.data()?.royalId || null;
    const userData = userDoc.data() as Record<string, any>;

    // قراءة special_ids خارج الـ transaction
    const specialDoc = await db.collection("special_ids")
      .where("royalId", "==", newRoyalId)
      .limit(1)
      .get();

    await db.runTransaction(async (tx) => {
      // تحديث المستخدم بالرقم الجديد
      const grantKey = royalIdKey(newRoyalId);
      tx.update(userRef, {
        royalId: newRoyalId,
        shortId: newRoyalId,
        royalIdKey: grantKey,
        shortIdKey: grantKey,
        hasCustomId: true,
        royalIdAssignedAt: admin.firestore.FieldValue.serverTimestamp(),
        royalIdAssignmentType: "admin_grant_accepted",
      });

      // إذا كان الرقم الجديد من special_ids، قم بتحديثه
      if (!specialDoc.empty) {
        const specialDocRef = specialDoc.docs[0].ref;
        tx.update(specialDocRef, {
          isSold: true,
          ownerUid: uid,
          soldAt: admin.firestore.FieldValue.serverTimestamp(),
        });
      }

      // إذا كان الرقم القديم من special_ids، أعد إضافته للمتجر
      if (oldRoyalId && userData["royalIdAssignmentSource"]?.toString().startsWith("special_ids/")) {
        const oldSource = userData["royalIdAssignmentSource"] as string;
        const oldDocId = oldSource.split("/")[1];
        const oldSpecialRef = db.collection("special_ids").doc(oldDocId);
        tx.update(oldSpecialRef, {
          isSold: false,
          ownerUid: admin.firestore.FieldValue.delete(),
          soldAt: admin.firestore.FieldValue.delete(),
        });
      }

      const historyRef = userRef.collection("royalIdHistory").doc();
      tx.set(historyRef, royalIdAuditEntry(uid, oldRoyalId, newRoyalId, requestData.adminUid, "admin_grant_accepted", requestData.reason));
    });

    // حذف الإشعار بعد التنفيذ
    await notificationRef.delete();
    return {success: true, royalId: newRoyalId};
  } else {
    // رفض الطلب
    await notificationRef.delete();
    return {success: false, message: "تم رفض الطلب"};
  }
});


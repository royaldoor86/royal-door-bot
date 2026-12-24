import * as functions from "firebase-functions";
import * as admin from "firebase-admin";
import {CallableRequest, onCall} from "firebase-functions/v2/https";
import {royalIdKey} from "../royalIdKey";

const db = admin.firestore();

type RoomIdData = Record<string, any>;

function resolveCurrency(currencyType: unknown): string {
  const value = (currencyType ?? "stars").toString();
  return value === "gems" || value === "points" ? "points" : "stars";
}

async function resolveUid(request: CallableRequest): Promise<string> {
  let uid = request.auth?.uid;
  if (!uid) {
    const headers = request.rawRequest?.headers;
    const authorization = headers?.authorization ?? headers?.Authorization;
    const authorizationValue = Array.isArray(authorization) ? authorization[0] : authorization;
    const token = typeof authorizationValue === "string" &&
      authorizationValue.trimStart().startsWith("Bearer ") ?
      authorizationValue.trimStart().substring(7).trim() : "";
    if (token) {
      try {
        const decoded = await admin.auth().verifyIdToken(token, false);
        uid = decoded.uid;
      } catch (_) {
        uid = undefined;
      }
    }
  }
  if (!uid) {
    throw new functions.https.HttpsError("unauthenticated", "المستخدم غير مسجل");
  }
  return uid;
}

/**
 * يضمن أن قيمة معرف الغرفة غير مستخدمة في المتجر كوثيقة غير مباعة أخرى.
 */
async function ensureRoomIdValueAvailableInStore(
  value: string,
  excludeDocId?: string,
): Promise<void> {
  const snap = await db.collection("room_ids")
    .where("value", "==", value)
    .limit(10)
    .get();
  const conflict = snap.docs.find((d) =>
    d.id !== excludeDocId &&
    (d.data() as RoomIdData)["isSold"] !== true);
  if (conflict) {
    throw new functions.https.HttpsError(
      "already-exists", "قيمة المعرف معروضة بالفعل في المتجر");
  }
}

/**
 * التحقق من أن المستخدم مدير للغرفة (مالك أو مشرف أو مشرف أعلى).
 */
async function assertRoomManager(roomId: string, uid: string): Promise<admin.firestore.DocumentSnapshot> {
  const roomRef = db.collection("rooms").doc(roomId);
  const roomDoc = await roomRef.get();
  if (!roomDoc.exists) {
    throw new functions.https.HttpsError("not-found", "الغرفة غير موجودة");
  }
  const data = roomDoc.data() as RoomIdData;
  const admins = Array.isArray(data["admins"]) ? data["admins"] : [];
  const moderators = Array.isArray(data["moderators"]) ? data["moderators"] : [];
  const isManager = data["ownerId"] === uid ||
    admins.includes(uid) ||
    moderators.includes(uid);
  if (!isManager) {
    // الأدمن العام يمكنه الإدارة أيضاً
    const userDoc = await db.collection("users").doc(uid).get();
    const role = userDoc.data()?.role;
    const isAdmin = userDoc.data()?.isAdmin === true ||
      userDoc.data()?.isOwner === true ||
      ["admin", "owner", "developer", "manager", "super_admin"].includes(role ?? "");
    if (!isAdmin) {
      throw new functions.https.HttpsError(
        "permission-denied", "ليس لديك صلاحية إدارة هذه الغرفة");
    }
  }
  return roomDoc;
}

/**
 * شراء معرف غرفة مخصص من المتجر.
 */
export const purchaseRoomId = onCall(
  {region: "us-central1", enforceAppCheck: false},
  async (request) => {
    try {
      const data = request.data as RoomIdData;
      const uid = await resolveUid(request);
      const roomIdDocId = data?.roomIdDocId;

      if (!roomIdDocId || typeof roomIdDocId !== "string") {
        throw new functions.https.HttpsError(
          "invalid-argument", "معرف وثيقة معرف الغرفة مطلوب");
      }

      const idDocRef = db.collection("room_ids").doc(roomIdDocId);
      const idDoc = await idDocRef.get();
      if (!idDoc.exists) {
        throw new functions.https.HttpsError("not-found", "معرف الغرفة غير موجود");
      }

      const idData = idDoc.data() as RoomIdData;
      const isSold = idData["isSold"] === true;
      const showInStore = idData["showInStore"] !== false;
      const value = (idData["value"] ?? idData["roomId"] ?? "").toString();
      const currency = resolveCurrency(idData["currencyType"]);
      const price = Number(idData["price"] ?? 0) || 0;

      if (isSold) {
        throw new functions.https.HttpsError(
          "failed-precondition", "معرف الغرفة هذا تم بيعه سابقاً");
      }
      if (!showInStore) {
        throw new functions.https.HttpsError(
          "failed-precondition", "معرف الغرفة غير متاح للبيع حالياً");
      }
      if (value.trim().length === 0) {
        throw new functions.https.HttpsError(
          "invalid-argument", "قيمة معرف الغرفة غير صالحة");
      }

      const userRef = db.collection("users").doc(uid);
      const userDoc = await userRef.get();
      if (!userDoc.exists) {
        throw new functions.https.HttpsError("not-found", "المستخدم غير موجود");
      }
      const balance = Number((userDoc.data() as RoomIdData)[currency] ?? 0) || 0;
      if (balance < price) {
        throw new functions.https.HttpsError(
          "failed-precondition", "الرصيد غير كافٍ لشراء معرف الغرفة");
      }

      await ensureRoomIdValueAvailableInStore(value, roomIdDocId);

      await db.runTransaction(async (tx) => {
        // Firestore: يجب تنفيذ جميع القراءات قبل أي كتابة داخل المعاملة.
        const [freshUserDoc, freshIdDoc, siblings] = await Promise.all([
          tx.get(userRef),
          tx.get(idDocRef),
          tx.get(db.collection("room_ids").where("value", "==", value)),
        ]);

        if (!freshUserDoc.exists) {
          throw new functions.https.HttpsError("not-found", "المستخدم غير موجود");
        }
        if (!freshIdDoc.exists) {
          throw new functions.https.HttpsError("not-found", "معرف الغرفة غير موجود");
        }

        const freshIdData = freshIdDoc.data() as RoomIdData;
        if (freshIdData["isSold"] === true) {
          throw new functions.https.HttpsError("failed-precondition", "معرف الغرفة هذا تم بيعه سابقاً");
        }
        if (freshIdData["showInStore"] === false) {
          throw new functions.https.HttpsError("failed-precondition", "معرف الغرفة غير متاح للبيع حالياً");
        }

        const freshUserData = freshUserDoc.data() as RoomIdData;
        const currentBalance = Number(freshUserData[currency] ?? 0) || 0;
        if (currentBalance < price) {
          throw new functions.https.HttpsError("failed-precondition", "الرصيد غير كافٍ");
        }

        tx.update(userRef, {[currency]: currentBalance - price});
        tx.update(idDocRef, {
          isSold: true,
          showInStore: false,
          ownerUid: uid,
          purchasedByUid: uid,
          status: "owned",
          soldAt: admin.firestore.FieldValue.serverTimestamp(),
        });

        // إغلاق أي نسخ مكررة من نفس القيمة في المتجر
        for (const d of siblings.docs) {
          if (d.id !== roomIdDocId &&
              (d.data() as RoomIdData)["isSold"] !== true) {
            tx.update(d.ref, {
              isSold: true,
              showInStore: false,
              ownerUid: uid,
              status: "owned",
              soldAt: admin.firestore.FieldValue.serverTimestamp(),
              soldViaDuplicateOf: roomIdDocId,
            });
          }
        }

        const historyRef = userRef.collection("roomIdHistory").doc();
        tx.set(historyRef, {
          action: "purchase",
          roomIdValue: value,
          storeDocId: roomIdDocId,
          price,
          currency,
          timestamp: admin.firestore.FieldValue.serverTimestamp(),
        });
      });

      return {success: true, value};
    } catch (e) {
      console.error("purchaseRoomId failed:", {
        uid: request.auth?.uid,
        data: request.data,
        error: e instanceof Error ? {message: e.message, stack: e.stack} : e,
      });
      throw e;
    }
  });

/**
 * تعيين معرف غرفة مملوك على غرفة يملكها/يديرها المستخدم.
 */
export const applyRoomId = onCall(
  {region: "us-central1", enforceAppCheck: false},
  async (request) => {
    const data = request.data as RoomIdData;
    const uid = await resolveUid(request);
    const roomIdDocId = data?.roomIdDocId;
    const targetRoomId = data?.targetRoomId;

    if (typeof roomIdDocId !== "string" || roomIdDocId.length === 0 ||
        typeof targetRoomId !== "string" || targetRoomId.length === 0) {
      throw new functions.https.HttpsError(
        "invalid-argument", "معرف وثيقة المعرف والغرفة مطلوبان");
    }

    const idDocRef = db.collection("room_ids").doc(roomIdDocId);
    const idDoc = await idDocRef.get();
    if (!idDoc.exists) {
      throw new functions.https.HttpsError("not-found", "معرف الغرفة غير موجود");
    }
    const idData = idDoc.data() as RoomIdData;
    const value = (idData["value"] ?? idData["roomId"] ?? "").toString();
    const ownerUid = (idData["ownerUid"] ?? idData["purchasedByUid"] ?? "").toString();
    const status = (idData["status"] ?? "").toString();

    if (idData["isSold"] !== true || ownerUid !== uid) {
      throw new functions.https.HttpsError(
        "permission-denied", "هذا المعرف غير مملوك لك");
    }
    if (status === "applied" && idData["appliedRoomId"] !== targetRoomId) {
      throw new functions.https.HttpsError(
        "failed-precondition", "هذا المعرف مسند لغرفة أخرى — أزله أولاً");
    }
    if (value.trim().length === 0) {
      throw new functions.https.HttpsError(
        "invalid-argument", "قيمة معرف الغرفة غير صالحة");
    }

    const roomDoc = await assertRoomManager(targetRoomId, uid);
    const roomData = roomDoc.data() as RoomIdData;
    const previousSource = (roomData["roomDisplayIdSource"] ?? "").toString();

    // التأكد أن القيمة غير مستخدمة في غرفة أخرى
    const key = royalIdKey(value);
    const conflictSnap = await db.collection("rooms")
      .where("roomDisplayIdKey", "==", key)
      .limit(5)
      .get();
    const conflict = conflictSnap.docs.find((d) => d.id !== targetRoomId);
    if (conflict) {
      throw new functions.https.HttpsError(
        "already-exists", "هذا المعرف مستخدم بالفعل في غرفة أخرى");
    }

    await db.runTransaction(async (tx) => {
      const roomRef = db.collection("rooms").doc(targetRoomId);
      tx.update(roomRef, {
        roomDisplayId: value,
        roomDisplayIdKey: key,
        roomDisplayIdSource: `room_ids/${roomIdDocId}`,
        roomDisplayIdAppliedAt: admin.firestore.FieldValue.serverTimestamp(),
      });

      tx.update(idDocRef, {
        status: "applied",
        appliedRoomId: targetRoomId,
        appliedAt: admin.firestore.FieldValue.serverTimestamp(),
      });

      // إذا كانت الغرفة تستخدم معرفاً آخر من المتجر، أعده لحالة "مملوك"
      if (previousSource.startsWith("room_ids/") &&
          previousSource !== `room_ids/${roomIdDocId}`) {
        const oldDocId = previousSource.split("/")[1];
        if (oldDocId) {
          tx.update(db.collection("room_ids").doc(oldDocId), {
            status: "owned",
            appliedRoomId: admin.firestore.FieldValue.delete(),
            appliedAt: admin.firestore.FieldValue.delete(),
          });
        }
      }

      const userRef = db.collection("users").doc(uid);
      const historyRef = userRef.collection("roomIdHistory").doc();
      tx.set(historyRef, {
        action: "apply",
        roomIdValue: value,
        storeDocId: roomIdDocId,
        targetRoomId,
        timestamp: admin.firestore.FieldValue.serverTimestamp(),
      });
    });

    return {success: true, value, roomId: targetRoomId};
  });

/**
 * إزالة المعرف المخصص من غرفة وإعادة وثيقة المتجر لحالة "مملوك".
 */
export const releaseRoomId = onCall(
  {region: "us-central1", enforceAppCheck: false},
  async (request) => {
    const data = request.data as RoomIdData;
    const uid = await resolveUid(request);
    const targetRoomId = data?.targetRoomId;

    if (typeof targetRoomId !== "string" || targetRoomId.length === 0) {
      throw new functions.https.HttpsError(
        "invalid-argument", "معرف الغرفة مطلوب");
    }

    const roomDoc = await assertRoomManager(targetRoomId, uid);
    const roomData = roomDoc.data() as RoomIdData;
    const source = (roomData["roomDisplayIdSource"] ?? "").toString();

    if (!source.startsWith("room_ids/")) {
      throw new functions.https.HttpsError(
        "failed-precondition", "هذه الغرفة لا تستخدم معرفاً مخصصاً من المتجر");
    }

    const storeDocId = source.split("/")[1];
    const roomRef = db.collection("rooms").doc(targetRoomId);
    const idDocRef = storeDocId
      ? db.collection("room_ids").doc(storeDocId)
      : null;

    await db.runTransaction(async (tx) => {
      // كل القراءات قبل الكتابات داخل المعاملة
      const idDoc = idDocRef ? await tx.get(idDocRef) : null;

      tx.update(roomRef, {
        roomDisplayId: admin.firestore.FieldValue.delete(),
        roomDisplayIdKey: admin.firestore.FieldValue.delete(),
        roomDisplayIdSource: admin.firestore.FieldValue.delete(),
        roomDisplayIdAppliedAt: admin.firestore.FieldValue.delete(),
      });

      if (idDoc?.exists) {
        const idData = idDoc.data() as RoomIdData;
        const ownerUid = (idData["ownerUid"] ?? idData["purchasedByUid"] ?? "").toString();
        if (ownerUid === uid || idData["isSold"] === true) {
          tx.update(idDocRef!, {
            status: "owned",
            appliedRoomId: admin.firestore.FieldValue.delete(),
            appliedAt: admin.firestore.FieldValue.delete(),
          });
        }
      }

      const userRef = db.collection("users").doc(uid);
      const historyRef = userRef.collection("roomIdHistory").doc();
      tx.set(historyRef, {
        action: "release",
        targetRoomId,
        storeDocId,
        timestamp: admin.firestore.FieldValue.serverTimestamp(),
      });
    });

    return {success: true, roomId: targetRoomId};
  });

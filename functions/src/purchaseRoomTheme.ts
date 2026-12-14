import * as functions from "firebase-functions";
import * as admin from "firebase-admin";
import {grantRoyalXP} from "./xpGrant";

export const purchaseRoomTheme = functions.region("us-central1").https.onCall(async (data, context) => {
  if (!context.auth) {
    throw new functions.https.HttpsError("unauthenticated", "يجب تسجيل الدخول أولاً");
  }

  const themeId = typeof data?.themeId === "string" ? data.themeId.trim() : "";
  if (!themeId) {
    throw new functions.https.HttpsError("invalid-argument", "معرف الموضوع غير صالح");
  }

  const db = admin.firestore();
  const themeRef = db.collection("room_themes").doc(themeId);
  const userRef = db.collection("users").doc(context.auth.uid);
  const ownedRef = userRef.collection("owned_themes").doc(themeId);
  const roomId = typeof data?.roomId === "string" ? data.roomId.trim() : "";
  const roomRef = roomId ? db.collection("rooms").doc(roomId) : null;

  const result = await db.runTransaction(async (transaction) => {
    const themeSnapshot = await transaction.get(themeRef);
    const userSnapshot = await transaction.get(userRef);
    const ownedSnapshot = await transaction.get(ownedRef);
    const roomSnapshot = roomRef ? await transaction.get(roomRef) : null;

    if (!themeSnapshot.exists) {
      throw new functions.https.HttpsError("not-found", "موضوع الغرفة غير موجود");
    }
    if (ownedSnapshot.exists) {
      throw new functions.https.HttpsError("already-exists", "موضوع الغرفة مملوك مسبقاً");
    }
    if (roomRef && !roomSnapshot?.exists) {
      throw new functions.https.HttpsError("not-found", "الغرفة غير موجودة");
    }

    if (roomRef) {
      const room = roomSnapshot?.data() || {};
      const roomAdmins = Array.isArray(room.admins) ? room.admins : [];
      const roomModerators = Array.isArray(room.moderators) ? room.moderators : [];
      const user = userSnapshot.data() || {};
      const adminEmails = [
        "royaldoor86@gmail.com",
        "doorty86@gmail.com",
        "amjidhadi96@gmail.com",
        "shahadhadi.h@gmail.com",
      ];
      const isGlobalAdmin = user.isAdmin === true ||
        user.isOwner === true ||
        ["admin", "owner", "developer", "manager", "super_admin"].includes(user.role) ||
        adminEmails.includes(context.auth.token.email || "");
      const isRoomManager = room.ownerId === context.auth.uid ||
        roomAdmins.includes(context.auth.uid) ||
        roomModerators.includes(context.auth.uid) ||
        isGlobalAdmin;

      if (!isRoomManager) {
        throw new functions.https.HttpsError("permission-denied", "لا تملك صلاحية تطبيق موضوع الغرفة");
      }
    }

    const theme = themeSnapshot.data() || {};
    const currency = theme.currencyType === "points" ? "points" : "stars";
    const price = Number(theme.price ?? 0);
    const balance = Number(userSnapshot.data()?.[currency] ?? 0);
    if (!Number.isFinite(price) || price < 0 || !Number.isFinite(balance) || balance < price) {
      throw new functions.https.HttpsError("failed-precondition", "الرصيد غير كافٍ");
    }

    transaction.update(userRef, {
      [currency]: admin.firestore.FieldValue.increment(-price),
    });
    transaction.set(ownedRef, {
      ...theme,
      imageUrl: theme.imageUrl ?? theme.url ?? "",
      themeId,
      boughtAt: admin.firestore.FieldValue.serverTimestamp(),
    });
    if (roomRef) {
      transaction.update(roomRef, {
        backgroundImage: theme.imageUrl ?? theme.url ?? "",
      });
    }

    return {success: true, price, currency, roomId};
  });
  await grantRoyalXP(context.auth.uid, "room_theme");
  return result;
});

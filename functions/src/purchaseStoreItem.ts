import * as functions from "firebase-functions";
import * as admin from "firebase-admin";
import {grantRoyalXP} from "./xpGrant";

const catalogs: Record<string, string> = {
  badge: "badges_templates",
  entry_effect: "entry_effects",
};

export const purchaseStoreItem = functions.region("us-central1").https.onCall(async (data, context) => {
  if (!context.auth) {
    throw new functions.https.HttpsError("unauthenticated", "يجب تسجيل الدخول أولاً");
  }
  const type = typeof data?.type === "string" ? data.type : "";
  const itemId = typeof data?.itemId === "string" ? data.itemId.trim() : "";
  const catalog = catalogs[type];
  if (!catalog || !itemId) {
    throw new functions.https.HttpsError("invalid-argument", "بيانات العنصر غير صالحة");
  }

  const db = admin.firestore();
  const itemRef = db.collection(catalog).doc(itemId);
  const userRef = db.collection("users").doc(context.auth.uid);
  const inventoryRef = userRef.collection("inventory").doc(`${type}_${itemId}`);

  const result = await db.runTransaction(async (transaction) => {
    const itemSnapshot = await transaction.get(itemRef);
    const userSnapshot = await transaction.get(userRef);
    const ownedSnapshot = await transaction.get(inventoryRef);
    if (!itemSnapshot.exists) {
      throw new functions.https.HttpsError("not-found", "العنصر غير موجود");
    }
    if (ownedSnapshot.exists) {
      throw new functions.https.HttpsError("already-exists", "العنصر مملوك مسبقاً");
    }

    const item = itemSnapshot.data() || {};
    if (item.isActive === false) {
      throw new functions.https.HttpsError("failed-precondition", "العنصر غير متاح حالياً");
    }
    const price = Number(item.price ?? 0);
    const stars = Number(userSnapshot.data()?.stars ?? 0);
    if (!Number.isFinite(price) || price < 0 || stars < price) {
      throw new functions.https.HttpsError("failed-precondition", "رصيد النجوم غير كافٍ");
    }

    transaction.update(userRef, {
      stars: admin.firestore.FieldValue.increment(-price),
    });
    transaction.set(inventoryRef, {
      type,
      itemId,
      name: item.name ?? "عنصر ملكي",
      icon: item.icon ?? "",
      imageUrl: item.lottieUrl ?? item.imageUrl ?? item.videoUrl ?? item.effectUrl ?? "",
      isImage: item.isImage === true,
      boughtAt: admin.firestore.FieldValue.serverTimestamp(),
    });
    return {success: true, price};
  });
  await grantRoyalXP(context.auth.uid, "store_item");
  return result;
});

import * as functions from "firebase-functions";
import * as admin from "firebase-admin";
import {grantRoyalXP} from "./xpGrant";

/**
 * شراء عناصر المتجر من السيرفر — يمنع التلاعب بالأسعار/الرصيد من الكلاينت.
 *
 * purchaseVoiceItem: عناصر الصوت الملكية (mic_styles / bubbles / royal_seats)
 *   - docId: عنصر من Firestore → السعر يُقرأ من الوثيقة
 *   - builtin: عنصر مدمج (style:...) → سعر ثابت من جدول السيرفر
 *
 * purchaseCatalogItem: مشتريات عامة بنقاط أو نجوم من مجموعات الكتالوج
 *   (titles, frames, covers, bubbles, vehicles, entry_effects, id_covers...)
 */

const VOICE_COLLECTIONS: Record<string, string> = {
  mic_frame: "mic_styles",
  chat_bubble: "bubbles",
  royal_seat: "royal_seats",
};

// أسعار العناصر المدمجة (مطابقة لـ royal_voice_catalog.dart)
const BUILTIN_VOICE_PRICES: Record<string, number> = {
  mic_frame: 5000,
  royal_seat: 15000,
};

const CATALOG_COLLECTIONS = new Set([
  "titles", "frames", "covers", "bubbles", "vehicles",
  "entry_effects", "id_covers", "mic_styles", "royal_seats",
  "profile_gifs", "badges_templates", "store_items",
]);

export const purchaseVoiceItem = functions
  .region("us-central1")
  .https.onCall(async (data, context) => {
    if (!context.auth) {
      throw new functions.https.HttpsError(
        "unauthenticated", "يجب تسجيل الدخول أولاً");
    }
    const type = typeof data?.type === "string" ? data.type : "";
    const collection = VOICE_COLLECTIONS[type];
    if (!collection) {
      throw new functions.https.HttpsError(
        "invalid-argument", "نوع عنصر غير مدعوم");
    }
    const docId = typeof data?.docId === "string" ? data.docId.trim() : "";
    const itemKey = typeof data?.itemKey === "string"
      ? data.itemKey.trim() : "";
    const name = typeof data?.name === "string" ? data.name.trim() : "";
    if (!itemKey || !name) {
      throw new functions.https.HttpsError(
        "invalid-argument", "بيانات العنصر ناقصة");
    }

    const db = admin.firestore();
    const userRef = db.collection("users").doc(context.auth.uid);

    const result = await db.runTransaction(async (tx) => {
      const userSnap = await tx.get(userRef);
      if (!userSnap.exists) {
        throw new functions.https.HttpsError("not-found", "المستخدم غير موجود");
      }

      let price: number;
      // العملة من وثيقة العنصر (currencyType: 'points' | 'stars') —
      // العميل لا يختار العملة، السيرفر يقرأها من الكتالوج
      let currency: "points" | "stars" = "points";
      if (docId) {
        const itemRef = db.collection(collection).doc(docId);
        const itemSnap = await tx.get(itemRef);
        if (!itemSnap.exists) {
          throw new functions.https.HttpsError("not-found", "العنصر غير موجود");
        }
        const d = itemSnap.data()!;
        if (d.isActive === false) {
          throw new functions.https.HttpsError(
            "failed-precondition", "العنصر غير متاح حالياً");
        }
        // توحيد العملة: coins/stars → stars، gems/points → points
        if (d.currencyType === "stars" || d.currencyType === "coins") {
          currency = "stars";
        }
        price = Number(d.price ?? d.coinsPrice ?? 0);
        if (!Number.isFinite(price) || price <= 0) {
          price = BUILTIN_VOICE_PRICES[type] ?? 0;
        }
      } else {
        // عنصر مدمج — السعر من جدول السيرفر فقط
        price = BUILTIN_VOICE_PRICES[type] ?? 0;
        if (price <= 0) {
          throw new functions.https.HttpsError(
            "invalid-argument", "العنصر المدمج غير مدعوم لهذا النوع");
        }
      }

      // خصم امتياز store_coupons (20%) — يُطبَّق من السيرفر
      const privSettings = userSnap.data()?.privilegeSettings;
      if (privSettings && privSettings.store_coupons === true) {
        price = Math.max(0, Math.round(price * 0.8));
      }

      const balance = Number(userSnap.data()?.[currency] ?? 0);
      if (balance < price) {
        throw new functions.https.HttpsError(
          "failed-precondition", "رصيدك غير كافٍ");
      }

      tx.update(userRef, {
        [currency]: admin.firestore.FieldValue.increment(-price),
      });
      tx.set(userRef.collection("inventory").doc(), {
        type,
        itemKey,
        name,
        price,
        currencyType: currency,
        sourceDocId: docId || null,
        boughtAt: admin.firestore.FieldValue.serverTimestamp(),
      });
      return {success: true, price, currency};
    });
    await grantRoyalXP(context.auth.uid, "voice_item");
    return result;
  });

export const purchaseCatalogItem = functions
  .region("us-central1")
  .https.onCall(async (data, context) => {
    if (!context.auth) {
      throw new functions.https.HttpsError(
        "unauthenticated", "يجب تسجيل الدخول أولاً");
    }
    const collection = typeof data?.collection === "string"
      ? data.collection.trim() : "";
    const itemId = typeof data?.itemId === "string"
      ? data.itemId.trim() : "";
    const currency = data?.currency === "stars" ? "stars" : "points";
    if (!CATALOG_COLLECTIONS.has(collection) || !itemId) {
      throw new functions.https.HttpsError(
        "invalid-argument", "بيانات العنصر غير صالحة");
    }

    const db = admin.firestore();
    const userRef = db.collection("users").doc(context.auth.uid);
    const itemRef = db.collection(collection).doc(itemId);
    const inventoryRef = userRef.collection("inventory")
      .doc(`${collection}_${itemId}`);

    const result = await db.runTransaction(async (tx) => {
      const [userSnap, itemSnap, invSnap] = await Promise.all([
        tx.get(userRef), tx.get(itemRef), tx.get(inventoryRef),
      ]);
      if (!userSnap.exists) {
        throw new functions.https.HttpsError("not-found", "المستخدم غير موجود");
      }
      if (!itemSnap.exists) {
        throw new functions.https.HttpsError("not-found", "العنصر غير موجود");
      }
      if (invSnap.exists) {
        throw new functions.https.HttpsError(
          "already-exists", "العنصر مملوك مسبقاً");
      }
      const d = itemSnap.data()!;
      if (d.isActive === false) {
        throw new functions.https.HttpsError(
          "failed-precondition", "العنصر غير متاح حالياً");
      }
      let price = d.onSale === true && Number(d.salePrice) > 0
        ? Number(d.salePrice)
        : Number(d.price ?? d.coinsPrice ?? 0);
      if (!Number.isFinite(price) || price < 0) {
        throw new functions.https.HttpsError(
          "failed-precondition", "سعر العنصر غير صالح");
      }
      // خصم امتياز store_coupons (20%)
      const privSettings = userSnap.data()?.privilegeSettings;
      if (privSettings && privSettings.store_coupons === true) {
        price = Math.max(0, Math.round(price * 0.8));
      }
      const balance = Number(userSnap.data()?.[currency] ?? 0);
      if (balance < price) {
        throw new functions.https.HttpsError(
          "failed-precondition", "الرصيد غير كافٍ");
      }

      tx.update(userRef, {
        [currency]: admin.firestore.FieldValue.increment(-price),
      });
      const typeMap: Record<string, string> = {
        titles: "title", frames: "frame", bubbles: "chat_bubble",
      };
      let invType = typeMap[collection] ?? collection;
      let itemKey = "";
      if (collection === "profile_gifs") {
        // زخارف البروفايل: النوع = kind (elite_frame|military_frame|...)
        const kind = String(d.kind ?? "");
        const kinds = new Set([
          "elite_frame", "military_frame",
          "animated_profile", "profile_deco",
        ]);
        if (!kinds.has(kind)) {
          throw new functions.https.HttpsError(
            "failed-precondition", "نوع الزخرفة غير صالح");
        }
        invType = kind;
        itemKey = String(d.imageUrl ?? d.url ?? "");
        if (!itemKey) {
          throw new functions.https.HttpsError(
            "failed-precondition", "رابط الزخرفة غير موجود");
        }
      }
      tx.set(inventoryRef, {
        type: invType,
        ...(itemKey.length > 0 ? {itemKey} : {}),
        itemId,
        titleId: collection === "titles" ? itemId : null,
        name: d.name ?? "عنصر ملكي",
        imageUrl: d.imageUrl ?? d.url ?? d.lottieUrl ?? "",
        icon: d.icon ?? "",
        price,
        boughtAt: admin.firestore.FieldValue.serverTimestamp(),
      });
      return {success: true, price};
    });
    await grantRoyalXP(
      context.auth.uid,
      collection === "vehicles" ? "vehicle_purchase" : "catalog_purchase",
    );
    return result;
  });

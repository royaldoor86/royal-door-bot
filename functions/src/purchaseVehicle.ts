import * as functions from "firebase-functions";
import * as admin from "firebase-admin";
import {grantRoyalXP} from "./xpGrant";

export const purchaseVehicle = functions.region("us-central1").https.onCall(async (data, context) => {
  if (!context.auth) {
    throw new functions.https.HttpsError("unauthenticated", "يجب تسجيل الدخول أولاً");
  }

  const vehicleId = typeof data?.vehicleId === "string" ? data.vehicleId.trim() : "";
  if (!vehicleId) {
    throw new functions.https.HttpsError("invalid-argument", "معرف المركبة غير صالح");
  }

  const db = admin.firestore();
  const vehicleRef = db.collection("vehicles").doc(vehicleId);
  const userRef = db.collection("users").doc(context.auth.uid);
  const inventoryQuery = userRef.collection("inventory").where("vehicleId", "==", vehicleId).limit(1);

  const result = await db.runTransaction(async (transaction) => {
    const vehicleSnapshot = await transaction.get(vehicleRef);
    const userSnapshot = await transaction.get(userRef);
    const ownedSnapshot = await transaction.get(inventoryQuery);

    if (!vehicleSnapshot.exists) {
      throw new functions.https.HttpsError("not-found", "المركبة غير موجودة");
    }
    const vehicle = vehicleSnapshot.data() || {};
    if (vehicle.isActive !== true) {
      throw new functions.https.HttpsError("failed-precondition", "المركبة غير متاحة حالياً");
    }
    if (ownedSnapshot.docs.length > 0) {
      throw new functions.https.HttpsError("already-exists", "المركبة مملوكة مسبقاً");
    }

    const price = Number(vehicle.price ?? 0);
    const stars = Number(userSnapshot.data()?.stars ?? 0);
    if (!Number.isFinite(price) || price < 0 || !Number.isFinite(stars) || stars < price) {
      throw new functions.https.HttpsError("failed-precondition", "رصيد النجوم غير كافٍ");
    }

    const inventoryRef = userRef.collection("inventory").doc(`vehicle_${vehicleId}`);
    transaction.update(userRef, {
      stars: admin.firestore.FieldValue.increment(-price),
    });
    transaction.set(inventoryRef, {
      type: "vehicle",
      vehicleId,
      name: vehicle.name ?? "مركبة",
      imageUrl: vehicle.url ?? "",
      vehicleType: vehicle.type ?? "gif",
      boughtAt: admin.firestore.FieldValue.serverTimestamp(),
    });

    return {success: true, price};
  });
  await grantRoyalXP(context.auth.uid, "vehicle_purchase");
  return result;
});

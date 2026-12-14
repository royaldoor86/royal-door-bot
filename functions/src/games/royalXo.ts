import * as admin from "firebase-admin";
import {onCall, HttpsError} from "firebase-functions/v2/https";
import {CallableRequest} from "firebase-functions/v2/https";

export const deductRoyalXoEntryFee = onCall(
  {region: "us-central1"},
  async (request: CallableRequest) => {
    if (!request.auth) {
      throw new HttpsError("unauthenticated", "يجب تسجيل الدخول");
    }

    const currency = request.data?.currency;
    const amount = Number(request.data?.amount);
    const balanceField = currency === "points" ? "points" :
      currency === "stars" ? "stars" : null;

    if (!balanceField || !Number.isInteger(amount) || amount <= 0 || amount > 1000000) {
      throw new HttpsError("invalid-argument", "بيانات رسوم اللعبة غير صحيحة");
    }

    const userRef = admin.firestore().collection("users").doc(request.auth.uid);

    await admin.firestore().runTransaction(async (transaction) => {
      const userSnap = await transaction.get(userRef);
      if (!userSnap.exists) {
        throw new HttpsError("not-found", "حساب المستخدم غير موجود");
      }

      const balance = Number(userSnap.data()?.[balanceField] ?? 0);
      if (!Number.isFinite(balance) || balance < amount) {
        throw new HttpsError("failed-precondition", "الرصيد غير كافٍ");
      }

      transaction.update(userRef, {
        [balanceField]: balance - amount,
      });
    });

    return {success: true, currency, amount};
  },
);

export const deductRoyalSnakeEntryFee = onCall(
  {region: "us-central1"},
  async (request: CallableRequest) => {
    if (!request.auth) {
      throw new HttpsError("unauthenticated", "يجب تسجيل الدخول");
    }

    const amount = Number(request.data?.amount);

    if (!Number.isInteger(amount) || amount <= 0 || amount > 1000000) {
      throw new HttpsError("invalid-argument", "بيانات رسوم اللعبة غير صحيحة");
    }

    const userRef = admin.firestore().collection("users").doc(request.auth.uid);

    await admin.firestore().runTransaction(async (transaction) => {
      const userSnap = await transaction.get(userRef);
      if (!userSnap.exists) {
        throw new HttpsError("not-found", "حساب المستخدم غير موجود");
      }

      const balance = Number(userSnap.data()?.["points"] ?? 0);
      if (!Number.isFinite(balance) || balance < amount) {
        throw new HttpsError("failed-precondition", "الرصيد غير كافٍ");
      }

      transaction.update(userRef, {
        points: balance - amount,
      });
    });

    // Return the new balance
    const userSnap = await userRef.get();
    const newBalance = Number(userSnap.data()?.["points"] ?? 0);

    return {success: true, balance: newBalance, amount};
  },
);
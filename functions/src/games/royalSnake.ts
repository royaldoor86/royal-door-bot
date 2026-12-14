import * as admin from "firebase-admin";
import {onCall, HttpsError} from "firebase-functions/v2/https";
import {CallableRequest} from "firebase-functions/v2/https";
import {resolveRoyalSnakeAction, RoyalSnakeAction} from "./royalSnakeRules";

interface ProcessMatchRequest {
  action: RoyalSnakeAction;
  matchId: string;
  amount?: number;
}

interface ProcessMatchResponse {
  approved?: boolean;
  balance: number;
  success: boolean;
}

export const processRoyalSnakeMatch = onCall(
  {region: "us-central1"},
  async (request: CallableRequest<ProcessMatchRequest>) => {
    if (!request.auth) {
      throw new HttpsError("unauthenticated", "يجب تسجيل الدخول");
    }

    const {action, matchId, amount} = request.data;

    if (!['start', 'win', 'loss', 'refund'].includes(action) ||
      typeof matchId !== 'string' || !/^[A-Za-z0-9_-]{1,128}$/.test(matchId)) {
      throw new HttpsError("invalid-argument", "بيانات الطلب غير صحيحة");
    }

    const db = admin.firestore();
    const userRef = db.collection("users").doc(request.auth.uid);
    const matchRef = userRef.collection("royal_snake_matches").doc(matchId);
    const settingsRef = db.collection("system_settings").doc("royal_snake");
    const result = await db.runTransaction(async (transaction) => {
      const userSnap = await transaction.get(userRef);
      const matchSnap = await transaction.get(matchRef);
      const settingsSnap = await transaction.get(settingsRef);
      if (!userSnap.exists) {
        throw new HttpsError("not-found", "حساب المستخدم غير موجود");
      }

      const userData = userSnap.data() || {};
      const currentBalance = Number(userData["points"] ?? 0);
      const settings = settingsSnap.data() || {};
      const entryPoints = Number(settings["entryPoints"] ?? 100);
      const winRewardPoints = Number(settings["winRewardPoints"] ?? 200);
      if (!Number.isSafeInteger(currentBalance) || currentBalance < 0 ||
          !Number.isSafeInteger(entryPoints) || entryPoints <= 0 ||
          !Number.isSafeInteger(winRewardPoints) || winRewardPoints < 0) {
        throw new HttpsError("failed-precondition", "إعدادات رصيد Royal Snake غير صالحة");
      }

      const decision = resolveRoyalSnakeAction({
        action,
        amount: amount ?? null,
        currentBalance,
        entryPoints,
        winRewardPoints,
        match: matchSnap.exists ? matchSnap.data() : undefined,
      });
      if (decision.changed) {
        transaction.update(userRef, {points: decision.balance});
        transaction.set(matchRef, {
          status: decision.status,
          entryPoints,
          updatedAt: admin.firestore.FieldValue.serverTimestamp(),
          ...(decision.status === "won" ? {reward: winRewardPoints} : {}),
        }, {merge: true});
      }
      return decision;
    });

    return {
      approved: result.approved,
      balance: result.balance,
      success: true,
    } as ProcessMatchResponse;
  },
);

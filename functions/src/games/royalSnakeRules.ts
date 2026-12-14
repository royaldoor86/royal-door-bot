import {HttpsError} from "firebase-functions/v2/https";

export type RoyalSnakeAction = "start" | "win" | "loss" | "refund";

export interface RoyalSnakeMatch {
  status?: unknown;
  entryPoints?: unknown;
}

export interface RoyalSnakeDecision {
  approved: boolean;
  balance: number;
  status?: "started" | "won" | "lost" | "refunded";
  changed: boolean;
  duplicate: boolean;
}

interface ResolveRoyalSnakeActionOptions {
  action: RoyalSnakeAction;
  amount: number | null;
  currentBalance: number;
  entryPoints: number;
  winRewardPoints: number;
  match: RoyalSnakeMatch | undefined;
}

export function resolveRoyalSnakeAction({
  action,
  amount,
  currentBalance,
  entryPoints,
  winRewardPoints,
  match,
}: ResolveRoyalSnakeActionOptions): RoyalSnakeDecision {
  if (action === "start") {
    if (amount !== entryPoints) {
      throw new HttpsError("failed-precondition", "رسوم دخول المباراة غير مطابقة");
    }
    if (match) {
      const approved = match.entryPoints === entryPoints && match.status === "started";
      return {approved, balance: currentBalance, changed: false, duplicate: true};
    }
    if (currentBalance < entryPoints) {
      return {approved: false, balance: currentBalance, changed: false, duplicate: false};
    }
    return {
      approved: true,
      balance: currentBalance - entryPoints,
      status: "started",
      changed: true,
      duplicate: false,
    };
  }

  if (!match) {
    throw new HttpsError("failed-precondition", "المباراة غير مسجلة على الخادم");
  }
  if (!Number.isSafeInteger(match.entryPoints) || Number(match.entryPoints) <= 0) {
    throw new HttpsError("failed-precondition", "رسوم المباراة المسجلة غير صالحة");
  }
  if (action === "refund" && amount !== match.entryPoints) {
    throw new HttpsError("failed-precondition", "قيمة الاسترداد غير مطابقة للرسوم");
  }

  if (action === "win" && match.status === "won") {
    return {approved: true, balance: currentBalance, changed: false, duplicate: true};
  }
  if (action === "loss" && match.status === "lost") {
    return {approved: true, balance: currentBalance, changed: false, duplicate: true};
  }
  if (action === "refund" && match.status === "refunded") {
    return {approved: true, balance: currentBalance, changed: false, duplicate: true};
  }
  if (match.status !== "started") {
    throw new HttpsError("failed-precondition", "لا يمكن اعتماد نتيجة هذه المباراة");
  }

  if (action === "win") {
    return {
      approved: true,
      balance: currentBalance + winRewardPoints,
      status: "won",
      changed: true,
      duplicate: false,
    };
  }
  if (action === "loss") {
    return {
      approved: true,
      balance: currentBalance,
      status: "lost",
      changed: true,
      duplicate: false,
    };
  }
  return {
    approved: true,
    balance: currentBalance + Number(match.entryPoints),
    status: "refunded",
    changed: true,
    duplicate: false,
  };
}
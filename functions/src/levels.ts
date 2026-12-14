import * as admin from "firebase-admin";

export const LEVEL_THRESHOLDS = [
  0,
  1000,
  3000,
  7000,
  15000,
  40000,
  100000,
  250000,
  500000,
  1000000,
  2000000,
  4000000,
  8000000,
  15000000,
  30000000,
  50000000,
  80000000,
  120000000,
  200000000,
  350000000,
];

export function levelFromXp(xp: number): number {
  const safeXp = Math.max(0, Math.floor(xp));
  for (let index = LEVEL_THRESHOLDS.length - 1; index >= 0; index -= 1) {
    if (safeXp >= LEVEL_THRESHOLDS[index]) return index + 1;
  }
  return 1;
}

export function xpForLevel(level: number): number {
  const safeLevel = Math.min(Math.max(Math.floor(level), 1), LEVEL_THRESHOLDS.length);
  return LEVEL_THRESHOLDS[safeLevel - 1];
}

export function numberValue(value: unknown, fallback = 0): number {
  if (typeof value === "number" && Number.isFinite(value)) return value;
  if (typeof value === "string") {
    const parsed = Number(value);
    if (Number.isFinite(parsed)) return parsed;
  }
  return fallback;
}

export async function syncUserLevelFromXp(
  userRef: admin.firestore.DocumentReference,
  xp: number,
): Promise<number> {
  const level = levelFromXp(xp);
  await userRef.set({
    royalXP: Math.max(0, Math.floor(xp)),
    xp: Math.max(0, Math.floor(xp)),
    userLevel: level,
    level,
  }, {merge: true});
  return level;
}

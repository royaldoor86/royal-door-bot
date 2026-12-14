export function isRecentAuthentication(authTime: number, nowMs = Date.now()): boolean {
  if (!Number.isFinite(authTime)) return false;
  const ageSeconds = nowMs / 1000 - authTime;
  return ageSeconds >= 0 && ageSeconds <= 300;
}
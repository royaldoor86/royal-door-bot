export function mergeAuthCreatedUserData(
  defaults: Record<string, unknown>,
  existing: Record<string, unknown> | undefined,
): Record<string, unknown> {
  const merged: Record<string, unknown> = {...defaults, ...existing, uid: defaults.uid};
  const isBanned = defaults.isBanned === true ||
    existing?.isBanned === true || existing?.banned === true;

  merged.banned = isBanned;
  merged.isBanned = isBanned;
  if (isBanned) {
    merged.banReason = defaults.isBanned === true ?
      defaults.banReason : existing?.banReason ?? defaults.banReason;
  }

  return merged;
}
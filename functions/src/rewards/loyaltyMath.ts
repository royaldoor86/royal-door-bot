export interface LoyaltyClaim {
  amount: number;
  nextClaimedDays: number;
  completesPackage: boolean;
}

export function resolveLoyaltyPackageTotal(
  dailyReward: number,
  configuredTotal: number,
  durationDays = 30,
): number | null {
  if (!Number.isFinite(dailyReward) || dailyReward <= 0 ||
      !Number.isSafeInteger(durationDays) || durationDays <= 0 ||
      !Number.isFinite(configuredTotal) || configuredTotal < 0 ||
      !Number.isSafeInteger(dailyReward)) {
    return null;
  }

  const expectedTotal = dailyReward * durationDays;
  const total = configuredTotal > 0 ? configuredTotal : expectedTotal;
  return Number.isSafeInteger(total) && total >= dailyReward ? total : null;
}

export function calculateLoyaltyClaim(
  totalReward: number,
  dailyReward: number,
  claimedDays: number,
  maxClaims: number,
): LoyaltyClaim | null {
  if (!Number.isFinite(totalReward) || totalReward <= 0 ||
      !Number.isFinite(dailyReward) || dailyReward <= 0 ||
      !Number.isSafeInteger(claimedDays) || claimedDays < 0 ||
      !Number.isSafeInteger(maxClaims) || maxClaims <= 0 ||
      claimedDays >= maxClaims) {
    return null;
  }

  const remainingReward = Math.max(0, totalReward - dailyReward * claimedDays);
  const nextClaimedDays = claimedDays + 1;
  const isFinalClaim = nextClaimedDays >= maxClaims;
  const amount = isFinalClaim
    ? remainingReward
    : Math.min(dailyReward, remainingReward);
  if (amount <= 0) return null;

  return {
    amount,
    nextClaimedDays,
    completesPackage: isFinalClaim || amount >= remainingReward,
  };
}
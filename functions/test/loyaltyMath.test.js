const assert = require("node:assert/strict");
const {test} = require("node:test");
const {
  calculateLoyaltyClaim,
  resolveLoyaltyPackageTotal,
} = require("../lib/rewards/loyaltyMath.js");

test("loyalty package total defaults to 30 daily rewards", () => {
  assert.equal(resolveLoyaltyPackageTotal(12, 0), 360);
  assert.equal(resolveLoyaltyPackageTotal(12, 360), 360);
  assert.equal(resolveLoyaltyPackageTotal(12, 400), 400);
  assert.equal(resolveLoyaltyPackageTotal(12, 5), null);
});

test("the 30th loyalty claim pays the full daily amount and completes", () => {
  assert.deepEqual(calculateLoyaltyClaim(300, 10, 29, 30), {
    amount: 10,
    nextClaimedDays: 30,
    completesPackage: true,
  });
});

test("the last claim pays an additional configured package remainder", () => {
  assert.deepEqual(calculateLoyaltyClaim(9009, 300, 29, 30), {
    amount: 309,
    nextClaimedDays: 30,
    completesPackage: true,
  });
});

test("a configured total exhausted early pays the remainder and completes", () => {
  assert.deepEqual(calculateLoyaltyClaim(25, 10, 2, 30), {
    amount: 5,
    nextClaimedDays: 3,
    completesPackage: true,
  });
});

test("invalid and exhausted loyalty claims are rejected", () => {
  assert.equal(calculateLoyaltyClaim(300, 10, 30, 30), null);
  assert.equal(calculateLoyaltyClaim(0, 10, 0, 30), null);
  assert.equal(resolveLoyaltyPackageTotal(-1, 0), null);
});
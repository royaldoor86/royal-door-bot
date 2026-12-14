const assert = require("node:assert/strict");
const {test} = require("node:test");
const {isRecentAuthentication} = require("../lib/accountDeletion.js");

const nowMs = 1_800_000_000_000;

test("accepts authentication within five minutes", () => {
  assert.equal(isRecentAuthentication(nowMs / 1000 - 299, nowMs), true);
  assert.equal(isRecentAuthentication(nowMs / 1000 - 300, nowMs), true);
});

test("rejects stale, future, or invalid authentication timestamps", () => {
  assert.equal(isRecentAuthentication(nowMs / 1000 - 301, nowMs), false);
  assert.equal(isRecentAuthentication(nowMs / 1000 + 1, nowMs), false);
  assert.equal(isRecentAuthentication(Number.NaN, nowMs), false);
});
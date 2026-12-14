const assert = require("node:assert/strict");
const {test} = require("node:test");
const {resolveRoyalSnakeAction} = require("../lib/games/royalSnakeRules.js");

const base = {
  entryPoints: 100,
  winRewardPoints: 75,
  amount: 100,
};

test("start charges exactly once and returns the same approval on retry", () => {
  const first = resolveRoyalSnakeAction({
    ...base,
    action: "start",
    currentBalance: 250,
    match: undefined,
  });
  const retry = resolveRoyalSnakeAction({
    ...base,
    action: "start",
    currentBalance: first.balance,
    match: {status: first.status, entryPoints: 100},
  });

  assert.equal(first.balance, 150);
  assert.equal(first.status, "started");
  assert.equal(retry.balance, 150);
  assert.equal(retry.duplicate, true);
});

test("start rejects an insufficient balance without changing it", () => {
  const decision = resolveRoyalSnakeAction({
    ...base,
    action: "start",
    currentBalance: 99,
    match: undefined,
  });

  assert.equal(decision.approved, false);
  assert.equal(decision.balance, 99);
  assert.equal(decision.changed, false);
});

test("win credits only the configured reward once", () => {
  const first = resolveRoyalSnakeAction({
    ...base,
    action: "win",
    currentBalance: 150,
    match: {status: "started", entryPoints: 100},
  });
  const retry = resolveRoyalSnakeAction({
    ...base,
    action: "win",
    currentBalance: first.balance,
    match: {status: first.status, entryPoints: 100},
  });

  assert.equal(first.balance, 225);
  assert.equal(retry.balance, 225);
  assert.equal(retry.duplicate, true);
});

test("loss never adds a reward and cannot later be changed to a win", () => {
  const loss = resolveRoyalSnakeAction({
    ...base,
    action: "loss",
    currentBalance: 150,
    match: {status: "started", entryPoints: 100},
  });

  assert.equal(loss.balance, 150);
  assert.equal(loss.status, "lost");
  assert.throws(() => resolveRoyalSnakeAction({
    ...base,
    action: "win",
    currentBalance: loss.balance,
    match: {status: loss.status, entryPoints: 100},
  }), {code: "failed-precondition"});
});

test("refund returns the recorded entry fee once and validates retries", () => {
  const first = resolveRoyalSnakeAction({
    ...base,
    action: "refund",
    currentBalance: 150,
    match: {status: "started", entryPoints: 100},
  });
  const retry = resolveRoyalSnakeAction({
    ...base,
    action: "refund",
    currentBalance: first.balance,
    match: {status: first.status, entryPoints: 100},
  });

  assert.equal(first.balance, 250);
  assert.equal(retry.balance, 250);
  assert.equal(retry.duplicate, true);
  assert.throws(() => resolveRoyalSnakeAction({
    ...base,
    action: "refund",
    amount: 99,
    currentBalance: first.balance,
    match: {status: first.status, entryPoints: 100},
  }), {code: "failed-precondition"});
});
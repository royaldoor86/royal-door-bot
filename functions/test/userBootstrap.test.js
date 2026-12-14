const assert = require("node:assert/strict");
const {test} = require("node:test");
const {mergeAuthCreatedUserData} = require("../lib/userBootstrap.js");

test("Auth creation preserves an existing account profile and progress", () => {
  const merged = mergeAuthCreatedUserData({
    uid: "new-uid",
    email: "member@example.com",
    points: 0,
    stars: 0,
    level: 1,
    role: "user",
  }, {
    uid: "new-uid",
    email: "member@example.com",
    royalId: "87654321",
    points: 420,
    stars: 95,
    level: 8,
    profilePic: "profile-url",
  });

  assert.equal(merged.royalId, "87654321");
  assert.equal(merged.points, 420);
  assert.equal(merged.stars, 95);
  assert.equal(merged.level, 8);
  assert.equal(merged.profilePic, "profile-url");
  assert.equal(merged.role, "user");
});

test("Auth creation still enforces a newly detected ban", () => {
  const merged = mergeAuthCreatedUserData({
    uid: "new-uid",
    isBanned: true,
    banned: true,
    banReason: "محظور",
  }, {
    uid: "new-uid",
    isBanned: false,
    banned: false,
  });

  assert.equal(merged.isBanned, true);
  assert.equal(merged.banned, true);
  assert.equal(merged.banReason, "محظور");
});
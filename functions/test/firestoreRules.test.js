const fs = require("node:fs");
const path = require("node:path");
const assert = require("node:assert/strict");
const {after, before, beforeEach, test} = require("node:test");
const {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} = require("@firebase/rules-unit-testing");
const {deleteDoc, doc, getDoc, setDoc, updateDoc, Timestamp} = require("firebase/firestore");

const projectId = "royaldoor-rules-tests";
let testEnv;

if (!process.env.FIRESTORE_EMULATOR_HOST) {
  test("Firestore rules tests require FIRESTORE_EMULATOR_HOST", {
    skip: "run inside Firebase Emulator Suite",
  }, () => {});
} else {
before(async () => {
  testEnv = await initializeTestEnvironment({
    projectId,
    firestore: {
      rules: fs.readFileSync(path.resolve(__dirname, "../../firestore.rules"), "utf8"),
    },
  });
});

beforeEach(async () => {
  await testEnv.clearFirestore();
});

after(async () => {
  await testEnv.cleanup();
});

function userData(overrides = {}) {
  return {
    uid: "test-user",
    role: "user",
    isAdmin: false,
    isOwner: false,
    ageVerified: true,
    birthDate: Timestamp.fromDate(new Date("1990-01-01T00:00:00.000Z")),
    points: 0,
    stars: 0,
    loyaltyGems: 0,
    loyaltyDinarBalance: 0,
    rewards_wallet_points: 0,
    rewards_wallet_stars: 0,
    ...overrides,
  };
}

async function seedUser(uid, data = {}) {
  await testEnv.withSecurityRulesDisabled(async (context) => {
    await setDoc(doc(context.firestore(), "users", uid), userData({uid, ...data}));
  });
}

test("users cannot create an account with funded balances", async () => {
  const alice = testEnv.authenticatedContext("alice").firestore();
  const account = userData({uid: "alice", points: 1});

  await assertFails(setDoc(doc(alice, "users", "alice"), account));
  await assertSucceeds(setDoc(
    doc(alice, "users", "alice"),
    userData({uid: "alice"}),
  ));
});

test("users can only decrease their own points and stars", async () => {
  await seedUser("alice", {points: 100, stars: 50});
  await seedUser("bob", {points: 100, stars: 50});
  const alice = testEnv.authenticatedContext("alice").firestore();

  await assertFails(updateDoc(doc(alice, "users", "bob"), {points: 1}));
  await assertFails(updateDoc(doc(alice, "users", "alice"), {points: 101}));
  await assertFails(updateDoc(doc(alice, "users", "alice"), {stars: 51}));
  await assertFails(updateDoc(doc(alice, "users", "alice"), {loyaltyGems: 500}));
  await assertFails(updateDoc(doc(alice, "users", "alice"), {loyaltyDinarBalance: 500}));
  await assertSucceeds(updateDoc(doc(alice, "users", "alice"), {points: 90}));
  await assertSucceeds(updateDoc(doc(alice, "users", "alice"), {stars: 45}));
});

test("daily task and daily login reward ledgers are server-write-only", async () => {
  const alice = testEnv.authenticatedContext("alice").firestore();
  const today = doc(alice, "daily_tasks", "alice", "days", "2026-12-12");

  await assertSucceeds(getDoc(today));
  await assertFails(setDoc(today, {ad_task_1: true}));
  await assertFails(updateDoc(
    doc(alice, "daily_tasks", "alice"),
    {ad_task_1: false},
  ));
  await assertFails(setDoc(doc(alice, "daily_logins", "alice"), {
    lastLogin: Timestamp.now(),
    streak: 1,
  }));
  await assertFails(updateDoc(doc(alice, "daily_logins", "alice"), {
    streak: 1,
  }));
  await assertFails(deleteDoc(doc(alice, "daily_logins", "alice")));
});
}
import * as functions from "firebase-functions";
import * as admin from "firebase-admin";
import {onSchedule} from "firebase-functions/v2/scheduler";

const db = admin.firestore();
const BAGHDAD_TIME_ZONE = "Asia/Baghdad";
const PAGE_SIZE = 500;

type RoomTotal = {roomId: string; score: number; gifts: number};
type RewardItem = {
  collection: string;
  id: string;
  type: string;
  name: string;
  imageUrl: string;
  itemKey?: string;
  titleId?: string;
};

function baghdadParts(date: Date): {year: number; month: number; day: number; weekday: number} {
  const parts = new Intl.DateTimeFormat("en-US", {
    timeZone: BAGHDAD_TIME_ZONE,
    year: "numeric",
    month: "numeric",
    day: "numeric",
    weekday: "short",
  }).formatToParts(date);
  const value = (type: string) => parts.find((part) => part.type === type)?.value ?? "0";
  const weekdayNames: Record<string, number> = {
    Sun: 0, Mon: 1, Tue: 2, Wed: 3, Thu: 4, Fri: 5, Sat: 6,
  };
  return {
    year: Number(value("year")),
    month: Number(value("month")),
    day: Number(value("day")),
    weekday: weekdayNames[value("weekday")] ?? 0,
  };
}

function baghdadMidnightUtc(year: number, month: number, day: number): Date {
  // Baghdad is UTC+3; local midnight is therefore 21:00 UTC on the prior date.
  return new Date(Date.UTC(year, month - 1, day) - 3 * 60 * 60 * 1000);
}

function previousWeekRange(now: Date): {start: Date; end: Date; id: string} {
  const parts = baghdadParts(now);
  const daysSinceSaturday = (parts.weekday + 1) % 7;
  const currentStart = new Date(Date.UTC(parts.year, parts.month - 1, parts.day - daysSinceSaturday));
  const end = baghdadMidnightUtc(
    currentStart.getUTCFullYear(),
    currentStart.getUTCMonth() + 1,
    currentStart.getUTCDate(),
  );
  const start = new Date(end.getTime() - 7 * 24 * 60 * 60 * 1000);
  const localStart = baghdadParts(start);
  const id = `week_${localStart.year}-${String(localStart.month).padStart(2, "0")}-${String(localStart.day).padStart(2, "0")}`;
  return {start, end, id};
}

function previousMonthRange(now: Date): {start: Date; end: Date; id: string} {
  const parts = baghdadParts(now);
  const end = baghdadMidnightUtc(parts.year, parts.month, 1);
  const previousMonth = new Date(Date.UTC(parts.year, parts.month - 2, 1));
  const start = baghdadMidnightUtc(
    previousMonth.getUTCFullYear(),
    previousMonth.getUTCMonth() + 1,
    1,
  );
  const id = `month_${previousMonth.getUTCFullYear()}-${String(previousMonth.getUTCMonth() + 1).padStart(2, "0")}`;
  return {start, end, id};
}

async function loadRoomTotals(start: Date, end: Date): Promise<RoomTotal[]> {
  const totals = new Map<string, RoomTotal>();
  let last: admin.firestore.QueryDocumentSnapshot | undefined;
  while (true) {
    let query = db.collection("sent_gifts")
      .where("sentAt", ">=", admin.firestore.Timestamp.fromDate(start))
      .where("sentAt", "<", admin.firestore.Timestamp.fromDate(end))
      .orderBy("sentAt", "asc")
      .limit(PAGE_SIZE);
    if (last) query = query.startAfter(last);
    const snapshot = await query.get();
    for (const gift of snapshot.docs) {
      const data = gift.data();
      const roomId = String(data.roomId ?? "").trim();
      if (!roomId) continue;
      const current = totals.get(roomId) ?? {roomId, score: 0, gifts: 0};
      current.score += Math.max(0, Number(data.totalCost ?? 0) || 0);
      current.gifts += Math.max(0, Number(data.count ?? 1) || 1);
      totals.set(roomId, current);
    }
    if (snapshot.size < PAGE_SIZE) break;
    last = snapshot.docs[snapshot.docs.length - 1];
  }
  return [...totals.values()].sort((a, b) => b.score - a.score || a.roomId.localeCompare(b.roomId));
}

async function loadRooms(roomIds: string[]): Promise<Map<string, admin.firestore.DocumentData>> {
  const result = new Map<string, admin.firestore.DocumentData>();
  for (let offset = 0; offset < roomIds.length; offset += 30) {
    const chunk = roomIds.slice(offset, offset + 30);
    if (chunk.length === 0) continue;
    const snapshot = await db.collection("rooms")
      .where(admin.firestore.FieldPath.documentId(), "in", chunk)
      .get();
    for (const room of snapshot.docs) result.set(room.id, room.data());
  }
  return result;
}

async function awardCurrency(
  periodId: string,
  periodType: "weekly" | "monthly",
  winner: RoomTotal,
  room: admin.firestore.DocumentData,
): Promise<boolean> {
  const ownerId = String(room.ownerId ?? "").trim();
  if (!ownerId) return false;
  const awardRef = db.collection("room_tournament_awards").doc(periodId);
  const userRef = db.collection("users").doc(ownerId);
  return db.runTransaction(async (tx) => {
    const [awardSnap, userSnap] = await Promise.all([tx.get(awardRef), tx.get(userRef)]);
    if (awardSnap.exists) return false;
    if (!userSnap.exists) return false;
    const monthly = periodType === "monthly";
    const points = monthly ? 1000 : 100;
    const stars = monthly ? 1000 : 100;
    tx.update(userRef, {
      points: admin.firestore.FieldValue.increment(points),
      stars: admin.firestore.FieldValue.increment(stars),
      ...(monthly ? {
        freeFamilyCreationCredits: admin.firestore.FieldValue.increment(1),
        roomTournamentMonthlyWins: admin.firestore.FieldValue.increment(1),
      } : {}),
    });
    tx.create(awardRef, {
      periodId,
      periodType,
      roomId: winner.roomId,
      roomName: String(room.name ?? "غرفة ملكية"),
      ownerId,
      score: winner.score,
      giftCount: winner.gifts,
      points,
      stars,
      createdAt: admin.firestore.FieldValue.serverTimestamp(),
    });
    tx.create(userRef.collection("room_tournament_rewards").doc(periodId), {
      periodId,
      periodType,
      roomId: winner.roomId,
      points,
      stars,
      createdAt: admin.firestore.FieldValue.serverTimestamp(),
    });
    return true;
  });
}

async function randomRewardItems(ownerId: string, awardId: string): Promise<RewardItem[]> {
  const specs = [
    {collection: "frames", type: "frame"},
    {collection: "titles", type: "title"},
    {collection: "profile_gifs", type: "profile_deco", kind: "profile_deco"},
    {collection: "profile_gifs", type: "military_frame", kind: "military_frame"},
  ];
  const inventory = await db.collection("users").doc(ownerId).collection("inventory").get();
  const ownedIds = new Set(inventory.docs.map((doc) => {
    const data = doc.data();
    return `${String(data.sourceCollection ?? "")}:${String(data.itemId ?? "")}`;
  }));
  const rewards: RewardItem[] = [];
  for (const spec of specs) {
    let query: admin.firestore.Query = db.collection(spec.collection);
    if (spec.kind) query = query.where("kind", "==", spec.kind);
    const snapshot = await query.limit(500).get();
    const available = snapshot.docs.filter((doc) => {
      const item = doc.data();
      return item.isActive !== false &&
        String(item.imageUrl ?? item.url ?? item.lottieUrl ?? "").trim() !== "" &&
        !ownedIds.has(`${spec.collection}:${doc.id}`);
    });
    if (available.length === 0) continue;
    const selected = available[Math.floor(Math.random() * available.length)];
    const data = selected.data();
    const imageUrl = String(data.imageUrl ?? data.url ?? data.lottieUrl ?? "");
    rewards.push({
      collection: spec.collection,
      id: selected.id,
      type: spec.type,
      name: String(data.name ?? "جائزة ملكية"),
      imageUrl,
      ...(spec.collection === "profile_gifs" ? {itemKey: imageUrl} : {}),
      ...(spec.collection === "titles" ? {titleId: selected.id} : {}),
    });
  }
  return rewards;
}

async function awardMonthlyChampion(
  periodId: string,
  winner: RoomTotal,
  room: admin.firestore.DocumentData,
  items: RewardItem[],
): Promise<boolean> {
  const ownerId = String(room.ownerId ?? "").trim();
  if (!ownerId) return false;
  const awardRef = db.collection("room_tournament_awards").doc(periodId);
  const userRef = db.collection("users").doc(ownerId);
  const inventoryRefs = items.map((item) => userRef.collection("inventory")
    .doc(item.collection === "titles" ? item.id : `${item.collection}_${item.id}`));
  return db.runTransaction(async (tx) => {
    const [awardSnap, userSnap] = await Promise.all([tx.get(awardRef), tx.get(userRef)]);
    if (awardSnap.exists) return false;
    if (!userSnap.exists) return false;
    const inventorySnaps = await Promise.all(inventoryRefs.map((ref) => tx.get(ref)));
    tx.update(userRef, {
      points: admin.firestore.FieldValue.increment(1000),
      stars: admin.firestore.FieldValue.increment(1000),
      freeFamilyCreationCredits: admin.firestore.FieldValue.increment(1),
      roomTournamentMonthlyWins: admin.firestore.FieldValue.increment(1),
    });
    items.forEach((item, index) => {
      if (inventorySnaps[index].exists) return;
      tx.create(inventoryRefs[index], {
        type: item.type,
        itemId: item.id,
        ...(item.titleId ? {titleId: item.titleId} : {}),
        ...(item.itemKey ? {itemKey: item.itemKey} : {}),
        sourceCollection: item.collection,
        source: "room_tournament",
        awardId: periodId,
        name: item.name,
        imageUrl: item.imageUrl,
        boughtAt: admin.firestore.FieldValue.serverTimestamp(),
      });
    });
    tx.create(awardRef, {
      periodId,
      periodType: "monthly",
      roomId: winner.roomId,
      roomName: String(room.name ?? "غرفة ملكية"),
      ownerId,
      score: winner.score,
      giftCount: winner.gifts,
      points: 1000,
      stars: 1000,
      rewardItems: items.map(({collection, id, type, name, imageUrl}) =>
        ({collection, id, type, name, imageUrl})),
      createdAt: admin.firestore.FieldValue.serverTimestamp(),
    });
    tx.create(userRef.collection("room_tournament_rewards").doc(periodId), {
      periodId,
      periodType: "monthly",
      roomId: winner.roomId,
      points: 1000,
      stars: 1000,
      rewardItems: items.map(({collection, id, type, name}) => ({collection, id, type, name})),
      createdAt: admin.firestore.FieldValue.serverTimestamp(),
    });
    return true;
  });
}

async function settlePeriod(
  periodType: "weekly" | "monthly",
  start: Date,
  end: Date,
  periodId: string,
): Promise<void> {
  const totals = await loadRoomTotals(start, end);
  if (totals.length === 0) {
    functions.logger.info("No qualifying room gifts for period", {periodId});
    return;
  }
  const rooms = await loadRooms(totals.map((total) => total.roomId));
  const winner = totals.find((total) => {
    const room = rooms.get(total.roomId);
    return room && String(room.ownerId ?? "").trim() !== "";
  });
  if (!winner) {
    functions.logger.info("No eligible room owner for period", {periodId});
    return;
  }
  const room = rooms.get(winner.roomId)!;
  if (periodType === "weekly") {
    const awarded = await awardCurrency(periodId, periodType, winner, room);
    functions.logger.info("Weekly room tournament settled", {periodId, roomId: winner.roomId, awarded});
    return;
  }
  const ownerId = String(room.ownerId ?? "");
  const items = await randomRewardItems(ownerId, periodId);
  const awarded = await awardMonthlyChampion(periodId, winner, room, items);
  functions.logger.info("Monthly room tournament settled", {
    periodId, roomId: winner.roomId, awarded, itemCount: items.length,
  });
}

export const settleWeeklyRoomTournament = onSchedule(
  {
    schedule: "5 0 * * 6",
    timeZone: BAGHDAD_TIME_ZONE,
    region: "us-central1",
    timeoutSeconds: 540,
    memory: "1GiB",
  },
  async () => {
    const range = previousWeekRange(new Date());
    await settlePeriod("weekly", range.start, range.end, range.id);
  },
);

export const settleMonthlyRoomTournament = onSchedule(
  {
    schedule: "15 0 1 * *",
    timeZone: BAGHDAD_TIME_ZONE,
    region: "us-central1",
    timeoutSeconds: 540,
    memory: "1GiB",
  },
  async () => {
    const range = previousMonthRange(new Date());
    await settlePeriod("monthly", range.start, range.end, range.id);
  },
);

export const createFamilyWithRoomTournamentCredit = functions
  .region("us-central1")
  .https.onCall(async (data, context) => {
    if (!context.auth) {
      throw new functions.https.HttpsError("unauthenticated", "يجب تسجيل الدخول أولاً");
    }
    const uid = context.auth.uid;
    const name = String(data?.name ?? "").trim();
    const description = String(data?.description ?? "").trim();
    const slogan = String(data?.slogan ?? "").trim();
    const logoUrl = String(data?.logoUrl ?? "").trim();
    const roomId = String(data?.roomId ?? "").trim();
    if (name.length < 2 || name.length > 40 || !logoUrl || !roomId) {
      throw new functions.https.HttpsError("invalid-argument", "بيانات العائلة غير مكتملة");
    }

    const userRef = db.collection("users").doc(uid);
    const roomRef = db.collection("rooms").doc(roomId);
    const familyRef = db.collection("families").doc();
    await db.runTransaction(async (tx) => {
      const [userSnap, roomSnap] = await Promise.all([tx.get(userRef), tx.get(roomRef)]);
      if (!userSnap.exists) {
        throw new functions.https.HttpsError("not-found", "المستخدم غير موجود");
      }
      const user = userSnap.data()!;
      if (user.familyId != null && user.familyId !== "") {
        throw new functions.https.HttpsError("failed-precondition", "أنت منضم لعائلة بالفعل");
      }
      if (Number(user.freeFamilyCreationCredits ?? 0) < 1) {
        throw new functions.https.HttpsError("failed-precondition", "لا يوجد رصيد تأسيس مجاني متاح");
      }
      if (!roomSnap.exists || String(roomSnap.data()?.ownerId ?? "") !== uid) {
        throw new functions.https.HttpsError("permission-denied", "اختر غرفة تملكها لتكون مقراً للعائلة");
      }

      tx.create(familyRef, {
        name,
        description,
        slogan,
        logoUrl,
        creatorId: uid,
        roomId,
        totalExp: 0,
        totalPoints: 0,
        dailyExp: 0,
        dailyPoints: 0,
        weeklyExp: 0,
        weeklyPoints: 0,
        monthlyExp: 0,
        monthlyPoints: 0,
        memberCount: 1,
        maxMembers: 50,
        level: 1,
        minLevelToJoin: 1,
        isVerified: false,
        createdAt: admin.firestore.FieldValue.serverTimestamp(),
        familyGems: 0,
        familyCoins: 0,
        perks: {},
        isPrivate: false,
        warWins: 0,
        warLosses: 0,
        warExp: 0,
        warPoints: 0,
      });
      tx.update(userRef, {
        familyId: familyRef.id,
        familyRole: "leader",
        freeFamilyCreationCredits: admin.firestore.FieldValue.increment(-1),
      });
      tx.create(familyRef.collection("members").doc(uid), {
        uid,
        role: "leader",
        joinedAt: admin.firestore.FieldValue.serverTimestamp(),
        totalContribution: 0,
        lastClaimedLevel: 1,
      });
    });
    return {success: true, familyId: familyRef.id, freeCreation: true};
  });
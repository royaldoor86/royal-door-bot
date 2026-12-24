import * as functions from "firebase-functions";
import * as admin from "firebase-admin";
import * as crypto from "crypto";
import { AppCheck } from "firebase-admin/app-check";
import {onSchedule} from "firebase-functions/v2/scheduler";

// Version: 1.0.1 - Removed Agora
import {claimDailyLogin} from "./rewards/dailyLogin";
import {adMobRewardSsv, completeDailyTaskV2, createDailyTaskAdSession} from "./rewards/dailyTasks";
import {resetDailyTasks} from "./rewards/resetDailyTasks";
import {generateAgoraToken} from "./agora";
import {applyRoomPenalty} from "./moderation";
// import {sendOTP, verifyOTP, resendOTP, checkOTPStatus} from "./otp"; // File not found

admin.initializeApp();

// دالة مساعدة للتحقق من App Check token
async function verifyAppCheckToken(context: functions.https.CallableContext): Promise<void> {
  const appCheckToken = context.rawRequest?.headers?.['x-firebase-appcheck'];

  if (!appCheckToken) {
    throw new functions.https.HttpsError(
      'unauthenticated',
      'App Check token is missing'
    );
  }

  try {
    const token = typeof appCheckToken === 'string' ? appCheckToken : appCheckToken[0];
    await admin.appCheck().verifyToken(token);
  } catch (error) {
    throw new functions.https.HttpsError(
      'unauthenticated',
      'Invalid App Check token'
    );
  }
}


// إرسال إشعار إداري لمستخدم واحد: سجل داخلي + Push (FCM) إن وُجد توكن.
// يُستخدم في إجراءات الديوان الملكي (حظر/فك حظر/تعديل محافظ...)
async function notifyUser(
  uid: string,
  payload: {title: string; body: string; type?: string; data?: Record<string, string>},
): Promise<void> {
  try {
    const db = admin.firestore();
    const userRef = db.collection("users").doc(uid);
    const userSnap = await userRef.get();
    const fcmToken = userSnap.data()?.fcmToken;
    if (typeof fcmToken === "string" && fcmToken.trim()) {
      try {
        await admin.messaging().send({
          token: fcmToken.trim(),
          notification: {title: payload.title, body: payload.body},
          data: {type: payload.type || "system", ...(payload.data || {})},
          android: {priority: "high"},
          apns: {payload: {aps: {sound: "default"}}},
        });
      } catch (error: unknown) {
        const code = (error as {code?: string})?.code;
        if (code === "messaging/registration-token-not-registered" ||
            code === "messaging/invalid-registration-token") {
          await userRef.update({fcmToken: admin.firestore.FieldValue.delete()});
        }
      }
    }
    await db.collection("notifications").doc(uid).collection("items").add({
      title: payload.title,
      body: payload.body,
      message: payload.body,
      type: payload.type || "system",
      data: payload.data || {},
      isRead: false,
      read: false,
      senderId: "royal_court",
      timestamp: admin.firestore.FieldValue.serverTimestamp(),
    });
  } catch (error) {
    console.error(`notifyUser failed for ${uid}:`, error);
  }
}

export {claimDailyLogin, completeDailyTaskV2, createDailyTaskAdSession, adMobRewardSsv, resetDailyTasks, generateAgoraToken, applyRoomPenalty};

import {manageChallenge, claimChallengeReward} from "./admin/challenges";
import {purchaseRoyalId, assignRoyalIdToUser, respondToRoyalIdRequest} from "./admin/royalIdManagement";
import {purchaseRoomId, applyRoomId, releaseRoomId} from "./admin/roomIdManagement";
import {verifyRoyalIdPersistence} from "./admin/verifyRoyalIdPersistence";
import {sendGift, sendChatGift} from "./gifts";
import {sendPushNotification, sendBroadcastNotification, sendGlobalAppNotification} from "./admin/notifications";
import {updateUserPointsXP} from "./admin/points_xp";
import {levelFromXp, numberValue} from "./levels";
import {royalIdKey} from "./royalIdKey";
import {processReferral} from "./referrals";
import {convertFriendshipReward} from "./friendshipRewards";
import {activateLoyaltyGift} from "./rewards/activateLoyaltyGift";
import {purchaseLoyaltyPackage} from "./rewards/purchaseLoyaltyPackage";
import {expireLoyaltyPackages} from "./rewards/expireLoyaltyPackages";
import {adjustLoyaltyWallet} from "./rewards/adjustLoyaltyWallet";
import {adminResetLoyaltyData} from "./rewards/adminResetLoyaltyData";
import {resetMyLoyaltyData} from "./rewards/resetMyLoyaltyData";
import {claimVerificationReward} from "./verificationRewards";
import {purchaseVehicle} from "./purchaseVehicle";
import {purchaseRoomTheme} from "./purchaseRoomTheme";
import {purchaseVerification} from "./purchaseVerification";
import {purchaseStoreItem} from "./purchaseStoreItem";
import {purchaseVoiceItem, purchaseCatalogItem} from "./purchaseStoreCatalog";
import {debitUserCurrency, sendRoomGift, claimVipDailyGift, purchaseRoomPin, joinFanClub, purchaseRoomLock, purchaseRoyalWatch, openLuckyBox, payRoomEntryFee, purchaseMicMode, startTeamBattle, createVoiceRoom, chargeChatMedia, refundChatMedia, claimLevelReward, agencyTransfer, unityGameAction, awardGameCurrency, claimDailyChallengeProgress, awardSocialReward, claimRoyalChest, awardRoyalXP} from "./economy";
import {familyClaimLevelRewards, familyWarContribute, familyDonate, familyClaimDailyBonus, familyClaimDailyLogin, familyClaimActivityReward} from "./familyEconomy";
import {purchaseVipPackage, revokeExpiredVipPrivileges} from "./purchaseVipPackage";
import {deductRoyalXoEntryFee, deductRoyalSnakeEntryFee} from "./games/royalXo";
import {activateAgencyMember} from "./agency/activateMember";
import {completeRoyalCenterTask, completeRoyalCenterTaskV2, createRoyalTaskAdSession, ensureRoyalTaskCycleV2} from "./rewards/royalCenterTask";
import {cpaLeadPostback} from "./rewards/cpaLeadPostback";
import {processRoyalSnakeMatch} from "./games/royalSnake";
import {isRecentAuthentication} from "./accountDeletion";
import {
  getBlockExclusionUids,
  manageFriendship,
  manageUserBlock,
  maybeAutoBlockSender,
  setUserFollow,
  setUserProfileLike,
} from "./blocking";
import {mergeAuthCreatedUserData} from "./userBootstrap";
import {trackRoomVisitor, trackRoomGift, trackRoomBattle} from "./roomStats";
import {
  settleWeeklyRoomTournament,
  settleMonthlyRoomTournament,
  createFamilyWithRoomTournamentCredit,
} from "./roomTournaments";
import {searchMentionUsers, getPopularHashtags} from "./socialSearch";
import {recordEffectStat} from "./effects";
import {
  sendChatSocialNotifications,
  sendPostSocialNotifications,
  sendReelSocialNotifications,
  sendStorySocialNotifications,
  sendPostCommentSocialNotifications,
  sendReelCommentSocialNotifications,
  sendStoryReplySocialNotifications,
  sendFamilyMessageSocialNotifications,
} from "./socialNotifications";

export {searchMentionUsers, getPopularHashtags};
export {getBlockExclusionUids, manageFriendship, manageUserBlock, maybeAutoBlockSender, setUserFollow, setUserProfileLike};
export {recordEffectStat};
export {
  sendChatSocialNotifications,
  sendPostSocialNotifications,
  sendReelSocialNotifications,
  sendStorySocialNotifications,
  sendPostCommentSocialNotifications,
  sendReelCommentSocialNotifications,
  sendStoryReplySocialNotifications,
  sendFamilyMessageSocialNotifications,
};

export {manageChallenge, claimChallengeReward, purchaseRoyalId, assignRoyalIdToUser, respondToRoyalIdRequest, purchaseRoomId, applyRoomId, releaseRoomId, verifyRoyalIdPersistence, sendGift, sendChatGift, sendPushNotification, sendBroadcastNotification, sendGlobalAppNotification, updateUserPointsXP, processReferral, convertFriendshipReward, activateLoyaltyGift, purchaseLoyaltyPackage, expireLoyaltyPackages, adjustLoyaltyWallet, adminResetLoyaltyData, resetMyLoyaltyData, claimVerificationReward, purchaseVehicle, purchaseRoomTheme, purchaseVerification, purchaseStoreItem, deductRoyalXoEntryFee, deductRoyalSnakeEntryFee, activateAgencyMember, completeRoyalCenterTask, completeRoyalCenterTaskV2, createRoyalTaskAdSession, ensureRoyalTaskCycleV2, cpaLeadPostback, processRoyalSnakeMatch, purchaseVipPackage, revokeExpiredVipPrivileges, purchaseVoiceItem, purchaseCatalogItem, debitUserCurrency, sendRoomGift, claimVipDailyGift, purchaseRoomPin, joinFanClub, purchaseRoomLock, purchaseRoyalWatch, openLuckyBox, payRoomEntryFee, purchaseMicMode, startTeamBattle, createVoiceRoom, chargeChatMedia, refundChatMedia, claimLevelReward, agencyTransfer, unityGameAction, awardGameCurrency, claimDailyChallengeProgress, awardSocialReward, claimRoyalChest, awardRoyalXP, familyClaimLevelRewards, familyWarContribute, familyDonate, familyClaimDailyBonus, familyClaimDailyLogin, familyClaimActivityReward, trackRoomVisitor, trackRoomGift, trackRoomBattle, settleWeeklyRoomTournament, settleMonthlyRoomTournament, createFamilyWithRoomTournamentCredit};

// Keep the displayed level synchronized with the canonical royalXP value.
export const syncUserLevelFromXp = functions.region("us-central1").firestore
  .document("users/{userId}")
  .onWrite(async (change) => {
    if (!change.after.exists) return null;

    const beforeData = change.before.exists ? change.before.data() || {} : {};
    const afterData = change.after.data() || {};
    const beforeXp = numberValue(beforeData.royalXP ?? beforeData.xp);
    const afterXp = numberValue(afterData.royalXP ?? afterData.xp);

    if (beforeXp === afterXp) return null;

    const level = levelFromXp(afterXp);
    if (numberValue(afterData.userLevel, 1) === level &&
        numberValue(afterData.level, 1) === level &&
        numberValue(afterData.xp) === afterXp) {
      return null;
    }

    await change.after.ref.set({
      royalXP: afterXp,
      xp: afterXp,
      userLevel: level,
      level,
    }, {merge: true});
    return null;
  });

const privilegedAdminEmails = new Set([
  "royaldoor86@gmail.com",
  "doorty86@gmail.com",
  "amjidhadi96@gmail.com",
  "shahadhadi.h@gmail.com",
]);

async function isPrivilegedAdmin(uid: string): Promise<boolean> {
  const authUser = await admin.auth().getUser(uid);
  if (authUser.email && privilegedAdminEmails.has(authUser.email.toLowerCase())) {
    return true;
  }

  const doc = await admin.firestore().collection("users").doc(uid).get();
  return doc.exists && (() => {
    const data = doc.data() || {};
    return data.role === "admin" || data.role === "owner" ||
      data.role === "developer" || data.role === "manager" ||
      data.isAdmin === true || data.isOwner === true;
  })();
}

function meaningfulProfileValue(value: unknown): string | null {
  if (typeof value !== "string") return null;
  const normalized = value.trim();
  if (!normalized || ["غير متوفر", "مستخدم", "مستخدم جديد", "---"].includes(normalized)) return null;
  return normalized;
}

function sanitizeProfileForAdmin(value: unknown, key = ""): unknown {
  if (/(token|password|secret|credential|privatekey)/i.test(key)) return undefined;
  if (value === null || typeof value === "string" || typeof value === "boolean" || typeof value === "number") return value;
  if (value instanceof Date) return value.toISOString();
  if (value instanceof admin.firestore.Timestamp) return value.toDate().toISOString();
  if (value instanceof admin.firestore.GeoPoint) return {latitude: value.latitude, longitude: value.longitude};
  if (value instanceof admin.firestore.DocumentReference) return value.path;
  if (Array.isArray(value)) return value.map((item) => sanitizeProfileForAdmin(item)).filter((item) => item !== undefined);
  if (typeof value === "object") {
    const output: Record<string, unknown> = {};
    for (const [childKey, childValue] of Object.entries(value as Record<string, unknown>)) {
      const sanitized = sanitizeProfileForAdmin(childValue, childKey);
      if (sanitized !== undefined) output[childKey] = sanitized;
    }
    return output;
  }
  return String(value);
}

async function generateUniqueRoyalId(uid: string): Promise<string> {
  const db = admin.firestore();
  for (let attempt = 0; attempt < 30; attempt++) {
    const candidate = crypto.randomInt(10_000_000, 100_000_000).toString();
    const [royalIdMatch, shortIdMatch] = await Promise.all([
      db.collection("users").where("royalId", "==", candidate).limit(1).get(),
      db.collection("users").where("shortId", "==", candidate).limit(1).get(),
    ]);
    const usedByOtherUser = [...royalIdMatch.docs, ...shortIdMatch.docs]
      .some((doc) => doc.id !== uid);
    if (!usedByOtherUser) return candidate;
  }
  throw new functions.https.HttpsError("resource-exhausted", "تعذر إنشاء معرف قصير فريد");
}

export const adminRepairUserProfiles = functions
  .runWith({timeoutSeconds: 120, memory: "512MB"})
  .region("us-central1")
  .https.onCall(async (data, context) => {
    if (!context.auth) {
      throw new functions.https.HttpsError("unauthenticated", "يجب تسجيل الدخول");
    }
    if (!(await isPrivilegedAdmin(context.auth.uid))) {
      throw new functions.https.HttpsError("permission-denied", "ليس لديك صلاحية");
    }
    if (!Array.isArray(data?.uids) || data.uids.length < 1 || data.uids.length > 50 ||
        data.uids.some((uid: unknown) => typeof uid !== "string" || !uid.trim())) {
      throw new functions.https.HttpsError("invalid-argument", "أرسل من 1 إلى 50 UID صالحاً");
    }

    const db = admin.firestore();
    const result: Record<string, Record<string, unknown>> = {};
    const uids = [...new Set<string>(data.uids.map((uid: string) => uid.trim()))];
    await Promise.all(uids.map(async (uid) => {
      const userRef = db.collection("users").doc(uid);
      const [userSnapshot, authUser] = await Promise.all([
        userRef.get(),
        admin.auth().getUser(uid).catch((error: any) => {
          if (error.code === "auth/user-not-found") return null;
          throw error;
        }),
      ]);
      if (!userSnapshot.exists && !authUser) return;

      const existing = userSnapshot.data() || {};
      const email = meaningfulProfileValue(existing.email) || authUser?.email || null;
      const phoneNumber = meaningfulProfileValue(existing.phoneNumber) || authUser?.phoneNumber || null;
      const displayName = meaningfulProfileValue(existing.name) ||
        meaningfulProfileValue(existing.displayName) ||
        meaningfulProfileValue(existing.username) ||
        meaningfulProfileValue(authUser?.displayName) ||
        email?.split("@")[0] || phoneNumber || `مستخدم ${uid.slice(0, 6)}`;
      const profilePic = meaningfulProfileValue(existing.profilePic) ||
        meaningfulProfileValue(existing.photoURL) ||
        meaningfulProfileValue(existing.avatarUrl) ||
        meaningfulProfileValue(authUser?.photoURL) || "";
      const royalId = meaningfulProfileValue(existing.royalId) ||
        meaningfulProfileValue(existing.shortId) ||
        await generateUniqueRoyalId(uid);
      const createdAt = existing.createdAt || existing.joinDate ||
        (authUser?.metadata.creationTime ?
          admin.firestore.Timestamp.fromDate(new Date(authUser.metadata.creationTime)) :
          admin.firestore.FieldValue.serverTimestamp());
      const lastLoginAt = existing.lastLoginAt || existing.lastLoginDate ||
        (authUser?.metadata.lastSignInTime ?
          admin.firestore.Timestamp.fromDate(new Date(authUser.metadata.lastSignInTime)) : null);
      const providerIds = authUser?.providerData.map((provider) => provider.providerId) ?? [];
      const authProvider = existing.authProvider || providerIds[0] || null;

      const profile = {
        ...existing,
        uid,
        name: displayName,
        displayName: existing.displayName || authUser?.displayName || displayName,
        email: email || existing.email || "",
        phoneNumber: phoneNumber || existing.phoneNumber || "",
        profilePic,
        royalId,
        shortId: meaningfulProfileValue(existing.shortId) || royalId,
        createdAt,
        isActive: existing.isActive ?? true,
        role: existing.role || "user",
        ...(lastLoginAt ? {lastLoginAt} : {}),
        ...(authProvider ? {authProvider} : {}),
        ...(providerIds.length ? {authProviders: existing.authProviders || providerIds} : {}),
      };
      await userRef.set(profile, {merge: true});

      const saved = await userRef.get();
      const savedData: FirebaseFirestore.DocumentData = saved.data() || profile;
      const timestampToIso = (value: any) => value?.toDate ? value.toDate().toISOString() : value ?? null;
      result[uid] = {
        profileData: sanitizeProfileForAdmin(savedData),
        uid,
        name: savedData.name || savedData.displayName || displayName,
        displayName: savedData.displayName || savedData.name || displayName,
        email: savedData.email || email || "",
        phoneNumber: savedData.phoneNumber || phoneNumber || "",
        profilePic: savedData.profilePic || profilePic,
        royalId: savedData.royalId || royalId,
        shortId: savedData.shortId || savedData.royalId || royalId,
        createdAt: timestampToIso(savedData.createdAt),
        lastLoginAt: timestampToIso(savedData.lastLoginAt),
        country: savedData.country || "",
        gender: savedData.gender || "",
        role: savedData.role || "user",
        points: savedData.points ?? 0,
        stars: savedData.stars ?? 0,
        royalXP: savedData.royalXP ?? savedData.xp ?? 0,
        userLevel: savedData.userLevel ?? savedData.level ?? 1,
        accountLevel: savedData.accountLevel ?? 1,
        familyId: savedData.familyId || "",
        isBanned: savedData.isBanned === true || savedData.banned === true,
        isVerified: savedData.isVerified === true,
        isPrivate: savedData.isPrivate === true,
        isActive: savedData.isActive !== false,
        vipRank: savedData.vipRank || "",
        authProvider: savedData.authProvider || authProvider || "",
      };
    }));

    return {users: result};
  });

function identifierKey(type: string, value: string): string {
  return `${type}_${crypto.createHash("sha256").update(value).digest("hex")}`;
}

function collectBanIdentifiers(authUser: admin.auth.UserRecord, userData: FirebaseFirestore.DocumentData): Record<string, string> {
  const identifiers: Record<string, string> = {};
  const add = (type: string, value: unknown) => {
    if (typeof value !== "string" || !value.trim()) return;
    identifiers[type] = value.trim().toLowerCase();
  };

  add("email", authUser.email);
  add("phone", authUser.phoneNumber);
  add("email", userData.email);
  add("phone", userData.phoneNumber);

  for (const provider of authUser.providerData) {
    if (provider.providerId === "facebook.com") add("facebook", provider.uid);
  }

  const providerDetails = userData.authProviderDetails || userData.linkedProviders || {};
  if (providerDetails && typeof providerDetails === "object") {
    const facebook = providerDetails.facebook || {};
    add("facebook", facebook.uid || facebook.providerId || facebook.id);
  }
  return identifiers;
}

function normalizeIdentity(value: unknown): string | null {
  if (typeof value !== "string" || !value.trim()) return null;
  return value.trim().toLowerCase();
}

async function collectIdentityKeys(uid: string, userData: FirebaseFirestore.DocumentData): Promise<string[]> {
  const keys = new Set<string>();
  const add = (type: string, value: unknown) => {
    const normalized = normalizeIdentity(value);
    if (normalized) keys.add(`${type}:${normalized}`);
  };

  add("email", userData.email);
  add("phone", userData.phoneNumber);
  const providerDetails = userData.authProviderDetails || userData.linkedProviders || {};
  if (providerDetails && typeof providerDetails === "object") {
    const facebook = providerDetails.facebook || {};
    add("facebook", facebook.uid || facebook.providerId || facebook.id);
  }

  try {
    const authUser = await admin.auth().getUser(uid);
    add("email", authUser.email);
    add("phone", authUser.phoneNumber);
    for (const provider of authUser.providerData) {
      if (provider.providerId === "facebook.com") add("facebook", provider.uid);
    }
  } catch (error: any) {
    if (error.code !== "auth/user-not-found") throw error;
  }
  return [...keys];
}

async function purgeUser(uid: string): Promise<void> {
  const db = admin.firestore();
  const storagePaths = new Set<string>();

  const addStoragePathFromUrl = (value: unknown) => {
    if (typeof value !== "string" || !value.includes("/o/")) return;
    const encodedPath = value.split("/o/")[1]?.split("?")[0];
    if (!encodedPath) return;
    try {
      const path = decodeURIComponent(encodedPath);
      const segments = path.split("/");
      const userOwnedPath = [
        `users/${uid}/`,
        `user_uploads/${uid}/`,
        `profile_images/${uid}/`,
        `profile_pics/${uid}/`,
        `stories/${uid}/`,
        `posts/${uid}/`,
        `daily_posts/${uid}/`,
      ].some((prefix) => path.startsWith(prefix));
      const privateChatPath = segments[0] === "chats" && segments[2] === uid;
      if (userOwnedPath || privateChatPath) storagePaths.add(path);
    } catch {
      throw new Error(`Invalid Storage URL in account data for ${uid}`);
    }
  };

  const deleteStorageFiles = async (bucket: any, prefix: string) => {
    const [files] = await bucket.getFiles({prefix});
    await Promise.all(files.map(async (file: any) => {
      try {
        await file.delete();
      } catch (error: any) {
        if (error?.code !== 404 && error?.code !== "storage/object-not-found") throw error;
      }
    }));
  };

  const deleteStorageObject = async (bucket: any, path: string) => {
    try {
      await bucket.file(path).delete();
    } catch (error: any) {
      if (error?.code !== 404 && error?.code !== "storage/object-not-found") throw error;
    }
  };

  const deleteByField = async (collectionName: string, field: string) => {
    while (true) {
      const snapshot = await db.collection(collectionName)
        .where(field, "==", uid)
        .limit(200)
        .get();
      if (snapshot.empty) break;
      await Promise.all(snapshot.docs.map((doc) => db.recursiveDelete(doc.ref)));
    }
  };

  const userOwnedCollections: Array<[string, string]> = [
    ["posts", "authorId"],
    ["stories", "userId"],
    ["moments", "userId"],
    ["daily_posts", "userId"],
    ["reels", "authorId"],
    ["payments", "userId"],
    ["purchases", "userId"],
    ["investments", "userId"],
    ["reward_transactions", "userId"],
    ["harvest_transactions", "userId"],
    ["session_tracking", "userId"],
    ["notifications", "userId"],
    ["reports", "reporterId"],
    ["gifts_sent", "senderId"],
    ["gifts_sent", "receiverId"],
    ["friend_requests", "fromUserId"],
    ["friend_requests", "toUserId"],
    ["friendRequests", "senderId"],
    ["friendRequests", "receiverId"],
    ["gameInvites", "senderId"],
    ["gameInvites", "receiverId"],
    ["sent_gifts", "senderId"],
    ["sent_gifts", "receiverId"],
    ["game_sessions", "userId"],
    ["visitors", "userId"],
  ];
  for (const [collectionName, field] of userOwnedCollections) {
    await deleteByField(collectionName, field);
  }

  const ownedRooms = await db.collection("rooms").where("ownerId", "==", uid).get();
  for (const room of ownedRooms.docs) {
    const members = await room.ref.collection("members").get();
    const replacement = members.docs.find((member) => {
      const data = member.data();
      return member.id !== uid && data.uid !== uid && data.userId !== uid;
    });
    const replacementUid = replacement?.data().uid || replacement?.data().userId || replacement?.id;
    await room.ref.update({
      ownerId: replacementUid || admin.firestore.FieldValue.delete(),
      ...(room.data().creatorId === uid ? {creatorId: replacementUid || admin.firestore.FieldValue.delete()} : {}),
      admins: admin.firestore.FieldValue.arrayRemove(uid),
      moderators: admin.firestore.FieldValue.arrayRemove(uid),
    });
  }

  for (const field of ["admins", "moderators"]) {
    const managedRooms = await db.collection("rooms").where(field, "array-contains", uid).get();
    const batch = db.batch();
    managedRooms.docs.forEach((room) => batch.update(room.ref, {
      [field]: admin.firestore.FieldValue.arrayRemove(uid),
    }));
    if (!managedRooms.empty) await batch.commit();
  }

  let roomPage = await db.collection("rooms")
    .orderBy(admin.firestore.FieldPath.documentId())
    .limit(100)
    .get();
  while (!roomPage.empty) {
    for (const room of roomPage.docs) {
      const membershipRefs = [
        "online_users",
        "bans",
        "members",
        "fan_club",
        "silenced",
        "mic_requests",
      ].map((collectionName) => room.ref.collection(collectionName).doc(uid));
      const seatSnapshot = await room.ref.collection("mic_seats")
        .where("userId", "==", uid)
        .get();
      await Promise.all([
        ...membershipRefs.map((reference) => reference.delete()),
        ...seatSnapshot.docs.map((seat) => seat.ref.delete()),
        admin.database().ref(`rooms/${room.id}/online_users/${uid}`).remove(),
      ]);
    }
    const lastRoom = roomPage.docs[roomPage.docs.length - 1];
    roomPage = await db.collection("rooms")
      .orderBy(admin.firestore.FieldPath.documentId())
      .startAfter(lastRoom)
      .limit(100)
      .get();
  }

  const messageSnapshots = await db.collectionGroup("messages")
    .where("senderId", "==", uid)
    .get();
  const roomChatSnapshots = await db.collectionGroup("chat")
    .where("senderId", "==", uid)
    .get();
  for (const message of [...messageSnapshots.docs, ...roomChatSnapshots.docs]) {
    const data = message.data();
    for (const field of ["imageUrl", "videoUrl", "audioUrl", "fileUrl", "mediaUrl"]) {
      addStoragePathFromUrl(data[field]);
    }
  }
  await Promise.all([
    ...messageSnapshots.docs.map((doc) => db.recursiveDelete(doc.ref)),
    ...roomChatSnapshots.docs.map((doc) => db.recursiveDelete(doc.ref)),
  ]);

  for (const collectionName of [
    "daily_tasks",
    "daily_logins",
    "user_devices",
    "blocked_users",
    "notifications",
    "settings",
    "social_points",
    "challenge_logs",
    "followers",
    "follows",
  ]) {
    await db.recursiveDelete(db.collection(collectionName).doc(uid));
  }

  for (const field of ["friends", "followers", "following", "blockedUsers", "blockedUsersList"]) {
    while (true) {
      const references = await db.collection("users")
        .where(field, "array-contains", uid)
        .limit(200)
        .get();
      if (references.empty) break;
      const batch = db.batch();
      references.docs.forEach((doc) => batch.update(doc.ref, {
        [field]: admin.firestore.FieldValue.arrayRemove(uid),
      }));
      await batch.commit();
    }
  }

  const socialItemSnapshots = await db.collectionGroup("items")
    .where("uid", "==", uid)
    .get();
  for (const item of socialItemSnapshots.docs) {
    const aggregateRef = item.ref.parent.parent;
    const aggregateCollection = aggregateRef?.parent.id;
    if (!aggregateRef || !["followers", "follows"].includes(aggregateCollection ?? "")) continue;
    await db.runTransaction(async (transaction) => {
      const currentItem = await transaction.get(item.ref);
      if (!currentItem.exists) return;
      transaction.delete(item.ref);
      transaction.set(aggregateRef, {
        count: admin.firestore.FieldValue.increment(-1),
      }, {merge: true});
    });
  }

  const familyMemberships = await Promise.all([
    db.collectionGroup("members").where("uid", "==", uid).get(),
    db.collectionGroup("members").where("userId", "==", uid).get(),
  ]);
  const membershipRefs = new Map<string, FirebaseFirestore.QueryDocumentSnapshot>();
  familyMemberships.flatMap((snapshot) => snapshot.docs).forEach((member) => membershipRefs.set(member.ref.path, member));
  for (const member of membershipRefs.values()) {
    const familyRef = member.ref.parent.parent;
    await db.runTransaction(async (transaction) => {
      const currentMember = await transaction.get(member.ref);
      if (!currentMember.exists) return;
      transaction.delete(member.ref);
      if (familyRef) transaction.set(familyRef, {
        memberCount: admin.firestore.FieldValue.increment(-1),
      }, {merge: true});
    });
    if (!familyRef || member.ref.parent.id !== "members" ||
      familyRef.parent.parent?.id !== "families") continue;
    const family = await familyRef.get();
    if (!family.exists || family.data()?.creatorId !== uid) continue;
    const remaining = await familyRef.collection("members").limit(1).get();
    const nextLeader = remaining.docs[0];
    const nextUid = nextLeader?.data().uid || nextLeader?.data().userId || nextLeader?.id;
    if (nextUid) {
      await familyRef.update({creatorId: nextUid});
    } else {
      await db.recursiveDelete(familyRef);
    }
  }

  const createdFamilies = await db.collection("families")
    .where("creatorId", "==", uid)
    .get();
  for (const family of createdFamilies.docs) {
    const remaining = await family.ref.collection("members").get();
    const nextLeader = remaining.docs.find((member) => {
      const data = member.data();
      return member.id !== uid && data.uid !== uid && data.userId !== uid;
    });
    const nextUid = nextLeader?.data().uid || nextLeader?.data().userId || nextLeader?.id;
    if (nextUid) {
      await family.ref.update({creatorId: nextUid});
    } else {
      await db.recursiveDelete(family.ref);
    }
  }

  await db.recursiveDelete(db.collection("users").doc(uid));
  await db.recursiveDelete(db.collection("account_linking").doc(uid));
  await db.recursiveDelete(db.collection("banned_accounts").doc(uid));

  const bucket = admin.storage().bucket();
  for (const path of storagePaths) await deleteStorageObject(bucket, path);
  for (const prefix of [
    `users/${uid}/`,
    `user_uploads/${uid}/`,
    `profile_images/${uid}/`,
    `profile_pics/${uid}/`,
    `stories/${uid}/`,
    `posts/${uid}/`,
    `daily_posts/${uid}/`,
    `reels/${uid}/`,
  ]) {
    await deleteStorageFiles(bucket, prefix);
  }

  const [profileCoverFiles] = await bucket.getFiles({prefix: "profile_covers/"});
  await Promise.all(profileCoverFiles
    .filter((file) => file.name.split("/").pop()?.startsWith(`${uid}_`))
    .map((file) => deleteStorageObject(bucket, file.name)));

  const [voiceFiles] = await bucket.getFiles({prefix: "voice_bios/"});
  await Promise.all(voiceFiles
    .filter((file) => file.name.includes(`voice_${uid}_`))
    .map((file) => deleteStorageObject(bucket, file.name)));

  const [chatFiles] = await bucket.getFiles({prefix: "chats/"});
  await Promise.all(chatFiles
    .filter((file) => file.name.split("/").includes(uid))
    .map((file) => deleteStorageObject(bucket, file.name)));

  await admin.database().ref().update({
    [`presence/${uid}`]: null,
    [`status/${uid}`]: null,
    [`users/${uid}`]: null,
  });

  try {
    await admin.auth().deleteUser(uid);
  } catch (error: any) {
    if (error.code !== "auth/user-not-found") throw error;
  }
}

export const deleteOwnAccount = functions
  .runWith({timeoutSeconds: 540, memory: "1GB"})
  .region("us-central1")
  .https.onCall(async (_data, context) => {
  if (!context.auth) {
    throw new functions.https.HttpsError("unauthenticated", "يجب تسجيل الدخول");
  }
  const authTime = Number(context.auth.token.auth_time);
  if (!isRecentAuthentication(authTime)) {
    throw new functions.https.HttpsError(
      "failed-precondition",
      "يرجى إعادة تسجيل الدخول للتأكد من هويتك قبل حذف الحساب",
    );
  }
  await purgeUser(context.auth.uid);
  return {success: true, message: "تم حذف الحساب وبياناته بالكامل"};
  });

// تصدير كافة وظائف الإشعارات من الملف الموحد
export {
  sendChatNotification,
  sendGiftNotification,
  sendFriendRequestNotification,
  sendVisitorNotification,
  sendNewPostNotification,
  sendBattleNotification,
  sendInteractionNotification,
  sendMicInviteNotification,
  sendFollowNotification,
  sendStoryInteractionNotification,
  sendFamilyNotification,
  sendGameInviteNotification,
  sendFamilyWarNotification,
  sendFamilyVoteNotification,
  sendFamilyMiniGameNotification,
  sendFamilyChallengeNotification,
  sendFamilyAllianceNotification,
  sendFamilyMemberJoinedNotification,
  sendPostLikeNotification,
  sendReelLikeNotification,
  sendReelCommentNotification,
  sendNewStoryNotification,
  sendNewReelNotification,
} from "./notifications";

/* ================================
   1️⃣ onUserCreated
   ================================ */
export const onUserCreated = functions.auth.user().onCreate(async (user) => {
  const uid = user.uid;
  const creationTime = user.metadata.creationTime ? new Date(user.metadata.creationTime) : new Date();
  const identifiers = collectBanIdentifiers(user, {});
  const bannedIdentifierDocs = await Promise.all(
    Object.entries(identifiers).map(([type, value]) =>
      admin.firestore().collection("banned_identifiers").doc(identifierKey(type, value)).get()),
  );
  const isBanned = bannedIdentifierDocs.some((doc) => doc.exists && doc.data()?.active === true);
  if (isBanned) await admin.auth().updateUser(uid, {disabled: true});

  const userData = {
    uid: uid,
    email: user.email ?? null,
    name: user.displayName ?? "مستخدم جديد",
    photo: user.photoURL ?? null,
    role: "user",
    banned: isBanned,
    isBanned,
    banReason: isBanned ? "محاولة تسجيل بمعرّف محظور" : null,
    stars: 0,
    points: 0,
    level: 1,
    createdAt: admin.firestore.FieldValue.serverTimestamp(),
    cleanupAfter: admin.firestore.Timestamp.fromDate(new Date(creationTime.getTime() + 30 * 60 * 1000)),
  };
  const userRef = admin.firestore().collection("users").doc(uid);
  await admin.firestore().runTransaction(async (transaction) => {
    const snapshot = await transaction.get(userRef);
    transaction.set(
      userRef,
      mergeAuthCreatedUserData(userData, snapshot.data()),
      {merge: true},
    );
  });
});

export const validateUserAge = functions.firestore.document("users/{uid}").onWrite(async (change, context) => {
  const data = change.after.data();
  if (!data || data.ageVerified !== true || !data.birthDate) return;
  if (data.role !== "user") return;

  const birthDate = data.birthDate.toDate ? data.birthDate.toDate() : new Date(data.birthDate);
  const now = new Date();
  let age = now.getUTCFullYear() - birthDate.getUTCFullYear();
  if (now.getUTCMonth() < birthDate.getUTCMonth() ||
      (now.getUTCMonth() === birthDate.getUTCMonth() && now.getUTCDate() < birthDate.getUTCDate())) {
    age--;
  }
  if (age >= 13) return;

  await admin.auth().updateUser(context.params.uid, {disabled: true});
  await purgeUser(context.params.uid);
});

const serverUnsafeText = /(?:porn|pornhub|sex|nude|xxx|child\s*sex|إباحي|اباحي|عري|عارية|جنس|اغتصاب|استغلال\s*أطفال|استغلال\s*اطفال|تحرش|اتجار\s*بالبشر)/iu;

async function moderateMessageCreate(
  snapshot: FirebaseFirestore.DocumentSnapshot,
  path: string,
): Promise<void> {
  const data = snapshot.data();
  const text = typeof data?.text === "string" ? data.text : "";
  if (!serverUnsafeText.test(text)) return;

  await snapshot.ref.delete();
  await admin.firestore().collection("reports").add({
    reporterId: "system",
    targetId: snapshot.id,
    targetPath: path,
    type: "message",
    reason: "Automated safety moderation",
    description: "Message removed by server-side content moderation.",
    status: "new",
    createdAt: admin.firestore.FieldValue.serverTimestamp(),
  });
}

export const moderatePrivateMessage = functions.firestore
  .document("chatRooms/{roomId}/messages/{messageId}")
  .onCreate((snapshot, context) => moderateMessageCreate(
    snapshot,
    `chatRooms/${context.params.roomId}/messages/${context.params.messageId}`,
  ));

export const moderateRoomMessage = functions.firestore
  .document("rooms/{roomId}/chat/{messageId}")
  .onCreate((snapshot, context) => moderateMessageCreate(
    snapshot,
    `rooms/${context.params.roomId}/chat/${context.params.messageId}`,
  ));

export const cleanupDuplicateAndUnverifiedUsers = onSchedule(
  {schedule: "every 30 minutes", timeZone: "Asia/Baghdad", region: "us-central1"},
  async () => {
    const db = admin.firestore();
    const users = await db.collection("users").get();
    const records = new Map<string, {keys: string[]; authUser: admin.auth.UserRecord}>();

    for (const doc of users.docs) {
      const data = doc.data();
      try {
        const authUser = await admin.auth().getUser(doc.id);
        const keys = await collectIdentityKeys(doc.id, data);
        if (keys.length === 0) {
          console.warn("Authenticated account has no linked identity; automatic deletion skipped", {uid: doc.id});
          continue;
        }
        records.set(doc.id, {keys, authUser});
      } catch (error: any) {
        if (error.code === "auth/user-not-found" && data.cleanupAfter?.toMillis && data.cleanupAfter.toMillis() <= Date.now()) {
          await purgeUser(doc.id);
        }
      }
    }

    const parent = new Map<string, string>();
    const find = (uid: string): string => {
      const root = parent.get(uid);
      if (!root || root === uid) return root || uid;
      const resolved = find(root);
      parent.set(uid, resolved);
      return resolved;
    };
    const union = (left: string, right: string) => {
      parent.set(find(left), find(right));
    };
    const firstByKey = new Map<string, string>();

    for (const [uid, record] of records) {
      parent.set(uid, uid);
      for (const key of record.keys) {
        const first = firstByKey.get(key);
        if (first) union(uid, first);
        else firstByKey.set(key, uid);
      }
    }

    const components = new Map<string, string[]>();
    for (const uid of records.keys()) {
      const root = find(uid);
      components.set(root, [...(components.get(root) || []), uid]);
    }

    for (const component of components.values()) {
      if (component.length > 1) {
        console.warn("Duplicate account identities detected; automatic deletion skipped", {
          accountCount: component.length,
        });
      }
    }
    return null;
  },
);

/* ================================
   2️⃣ adminBanUser
   ================================ */
export const adminBanUser = functions.region("us-central1").https.onCall(async (data, context) => {
  if (!context.auth) throw new functions.https.HttpsError("unauthenticated", "المستخدم غير مسجل");
  const adminUid = context.auth.uid;
  if (!(await isPrivilegedAdmin(adminUid))) {
    throw new functions.https.HttpsError("permission-denied", "ليس لديك صلاحية");
  }
  const {uid, reason} = data;
  if (!uid) throw new functions.https.HttpsError("invalid-argument", "uid مطلوب");
  const db = admin.firestore();
  const authUser = await admin.auth().getUser(uid);
  const userRef = db.collection("users").doc(uid);
  const userSnapshot = await userRef.get();
  const identifiers = collectBanIdentifiers(authUser, userSnapshot.data() || {});
  const batch = db.batch();
  const bannedAt = admin.firestore.FieldValue.serverTimestamp();

  for (const [type, value] of Object.entries(identifiers)) {
    batch.set(db.collection("banned_identifiers").doc(identifierKey(type, value)), {
      type,
      value,
      uid,
      active: true,
      bannedAt,
      reason: reason || "حظر إداري",
    });
  }
  batch.set(db.collection("banned_accounts").doc(uid), {
    uid,
    identifiers,
    active: true,
    bannedAt,
    reason: reason || "حظر إداري",
  });
  batch.set(userRef, {
    banned: true,
    isBanned: true,
    banReason: reason || "حظر إداري",
    bannedAt,
  }, {merge: true});
  await batch.commit();
  await admin.auth().updateUser(uid, {disabled: true});
  await notifyUser(uid, {
    title: "إجراء إداري من الديوان الملكي 🚫",
    body: `تم حظر حسابك${reason ? ` بسبب: ${reason}` : ""}. يمكنك التواصل مع الإدارة إذا كنت تعتقد أن هذا خطأ.`,
    type: "system",
  });
  return {success: true, message: "تم حظر الحساب ومعرّفات تسجيل الدخول المرتبطة"};
});

export const searchUserByRoyalId = functions.region("us-central1").https.onCall(async (data, context) => {
  if (!context.auth) {
    throw new functions.https.HttpsError("unauthenticated", "يجب تسجيل الدخول للبحث عن المستخدمين");
  }

  const query = typeof data?.query === "string" ? data.query.trim() : "";
  if (!query || query.length > 128) {
    throw new functions.https.HttpsError("invalid-argument", "المعرّف غير صالح");
  }

  // تطبيع الأرقام العربية/الفارسية إلى لاتينية — لوحة المفاتيح العربية
  // تُدخل ٠-٩ أو ۰-۹ بينما الآيدي مخزّن بأرقام لاتينية
  const normalizedQuery = query
    .replace(/[٠-٩]/g, (c) => String("٠١٢٣٤٥٦٧٨٩".indexOf(c)))
    .replace(/[۰-۹]/g, (c) => String("۰۱۲۳۴۵۶۷۸۹".indexOf(c)));

  const db = admin.firestore();
  const directMatch = await db.collection("users").doc(normalizedQuery).get();
  let match = directMatch.exists ? directMatch : null;

  if (!match) {
    // المطابقة بالمفتاح المطبّع royalIdKey/shortIdKey — غير حساسة
    // لحالة الأحرف (Abas_84 = abas_84) وتدعم كل الصيغ: أرقام، حروف،
    // فواصل (- _ . $ &) ومسافات — مع بقاء الفواصل مميِّزة
    const key = royalIdKey(normalizedQuery);
    if (key) {
      const [byKeyRoyal, byKeyShort] = await Promise.all([
        db.collection("users").where("royalIdKey", "==", key).limit(1).get(),
        db.collection("users").where("shortIdKey", "==", key).limit(1).get(),
      ]);
      match = (!byKeyRoyal.empty ? byKeyRoyal.docs[0] : null) ??
        (!byKeyShort.empty ? byKeyShort.docs[0] : null);
    }
  }

  if (!match) {
    // بعض الحسابات القديمة قد تخزّن الآيدي كرقم وليس نصاً —
    // نجرب المطابقة الرقمية أيضاً (تشمل الأعداد العشرية مثل 1.2)
    const numericValue = /^-?\d+(\.\d+)?$/.test(normalizedQuery)
      ? Number(normalizedQuery)
      : null;
    const strippedQuery = normalizedQuery.replace(/[\s\-–—_.]/g, "");
    const identifiers = new Set<string>([
      normalizedQuery,
      query,
      normalizedQuery.toUpperCase(),
      normalizedQuery.toLowerCase(),
      ...(strippedQuery && strippedQuery !== normalizedQuery ? [strippedQuery] : []),
    ]);
    for (const identifier of identifiers) {
      const byRoyalId = await db.collection("users")
        .where("royalId", "==", identifier)
        .limit(1)
        .get();
      if (!byRoyalId.empty) {
        match = byRoyalId.docs[0];
        break;
      }

      const byShortId = await db.collection("users")
        .where("shortId", "==", identifier)
        .limit(1)
        .get();
      if (!byShortId.empty) {
        match = byShortId.docs[0];
        break;
      }

      if (numericValue !== null) {
        const byRoyalIdNum = await db.collection("users")
          .where("royalId", "==", numericValue)
          .limit(1)
          .get();
        if (!byRoyalIdNum.empty) {
          match = byRoyalIdNum.docs[0];
          break;
        }

        const byShortIdNum = await db.collection("users")
          .where("shortId", "==", numericValue)
          .limit(1)
          .get();
        if (!byShortIdNum.empty) {
          match = byShortIdNum.docs[0];
          break;
        }
      }
    }
  }

  // بعض الحسابات القديمة لا تملك royalId/shortId — التطبيق يعرض
  // أول 8 خانات من uid كآيدي، لذا نبحث بالبادئة على معرف المستند
  if (!match && normalizedQuery.length >= 4) {
    const byDocIdPrefix = await db.collection("users")
      .where(
        admin.firestore.FieldPath.documentId(),
        ">=",
        normalizedQuery,
      )
      .where(
        admin.firestore.FieldPath.documentId(),
        "<=",
        `${normalizedQuery}\uf8ff`,
      )
      .limit(5)
      .get();
    if (!byDocIdPrefix.empty) {
      match = byDocIdPrefix.docs.find((d) => d.id === normalizedQuery)
        ?? byDocIdPrefix.docs[0];
    }
  }

  if (!match) return null;
  const user = match.data() || {};

  // حسابات قديمة بلا آيدي ملكي — نولّد واحداً ونخزنه نهائياً
  // (هذا ما كان يجعل التطبيق يعرض بادئة uid كآيدي وهمي)
  if (user.royalId == null && user.shortId == null) {
    for (let attempt = 0; attempt < 10; attempt++) {
      const candidate = (10000000 + Math.floor(Math.random() * 90000000)).toString();
      const [clashRoyal, clashShort] = await Promise.all([
        db.collection("users").where("royalId", "==", candidate).limit(1).get(),
        db.collection("users").where("shortId", "==", candidate).limit(1).get(),
      ]);
      if (clashRoyal.empty && clashShort.empty) {
        await match.ref.set({
          royalId: candidate,
          shortId: candidate,
          royalIdKey: candidate,
          shortIdKey: candidate,
          royalIdAssignedAt: admin.firestore.FieldValue.serverTimestamp(),
          royalIdAssignmentType: "auto_backfill",
        }, {merge: true});
        user.royalId = candidate;
        user.shortId = candidate;
        break;
      }
    }
  }

  // نُخفي المحظورين فقط — الحسابات غير النشطة تبقى قابلة للعثور
  // (المستخدم قد يكون صديقاً قديماً بحساب موقوف مؤقتاً)
  if (user.isBanned === true || user.banned === true) return null;

  const requesterSnapshot = await db.collection("users").doc(context.auth.uid).get();
  const requesterBlocked = Array.isArray(requesterSnapshot.data()?.blockedUsers)
    ? requesterSnapshot.data()!.blockedUsers as string[]
    : [];
  const targetBlocked = Array.isArray(user.blockedUsers) ? user.blockedUsers : [];
  if (requesterBlocked.includes(match.id) || targetBlocked.includes(context.auth.uid)) return null;

  const profile = buildPublicProfile(match.id, user, context.auth.uid, requesterBlocked);
  // نُرجع الملف حتى لو كان خاصاً — isPrivate يبقى مرفوعاً
  // لتتعامل الواجهة معه (إخفاء المحتوى لا إخفاء الوجود)
  if (profile.isFriend === true) profile.isPrivate = false;

  return {uid: match.id, profile};
});

const PUBLIC_PROFILE_FIELDS = [
  "name", "displayName", "royalId", "shortId", "profilePic", "photo",
  "bio", "country", "gender", "zodiac", "userLevel", "accountLevel",
  "points", "stars", "charm", "contribution", "nobleLevel", "voiceBioUrl",
  "royalXP", "totalExp", "tags", "partners",
  "battleWins", "battleLosses", "voiceRoomWins", "voiceRoomLosses",
  "honoraryTitle", "isOwner", "isAgent", "isVerified", "isPrivate", "isActive",
  "currentFrame", "entryEffect", "profileCover", "chatBubble", "familyId",
  "familyRole", "verificationColor", "activeBadge", "activeTitleId",
  "activeTitleName", "activeTitleImageUrl", "activeVehicleUrl", "activeVehicleType",
  "activeCar",
  "eliteFrameGif", "militaryFrameGif", "animatedProfileGif", "profileDecoGif",
  "currentMicFrame", "currentRoyalSeat", "micAccentColor",
  "isOnline", "lastSeen", "vipRank", "vipExpiryDate", "vipIncognito", "createdAt",
  "privilegeSettings", "privileges",
  "friends", "following", "followers", "profileLikes",
  // إعدادات الخصوصية التفاعلية — آمنة للعرض العام لأنها تقرر سلوكهم هم
  "allowFriendRequests", "allowMessagesFromEveryone",
  "allowMessagesFromFriendsOnly", "allowMessagesFromNoOne",
  "showOnlineStatus", "profileVisibilityPublic", "notificationsFromNonFriends",
];

function buildPublicProfile(
  uid: string,
  user: FirebaseFirestore.DocumentData,
  requesterUid: string,
  requesterBlocked: string[],
): Record<string, unknown> {
  const profile: Record<string, unknown> = {};
  for (const field of PUBLIC_PROFILE_FIELDS) {
    if (user[field] !== undefined) profile[field] = user[field];
  }
  const targetBlocked = Array.isArray(user.blockedUsers) ? user.blockedUsers : [];
  profile.isFriend = Array.isArray(user.friends) && user.friends.includes(requesterUid);
  profile.blockedByMe = requesterBlocked.includes(uid);
  profile.blockedMe = targetBlocked.includes(requesterUid);

  // العمر يُحسب في السيرفر بدل كشف تاريخ الميلاد الكامل للملف العام
  const birthRaw = user.birthDate;
  let birthDate: Date | null = null;
  if (birthRaw instanceof Date) {
    birthDate = birthRaw;
  } else if (birthRaw && typeof birthRaw.toDate === "function") {
    birthDate = birthRaw.toDate();
  } else if (typeof birthRaw === "number") {
    birthDate = new Date(birthRaw);
  } else if (typeof birthRaw === "string") {
    const parsed = new Date(birthRaw);
    birthDate = isNaN(parsed.getTime()) ? null : parsed;
  }
  if (birthDate && !isNaN(birthDate.getTime())) {
    const now = new Date();
    let age = now.getFullYear() - birthDate.getFullYear();
    const monthDiff = now.getMonth() - birthDate.getMonth();
    if (monthDiff < 0 ||
        (monthDiff === 0 && now.getDate() < birthDate.getDate())) {
      age -= 1;
    }
    profile.age = age >= 0 && age < 120 ? age : null;
  }
  return profile;
}

export const getPublicUserProfiles = functions.region("us-central1").https.onCall(async (data, context) => {
  if (!context.auth) {
    throw new functions.https.HttpsError("unauthenticated", "يجب تسجيل الدخول");
  }

  const rawUids = Array.isArray(data?.uids) ? data.uids : (data?.uid ? [data.uid] : []);
  const uids = [...new Set<string>(
    rawUids.filter((u: unknown): u is string => typeof u === "string" && u.trim().length > 0 && u.trim().length <= 128)
      .map((u: string) => u.trim()),
  )].slice(0, 50);
  if (uids.length === 0) {
    throw new functions.https.HttpsError("invalid-argument", "معرفات المستخدمين مطلوبة");
  }

  const db = admin.firestore();
  const requesterSnap = await db.collection("users").doc(context.auth.uid).get();
  const requesterBlocked = Array.isArray(requesterSnap.data()?.blockedUsers)
    ? requesterSnap.data()!.blockedUsers as string[]
    : [];
  const requesterBlockedBy = Array.isArray(requesterSnap.data()?.blockedBy)
    ? requesterSnap.data()!.blockedBy as string[]
    : [];

  const refs = uids.map((u) => db.collection("users").doc(u));
  const snaps = await db.getAll(...refs);
  const profiles: Record<string, Record<string, unknown>> = {};
  for (const snap of snaps) {
    if (!snap.exists) continue;
    const user = snap.data() || {};
    // isActive في هذا التطبيق يمثل حالة الحضور/الاتصال وليس حالة الحساب —
    // لا نستخدمه للفلترة حتى لا تختفي الملفات غير المتصلة
    if (user.isBanned === true || user.banned === true) continue;
    if (requesterBlocked.includes(snap.id) || requesterBlockedBy.includes(snap.id) ||
      (Array.isArray(user.blockedUsers) && user.blockedUsers.includes(context.auth.uid)) ||
      (Array.isArray(user.blockedBy) && user.blockedBy.includes(context.auth.uid))) continue;
    profiles[snap.id] = buildPublicProfile(snap.id, user, context.auth.uid, requesterBlocked);
  }
  return {profiles};
});

// ====== عرض المعرض العام: شارات + مركبات مستخدم آخر ======
export const getPublicUserShowcase = functions.region("us-central1").https.onCall(async (data, context) => {
  if (!context.auth) {
    throw new functions.https.HttpsError("unauthenticated", "يجب تسجيل الدخول");
  }
  const uid = typeof data?.uid === "string" ? data.uid.trim() : "";
  if (!uid || uid.length > 128) {
    throw new functions.https.HttpsError("invalid-argument", "معرف المستخدم مطلوب");
  }

  const db = admin.firestore();
  const [userSnap, badgesSnap, inventorySnap] = await Promise.all([
    db.collection("users").doc(uid).get(),
    // الشارات تُخزَّن في inventory بنوع badge — مجموعة badges الفرعية غير مستخدمة
    db.collection("users").doc(uid).collection("inventory")
      .where("type", "==", "badge").get(),
    db.collection("users").doc(uid).collection("inventory").where("type", "==", "vehicle").get(),
  ]);
  if (!userSnap.exists) {
    throw new functions.https.HttpsError("not-found", "المستخدم غير موجود");
  }
  const user = userSnap.data() || {};
  if (user.isBanned === true || user.banned === true) {
    throw new functions.https.HttpsError("not-found", "المستخدم غير موجود");
  }

  const requesterSnap = await db.collection("users").doc(context.auth.uid).get();
  const requesterBlocked = Array.isArray(requesterSnap.data()?.blockedUsers)
    ? requesterSnap.data()!.blockedUsers as string[]
    : [];
  const requesterBlockedBy = Array.isArray(requesterSnap.data()?.blockedBy)
    ? requesterSnap.data()!.blockedBy as string[]
    : [];
  const targetBlocked = Array.isArray(user.blockedUsers) ? user.blockedUsers : [];
  const targetBlockedBy = Array.isArray(user.blockedBy) ? user.blockedBy : [];
  if (requesterBlocked.includes(uid) || requesterBlockedBy.includes(uid) ||
      targetBlocked.includes(context.auth.uid) || targetBlockedBy.includes(context.auth.uid)) {
    throw new functions.https.HttpsError("permission-denied", "غير مسموح");
  }

  return {
    badges: badgesSnap.docs.map((d) => d.data()),
    vehicles: inventorySnap.docs.map((d) => d.data()),
  };
});

export const getMyBlockedUsers = functions.region("us-central1").https.onCall(async (_data, context) => {
  if (!context.auth) {
    throw new functions.https.HttpsError("unauthenticated", "يجب تسجيل الدخول");
  }

  const db = admin.firestore();
  const userRef = db.collection("users").doc(context.auth.uid);
  const [userSnapshot, blockedDocs] = await Promise.all([
    userRef.get(),
    userRef.collection("blockedUsers").get(),
  ]);
  const blockedIds = new Set<string>(blockedDocs.docs.map((doc) => doc.id));
  const legacyIds = userSnapshot.data()?.blockedUsers;
  if (Array.isArray(legacyIds)) {
    for (const id of legacyIds) {
      if (typeof id === "string" && id.trim()) blockedIds.add(id.trim());
    }
  }

  const users = await Promise.all(
    [...blockedIds].slice(0, 500).map(async (uid) => {
      const snapshot = await db.collection("users").doc(uid).get();
      const data = snapshot.data() || {};
      return {
        uid,
        name: data.name || data.displayName || "مستخدم محذوف",
        royalId: data.royalId || data.shortId || uid.substring(0, 8),
        profilePic: data.profilePic || data.photo || "",
        exists: snapshot.exists,
      };
    }),
  );

  return users;
});

/* ================================
   3️⃣ adminUnbanUser
   ================================ */
export const adminUnbanUser = functions.region("us-central1").https.onCall(async (data, context) => {
  if (!context.auth) throw new functions.https.HttpsError("unauthenticated", "المستخدم غير مسجل");
  const adminUid = context.auth.uid;
  if (!(await isPrivilegedAdmin(adminUid))) {
    throw new functions.https.HttpsError("permission-denied", "ليس لديك صلاحية");
  }
  const {uid} = data;
  if (!uid) throw new functions.https.HttpsError("invalid-argument", "uid مطلوب");
  const db = admin.firestore();
  const banRef = db.collection("banned_accounts").doc(uid);
  const banSnapshot = await banRef.get();
  const batch = db.batch();
  const identifiers = banSnapshot.data()?.identifiers || {};
  for (const [type, value] of Object.entries(identifiers)) {
    batch.delete(db.collection("banned_identifiers").doc(identifierKey(type, value as string)));
  }
  batch.set(banRef, {active: false, unbannedAt: admin.firestore.FieldValue.serverTimestamp()}, {merge: true});
  batch.set(db.collection("users").doc(uid), {banned: false, isBanned: false, unbannedAt: admin.firestore.FieldValue.serverTimestamp()}, {merge: true});
  await batch.commit();
  await admin.auth().updateUser(uid, {disabled: false});
  await notifyUser(uid, {
    title: "إجراء إداري من الديوان الملكي ✅",
    body: "تم فك الحظر عن حسابك من قبل الديوان الملكي. يمكنك تسجيل الدخول بشكل طبيعي الآن.",
    type: "system",
  });
  return {success: true, message: "تم فك الحظر"};
});

/* ================================
   4️⃣ adminDeleteUser
   ================================ */
export const adminDeleteUser = functions.region("us-central1").https.onCall(async (data, context) => {
  if (!context.auth) throw new functions.https.HttpsError("unauthenticated", "المستخدم غير مسجل");
  const adminUid = context.auth.uid;
  if (!(await isPrivilegedAdmin(adminUid))) {
    throw new functions.https.HttpsError("permission-denied", "ليس لديك صلاحية");
  }
  const uid = typeof data?.uid === "string" ? data.uid.trim() : "";
  if (!uid) throw new functions.https.HttpsError("invalid-argument", "uid مطلوب");
  if (uid === adminUid) {
    throw new functions.https.HttpsError("failed-precondition", "لا يمكن حذف حسابك من هذه الشاشة");
  }
  
  try {
    await purgeUser(uid);
  } catch (error: any) {
    console.error("adminDeleteUser cleanup failed", {uid, error});
    throw new functions.https.HttpsError(
      "internal",
      `فشل تنظيف بيانات المستخدم: ${error?.message || "خطأ غير معروف"}`,
    );
  }
  await admin.firestore().collection("admin_logs").add({
    type: "permanent_deletion",
    adminId: adminUid,
    targetUserId: uid,
    timestamp: admin.firestore.FieldValue.serverTimestamp(),
  });
  return {success: true, message: "تم حذف الحساب وبياناته بالكامل"};
});

// تصدير وظائف الستوري
export {onStoryDelete, onNotificationCreate} from "./storyFunctions";

// ============================================================
// توحيد الحسابات — البحث عن حساب موجود وربط طرق الدخول
// (العميل لا يستطيع قراءة users/account_linking لمستخدمين آخرين)
// ============================================================

async function findAccountByContact(
  db: admin.firestore.Firestore,
  email?: string,
  phoneNumber?: string,
  providerId?: string,
): Promise<{found: boolean; uid: string | null; isFake: boolean}> {
  const normEmail = typeof email === "string" ? email.toLowerCase().trim() : "";
  const rawEmail = typeof email === "string" ? email.trim() : "";
  const normPhone = typeof phoneNumber === "string"
    ? phoneNumber.replace(/[\s\-\(\)]/g, "")
    : "";
  const result = {found: false, uid: null as string | null, isFake: false};

  // القائمة السوداء
  if (normEmail) {
    const bl = await db.collection("blacklist")
      .where("email", "==", normEmail).limit(1).get();
    if (!bl.empty) result.isFake = true;
  }
  if (!result.isFake && normPhone) {
    const bl = await db.collection("blacklist")
      .where("phoneNumber", "==", normPhone).limit(1).get();
    if (!bl.empty) result.isFake = true;
  }

  const emailsToTry = [...new Set([normEmail, rawEmail].filter(Boolean))];
  for (const em of emailsToTry) {
    if (result.found) break;
    const byUser = await db.collection("users")
      .where("email", "==", em).limit(1).get();
    if (!byUser.empty) {
      result.found = true;
      result.uid = byUser.docs[0].id;
      break;
    }
    const byLink = await db.collection("account_linking")
      .where("email", "==", em).limit(1).get();
    if (!byLink.empty) {
      const pu = byLink.docs[0].data()?.primaryUid;
      if (typeof pu === "string" && pu) {
        result.found = true;
        result.uid = pu;
        break;
      }
    }
  }

  if (!result.found && normPhone) {
    const byUser = await db.collection("users")
      .where("phoneNumber", "==", normPhone).limit(1).get();
    if (!byUser.empty) {
      result.found = true;
      result.uid = byUser.docs[0].id;
    } else {
      const byLink = await db.collection("account_linking")
        .where("phoneNumber", "==", normPhone).limit(1).get();
      if (!byLink.empty) {
        const pu = byLink.docs[0].data()?.primaryUid;
        if (typeof pu === "string" && pu) {
          result.found = true;
          result.uid = pu;
        }
      }
    }
  }

  if (!result.found && providerId) {
    const byProvider = await db.collection("account_linking")
      .where("providerIds", "array-contains", providerId)
      .limit(1).get();
    if (!byProvider.empty) {
      const pu = byProvider.docs[0].data()?.primaryUid;
      if (typeof pu === "string" && pu) {
        result.found = true;
        result.uid = pu;
      }
    }
  }

  return result;
}

/// بحث عن حساب موحد — يعمل قبل تسجيل الدخول (لمنع التكرار) وبعده
export const findUnifiedAccount = functions.region("us-central1").https.onCall(
  async (data) => {
    const {email, phoneNumber, providerId} = data ?? {};
    if (!email && !phoneNumber && !providerId) {
      return {found: false, primaryUid: null, isFake: false};
    }
    const db = admin.firestore();
    const r = await findAccountByContact(db, email, phoneNumber, providerId);
    return {found: r.found, primaryUid: r.uid, isFake: r.isFake};
  },
);

/// ربط طريقة دخول بالحساب الموحد — يستدعيه العميل بعد تسجيل الدخول
export const linkAuthProviderAccount = functions.region("us-central1").https.onCall(
  async (data, context) => {
    if (!context.auth) {
      throw new functions.https.HttpsError("unauthenticated", "يجب تسجيل الدخول");
    }
    const currentUid = context.auth.uid;
    const {
      email, phoneNumber, providerId, providerType, providerDetails, primaryUid: forcedPrimary,
    } = data ?? {};
    const provider = typeof providerType === "string" && providerType
      ? providerType : "unknown";
    const db = admin.firestore();

    // تحديد الحساب الأساسي: المُمرَّر أو الموجود أو الحالي
    let primaryUid = typeof forcedPrimary === "string" && forcedPrimary
      ? forcedPrimary : null;
    if (!primaryUid) {
      const r = await findAccountByContact(db, email, phoneNumber, providerId);
      if (r.isFake) {
        throw new functions.https.HttpsError("permission-denied", "الحساب محظور");
      }
      primaryUid = (r.found && r.uid && r.uid !== currentUid) ? r.uid : currentUid;
    }
    if (primaryUid === currentUid) {
      // المستخدم هو الأساسي — لا حاجة لتعليم الربط
    }

    const normEmail = typeof email === "string" ? email.toLowerCase().trim() : "";
    const normPhone = typeof phoneNumber === "string"
      ? phoneNumber.replace(/[\s\-\(\)]/g, "") : "";

    // upsert account_linking/{primaryUid}
    const linkingRef = db.collection("account_linking").doc(primaryUid);
    const linkingDoc = await linkingRef.get();
    const linkingData: Record<string, unknown> = {
      primaryUid,
      updatedAt: admin.firestore.FieldValue.serverTimestamp(),
    };
    const providers: string[] = [];
    const providerIds: string[] = [];
    let existingEmail = "";
    let existingPhone = "";
    const detailsMap: Record<string, unknown> = {};
    if (linkingDoc.exists) {
      const ed = linkingDoc.data() || {};
      if (Array.isArray(ed.providers)) providers.push(...ed.providers);
      if (Array.isArray(ed.providerIds)) providerIds.push(...ed.providerIds);
      existingEmail = typeof ed.email === "string" ? ed.email : "";
      existingPhone = typeof ed.phoneNumber === "string" ? ed.phoneNumber : "";
      if (ed.providerDetails && typeof ed.providerDetails === "object") {
        Object.assign(detailsMap, ed.providerDetails);
      }
    }
    if (!providers.includes(provider)) providers.push(provider);
    if (providerId && !providerIds.includes(providerId)) providerIds.push(providerId);
    linkingData.providers = providers;
    linkingData.providerIds = providerIds;
    linkingData.email = existingEmail || normEmail;
    linkingData.phoneNumber = existingPhone || normPhone;
    if (providerDetails && typeof providerDetails === "object") {
      detailsMap[provider] = {
        ...(detailsMap[provider] && typeof detailsMap[provider] === "object"
          ? detailsMap[provider] as Record<string, unknown> : {}),
        ...providerDetails,
      };
    }
    linkingData.providerDetails = detailsMap;
    if (!linkingDoc.exists) {
      linkingData.createdAt = admin.firestore.FieldValue.serverTimestamp();
    }
    await linkingRef.set(linkingData, {merge: true});

    // تحديث وثيقة المستخدم الأساسي ببيانات الدخول
    const primaryRef = db.collection("users").doc(primaryUid);
    const primarySnap = await primaryRef.get();
    if (primarySnap.exists) {
      const ud = primarySnap.data() || {};
      const authProviders: string[] = Array.isArray(ud.authProviders)
        ? [...ud.authProviders] : [];
      const userUpdates: Record<string, unknown> = {
        authProvider: provider,
        lastAuthProvider: provider,
        lastAuthAt: admin.firestore.FieldValue.serverTimestamp(),
      };
      if (!authProviders.includes(provider)) {
        authProviders.push(provider);
        userUpdates.authProviders = authProviders;
      }
      if (normEmail && !ud.email) userUpdates.email = normEmail;
      if (normPhone && !ud.phoneNumber) userUpdates.phoneNumber = normPhone;
      await primaryRef.update(userUpdates);
    }

    // إذا كان المستخدم الحالي حساباً ثانوياً — علّمه كمربوط
    if (primaryUid !== currentUid) {
      await db.collection("users").doc(currentUid).set({
        primaryAccountId: primaryUid,
        isPrimaryAccount: false,
        updatedAt: admin.firestore.FieldValue.serverTimestamp(),
      }, {merge: true});
    }

    return {
      success: true,
      primaryUid,
      linked: primaryUid !== currentUid,
    };
  },
);

/// معلومات ربط الحساب — للعرض في الإعدادات/الأدمن
export const getLinkedAuthProvidersAccount = functions.region("us-central1").https.onCall(
  async (data, context) => {
    if (!context.auth) {
      throw new functions.https.HttpsError("unauthenticated", "يجب تسجيل الدخول");
    }
    const targetUid = typeof data?.uid === "string" && data.uid
      ? data.uid : context.auth.uid;
    if (targetUid !== context.auth.uid) {
      const requester = await admin.firestore()
        .collection("users").doc(context.auth.uid).get();
      const rd = requester.data() || {};
      const isAdmin = rd.isOwner === true || rd.isAdmin === true || rd.role === "admin";
      if (!isAdmin) {
        throw new functions.https.HttpsError("permission-denied", "غير مصرح");
      }
    }
    const snap = await admin.firestore()
      .collection("account_linking").doc(targetUid).get();
    return {success: true, data: snap.exists ? snap.data() : null};
  },
);

/// حل رموز @ والإشارات — royalId أو الاسم → uid + بيانات عامة
/// تُستخدم في إشعارات المنشن وفتح بروفايل المُشار إليه
export const resolveSocialMentions = functions.region("us-central1").https.onCall(
  async (data, context) => {
    if (!context.auth) {
      throw new functions.https.HttpsError("unauthenticated", "يجب تسجيل الدخول");
    }
    const raw: unknown[] = Array.isArray(data?.tokens) ? data.tokens : [];
    const tokens: string[] = [...new Set<string>(
      raw.map((t) => String(t ?? "").trim())
        .filter((t) => t.length > 0 && t.length <= 64)
    )].slice(0, 10);
    if (tokens.length === 0) return {resolved: {}};

    const db = admin.firestore();
    const resolved: Record<string, {uid: string; name: string; profilePic: string}> = {};
    await Promise.all(tokens.map(async (token) => {
      try {
        const key = royalIdKey(token);
        let snap = await db.collection("users")
          .where("royalIdKey", "==", key).limit(1).get();
        if (snap.empty) {
          snap = await db.collection("users")
            .where("name", "==", token).limit(1).get();
        }
        if (snap.empty) {
          snap = await db.collection("users")
            .where("displayName", "==", token).limit(1).get();
        }
        if (snap.empty) {
          const spaced = token.replace(/_/g, " ");
          if (spaced !== token) {
            snap = await db.collection("users")
              .where("name", "==", spaced).limit(1).get();
            if (snap.empty) {
              snap = await db.collection("users")
                .where("displayName", "==", spaced).limit(1).get();
            }
          }
        }
        if (snap.empty) {
          snap = await db.collection("users")
            .where("royalId", "==", token).limit(1).get();
        }
        if (snap.empty) {
          snap = await db.collection("users")
            .where("shortId", "==", token).limit(1).get();
        }
        if (snap.empty) {
          snap = await db.collection("users")
            .where("shortIdKey", "==", key).limit(1).get();
        }
        if (!snap.empty) {
          const d = snap.docs[0].data() || {};
          resolved[token] = {
            uid: snap.docs[0].id,
            name: d.name?.toString() || token,
            profilePic: (d.profilePic || d.profile_pic || "").toString(),
          };
        }
      } catch (_) {}
    }));
    return {resolved};
  },
);

// --- Backfill: ملء حقل hashtags للمنشورات والريلزات القديمة ---
// يُستدعى مرة واحدة عبر HTTPS مع مفتاح سري، ثم يمكن حذفه
const HASHTAG_TOKEN_RE = /([#@])([A-Za-z0-9_ء-ي٠-٩\u0750-\u077F\uFB50-\uFDFF\uFE70-\uFEFF]+)/g;
const HASHTAG_TRAILING_RE = /[.,!?:;،؛]+$/;

function extractHashtagsFromText(text: string): string[] {
  const tags: string[] = [];
  const seen = new Set<string>();
  HASHTAG_TOKEN_RE.lastIndex = 0;
  let m: RegExpExecArray | null;
  while ((m = HASHTAG_TOKEN_RE.exec(text)) !== null) {
    if (m[1] !== "#") continue;
    const tag = m[2].replace(HASHTAG_TRAILING_RE, "").toLowerCase();
    if (tag && !seen.has(tag)) {
      seen.add(tag);
      tags.push(tag);
    }
  }
  return tags;
}

export const backfillSocialHashtags = functions
  .region("us-central1")
  .https.onRequest(async (req, res) => {
    const secret = "rd-bf-" + crypto.createHash("sha256")
      .update("royaldoor-hashtag-backfill-2026").digest("hex").slice(0, 24);
    if (req.query.key !== secret && req.headers["x-backfill-key"] !== secret) {
      res.status(403).send("forbidden");
      return;
    }
    const db = admin.firestore();
    const stats: Record<string, number> = {};

    for (const coll of ["posts", "reels"]) {
      const snap = await db.collection(coll).get();
      let batch = db.batch();
      let pending = 0;
      let updated = 0;
      for (const doc of snap.docs) {
        const data = doc.data() || {};
        const text = coll === "posts"
          ? (data.content || "")
          : (data.caption || data.description || data.text || "");
        const tags = extractHashtagsFromText(String(text));
        const existing = Array.isArray(data.hashtags) ? data.hashtags : null;
        const same = existing &&
          existing.length === tags.length &&
          tags.every((t) => existing.includes(t));
        if (same) continue;
        batch.update(doc.ref, {hashtags: tags});
        pending++;
        updated++;
        if (pending === 400) {
          await batch.commit();
          batch = db.batch();
          pending = 0;
        }
      }
      if (pending > 0) await batch.commit();
      stats[coll] = {scanned: snap.size, updated} as any;
    }
    res.status(200).json(stats);
  });

// ====== تعبئة visibleTo للمحتوى غير العام القديم ======
// المحتوى المنشور قبل نظام visibleTo لا يملك الحقل، فلا يستطيع الأصدقاء
// رؤيته عبر الاستعلامات (القواعد لا تستطيع إثبات canViewUserContent في list).
// هذه الدالة تزرع visibleTo = قائمة أصدقاء الكاتب على كل منشور/ريلز
// خصوصيته ليست public وvisibleTo غير موجود.
export const backfillContentVisibleTo = functions
  .region("us-central1")
  .https.onRequest(async (req, res) => {
    const secret = "rd-bf-" + crypto.createHash("sha256")
      .update("royaldoor-visibleto-backfill-2026").digest("hex").slice(0, 24);
    if (req.query.key !== secret && req.headers["x-backfill-key"] !== secret) {
      res.status(403).send("forbidden");
      return;
    }
    const db = admin.firestore();
    const stats: Record<string, unknown> = {};
    const authorCache = new Map<string, string[]>();

    async function friendsOf(authorId: string): Promise<string[]> {
      if (!authorId) return [];
      if (authorCache.has(authorId)) return authorCache.get(authorId)!;
      let friends: string[] = [];
      try {
        const snap = await db.collection("users").doc(authorId).get();
        const raw = snap.data()?.friends;
        if (Array.isArray(raw)) {
          friends = [...new Set(raw.filter((f): f is string => typeof f === "string" && f.length > 0))].slice(0, 500);
        }
      } catch (_) {}
      authorCache.set(authorId, friends);
      return friends;
    }

    for (const coll of ["posts", "reels"]) {
      const snap = await db.collection(coll).get();
      let batch = db.batch();
      let pending = 0;
      let updated = 0;
      let skipped = 0;
      for (const doc of snap.docs) {
        const data = doc.data() || {};
        const privacy = data.privacy;
        if (typeof privacy !== "string" || privacy === "public") { skipped++; continue; }
        if (Array.isArray(data.visibleTo) && data.visibleTo.length > 0) { skipped++; continue; }
        const authorId = typeof data.authorId === "string" ? data.authorId : "";
        const visibleTo = await friendsOf(authorId);
        // حتى لو كانت القائمة فارغة نزرع [] — القواعد تقبل الاستعلام وتعيد فارغاً
        batch.update(doc.ref, {visibleTo});
        pending++;
        updated++;
        if (pending === 400) {
          await batch.commit();
          batch = db.batch();
          pending = 0;
        }
      }
      if (pending > 0) await batch.commit();
      stats[coll] = {scanned: snap.size, updated, skipped} as any;
    }
    res.status(200).json(stats);
  });

import * as admin from "firebase-admin";
import * as functions from "firebase-functions";

const REGION = "us-central1";
const DELETE_BATCH_SIZE = 400;

type FirestoreDocument = admin.firestore.QueryDocumentSnapshot;

async function deleteDocuments(
  db: admin.firestore.Firestore,
  documents: FirestoreDocument[],
): Promise<number> {
  for (let offset = 0; offset < documents.length; offset += DELETE_BATCH_SIZE) {
    const batch = db.batch();
    for (const document of documents.slice(offset, offset + DELETE_BATCH_SIZE)) {
      batch.delete(document.ref);
    }
    await batch.commit();
  }
  return documents.length;
}

function hasSender(data: Record<string, unknown>, senderUid: string): boolean {
  const nested = data.data && typeof data.data === "object"
    ? data.data as Record<string, unknown>
    : {};
  return [data.senderId, data.senderUid, data.from, data.fromUid, data.actorId,
    nested.senderId, nested.from, nested.actorId].includes(senderUid);
}

async function removePairNotifications(
  db: admin.firestore.Firestore,
  recipientUid: string,
  senderUid: string,
): Promise<number> {
  const collections = [
    db.collection("notifications").doc(recipientUid).collection("items"),
    db.collection("users").doc(recipientUid).collection("notifications"),
  ];
  const documents = new Map<string, FirestoreDocument>();
  for (const collection of collections) {
    const snapshot = await collection.get();
    for (const document of snapshot.docs) {
      if (hasSender(document.data(), senderUid)) {
        documents.set(document.ref.path, document);
      }
    }
  }

  const rootQueries = [
    db.collection("notifications").where("to", "==", recipientUid),
    db.collection("notifications").where("userId", "==", recipientUid),
    db.collection("notifications").where("recipientId", "==", recipientUid),
  ];
  for (const query of rootQueries) {
    const snapshot = await query.get();
    for (const document of snapshot.docs) {
      if (hasSender(document.data(), senderUid)) {
        documents.set(document.ref.path, document);
      }
    }
  }
  return deleteDocuments(db, [...documents.values()]);
}

async function removeFriendRequests(
  db: admin.firestore.Firestore,
  firstUid: string,
  secondUid: string,
): Promise<number> {
  const documents = new Map<string, FirestoreDocument>();
  for (const collectionName of ["friendRequests", "friend_requests"]) {
    const collection = db.collection(collectionName);
    for (const [senderUid, receiverUid] of [
      [firstUid, secondUid],
      [secondUid, firstUid],
    ]) {
      for (const [senderField, receiverField] of [
        ["senderId", "receiverId"],
        ["fromUserId", "toUserId"],
      ]) {
        const snapshot = await collection
          .where(senderField, "==", senderUid)
          .where(receiverField, "==", receiverUid)
          .get();
        for (const document of snapshot.docs) {
          documents.set(document.ref.path, document);
        }
      }
    }
  }
  return deleteDocuments(db, [...documents.values()]);
}

async function removeGameInvites(
  db: admin.firestore.Firestore,
  firstUid: string,
  secondUid: string,
): Promise<number> {
  const documents = new Map<string, FirestoreDocument>();
  const collection = db.collection("gameInvites");
  for (const [senderUid, receiverUid] of [
    [firstUid, secondUid],
    [secondUid, firstUid],
  ]) {
    const snapshot = await collection
      .where("senderId", "==", senderUid)
      .where("receiverId", "==", receiverUid)
      .get();
    for (const document of snapshot.docs) {
      documents.set(document.ref.path, document);
    }
  }
  return deleteDocuments(db, [...documents.values()]);
}

async function removeDirectChats(
  db: admin.firestore.Firestore,
  firstUid: string,
  secondUid: string,
): Promise<number> {
  const rooms = new Map<string, FirestoreDocument>();
  for (const collectionName of ["chatRooms", "chats"]) {
    for (const field of ["participants", "participantIds"]) {
      const snapshot = await db.collection(collectionName)
        .where(field, "array-contains", firstUid)
        .get();
      for (const room of snapshot.docs) rooms.set(room.ref.path, room);
    }
  }

  let deletedMessages = 0;
  for (const room of rooms.values()) {
    const data = room.data();
    const participants = Array.isArray(data.participants)
      ? data.participants as string[]
      : Array.isArray(data.participantIds)
        ? data.participantIds as string[]
      : [];
    if (data.isGroup === true || participants.length !== 2 ||
        !participants.includes(secondUid)) {
      continue;
    }
    const messages = await room.ref.collection("messages").get();
    deletedMessages += await deleteDocuments(db, messages.docs);
    await room.ref.delete();
  }

  const messageDocs = new Map<string, FirestoreDocument>();
  for (const [senderUid, receiverUid] of [
    [firstUid, secondUid],
    [secondUid, firstUid],
  ]) {
    for (const [senderField, receiverField] of [
      ["senderId", "receiverId"],
      ["fromUserId", "toUserId"],
    ]) {
      const snapshot = await db.collection("messages")
        .where(senderField, "==", senderUid)
        .where(receiverField, "==", receiverUid)
        .get();
      for (const message of snapshot.docs) messageDocs.set(message.ref.path, message);
    }
  }
  deletedMessages += await deleteDocuments(db, [...messageDocs.values()]);

  for (const [collectionName, firstField, secondField] of [
    ["conversations", "senderId", "receiverId"],
    ["conversations", "fromUserId", "toUserId"],
  ]) {
    for (const [firstValue, secondValue] of [
      [firstUid, secondUid],
      [secondUid, firstUid],
    ]) {
      const snapshot = await db.collection(collectionName)
        .where(firstField, "==", firstValue)
        .where(secondField, "==", secondValue)
        .get();
      await deleteDocuments(db, snapshot.docs);
    }
  }
  return deletedMessages;
}

async function removePairVisitors(
  db: admin.firestore.Firestore,
  firstUid: string,
  secondUid: string,
): Promise<number> {
  const refs = [
    db.collection("users").doc(firstUid).collection("visitors").doc(secondUid),
    db.collection("users").doc(secondUid).collection("visitors").doc(firstUid),
  ];
  const batch = db.batch();
  for (const ref of refs) batch.delete(ref);
  await batch.commit();
  return refs.length;
}

async function removeFollowIndexes(
  db: admin.firestore.Firestore,
  firstUid: string,
  secondUid: string,
): Promise<void> {
  const paths = [
    `followers/${firstUid}/items/${secondUid}`,
    `follows/${secondUid}/items/${firstUid}`,
    `followers/${secondUid}/items/${firstUid}`,
    `follows/${firstUid}/items/${secondUid}`,
  ];
  const refs = paths.map((path) => db.doc(path));
  const snapshots = await db.getAll(...refs);
  const batch = db.batch();
  const decrements = new Map<string, number>();
  snapshots.forEach((snapshot, index) => {
    if (!snapshot.exists) return;
    batch.delete(snapshot.ref);
    const parentPath = refs[index].parent.parent?.path;
    if (parentPath) decrements.set(parentPath, (decrements.get(parentPath) || 0) + 1);
  });
  for (const [parentPath, amount] of decrements) {
    const parent = db.doc(parentPath);
    const snapshot = await parent.get();
    if (!snapshot.exists) continue;
    const count = Number(snapshot.get("count") || 0);
    batch.set(parent, {count: Math.max(0, count - amount)}, {merge: true});
  }
  await batch.commit();
}

export const manageUserBlock = functions.region(REGION).https.onCall(
  async (data: {targetUid?: unknown; blocked?: unknown}, context) => {
    const actorUid = context.auth?.uid;
    if (!actorUid) {
      throw new functions.https.HttpsError("unauthenticated", "يجب تسجيل الدخول");
    }
    const targetUid = typeof data?.targetUid === "string" ? data.targetUid.trim() : "";
    if (!targetUid || targetUid.length > 128 || targetUid === actorUid ||
        typeof data?.blocked !== "boolean") {
      throw new functions.https.HttpsError("invalid-argument", "بيانات الحظر غير صالحة");
    }

    const db = admin.firestore();
    const actorRef = db.collection("users").doc(actorUid);
    const targetRef = db.collection("users").doc(targetUid);
    const blockRef = actorRef.collection("blockedUsers").doc(targetUid);
    await db.runTransaction(async (transaction) => {
      const [actor, target] = await Promise.all([
        transaction.get(actorRef),
        transaction.get(targetRef),
      ]);
      if (!actor.exists || !target.exists) {
        throw new functions.https.HttpsError("not-found", "المستخدم غير موجود");
      }
      if (data.blocked) {
        transaction.set(blockRef, {blockedAt: admin.firestore.FieldValue.serverTimestamp()});
        transaction.update(actorRef, {
          blockedUsers: admin.firestore.FieldValue.arrayUnion(targetUid),
          following: admin.firestore.FieldValue.arrayRemove(targetUid),
          followers: admin.firestore.FieldValue.arrayRemove(targetUid),
          friends: admin.firestore.FieldValue.arrayRemove(targetUid),
          profileLikes: admin.firestore.FieldValue.arrayRemove(targetUid),
          likedProfiles: admin.firestore.FieldValue.arrayRemove(targetUid),
        });
        transaction.update(targetRef, {
          blockedBy: admin.firestore.FieldValue.arrayUnion(actorUid),
          following: admin.firestore.FieldValue.arrayRemove(actorUid),
          followers: admin.firestore.FieldValue.arrayRemove(actorUid),
          friends: admin.firestore.FieldValue.arrayRemove(actorUid),
          profileLikes: admin.firestore.FieldValue.arrayRemove(actorUid),
          likedProfiles: admin.firestore.FieldValue.arrayRemove(actorUid),
        });
      } else {
        transaction.delete(blockRef);
        transaction.update(actorRef, {
          blockedUsers: admin.firestore.FieldValue.arrayRemove(targetUid),
        });
        transaction.update(targetRef, {
          blockedBy: admin.firestore.FieldValue.arrayRemove(actorUid),
        });
      }
    });

    if (!data.blocked) return {blocked: false};

    const cleanupResults = await Promise.allSettled([
      removeFriendRequests(db, actorUid, targetUid),
      removeGameInvites(db, actorUid, targetUid),
      removeDirectChats(db, actorUid, targetUid),
      removeFollowIndexes(db, actorUid, targetUid),
      removePairVisitors(db, actorUid, targetUid),
      removePairNotifications(db, actorUid, targetUid),
      removePairNotifications(db, targetUid, actorUid),
    ]);
    const failures = cleanupResults.filter((result) => result.status === "rejected");
    if (failures.length > 0) {
      console.error("Block cleanup had partial failures", {
        actorUid,
        targetUid,
        failures: failures.map((result) => result.status === "rejected"
          ? String(result.reason)
          : ""),
      });
    }
    const messages = cleanupResults[2].status === "fulfilled"
      ? cleanupResults[2].value
      : 0;
    const requests = cleanupResults[0].status === "fulfilled"
      ? cleanupResults[0].value
      : 0;
    const notifications = cleanupResults.slice(5).reduce((total, result) =>
      total + (result.status === "fulfilled" && typeof result.value === "number"
        ? result.value
        : 0), 0);
    return {blocked: true, deletedMessages: messages, deletedFriendRequests: requests,
      deletedNotifications: notifications, cleanupIncomplete: failures.length > 0};
  },
);

/**
 * حظر تلقائي: عندما يحاول مرسل غير مرغوب فيه مراسلة مستخدم مفعّل
 * لديه "الحظر التلقائي" (autoBlockEnabled) ولا تسمح له إعدادات
 * الخصوصية بالمراسلة، نحظره نيابة عن المستهدف.
 * يُستدعى من العميل عند رفض الإرسال — لا يحظر الأصدقاء أو المسموح لهم.
 */
export const maybeAutoBlockSender = functions.region(REGION).https.onCall(
  async (data: {targetUid?: unknown}, context) => {
    const actorUid = context.auth?.uid;
    if (!actorUid) {
      throw new functions.https.HttpsError("unauthenticated", "يجب تسجيل الدخول");
    }
    const targetUid = typeof data?.targetUid === "string" ? data.targetUid.trim() : "";
    if (!targetUid || targetUid.length > 128 || targetUid === actorUid) {
      throw new functions.https.HttpsError("invalid-argument", "معرّف المستخدم غير صالح");
    }

    const db = admin.firestore();
    const targetRef = db.collection("users").doc(targetUid);
    const actorRef = db.collection("users").doc(actorUid);
    const targetSnap = await targetRef.get();
    if (!targetSnap.exists) return {autoBlocked: false};
    const target = targetSnap.data()!;

    if (target.autoBlockEnabled !== true) return {autoBlocked: false};

    const friends = Array.isArray(target.friends)
      ? target.friends.filter((v): v is string => typeof v === "string")
      : [];
    // لا نحظر الأصدقاء أبداً
    if (friends.includes(actorUid)) return {autoBlocked: false};

    const allowEveryone = target.allowMessagesFromEveryone ?? true;
    const allowFriendsOnly = target.allowMessagesFromFriendsOnly ?? false;
    const allowNoOne = target.allowMessagesFromNoOne ?? false;
    const permitted = allowNoOne
      ? false
      : allowEveryone
        ? true
        : allowFriendsOnly && friends.includes(actorUid);
    // المرسل مسموح له — لا حظر
    if (permitted) return {autoBlocked: false};

    const blockRef = targetRef.collection("blockedUsers").doc(actorUid);
    await db.runTransaction(async (transaction) => {
      transaction.set(blockRef, {
        blockedAt: admin.firestore.FieldValue.serverTimestamp(),
        auto: true,
      });
      transaction.update(targetRef, {
        blockedUsers: admin.firestore.FieldValue.arrayUnion(actorUid),
        following: admin.firestore.FieldValue.arrayRemove(actorUid),
        followers: admin.firestore.FieldValue.arrayRemove(actorUid),
        friends: admin.firestore.FieldValue.arrayRemove(actorUid),
        profileLikes: admin.firestore.FieldValue.arrayRemove(actorUid),
        likedProfiles: admin.firestore.FieldValue.arrayRemove(actorUid),
      });
      transaction.update(actorRef, {
        blockedBy: admin.firestore.FieldValue.arrayUnion(targetUid),
        following: admin.firestore.FieldValue.arrayRemove(targetUid),
        followers: admin.firestore.FieldValue.arrayRemove(targetUid),
        friends: admin.firestore.FieldValue.arrayRemove(targetUid),
        profileLikes: admin.firestore.FieldValue.arrayRemove(targetUid),
        likedProfiles: admin.firestore.FieldValue.arrayRemove(targetUid),
      });
    });
    return {autoBlocked: true};
  },
);

export const getBlockExclusionUids = functions.region(REGION).https.onCall(
  async (_data, context) => {
    const uid = context.auth?.uid;
    if (!uid) {
      throw new functions.https.HttpsError("unauthenticated", "يجب تسجيل الدخول");
    }
    const db = admin.firestore();
    const [blockedByMe, blockedMe] = await Promise.all([
      db.collection("users").doc(uid).get(),
      db.collection("users").where("blockedUsers", "array-contains", uid).get(),
    ]);
    const outgoing = blockedByMe.data()?.blockedUsers;
    const incoming = blockedByMe.data()?.blockedBy;
    return {
      uids: [...new Set([
        ...(Array.isArray(outgoing) ? outgoing.filter((value): value is string =>
          typeof value === "string") : []),
        ...(Array.isArray(incoming) ? incoming.filter((value): value is string =>
          typeof value === "string") : []),
        ...blockedMe.docs.map((document) => document.id),
      ])].filter((blockedUid) => blockedUid !== uid),
    };
  },
);

export const setUserFollow = functions.region(REGION).https.onCall(
  async (data: {targetUid?: unknown; following?: unknown}, context) => {
    const actorUid = context.auth?.uid;
    const targetUid = typeof data?.targetUid === "string" ? data.targetUid.trim() : "";
    if (!actorUid) {
      throw new functions.https.HttpsError("unauthenticated", "يجب تسجيل الدخول");
    }
    if (!targetUid || targetUid.length > 128 || targetUid === actorUid ||
        typeof data?.following !== "boolean") {
      throw new functions.https.HttpsError("invalid-argument", "بيانات المتابعة غير صالحة");
    }

    const db = admin.firestore();
    const actorRef = db.collection("users").doc(actorUid);
    const targetRef = db.collection("users").doc(targetUid);
    const followerItemRef = db.collection("followers").doc(targetUid)
      .collection("items").doc(actorUid);
    const followingItemRef = db.collection("follows").doc(actorUid)
      .collection("items").doc(targetUid);
    const actorBlockRef = actorRef.collection("blockedUsers").doc(targetUid);
    const targetBlockRef = targetRef.collection("blockedUsers").doc(actorUid);

    await db.runTransaction(async (transaction) => {
      const [actor, target, actorBlock, targetBlock, followerItem, followingItem,
        followersDoc, followsDoc] = await Promise.all([
        transaction.get(actorRef),
        transaction.get(targetRef),
        transaction.get(actorBlockRef),
        transaction.get(targetBlockRef),
        transaction.get(followerItemRef),
        transaction.get(followingItemRef),
        transaction.get(followerItemRef.parent.parent!),
        transaction.get(followingItemRef.parent.parent!),
      ]);
      if (!actor.exists || !target.exists) {
        throw new functions.https.HttpsError("not-found", "المستخدم غير موجود");
      }
      const actorBlocks: string[] = actor.data()?.blockedUsers || [];
      const targetBlocks: string[] = target.data()?.blockedUsers || [];
      if (data.following && (actorBlocks.includes(targetUid) ||
          targetBlocks.includes(actorUid) || actorBlock.exists || targetBlock.exists)) {
        throw new functions.https.HttpsError("failed-precondition", "لا يمكن المتابعة بسبب الحظر");
      }

      if (data.following) {
        transaction.update(actorRef, {
          following: admin.firestore.FieldValue.arrayUnion(targetUid),
        });
        transaction.update(targetRef, {
          followers: admin.firestore.FieldValue.arrayUnion(actorUid),
        });
        if (!followerItem.exists) {
          transaction.set(followerItemRef, {
            uid: actorUid,
            timestamp: admin.firestore.FieldValue.serverTimestamp(),
          });
          const count = Number(followersDoc.get("count") || 0);
          transaction.set(followerItemRef.parent.parent!, {count: count + 1}, {merge: true});
        }
        if (!followingItem.exists) {
          transaction.set(followingItemRef, {
            uid: targetUid,
            timestamp: admin.firestore.FieldValue.serverTimestamp(),
          });
          const count = Number(followsDoc.get("count") || 0);
          transaction.set(followingItemRef.parent.parent!, {count: count + 1}, {merge: true});
        }
      } else {
        transaction.update(actorRef, {
          following: admin.firestore.FieldValue.arrayRemove(targetUid),
        });
        transaction.update(targetRef, {
          followers: admin.firestore.FieldValue.arrayRemove(actorUid),
        });
        if (followerItem.exists) {
          transaction.delete(followerItemRef);
          const count = Number(followersDoc.get("count") || 0);
          transaction.set(followerItemRef.parent.parent!, {count: Math.max(0, count - 1)}, {merge: true});
        }
        if (followingItem.exists) {
          transaction.delete(followingItemRef);
          const count = Number(followsDoc.get("count") || 0);
          transaction.set(followingItemRef.parent.parent!, {count: Math.max(0, count - 1)}, {merge: true});
        }
      }
    });
    return {following: data.following};
  },
);

export const manageFriendship = functions.region(REGION).https.onCall(
  async (data: {action?: unknown; requestId?: unknown; targetUid?: unknown}, context) => {
    const actorUid = context.auth?.uid;
    if (!actorUid) {
      throw new functions.https.HttpsError("unauthenticated", "يجب تسجيل الدخول");
    }
    const action = data?.action;
    const db = admin.firestore();
    if (action === "accept") {
      const requestId = typeof data.requestId === "string" ? data.requestId.trim() : "";
      if (!requestId) {
        throw new functions.https.HttpsError("invalid-argument", "طلب الصداقة غير صالح");
      }
      const requestRef = db.collection("friendRequests").doc(requestId);
      await db.runTransaction(async (transaction) => {
        const request = await transaction.get(requestRef);
        const requestData = request.data();
        if (!request.exists || !requestData || requestData.status !== "pending" ||
            requestData.receiverId !== actorUid || typeof requestData.senderId !== "string") {
          throw new functions.https.HttpsError("failed-precondition", "طلب الصداقة غير متاح");
        }
        const senderUid = requestData.senderId;
        const senderRef = db.collection("users").doc(senderUid);
        const receiverRef = db.collection("users").doc(actorUid);
        const [sender, receiver] = await Promise.all([
          transaction.get(senderRef),
          transaction.get(receiverRef),
        ]);
        const senderBlocks: string[] = sender.data()?.blockedUsers || [];
        const receiverBlocks: string[] = receiver.data()?.blockedUsers || [];
        if (!sender.exists || !receiver.exists || senderBlocks.includes(actorUid) ||
            receiverBlocks.includes(senderUid)) {
          throw new functions.https.HttpsError("failed-precondition", "لا يمكن قبول طلب الصداقة بسبب الحظر");
        }
        transaction.update(requestRef, {
          status: "accepted",
          acceptedAt: admin.firestore.FieldValue.serverTimestamp(),
        });
        transaction.update(senderRef, {
          friends: admin.firestore.FieldValue.arrayUnion(actorUid),
        });
        transaction.update(receiverRef, {
          friends: admin.firestore.FieldValue.arrayUnion(senderUid),
        });
      });
      return {accepted: true};
    }

    if (action === "remove") {
      const targetUid = typeof data.targetUid === "string" ? data.targetUid.trim() : "";
      if (!targetUid || targetUid.length > 128 || targetUid === actorUid) {
        throw new functions.https.HttpsError("invalid-argument", "المستخدم غير صالح");
      }
      const actorRef = db.collection("users").doc(actorUid);
      const targetRef = db.collection("users").doc(targetUid);
      await db.runTransaction(async (transaction) => {
        const [actor, target] = await Promise.all([
          transaction.get(actorRef),
          transaction.get(targetRef),
        ]);
        if (!actor.exists || !target.exists) {
          throw new functions.https.HttpsError("not-found", "المستخدم غير موجود");
        }
        transaction.update(actorRef, {
          friends: admin.firestore.FieldValue.arrayRemove(targetUid),
        });
        transaction.update(targetRef, {
          friends: admin.firestore.FieldValue.arrayRemove(actorUid),
        });
      });
      await removeFriendRequests(db, actorUid, targetUid);
      return {removed: true};
    }

    throw new functions.https.HttpsError("invalid-argument", "الإجراء غير مدعوم");
  },
);

export const setUserProfileLike = functions.region(REGION).https.onCall(
  async (data: {targetUid?: unknown; liked?: unknown}, context) => {
    const actorUid = context.auth?.uid;
    const targetUid = typeof data?.targetUid === "string" ? data.targetUid.trim() : "";
    if (!actorUid) {
      throw new functions.https.HttpsError("unauthenticated", "يجب تسجيل الدخول");
    }
    if (!targetUid || targetUid.length > 128 || targetUid === actorUid ||
        typeof data?.liked !== "boolean") {
      throw new functions.https.HttpsError("invalid-argument", "بيانات الإعجاب غير صالحة");
    }
    const db = admin.firestore();
    const actorRef = db.collection("users").doc(actorUid);
    const targetRef = db.collection("users").doc(targetUid);
    await db.runTransaction(async (transaction) => {
      const [actor, target] = await Promise.all([
        transaction.get(actorRef),
        transaction.get(targetRef),
      ]);
      if (!actor.exists || !target.exists) {
        throw new functions.https.HttpsError("not-found", "المستخدم غير موجود");
      }
      const actorBlocks: string[] = actor.data()?.blockedUsers || [];
      const targetBlocks: string[] = target.data()?.blockedUsers || [];
      if (data.liked && (actorBlocks.includes(targetUid) || targetBlocks.includes(actorUid))) {
        throw new functions.https.HttpsError("failed-precondition", "لا يمكن التفاعل بسبب الحظر");
      }
      transaction.update(actorRef, {
        likedProfiles: data.liked
          ? admin.firestore.FieldValue.arrayUnion(targetUid)
          : admin.firestore.FieldValue.arrayRemove(targetUid),
      });
      transaction.update(targetRef, {
        profileLikes: data.liked
          ? admin.firestore.FieldValue.arrayUnion(actorUid)
          : admin.firestore.FieldValue.arrayRemove(actorUid),
      });
    });
    return {liked: data.liked};
  },
);
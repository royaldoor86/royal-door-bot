import * as functions from "firebase-functions";
import * as admin from "firebase-admin";

const androidConfig = {
  notification: {
    channelId: "high_importance_channel",
    clickAction: "FLUTTER_NOTIFICATION_CLICK",
    sound: "default",
  },
};

// الإشعارات مقتصرة على شبكة علاقات صاحب المحتوى —
// المسموح: المتابعون (followers) والأصدقاء (friends) فقط.
function canActorNotifyOwner(ownerData: FirebaseFirestore.DocumentData | undefined | null, actorId: string): boolean {
  if (!ownerData) return true;
  const followers = Array.isArray(ownerData.followers) ? ownerData.followers : [];
  const friends = Array.isArray(ownerData.friends) ? ownerData.friends : [];
  return followers.includes(actorId) || friends.includes(actorId);
}

async function isBlockedBetween(firstUid: string, secondUid: string): Promise<boolean> {
  if (!firstUid || !secondUid || firstUid === secondUid) return false;
  const db = admin.firestore();
  const [first, second, firstBlock, secondBlock] = await Promise.all([
    db.collection("users").doc(firstUid).get(),
    db.collection("users").doc(secondUid).get(),
    db.collection("users").doc(firstUid).collection("blockedUsers").doc(secondUid).get(),
    db.collection("users").doc(secondUid).collection("blockedUsers").doc(firstUid).get(),
  ]);
  const firstBlocked: string[] = first.data()?.blockedUsers || [];
  const secondBlocked: string[] = second.data()?.blockedUsers || [];
  return firstBlocked.includes(secondUid) || secondBlocked.includes(firstUid) ||
    firstBlock.exists || secondBlock.exists;
}

// 1. Enhanced Chat Notification
export const sendChatNotification = functions.firestore
  .document("chatRooms/{roomId}/messages/{messageId}")
  .onCreate(async (snapshot, context) => {
    const messageData = snapshot.data();
    if (!messageData || messageData.type === "gift") {
      return null;
    }

    const roomId = context.params.roomId;
    const roomDoc = await admin.firestore().collection("chatRooms").doc(roomId).get();
    const roomData = roomDoc.data();
    if (!roomData) {
      return null;
    }

    const participants: string[] = roomData.participants || [];
    const senderId = messageData.senderId;

    const senderDoc = await admin.firestore().collection("users").doc(senderId).get();
    const senderData = senderDoc.data();
    const senderName = senderData?.name || "مستخدم";
    const senderBlockedUsers: string[] = senderData?.blockedUsers || [];

    const message: admin.messaging.MulticastMessage = {
      notification: {
        title: roomData.isGroup ? `${roomData.groupName}` : senderName,
        body: roomData.isGroup ? `${senderName}: ${messageData.text}` : messageData.text,
      },
      android: androidConfig,
      data: {type: "chat", roomId: roomId},
      tokens: [],
    };

    const mutedBy = roomData.mutedBy || {};
    const tokens: string[] = [];
    for (const uid of participants) {
      if (uid === senderId) {
        continue;
      }
      // احترام كتم إشعارات المجموعة لكل عضو
      if (mutedBy[uid] === true) {
        continue;
      }
      const userDoc = await admin.firestore().collection("users").doc(uid).get();
      const userData = userDoc.data();

      // لا نرسل إشعاراً من مستخدم محظور، حتى داخل المجموعات المشتركة.
      if (await isBlockedBetween(senderId, uid)) {
        continue;
      }

      // التحقق من إعدادات الإشعارات للمستخدم
      const chatNotificationsEnabled = userData?.chatNotificationsEnabled ?? true;
      const pushNotificationsEnabled = userData?.pushNotificationsEnabled ?? true;

      if (userData?.fcmToken && chatNotificationsEnabled && pushNotificationsEnabled && (!userData.isActive || userData.currentRoomId !== roomId)) {
        tokens.push(userData.fcmToken);
      }
    }

    if (tokens.length > 0) {
      message.tokens = tokens;
      return admin.messaging().sendEachForMulticast(message);
    }
    return null;
  });

// 2. Friend Request Notification
export const sendFriendRequestNotification = functions.firestore
  .document("friendRequests/{requestId}")
  .onCreate(async (snapshot) => {
    const data = snapshot.data();
    if (!data || data.status !== "pending") {
      return null;
    }
    if (await isBlockedBetween(data.senderId, data.receiverId)) {
      return null;
    }

    const receiverDoc = await admin.firestore().collection("users").doc(data.receiverId).get();
    const receiverData = receiverDoc.data();
    if (!receiverData?.fcmToken) {
      return null;
    }

    // التحقق من إعدادات الإشعارات
    const friendRequestNotificationsEnabled = receiverData?.friendRequestNotificationsEnabled ?? true;
    const pushNotificationsEnabled = receiverData?.pushNotificationsEnabled ?? true;
    const allowFriendRequests = receiverData?.allowFriendRequests ?? true;

    if (!friendRequestNotificationsEnabled || !pushNotificationsEnabled || !allowFriendRequests) {
      return null;
    }

    const senderDoc = await admin.firestore().collection("users").doc(data.senderId).get();
    const senderName = senderDoc.data()?.name || "مستخدم";

    const message: admin.messaging.Message = {
      token: receiverData.fcmToken,
      notification: {
        title: "طلب صداقة جديد 🤝",
        body: `يرغب ${senderName} في إضافتك لقائمة أصدقائه`,
      },
      android: androidConfig,
      data: {type: "friend_request", senderId: data.senderId},
    };

    return admin.messaging().send(message);
  });

// 3. Profile Visitor Notification
export const sendVisitorNotification = functions.firestore
  .document("users/{userId}/visitors/{visitorId}")
  .onWrite(async (change, context) => {
    if (!change.after.exists) {
      return null;
    }

    const userId = context.params.userId;
    const visitorId = context.params.visitorId;
    if (userId === visitorId) {
      return null;
    }
    if (await isBlockedBetween(userId, visitorId)) {
      return null;
    }

    const userDoc = await admin.firestore().collection("users").doc(userId).get();
    const userData = userDoc.data();
    if (!userData?.fcmToken) {
      return null;
    }

    // التحقق من إعدادات الإشعارات
    const notificationsFromNonFriends = userData?.notificationsFromNonFriends ?? true;
    const pushNotificationsEnabled = userData?.pushNotificationsEnabled ?? true;

    if (!notificationsFromNonFriends || !pushNotificationsEnabled) {
      return null;
    }

    // الحساب الخاص لا يُشعَر بزيارات الغرباء — المتابعون والأصدقاء فقط
    if (!canActorNotifyOwner(userData, visitorId)) {
      return null;
    }

    const visitorDoc = await admin.firestore().collection("users").doc(visitorId).get();
    const visitorName = visitorDoc.data()?.name || "شخص ما";

    const message: admin.messaging.Message = {
      token: userData.fcmToken,
      notification: {
        title: "زائر جديد 👀",
        body: `قام ${visitorName} بزيارة بروفايلك الآن`,
      },
      android: androidConfig,
      data: {type: "visitor", visitorId: visitorId},
    };

    return admin.messaging().send(message);
  });

// 4. Follow Notification
export const sendFollowNotification = functions.firestore
  .document("users/{userId}")
  .onUpdate(async (change, context) => {
    const before = change.before.data();
    const after = change.after.data();

    const beforeFollowers = before.followers || [];
    const afterFollowers = after.followers || [];

    const newFollowerId = afterFollowers.find((id: string) => !beforeFollowers.includes(id));
    if (!newFollowerId) {
      return null;
    }
    if (await isBlockedBetween(context.params.userId, newFollowerId)) {
      return null;
    }

    if (!after.fcmToken) {
      return null;
    }

    // التحقق من إعدادات الإشعارات
    const followNotificationsEnabled = after.followNotificationsEnabled ?? true;
    const pushNotificationsEnabled = after.pushNotificationsEnabled ?? true;

    if (!followNotificationsEnabled || !pushNotificationsEnabled) {
      return null;
    }

    const followerDoc = await admin.firestore().collection("users").doc(newFollowerId).get();
    const followerName = followerDoc.data()?.name || "متابع جديد";

    const message: admin.messaging.Message = {
      token: after.fcmToken,
      notification: {
        title: "متابع جديد ✨",
        body: `بدأ ${followerName} بمتابعتك الآن`,
      },
      android: androidConfig,
      data: {type: "follow", followerId: newFollowerId},
    };

    return admin.messaging().send(message);
  });

// 5. Gift Notification
export const sendGiftNotification = functions.firestore
  .document("chatRooms/{roomId}/messages/{messageId}")
  .onCreate(async (snapshot, context) => {
    const messageData = snapshot.data();
    if (messageData?.type !== "gift") {
      return null;
    }

    const roomId = context.params.roomId;
    const roomDoc = await admin.firestore().collection("chatRooms").doc(roomId).get();
    const roomData = roomDoc.data() || {};
    const participants: string[] = roomData.participants || [];
    // في المجموعات المستلم الحقيقي هو giftReceiverId المخزّن في الرسالة
    const receiverId = messageData.giftReceiverId ||
      participants.find((id: string) => id !== messageData.senderId);

    if (!receiverId) {
      return null;
    }

    // احترام كتم إشعارات المجموعة
    if (roomData.mutedBy?.[receiverId] === true) {
      return null;
    }

    const userDoc = await admin.firestore().collection("users").doc(receiverId).get();
    const userData = userDoc.data();
    if (!userData?.fcmToken) {
      return null;
    }

    // في المحادثات الخاصة: لا إشعارات هدايا إذا كان هناك حظر في أي اتجاه
    if (!roomData.isGroup) {
      const recipientBlocked: string[] = userData?.blockedUsers || [];
      const senderDocEarly = await admin.firestore().collection("users").doc(messageData.senderId).get();
      const senderBlockedEarly: string[] = senderDocEarly.data()?.blockedUsers || [];
      if (recipientBlocked.includes(messageData.senderId) ||
          senderBlockedEarly.includes(receiverId)) {
        return null;
      }
    }

    // التحقق من إعدادات الإشعارات
    const giftNotificationsEnabled = userData?.giftNotificationsEnabled ?? true;
    const pushNotificationsEnabled = userData?.pushNotificationsEnabled ?? true;

    if (!giftNotificationsEnabled || !pushNotificationsEnabled) {
      return null;
    }

    const senderDoc = await admin.firestore().collection("users").doc(messageData.senderId).get();
    const senderName = senderDoc.data()?.name || "مستخدم";

    const message: admin.messaging.Message = {
      token: userData.fcmToken,
      notification: {
        title: "هدية جديدة! 🎁",
        body: `لقد أرسل لك ${senderName} هدية: ${messageData.giftName}`,
      },
      android: androidConfig,
      data: {type: "gift", roomId: roomId},
    };

    return admin.messaging().send(message);
  });

// 6. Mic Invite Notification
export const sendMicInviteNotification = functions.firestore
  .document("rooms/{roomId}/mic_invites/{inviteId}")
  .onCreate(async (snapshot, context) => {
    const inviteData = snapshot.data();
    if (!inviteData) {
      return null;
    }
    if (await isBlockedBetween(inviteData.fromUserId, inviteData.toUserId)) {
      return null;
    }

    const userDoc = await admin.firestore().collection("users").doc(inviteData.toUserId).get();
    const userData = userDoc.data();
    if (!userData?.fcmToken) {
      return null;
    }

    // التحقق من إعدادات الإشعارات
    const systemNotificationsEnabled = userData?.systemNotificationsEnabled ?? true;
    const pushNotificationsEnabled = userData?.pushNotificationsEnabled ?? true;

    if (!systemNotificationsEnabled || !pushNotificationsEnabled) {
      return null;
    }

    const senderDoc = await admin.firestore().collection("users").doc(inviteData.fromUserId).get();
    const senderName = senderDoc.data()?.name || "مستخدم";

    const roomDoc = await admin.firestore().collection("rooms").doc(context.params.roomId).get();
    const roomName = roomDoc.data()?.name || "غرفة صوتية";

    const message: admin.messaging.Message = {
      token: userData.fcmToken,
      notification: {
        title: "دعوة للمايك 🎤",
        body: `يدعوك ${senderName} للتحدث في غرفة ${roomName}`,
      },
      android: androidConfig,
      data: {
        type: "mic_invite",
        roomId: context.params.roomId,
        seat: inviteData.seat.toString(),
      },
    };

    return admin.messaging().send(message);
  });

// 7. New Post Notification (Individual Feed)
export const sendNewPostNotification = functions.firestore
  .document("posts/{postId}")
  .onCreate(async (snapshot) => {
    const postData = snapshot.data();
    if (!postData) {
      return null;
    }
    const authorDoc = await admin.firestore().collection("users").doc(postData.authorId).get();
    const authorName = authorDoc.data()?.name || "صديقك";

    const followers = Array.isArray(authorDoc.data()?.followers) ? authorDoc.data()?.followers : [];
    const friends = Array.isArray(authorDoc.data()?.friends) ? authorDoc.data()?.friends : [];

    // اتحاد المتلقين: متابعين + أصدقاء، مع إزالة الكاتب نفسه
    const recipients = Array.from(new Set([...(followers || []), ...(friends || [])]))
      .filter((uid) => uid !== postData.authorId && !authorDoc.data()?.blockedUsers?.includes(uid));
    if (recipients.length === 0) {
      return null;
    }
    const blockedAuthor = await admin.firestore().collection("users")
      .where("blockedUsers", "array-contains", postData.authorId).get();
    const blockedRecipientIds = new Set(blockedAuthor.docs.map((doc) => doc.id));
    const allowedRecipients = recipients.filter((uid) => !blockedRecipientIds.has(uid));
    if (allowedRecipients.length === 0) return null;

    const notifTitle = "منشور جديد 📝";
    const notifBody = `${authorName} نشر منشوراً جديداً، اطلِع عليه.`;

    // احفظ إشعار داخلي لكل متلقي
    const writePromises: Array<Promise<unknown>> = [];
    allowedRecipients.forEach((uid) => {
      const ref = admin.firestore().collection("notifications").doc(uid).collection("items").doc();
      writePromises.push(ref.set({
        title: notifTitle,
        body: notifBody,
        type: "post",
        postId: snapshot.id,
        senderId: postData.authorId,
        read: false,
        timestamp: admin.firestore.FieldValue.serverTimestamp(),
      }));
    });

    // اجمع كل رموز الأجهزة في دفعات لاستهلاك where-in من Firestore
    const allTokens: string[] = [];
    for (let i = 0; i < allowedRecipients.length; i += 10) {
      const batch = allowedRecipients.slice(i, i + 10);
      const usersSnap = await admin.firestore().collection("users").where(admin.firestore.FieldPath.documentId(), "in", batch).get();
      usersSnap.forEach((u) => {
        const t = u.data()?.fcmToken;
        if (t) {
          allTokens.push(t);
        }
      });
    }

    // إرسال Push في دفعات (بحد 500 لكل إرسال متعدد)
    const sendPromises: Array<Promise<unknown>> = [];
    for (let i = 0; i < allTokens.length; i += 500) {
      const tokensBatch = allTokens.slice(i, i + 500);
      if (tokensBatch.length === 0) {
        continue;
      }
      const message: admin.messaging.MulticastMessage = {
        tokens: tokensBatch,
        notification: {
          title: notifTitle,
          body: notifBody,
        },
        android: androidConfig,
        data: {type: "post", postId: snapshot.id, actionUrl: `app://post/${snapshot.id}`},
      };
      sendPromises.push(admin.messaging().sendEachForMulticast(message));
    }

    await Promise.all(writePromises);
    if (sendPromises.length === 0) {
      return null;
    }
    return Promise.all(sendPromises);
  });

// 8. Story Published Notification
export const sendNewStoryNotification = functions.firestore
  .document("stories/{storyId}")
  .onCreate(async (snapshot) => {
    const storyData = snapshot.data();
    if (!storyData) {
      return null;
    }

    const authorId = storyData.userId;
    const authorDoc = await admin.firestore().collection("users").doc(authorId).get();
    const authorName = authorDoc.data()?.name || "صديقك";

    const followers = Array.isArray(authorDoc.data()?.followers) ?
      authorDoc.data()?.followers :
      [];
    const friends = Array.isArray(authorDoc.data()?.friends) ?
      authorDoc.data()?.friends :
      [];

    const recipients = Array.from(
      new Set([...(followers || []), ...(friends || [])])
    ).filter((uid) => uid !== authorId && !authorDoc.data()?.blockedUsers?.includes(uid));
    if (recipients.length === 0) {
      return null;
    }
    const blockedAuthor = await admin.firestore().collection("users")
      .where("blockedUsers", "array-contains", authorId).get();
    const blockedRecipientIds = new Set(blockedAuthor.docs.map((doc) => doc.id));
    const allowedRecipients = recipients.filter((uid) => !blockedRecipientIds.has(uid));
    if (allowedRecipients.length === 0) return null;

    const notifTitle = "قصة جديدة 🌟";
    const notifBody = `${authorName} نشر قصة جديدة، اطلع عليها الآن.`;

    const writePromises: Array<Promise<unknown>> = [];
    allowedRecipients.forEach((uid) => {
      const ref = admin.firestore()
        .collection("notifications")
        .doc(uid)
        .collection("items")
        .doc();
      writePromises.push(ref.set({
        title: notifTitle,
        body: notifBody,
        type: "story",
        storyId: snapshot.id,
        senderId: authorId,
        read: false,
        timestamp: admin.firestore.FieldValue.serverTimestamp(),
      }));
    });

    const allTokens: string[] = [];
    for (let i = 0; i < allowedRecipients.length; i += 10) {
      const batch = allowedRecipients.slice(i, i + 10);
      const usersSnap = await admin.firestore()
        .collection("users")
        .where(admin.firestore.FieldPath.documentId(), "in", batch)
        .get();
      usersSnap.forEach((u) => {
        const t = u.data()?.fcmToken;
        if (t) {
          allTokens.push(t);
        }
      });
    }

    const sendPromises: Array<Promise<unknown>> = [];
    for (let i = 0; i < allTokens.length; i += 500) {
      const tokensBatch = allTokens.slice(i, i + 500);
      if (tokensBatch.length === 0) {
        continue;
      }
      const message: admin.messaging.MulticastMessage = {
        tokens: tokensBatch,
        notification: {
          title: notifTitle,
          body: notifBody,
        },
        android: androidConfig,
        data: {
          type: "story",
          storyId: snapshot.id,
          actionUrl: `app://story/${snapshot.id}`,
        },
      };
      sendPromises.push(admin.messaging().sendEachForMulticast(message));
    }

    await Promise.all(writePromises);
    if (sendPromises.length === 0) {
      return null;
    }
    return Promise.all(sendPromises);
  });

// 9. Room Battle Notification
export const sendBattleNotification = functions.firestore
  .document("rooms/{roomId}")
  .onUpdate(async (change, context) => {
    const before = change.before.data();
    const after = change.after.data();

    if (!before.battle?.active && after.battle?.active === true) {
      const followersSnap = await admin.firestore().collection("rooms").doc(context.params.roomId).collection("followers").get();
      const uids = followersSnap.docs.map((doc) => doc.id);
      if (uids.length === 0) {
        return null;
      }

      const users = await admin.firestore().collection("users")
        .where(admin.firestore.FieldPath.documentId(), "in", uids.slice(0, 10))
        .get();

      const tokens: string[] = [];
      users.forEach((u) => {
        if (u.data().fcmToken) {
          tokens.push(u.data().fcmToken);
        }
      });

      if (tokens.length === 0) {
        return null;
      }

      const message: admin.messaging.MulticastMessage = {
        tokens: tokens,
        notification: {
          title: "بداية معركة! ⚔️",
          body: `بدأت معركة حماسية الآن في غرفة ${after.name}، انضم للدعم!`,
        },
        android: androidConfig,
        data: {type: "room", roomId: context.params.roomId},
      };

      return admin.messaging().sendEachForMulticast(message);
    }
    return null;
  });

// 10. Interaction Notification (Posts Comments)
export const sendInteractionNotification = functions.firestore
  .document("posts/{postId}/comments/{commentId}")
  .onCreate(async (snapshot, context) => {
    const comment = snapshot.data();
    if (!comment || !comment.userId) {
      return null;
    }

    const postDoc = await admin.firestore().collection("posts").doc(context.params.postId).get();
    const authorId = postDoc.data()?.authorId;
    if (!authorId || authorId === comment.userId) {
      return null;
    }

    // إشعار داخلي + Push مع اسم المعلّق — نفس نظام ريلزات/منشورات الأخرى
    return notifyContentActors({
      ownerId: authorId,
      actorIds: [comment.userId],
      contentType: "post",
      contentId: context.params.postId,
      action: "comment",
      commentText: comment.text,
      commentId: context.params.commentId,
    });
  });

// 11. Story Interaction
export const sendStoryInteractionNotification = functions.firestore
  .document("stories/{storyId}/replies/{replyId}")
  .onCreate(async (snapshot, context) => {
    const replyData = snapshot.data();
    if (!replyData) {
      return null;
    }

    const storyDoc = await admin.firestore().collection("stories").doc(context.params.storyId).get();
    const ownerId = storyDoc.data()?.userId;
    if (!ownerId || ownerId === replyData.userId) {
      return null;
    }
    if (await isBlockedBetween(ownerId, replyData.userId)) {
      return null;
    }

    const ownerDoc = await admin.firestore().collection("users").doc(ownerId).get();
    const ownerData = ownerDoc.data();
    if (!canActorNotifyOwner(ownerData, replyData.userId)) {
      return null;
    }

    // إشعار داخلي — يظهر في مركز الإشعارات ويفتح القصة عند الضغط
    await admin.firestore().collection("notifications").doc(ownerId)
      .collection("items").add({
        title: "رد على قصتك 🗨️",
        body: `${replyData.userName || "مستخدم"} رد على الستوري الخاصة بك`,
        type: "story_reply",
        read: false,
        timestamp: admin.firestore.FieldValue.serverTimestamp(),
        senderId: replyData.userId,
        senderName: replyData.userName || "مستخدم",
        senderPic: replyData.userPic || "",
        storyId: context.params.storyId,
      });

    const token = ownerData?.fcmToken;
    if (!token) {
      return null;
    }

    const message: admin.messaging.Message = {
      token: token,
      notification: {
        title: "رد على قصتك 🗨️",
        body: `${replyData.userName} رد على الستوري الخاصة بك`,
      },
      android: androidConfig,
      data: {type: "story", storyId: context.params.storyId},
    };

    return admin.messaging().send(message);
  });

// 12. Family Notification
export const sendFamilyNotification = functions.firestore
  .document("families/{familyId}")
  .onUpdate(async (change) => {
    const before = change.before.data();
    const after = change.after.data();
    const beforeMembers = before.members || [];
    const afterMembers = after.members || [];

    const newMemberId = afterMembers.find((id: string) => !beforeMembers.includes(id));
    if (!newMemberId) {
      return null;
    }

    const userDoc = await admin.firestore().collection("users").doc(newMemberId).get();
    const token = userDoc.data()?.fcmToken;
    if (!token) {
      return null;
    }

    const message: admin.messaging.Message = {
      token: token,
      notification: {
        title: "مرحباً بك في العائلة! 🛡️",
        body: `تمت إضافتك بنجاح إلى عائلة ${after.name}`,
      },
      android: androidConfig,
      data: {type: "family", familyId: change.after.id},
    };

    return admin.messaging().send(message);
  });

// 13. Game Invite Notification
export const sendGameInviteNotification = functions.firestore
  .document("gameInvites/{inviteId}")
  .onCreate(async (snapshot, context) => {
    const data = snapshot.data();
    if (!data || data.status !== "pending") {
      return null;
    }

    const inviteId = context.params.inviteId;
    const receiverId = data.receiverId;
    const senderId = data.senderId;
    if (await isBlockedBetween(senderId, receiverId)) {
      return null;
    }

    // جلب بيانات المستقبل
    const receiverDoc = await admin.firestore().collection("users").doc(receiverId).get();
    const receiverData = receiverDoc.data();
    if (!receiverData?.fcmToken) {
      return null;
    }

    // التحقق من إعدادات الإشعارات
    const gameNotificationsEnabled = receiverData?.gameNotificationsEnabled ?? true;
    const pushNotificationsEnabled = receiverData?.pushNotificationsEnabled ?? true;

    if (!gameNotificationsEnabled || !pushNotificationsEnabled) {
      return null;
    }

    // جلب بيانات المرسل
    const senderDoc = await admin.firestore().collection("users").doc(senderId).get();
    const senderName = senderDoc.data()?.name || senderDoc.data()?.displayName || "مستخدم";

    const playerCount = data.playerCount || 2;
    const entryPoints = data.entryPoints || 0;
    const gameType = data.gameType || "لعبة";

    const message: admin.messaging.Message = {
      token: receiverData.fcmToken,
      notification: {
        title: "دعوة للعب! 🎮",
        body: `يدعوك ${senderName} للعب ${gameType} (${playerCount} لاعبين)`,
      },
      android: androidConfig,
      data: {
        type: "game_invite",
        inviteId: inviteId,
        senderId: senderId,
        senderName: senderName,
        roomName: data.roomName || "",
        playerCount: playerCount.toString(),
        entryPoints: entryPoints.toString(),
        gameType: gameType,
      },
    };

    return admin.messaging().send(message);
  });

// 14. Family War Started Notification
export const sendFamilyWarNotification = functions.firestore
  .document("family_wars/{warId}")
  .onCreate(async (snapshot, context) => {
    const warData = snapshot.data();
    if (!warData || warData.status !== "active") {
      return null;
    }

    const warId = context.params.warId;
    const createdBy = warData.createdBy;
    const challengerId = warData.challengerId;
    const targetId = warData.targetId;
    const challengerName = warData.challengerName || "عائلة";
    const targetName = warData.targetName || "عائلة";
    const warType = warData.warType || "normal";

    const creatorDoc = await admin.firestore().collection("users").doc(createdBy).get();
    const friends: string[] = creatorDoc.data()?.friends || [];

    const organizerIds: string[] = [];
    for (const familyId of [challengerId, targetId]) {
      const membersSnap = await admin.firestore()
        .collection("families")
        .doc(familyId)
        .collection("members")
        .where("role", "in", ["leader", "co-leader"])
        .get();
      membersSnap.forEach((doc) => {
        if (!organizerIds.includes(doc.id)) {
          organizerIds.push(doc.id);
        }
      });
    }

    const recipientIds = [...new Set([...friends, ...organizerIds])];
    if (recipientIds.length === 0) {
      return null;
    }

    const tokens: string[] = [];
    const users = await admin.firestore()
      .collection("users")
      .where(admin.firestore.FieldPath.documentId(), "in", recipientIds.slice(0, 500))
      .get();
    users.forEach((u) => {
      if (u.data().fcmToken) {
        tokens.push(u.data().fcmToken);
      }
    });

    if (tokens.length === 0) {
      return null;
    }

    const warTypeText = warType === "championship" ?
      "حرب بطولة 🏆" :
      warType === "alliance" ?
        "حرب تحالف 🤝" :
        "حرب عادية ⚔️";

    const message: admin.messaging.MulticastMessage = {
      tokens: tokens,
      notification: {
        title: `${warTypeText} بدأت!`,
        body: `بدأت حرب بين ${challengerName} و ${targetName}. انضم لدعم عائلتك!`,
      },
      android: androidConfig,
      data: {
        type: "family_war",
        warId: warId,
        challengerId: challengerId,
        targetId: targetId,
      },
    };

    return admin.messaging().sendEachForMulticast(message);
  });

// 15. Family Vote Created Notification
export const sendFamilyVoteNotification = functions.firestore
  .document("family_votes/{voteId}")
  .onCreate(async (snapshot, context) => {
    const voteData = snapshot.data();
    if (!voteData) {
      return null;
    }

    const familyId = voteData.familyId;
    const membersSnap = await admin.firestore().collection("families").doc(familyId).collection("members").get();
    const memberIds = membersSnap.docs.map((doc) => doc.id);
    if (memberIds.length === 0) {
      return null;
    }

    const tokens: string[] = [];
    const users = await admin.firestore().collection("users").where(admin.firestore.FieldPath.documentId(), "in", memberIds.slice(0, 500)).get();
    users.forEach((u) => {
      if (u.data().fcmToken) {
        tokens.push(u.data().fcmToken);
      }
    });

    if (tokens.length === 0) {
      return null;
    }

    const message: admin.messaging.MulticastMessage = {
      tokens: tokens,
      notification: {
        title: "تصويت جديد 🗳️",
        body: `${voteData.title || "هناك تصويت جديد في العائلة"}. صوِ الآن!`,
      },
      android: androidConfig,
      data: {type: "family_vote", voteId: context.params.voteId, familyId},
    };
    return admin.messaging().sendEachForMulticast(message);
  });

// 16. Family Mini Game Created Notification
export const sendFamilyMiniGameNotification = functions.firestore
  .document("family_mini_games/{gameId}")
  .onCreate(async (snapshot, context) => {
    const gameData = snapshot.data();
    if (!gameData) {
      return null;
    }

    const familyId = gameData.familyId;
    const membersSnap = await admin.firestore().collection("families").doc(familyId).collection("members").get();
    const memberIds = membersSnap.docs.map((doc) => doc.id);
    if (memberIds.length === 0) {
      return null;
    }

    const tokens: string[] = [];
    const users = await admin.firestore().collection("users").where(admin.firestore.FieldPath.documentId(), "in", memberIds.slice(0, 500)).get();
    users.forEach((u) => {
      if (u.data().fcmToken) {
        tokens.push(u.data().fcmToken);
      }
    });

    if (tokens.length === 0) {
      return null;
    }

    const message: admin.messaging.MulticastMessage = {
      tokens: tokens,
      notification: {
        title: "لعبة عائلية جديدة 🎮",
        body: `${gameData.nameAr || "انضم للعب الآن!"}`,
      },
      android: androidConfig,
      data: {type: "family_game", gameId: context.params.gameId, familyId},
    };
    return admin.messaging().sendEachForMulticast(message);
  });

// 17. Family Challenge Created Notification
export const sendFamilyChallengeNotification = functions.firestore
  .document("family_challenges/{challengeId}")
  .onCreate(async (snapshot, context) => {
    const challengeData = snapshot.data();
    if (!challengeData) {
      return null;
    }

    const familyId = challengeData.familyId;
    const membersSnap = await admin.firestore().collection("families").doc(familyId).collection("members").get();
    const memberIds = membersSnap.docs.map((doc) => doc.id);
    if (memberIds.length === 0) {
      return null;
    }

    const tokens: string[] = [];
    const users = await admin.firestore().collection("users").where(admin.firestore.FieldPath.documentId(), "in", memberIds.slice(0, 500)).get();
    users.forEach((u) => {
      if (u.data().fcmToken) {
        tokens.push(u.data().fcmToken);
      }
    });

    if (tokens.length === 0) {
      return null;
    }

    const message: admin.messaging.MulticastMessage = {
      tokens: tokens,
      notification: {
        title: "تحدي عائلي جديد 🏆",
        body: `${challengeData.title || "شارك وتحدى نفسك!"}`,
      },
      android: androidConfig,
      data: {type: "family_challenge", challengeId: context.params.challengeId, familyId},
    };
    return admin.messaging().sendEachForMulticast(message);
  });

// 18. Family Alliance Request Notification
export const sendFamilyAllianceNotification = functions.firestore
  .document("family_alliances/{allianceId}")
  .onCreate(async (snapshot, context) => {
    const allianceData = snapshot.data();
    if (!allianceData || allianceData.status !== "pending") {
      return null;
    }

    const targetFamilyId = allianceData.familyId2;
    const membersSnap = await admin.firestore().collection("families").doc(targetFamilyId).collection("members").get();
    const memberIds = membersSnap.docs.map((doc) => doc.id);
    if (memberIds.length === 0) {
      return null;
    }

    const tokens: string[] = [];
    const users = await admin.firestore().collection("users").where(admin.firestore.FieldPath.documentId(), "in", memberIds.slice(0, 500)).get();
    users.forEach((u) => {
      if (u.data().fcmToken) {
        tokens.push(u.data().fcmToken);
      }
    });

    if (tokens.length === 0) {
      return null;
    }

    const message: admin.messaging.MulticastMessage = {
      tokens: tokens,
      notification: {
        title: "طلب تحالف جديد 🤝",
        body: `${allianceData.name || "عائلة ترغب في التحالف معكم"}`,
      },
      android: androidConfig,
      data: {type: "family_alliance", allianceId: context.params.allianceId},
    };
    return admin.messaging().sendEachForMulticast(message);
  });

// 19. Family Member Joined Notification
export const sendFamilyMemberJoinedNotification = functions.firestore
  .document("families/{familyId}/members/{memberId}")
  .onCreate(async (snapshot, context) => {
    const memberData = snapshot.data();
    if (!memberData) {
      return null;
    }

    const familyId = context.params.familyId;
    const familySnap = await admin.firestore().collection("families").doc(familyId).get();
    const familyName = familySnap.data()?.name || "العائلة";

    const membersSnap = await admin.firestore().collection("families").doc(familyId).collection("members").get();
    const memberIds = membersSnap.docs.map((doc) => doc.id).filter((id) => id !== context.params.memberId);
    if (memberIds.length === 0) {
      return null;
    }

    const userSnap = await admin.firestore().collection("users").doc(context.params.memberId).get();
    const userName = userSnap.data()?.name || "عضو جديد";

    const tokens: string[] = [];
    const users = await admin.firestore().collection("users").where(admin.firestore.FieldPath.documentId(), "in", memberIds.slice(0, 500)).get();
    users.forEach((u) => {
      if (u.data().fcmToken) {
        tokens.push(u.data().fcmToken);
      }
    });

    if (tokens.length === 0) {
      return null;
    }

    const message: admin.messaging.MulticastMessage = {
      tokens: tokens,
      notification: {
        title: "عضو جديد انضم! 👋",
        body: `${userName} انضم ل${familyName}`,
      },
      android: androidConfig,
      data: {type: "family_member_joined", familyId, memberId: context.params.memberId},
    };
    return admin.messaging().sendEachForMulticast(message);
  });


// ==================== إشعارات الإعجاب والتعليق على المنشورات والريلز ====================
// كل معجب/معلّق جديد يُشعِر صاحب المحتوى — إشعار داخلي (مع الاسم والصورة) + Push

interface ContentActorNotificationParams {
  ownerId: string;
  actorIds: string[];
  contentType: "post" | "reel";
  contentId: string;
  action: "like" | "comment";
  commentText?: string;
  commentId?: string;
}

async function notifyContentActors(params: ContentActorNotificationParams): Promise<null> {
  const db = admin.firestore();
  const ownerSnap = await db.collection("users").doc(params.ownerId).get();
  const ownerData = ownerSnap.data();
  if (!ownerData) {
    return null;
  }

  const pushEnabled = ownerData.pushNotificationsEnabled ?? true;
  const settingEnabled = params.action === "like"
    ? (ownerData.likeNotificationsEnabled ?? true)
    : (ownerData.commentNotificationsEnabled ?? true);
  const canPush = pushEnabled && settingEnabled && !!ownerData.fcmToken;

  const contentLabel = params.contentType === "reel" ? "ريلز" : "منشور";
  const actionLabel = params.action === "like" ? "أعجب بـ" : "علّق على";

  for (const actorId of params.actorIds) {
    if (actorId === params.ownerId) {
      continue;
    }
    if (await isBlockedBetween(params.ownerId, actorId)) {
      continue;
    }
    if (!canActorNotifyOwner(ownerData, actorId)) {
      continue;
    }
    const actorSnap = await db.collection("users").doc(actorId).get();
    const actorData = actorSnap.data();
    const actorName = actorData?.name || actorData?.displayName || "مستخدم";
    const actorPic = actorData?.profilePic || actorData?.photo || "";

    // إشعار داخلي في مركز الإشعارات — يتضمن من هو الفاعل
    let body = `${actorName} ${actionLabel} ${contentLabel}ك`;
    if (params.action === "comment" && params.commentText) {
      const snippet = params.commentText.length > 60
        ? `${params.commentText.slice(0, 60)}…`
        : params.commentText;
      body = `${actorName} علّق على ${contentLabel}ك: "${snippet}"`;
    }

    await db.collection("notifications").doc(params.ownerId)
      .collection("items").add({
        title: params.action === "like" ? "إعجاب جديد ❤️" : "تعليق جديد 💬",
        body: body,
        type: params.action,
        read: false,
        timestamp: admin.firestore.FieldValue.serverTimestamp(),
        senderId: actorId,
        senderName: actorName,
        senderPic: actorPic,
        targetId: params.contentId,
        targetType: params.contentType,
        ...(params.commentId ? {commentId: params.commentId} : {}),
      });

    if (canPush) {
      const message: admin.messaging.Message = {
        token: ownerData.fcmToken,
        notification: {
          title: params.action === "like" ? "إعجاب جديد ❤️" : "تعليق جديد 💬",
          body: body,
        },
        android: androidConfig,
        data: {
          type: params.action,
          targetId: params.contentId,
          targetType: params.contentType,
          senderId: actorId,
          ...(params.commentId ? {commentId: params.commentId} : {}),
        },
      };
      await admin.messaging().send(message).catch(() => null);
    }
  }
  return null;
}

// 16. إعجاب جديد على منشور — كل معجب جديد يُشعِر الناشر
export const sendPostLikeNotification = functions.firestore
  .document("posts/{postId}")
  .onUpdate(async (change) => {
    const before = change.before.data();
    const after = change.after.data();
    if (!before || !after) {
      return null;
    }
    const beforeLikes: string[] = Array.isArray(before.likes) ? before.likes : [];
    const afterLikes: string[] = Array.isArray(after.likes) ? after.likes : [];
    const authorId = after.authorId;
    if (!authorId) {
      return null;
    }
    const newLikers = afterLikes.filter(
      (id: string) => !beforeLikes.includes(id) && id !== authorId,
    );
    if (newLikers.length === 0) {
      return null;
    }
    return notifyContentActors({
      ownerId: authorId,
      actorIds: newLikers,
      contentType: "post",
      contentId: change.after.id,
      action: "like",
    });
  });

// 17. إعجاب جديد على ريلز — كل معجب جديد يُشعِر الناشر
export const sendReelLikeNotification = functions.firestore
  .document("reels/{reelId}")
  .onUpdate(async (change) => {
    const before = change.before.data();
    const after = change.after.data();
    if (!before || !after) {
      return null;
    }
    const beforeLikes: string[] = Array.isArray(before.likes) ? before.likes : [];
    const afterLikes: string[] = Array.isArray(after.likes) ? after.likes : [];
    const authorId = after.authorId;
    if (!authorId) {
      return null;
    }
    const newLikers = afterLikes.filter(
      (id: string) => !beforeLikes.includes(id) && id !== authorId,
    );
    if (newLikers.length === 0) {
      return null;
    }
    return notifyContentActors({
      ownerId: authorId,
      actorIds: newLikers,
      contentType: "reel",
      contentId: change.after.id,
      action: "like",
    });
  });

// 18. تعليق جديد على ريلز — يُشعِر الناشر مع اسم المعلّق
export const sendReelCommentNotification = functions.firestore
  .document("reels/{reelId}/comments/{commentId}")
  .onCreate(async (snapshot, context) => {
    const comment = snapshot.data();
    if (!comment || !comment.userId) {
      return null;
    }
    const reelDoc = await admin.firestore()
      .collection("reels").doc(context.params.reelId).get();
    const authorId = reelDoc.data()?.authorId;
    if (!authorId || authorId === comment.userId) {
      return null;
    }
    return notifyContentActors({
      ownerId: authorId,
      actorIds: [comment.userId],
      contentType: "reel",
      contentId: context.params.reelId,
      action: "comment",
      commentText: comment.text,
      commentId: context.params.commentId,
    });
  });

// 19. إشعار نشر ريلز جديد — يصل المتابعين والأصدقاء ويفتح الريلز عند الضغط
export const sendNewReelNotification = functions.firestore
  .document("reels/{reelId}")
  .onCreate(async (snapshot) => {
    const reelData = snapshot.data();
    if (!reelData) {
      return null;
    }
    const authorDoc = await admin.firestore().collection("users").doc(reelData.authorId).get();
    const authorName = authorDoc.data()?.name || "صديقك";

    const followers = Array.isArray(authorDoc.data()?.followers) ? authorDoc.data()?.followers : [];
    const friends = Array.isArray(authorDoc.data()?.friends) ? authorDoc.data()?.friends : [];

    const recipients = Array.from(new Set([...(followers || []), ...(friends || [])]))
      .filter((uid) => uid !== reelData.authorId && !authorDoc.data()?.blockedUsers?.includes(uid));
    if (recipients.length === 0) {
      return null;
    }
    const blockedAuthor = await admin.firestore().collection("users")
      .where("blockedUsers", "array-contains", reelData.authorId).get();
    const blockedRecipientIds = new Set(blockedAuthor.docs.map((doc) => doc.id));
    const allowedRecipients = recipients.filter((uid) => !blockedRecipientIds.has(uid));
    if (allowedRecipients.length === 0) return null;

    const notifTitle = "ريلز جديد 🎬";
    const notifBody = `${authorName} نشر ريلزاً جديداً، شاهده الآن.`;

    const writePromises: Array<Promise<unknown>> = [];
    allowedRecipients.forEach((uid) => {
      const ref = admin.firestore().collection("notifications").doc(uid).collection("items").doc();
      writePromises.push(ref.set({
        title: notifTitle,
        body: notifBody,
        type: "reel",
        reelId: snapshot.id,
        senderId: reelData.authorId,
        read: false,
        timestamp: admin.firestore.FieldValue.serverTimestamp(),
      }));
    });

    const allTokens: string[] = [];
    for (let i = 0; i < allowedRecipients.length; i += 10) {
      const batch = allowedRecipients.slice(i, i + 10);
      const usersSnap = await admin.firestore().collection("users").where(admin.firestore.FieldPath.documentId(), "in", batch).get();
      usersSnap.forEach((u) => {
        const t = u.data()?.fcmToken;
        if (t) {
          allTokens.push(t);
        }
      });
    }

    const sendPromises: Array<Promise<unknown>> = [];
    for (let i = 0; i < allTokens.length; i += 500) {
      const tokensBatch = allTokens.slice(i, i + 500);
      if (tokensBatch.length === 0) {
        continue;
      }
      const message: admin.messaging.MulticastMessage = {
        tokens: tokensBatch,
        notification: {
          title: notifTitle,
          body: notifBody,
        },
        android: androidConfig,
        data: {type: "reel", reelId: snapshot.id, actionUrl: `app://reel/${snapshot.id}`},
      };
      sendPromises.push(admin.messaging().sendEachForMulticast(message));
    }

    await Promise.all(writePromises);
    if (sendPromises.length === 0) {
      return null;
    }
    return Promise.all(sendPromises);
  });

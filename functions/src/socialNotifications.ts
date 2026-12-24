import * as functions from "firebase-functions";
import * as admin from "firebase-admin";
import {royalIdKey} from "./royalIdKey";

const REGION = "us-central1";
const androidConfig = {
  notification: {
    channelId: "high_importance_channel",
    clickAction: "FLUTTER_NOTIFICATION_CLICK",
    sound: "default",
  },
};

const MENTION_TOKEN_RE = /([#@])([A-Za-z0-9_ء-ي٠-٩\u0750-\u077F\uFB50-\uFDFF\uFE70-\uFEFF]+)/g;
const TRAILING_RE = /[.,!?:;،؛]+$/;

interface SocialContentParams {
  senderId: string;
  text: string;
  contentType: string;
  contentId: string;
  targetType: string;
  targetId: string;
  excerpt?: string;
  extraData?: Record<string, string>;
  /** إن كان المرسل حساباً خاصاً: المعرفات المسموح إشعارها فقط (متابعون + أصدقاء) */
  recipientFilter?: Set<string> | null;
}

function extractSocialTokens(text: string): {mentions: string[]; hashtags: string[]} {
  const mentions: string[] = [];
  const hashtags: string[] = [];
  const seenM = new Set<string>();
  const seenH = new Set<string>();
  MENTION_TOKEN_RE.lastIndex = 0;
  let m: RegExpExecArray | null;
  while ((m = MENTION_TOKEN_RE.exec(text)) !== null) {
    const symbol = m[1];
    const raw = m[2];
    const token = raw.replace(TRAILING_RE, "");
    if (!token) continue;
    if (symbol === "@") {
      if (!seenM.has(token)) {
        seenM.add(token);
        mentions.push(token);
      }
    } else if (symbol === "#") {
      const tag = token.toLowerCase();
      if (!seenH.has(tag)) {
        seenH.add(tag);
        hashtags.push(tag);
      }
    }
  }
  return {mentions, hashtags};
}

async function resolveMentionTokens(
  tokens: string[],
): Promise<Map<string, {uid: string; name: string; pic: string}>> {
  const resolved = new Map<string, {uid: string; name: string; pic: string}>();
  if (tokens.length === 0) return resolved;

  const db = admin.firestore();
  await Promise.all(
    tokens.slice(0, 10).map(async (token) => {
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
          resolved.set(token, {
            uid: snap.docs[0].id,
            name: (d.name || d.displayName || token).toString(),
            pic: (d.profilePic || d.photo || d.profile_pic || "").toString(),
          });
        }
      } catch (_) {}
    }),
  );
  return resolved;
}

function contentLabel(type: string): string {
  switch (type) {
    case "chat": return "محادثة";
    case "post": return "منشور";
    case "reel": return "ريلز";
    case "story": return "قصة";
    case "comment": return "تعليق على منشور";
    case "reel_comment": return "تعليق على ريلز";
    case "story_reply": return "رد على قصة";
    default: return "محتوى";
  }
}

async function notifyMentions(params: {
  senderId: string;
  senderName: string;
  senderPic: string;
  tokens: string[];
  contentType: string;
  contentId: string;
  targetType: string;
  targetId: string;
  excerpt: string;
  extraData?: Record<string, string>;
  recipientFilter?: Set<string> | null;
  blockedUids?: Set<string>;
}): Promise<void> {
  const resolved = await resolveMentionTokens(params.tokens);
  if (resolved.size === 0) return;

  const db = admin.firestore();
  const label = contentLabel(params.contentType);
  const short = params.excerpt.length > 60
    ? `${params.excerpt.slice(0, 60)}…`
    : params.excerpt;

  const tasks: Array<Promise<unknown>> = [];
  for (const [token, info] of resolved.entries()) {
    if (info.uid === params.senderId) continue;
    if (params.recipientFilter && !params.recipientFilter.has(info.uid)) continue;
    if (params.blockedUids?.has(info.uid)) continue;
    tasks.push((async () => {
      const userRef = db.collection("users").doc(info.uid);
      const userSnap = await userRef.get();
      const userData = userSnap.data() || {};
      const pushEnabled = userData.pushNotificationsEnabled ?? true;
      const internalEnabled = userData.internalNotificationsEnabled ?? true;
      if (!pushEnabled && !internalEnabled) return;

      const title = "تم الإشارة إليك 👑";
      const body = `${params.senderName} أشار إليك في ${label}: "${short}"`;
      const data: Record<string, string> = {
        type: "mention",
        targetType: params.targetType,
        targetId: params.targetId,
        senderId: params.senderId,
        ...(params.extraData || {}),
      };

      if (internalEnabled) {
        await db.collection("notifications").doc(info.uid)
          .collection("items").add({
            title,
            body,
            message: `${params.senderName} أشار إليك في ${label}`,
            type: "mention",
            read: false,
            timestamp: admin.firestore.FieldValue.serverTimestamp(),
            senderId: params.senderId,
            senderName: params.senderName,
            senderPic: params.senderPic,
            targetType: params.targetType,
            targetId: params.targetId,
            ...(params.extraData || {}),
          });
      }

      const token = userData.fcmToken;
      if (pushEnabled && token) {
        const message: admin.messaging.Message = {
          token,
          notification: {title, body},
          android: androidConfig,
          data,
        };
        await admin.messaging().send(message).catch(() => null);
      }
    })());
  }
  await Promise.all(tasks);
}

async function notifyHashtags(params: {
  senderId: string;
  senderName: string;
  senderPic: string;
  tags: string[];
  contentType: string;
  contentId: string;
  targetType: string;
  targetId: string;
  excerpt: string;
  extraData?: Record<string, string>;
  recipientFilter?: Set<string> | null;
  blockedUids?: Set<string>;
}): Promise<void> {
  const tags = Array.from(new Set(params.tags.map((t) => t.toLowerCase())));
  if (tags.length === 0) return;

  const db = admin.firestore();
  const label = contentLabel(params.contentType);
  const short = params.excerpt.length > 60
    ? `${params.excerpt.slice(0, 60)}…`
    : params.excerpt;
  const tagText = tags.map((t) => `#${t}`).join(" ");
  const title = "هاشتاق جديد 🔥";
  const body = `${params.senderName} استخدم ${tagText} في ${label}: "${short}"`;

  const pushTokens: string[] = [];
  let lastDoc: admin.firestore.QueryDocumentSnapshot | null = null;
  const pageSize = 400;

  // نسخ إشعارات داخلية على دفعات
  while (true) {
    let query = db.collection("users")
      .orderBy(admin.firestore.FieldPath.documentId())
      .limit(pageSize);
    if (lastDoc) {
      query = query.startAfter(lastDoc);
    }
    const snap = await query.get();
    if (snap.empty) break;

    const batch = db.batch();
    let batchCount = 0;
    for (const doc of snap.docs) {
      if (doc.id === params.senderId) continue;
      if (params.recipientFilter && !params.recipientFilter.has(doc.id)) continue;
      if (params.blockedUids?.has(doc.id)) continue;
      const data = doc.data() || {};
      const pushEnabled = data.pushNotificationsEnabled ?? true;
      const internalEnabled = data.internalNotificationsEnabled ?? true;
      if (!pushEnabled && !internalEnabled) continue;

      if (internalEnabled) {
        const itemRef = db.collection("notifications").doc(doc.id)
          .collection("items").doc();
        batch.set(itemRef, {
          title,
          body,
          message: `${params.senderName} استخدم هاشتاقات جديدة`,
          type: "hashtag",
          read: false,
          timestamp: admin.firestore.FieldValue.serverTimestamp(),
          senderId: params.senderId,
          senderName: params.senderName,
          senderPic: params.senderPic,
          targetType: params.targetType,
          targetId: params.targetId,
          tags,
          ...(params.extraData || {}),
        });
        batchCount++;
      }

      const fcm = data.fcmToken;
      if (pushEnabled && fcm) {
        pushTokens.push(fcm);
      }
    }

    if (batchCount > 0) {
      await batch.commit();
    }

    lastDoc = snap.docs[snap.docs.length - 1];
    if (snap.docs.length < pageSize) break;
  }

  // إرسال Push على دفعات (بحد أقصى 500 لكل دفعة)
  const data: Record<string, string> = {
    type: "hashtag",
    targetType: params.targetType,
    targetId: params.targetId,
    senderId: params.senderId,
    tags: tags.join(","),
    ...(params.extraData || {}),
  };

  for (let i = 0; i < pushTokens.length; i += 500) {
    const tokensBatch = pushTokens.slice(i, i + 500);
    if (tokensBatch.length === 0) continue;
    const message: admin.messaging.MulticastMessage = {
      tokens: tokensBatch,
      notification: {title, body},
      android: androidConfig,
      data,
    };
    await admin.messaging().sendEachForMulticast(message).catch(() => null);
  }
}

async function processSocialContent(params: SocialContentParams): Promise<void> {
  const {mentions, hashtags} = extractSocialTokens(params.text || "");
  if (mentions.length === 0 && hashtags.length === 0) return;

  const db = admin.firestore();
  const senderSnap = await db.collection("users").doc(params.senderId).get();
  const senderData = senderSnap.data() || {};
  const senderName = (senderData.name || senderData.displayName || "مستخدم").toString();
  const senderPic = (senderData.profilePic || senderData.photo || senderData.profile_pic || "").toString();
  const excerpt = params.excerpt ?? params.text ?? "";

  // الإشعارات مقتصرة على شبكة علاقات المُرسِل: متابعوه وأصدقاؤه فقط —
  // لا يصل أي إشعار (منشن/هاشتاق) من شخص ليس في شبكتك
  const recipientFilter = new Set<string>([
    ...((senderData.followers as string[] | undefined) ?? []),
    ...((senderData.friends as string[] | undefined) ?? []),
  ]);
  const blockedBySender = Array.isArray(senderData.blockedUsers)
    ? senderData.blockedUsers.filter((uid: unknown): uid is string => typeof uid === "string")
    : [];
  const blockedMe = await db.collection("users")
    .where("blockedUsers", "array-contains", params.senderId)
    .get();
  const blockedUids = new Set<string>([
    ...blockedBySender,
    ...blockedMe.docs.map((document) => document.id),
  ]);

  const jobs: Array<Promise<void>> = [];
  if (mentions.length > 0) {
    jobs.push(notifyMentions({
      senderId: params.senderId,
      senderName,
      senderPic,
      tokens: mentions,
      contentType: params.contentType,
      contentId: params.contentId,
      targetType: params.targetType,
      targetId: params.targetId,
      excerpt,
      extraData: params.extraData,
      recipientFilter,
      blockedUids,
    }));
  }
  if (hashtags.length > 0) {
    jobs.push(notifyHashtags({
      senderId: params.senderId,
      senderName,
      senderPic,
      tags: hashtags,
      contentType: params.contentType,
      contentId: params.contentId,
      targetType: params.targetType,
      targetId: params.targetId,
      excerpt,
      extraData: params.extraData,
      recipientFilter,
      blockedUids,
    }));
  }
  await Promise.all(jobs);
}

// ====== Triggers ======

export const sendChatSocialNotifications = functions
  .runWith({timeoutSeconds: 540, memory: "512MB"})
  .region(REGION)
  .firestore.document("chatRooms/{roomId}/messages/{messageId}")
  .onCreate(async (snapshot, context) => {
    const data = snapshot.data() || {};
    if (data.type === "gift") return null;
    const text = String(data.text || "");
    if (!text) return null;
    return processSocialContent({
      senderId: data.senderId,
      text,
      contentType: "chat",
      contentId: context.params.messageId,
      targetType: "chat",
      targetId: context.params.roomId,
      excerpt: text,
      extraData: {roomId: context.params.roomId},
    });
  });

export const sendPostSocialNotifications = functions
  .runWith({timeoutSeconds: 540, memory: "512MB"})
  .region(REGION)
  .firestore.document("posts/{postId}")
  .onCreate(async (snapshot, context) => {
    const data = snapshot.data() || {};
    const text = String(data.content || "");
    if (!text) return null;
    return processSocialContent({
      senderId: data.authorId,
      text,
      contentType: "post",
      contentId: context.params.postId,
      targetType: "post",
      targetId: context.params.postId,
      excerpt: text,
      extraData: {postId: context.params.postId},
    });
  });

export const sendReelSocialNotifications = functions
  .runWith({timeoutSeconds: 540, memory: "512MB"})
  .region(REGION)
  .firestore.document("reels/{reelId}")
  .onCreate(async (snapshot, context) => {
    const data = snapshot.data() || {};
    const text = String(data.caption || "");
    if (!text) return null;
    return processSocialContent({
      senderId: data.authorId,
      text,
      contentType: "reel",
      contentId: context.params.reelId,
      targetType: "reel",
      targetId: context.params.reelId,
      excerpt: text,
      extraData: {reelId: context.params.reelId},
    });
  });

export const sendStorySocialNotifications = functions
  .runWith({timeoutSeconds: 540, memory: "512MB"})
  .region(REGION)
  .firestore.document("stories/{storyId}")
  .onCreate(async (snapshot, context) => {
    const data = snapshot.data() || {};
    const text = `${data.storyText || ""} ${data.postContent || ""}`.trim();
    if (!text) return null;
    return processSocialContent({
      senderId: data.userId,
      text,
      contentType: "story",
      contentId: context.params.storyId,
      targetType: "story",
      targetId: context.params.storyId,
      excerpt: text,
      extraData: {storyId: context.params.storyId},
    });
  });

export const sendPostCommentSocialNotifications = functions
  .runWith({timeoutSeconds: 540, memory: "512MB"})
  .region(REGION)
  .firestore.document("posts/{postId}/comments/{commentId}")
  .onCreate(async (snapshot, context) => {
    const data = snapshot.data() || {};
    const text = String(data.text || "");
    if (!text) return null;
    return processSocialContent({
      senderId: data.userId,
      text,
      contentType: "comment",
      contentId: context.params.commentId,
      targetType: "post",
      targetId: context.params.postId,
      excerpt: text,
      extraData: {postId: context.params.postId, commentId: context.params.commentId},
    });
  });

export const sendReelCommentSocialNotifications = functions
  .runWith({timeoutSeconds: 540, memory: "512MB"})
  .region(REGION)
  .firestore.document("reels/{reelId}/comments/{commentId}")
  .onCreate(async (snapshot, context) => {
    const data = snapshot.data() || {};
    const text = String(data.text || "");
    if (!text) return null;
    return processSocialContent({
      senderId: data.userId,
      text,
      contentType: "reel_comment",
      contentId: context.params.commentId,
      targetType: "reel",
      targetId: context.params.reelId,
      excerpt: text,
      extraData: {reelId: context.params.reelId, commentId: context.params.commentId},
    });
  });

export const sendStoryReplySocialNotifications = functions
  .runWith({timeoutSeconds: 540, memory: "512MB"})
  .region(REGION)
  .firestore.document("stories/{storyId}/replies/{replyId}")
  .onCreate(async (snapshot, context) => {
    const data = snapshot.data() || {};
    const text = String(data.text || "");
    if (!text) return null;
    return processSocialContent({
      senderId: data.userId,
      text,
      contentType: "story_reply",
      contentId: context.params.replyId,
      targetType: "story",
      targetId: context.params.storyId,
      excerpt: text,
      extraData: {storyId: context.params.storyId},
    });
  });

export const sendFamilyMessageSocialNotifications = functions
  .runWith({timeoutSeconds: 540, memory: "512MB"})
  .region(REGION)
  .firestore.document("families/{familyId}/messages/{messageId}")
  .onCreate(async (snapshot, context) => {
    const data = snapshot.data() || {};
    const text = String(data.text || "");
    if (!text) return null;
    return processSocialContent({
      senderId: data.senderId,
      text,
      contentType: "chat",
      contentId: context.params.messageId,
      targetType: "family_chat",
      targetId: context.params.familyId,
      excerpt: text,
      extraData: {familyId: context.params.familyId},
    });
  });

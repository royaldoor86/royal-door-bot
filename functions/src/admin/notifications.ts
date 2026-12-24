// Cloud Function: إدارة الإشعارات (Push + سجل)
import * as functions from "firebase-functions";
import * as admin from "firebase-admin";

// Placeholder: إرسال إشعار Push Notification
export const sendPushNotification = functions.region("us-central1").https.onCall(async (data, context) => {
  if (!context.auth) throw new functions.https.HttpsError("unauthenticated", "يجب تسجيل الدخول");
  const adminDoc = await admin.firestore().collection("users").doc(context.auth.uid).get();
  const adminData = adminDoc.data() || {};
  const allowedRoles = new Set(["admin", "owner", "developer", "manager", "super_admin"]);
  if (!adminDoc.exists ||
    (!allowedRoles.has(adminData.role) &&
      adminData.isAdmin !== true && adminData.isOwner !== true)) {
    throw new functions.https.HttpsError("permission-denied", "غير مصرح");
  }
  const {targetUid, title, body, type, additionalData} = data;
  if (!targetUid || !title || !body) throw new functions.https.HttpsError("invalid-argument", "بيانات ناقصة");

  // إرسال إشعار عبر Firebase Messaging (إذا كان هناك توكن)
  const userDoc = await admin.firestore().collection("users").doc(targetUid).get();
  const fcmToken = userDoc.data()?.fcmToken;

  const fcmData = {type: type || "general", ...additionalData};

  if (fcmToken) {
    try {
      await admin.messaging().send({
        token: fcmToken,
        notification: {title, body},
        data: fcmData,
      });
    } catch (error: unknown) {
      const err = error as { code: string };
      if (err.code !== "messaging/registration-token-not-registered" &&
        err.code !== "messaging/invalid-registration-token") {
        throw error;
      }
      await userDoc.ref.update({fcmToken: admin.firestore.FieldValue.delete()});
    }
  }
  // تسجيل الإشعار في Firestore
  await admin.firestore().collection("notifications").doc(targetUid).collection("items").add({
    title,
    body,
    message: body,
    type: type || "general",
    data: additionalData || {},
    isRead: false,
    read: false,
    senderId: context.auth.uid,
    timestamp: admin.firestore.FieldValue.serverTimestamp(),
  });
  return {success: true};
});

// Cloud Function: إرسال إشعار لجميع المستخدمين (Broadcast)
export const sendBroadcastNotification = functions.region("us-central1").https.onCall(async (data, context) => {
  if (!context.auth) throw new functions.https.HttpsError("unauthenticated", "يجب تسجيل الدخول");

  // التحقق من صلاحيات المسؤول
  const adminDoc = await admin.firestore().collection("users").doc(context.auth.uid).get();
  const adminData = adminDoc.data() || {};
  const allowedRoles = new Set(["admin", "owner", "developer", "manager", "super_admin"]);

  if (!adminDoc.exists ||
    (!allowedRoles.has(adminData.role) &&
      adminData.isAdmin !== true && adminData.isOwner !== true)) {
    throw new functions.https.HttpsError("permission-denied", "غير مصرح");
  }

  const {title, body, type, data: additionalData, enablePush, enableInApp} = data;
  if (!title || !body) throw new functions.https.HttpsError("invalid-argument", "العنوان والمحتوى مطلوبان");

  try {
    // جلب جميع المستخدمين
    const usersSnapshot = await admin.firestore().collection("users").get();
    const users = usersSnapshot.docs;

    let successCount = 0;
    let failureCount = 0;
    const errors: string[] = [];

    // معالجة الإشعارات على دفعات
    const batchSize = 30; // دفعات صغيرة جداً
    const delayBetweenBatches = 300; // تأخير بين الدفعات

    // إرسال In-App notifications أولاً (أسرع)
    if (enableInApp) {
      for (let i = 0; i < users.length; i += batchSize) {
        const batch = users.slice(i, i + batchSize);

        const batchPromises = batch.map(async (userDoc) => {
          const userId = userDoc.id;

          try {
            await admin.firestore().collection("notifications").doc(userId).collection("items").add({
              title,
              body,
              type: type || "general",
              data: additionalData || {},
              isRead: false,
              senderId: context.auth.uid,
              timestamp: admin.firestore.FieldValue.serverTimestamp(),
              channel: "in-app",
            });
            successCount++;
          } catch (error: unknown) {
            failureCount++;
            errors.push(`In-App User ${userId}: ${(error as Error).message}`);
          }
        });

        await Promise.all(batchPromises);

        if (i + batchSize < users.length) {
          await new Promise((resolve) => setTimeout(resolve, delayBetweenBatches));
        }
      }
    }

    // إرسال Push notifications بشكل غير متزامن ومستقل
    if (enablePush) {
      // إرسال Push في الخلفية دون انتظار النتيجة
      sendPushNotificationsAsync(users, title, body, type || "general", additionalData || {})
        .catch((err) => console.error("Error in async push notifications:", err));
    }

    // تسجيل عملية البث في سجل النظام بشكل غير متزامن
    admin.firestore().collection("broadcast_logs").add({
      title,
      body,
      type: type || "general",
      senderId: context.auth.uid,
      totalUsers: users.length,
      successCount,
      failureCount,
      errors: errors.slice(0, 10),
      timestamp: admin.firestore.FieldValue.serverTimestamp(),
    }).catch((err) => console.error("Error logging broadcast:", err));

    return {
      success: true,
      totalUsers: users.length,
      successCount,
      failureCount,
      message: `تم إرسال الإشعار لـ ${successCount} من ${users.length} مستخدم`,
      pushStatus: enablePush ? "جاري الإرسال في الخلفية" : "معطل",
    };
  } catch (error: unknown) {
    console.error("Error in broadcast notification:", error);
    throw new functions.https.HttpsError("internal", (error as Error).message);
  }
});

export const sendGlobalAppNotification = functions
  .runWith({timeoutSeconds: 540, memory: "1GB"})
  .region("us-central1")
  .https.onCall(async (data, context) => {
    if (!context.auth) {
      throw new functions.https.HttpsError("unauthenticated", "يجب تسجيل الدخول");
    }

    const db = admin.firestore();
    const [adminSnapshot, authUser] = await Promise.all([
      db.collection("users").doc(context.auth.uid).get(),
      admin.auth().getUser(context.auth.uid),
    ]);
    const adminData = adminSnapshot.data() || {};
    const privilegedEmails = new Set([
      "royaldoor86@gmail.com",
      "doorty86@gmail.com",
      "amjidhadi96@gmail.com",
      "shahadhadi.h@gmail.com",
    ]);
    const allowedRoles = new Set(["admin", "owner", "developer", "manager", "super_admin"]);
    const authorized = (adminSnapshot.exists && (
      allowedRoles.has(adminData.role) || adminData.isAdmin === true || adminData.isOwner === true
    )) || Boolean(authUser.email && privilegedEmails.has(authUser.email.toLowerCase()));
    if (!authorized) {
      throw new functions.https.HttpsError("permission-denied", "غير مصرح بإرسال إشعار عام");
    }

    const title = typeof data?.title === "string" ? data.title.trim() : "";
    const body = typeof data?.body === "string" ? data.body.trim() : "";
    if (!title || title.length > 100 || !body || body.length > 1000) {
      throw new functions.https.HttpsError(
        "invalid-argument",
        "العنوان مطلوب وبحد أقصى 100 حرف، والمحتوى مطلوب وبحد أقصى 1000 حرف",
      );
    }
    if (data?.confirmAll !== true) {
      throw new functions.https.HttpsError("failed-precondition", "يلزم تأكيد الإرسال لجميع الأجهزة");
    }

    const rateLimitRef = db.collection("notification_broadcast_limits").doc(context.auth.uid);
    await db.runTransaction(async (transaction) => {
      const current = await transaction.get(rateLimitRef);
      const lastSentAt = current.data()?.lastSentAt;
      if (lastSentAt?.toMillis && Date.now() - lastSentAt.toMillis() < 60_000) {
        throw new functions.https.HttpsError(
          "resource-exhausted",
          "انتظر دقيقة قبل إرسال إشعار عام آخر",
        );
      }
      transaction.set(rateLimitRef, {
        lastSentAt: admin.firestore.FieldValue.serverTimestamp(),
        adminUid: context.auth!.uid,
      }, {merge: true});
    });

    const tokenOwners = new Map<string, FirebaseFirestore.DocumentReference[]>();
    let page = await db.collection("users")
      .orderBy(admin.firestore.FieldPath.documentId())
      .limit(500)
      .get();
    while (!page.empty) {
      for (const user of page.docs) {
        const token = user.data().fcmToken;
        if (typeof token !== "string" || !token.trim()) continue;
        const normalizedToken = token.trim();
        const refs = tokenOwners.get(normalizedToken) || [];
        refs.push(user.ref);
        tokenOwners.set(normalizedToken, refs);
      }
      if (tokenOwners.size > 100_000) {
        throw new functions.https.HttpsError(
          "resource-exhausted",
          "عدد الأجهزة المسجلة يتجاوز حد الإرسال الآمن؛ استخدم مهمة إرسال مجدولة",
        );
      }
      const lastDocument = page.docs[page.docs.length - 1];
      page = await db.collection("users")
        .orderBy(admin.firestore.FieldPath.documentId())
        .startAfter(lastDocument)
        .limit(500)
        .get();
    }

    const tokens = [...tokenOwners.keys()];
    const invalidTokens = new Set<string>();
    let acceptedCount = 0;
    let failedCount = 0;
    const broadcastId = db.collection("broadcast_logs").doc().id;

    for (let offset = 0; offset < tokens.length; offset += 500) {
      const batchTokens = tokens.slice(offset, offset + 500);
      const response = await admin.messaging().sendEachForMulticast({
        tokens: batchTokens,
        notification: {title, body},
        data: {type: "global_announcement", broadcastId},
        android: {priority: "high"},
        apns: {payload: {aps: {sound: "default"}}},
      });
      acceptedCount += response.successCount;
      failedCount += response.failureCount;
      response.responses.forEach((result, index) => {
        const code = result.error?.code;
        if (code === "messaging/registration-token-not-registered" ||
            code === "messaging/invalid-registration-token") {
          invalidTokens.add(batchTokens[index]);
        }
      });
    }

    const invalidRefs = [...invalidTokens].flatMap((token) =>
      (tokenOwners.get(token) || []).map((ref) => ({ref, token})),
    );
    for (let offset = 0; offset < invalidRefs.length; offset += 400) {
      const entries = invalidRefs.slice(offset, offset + 400);
      const snapshots = await db.getAll(...entries.map((entry) => entry.ref));
      const batch = db.batch();
      snapshots.forEach((snapshot, index) => {
        if (snapshot.data()?.fcmToken === entries[index].token) {
          batch.update(snapshot.ref, {fcmToken: admin.firestore.FieldValue.delete()});
        }
      });
      if (snapshots.length) await batch.commit();
    }

    await db.collection("broadcast_logs").doc(broadcastId).set({
      kind: "global_app_push",
      title,
      body,
      senderId: context.auth.uid,
      targetDeviceCount: tokens.length,
      acceptedCount,
      failedCount,
      invalidTokenCount: invalidTokens.size,
      timestamp: admin.firestore.FieldValue.serverTimestamp(),
    });

    return {
      success: true,
      targetDeviceCount: tokens.length,
      acceptedCount,
      failedCount,
      invalidTokenCount: invalidTokens.size,
    };
  });

/**
 * Sends push notifications to a list of users asynchronously using Firebase Messaging.
 *
 * @param {admin.firestore.QueryDocumentSnapshot[]} users Array of Firestore document snapshots for users.
 * @param {string} title The notification title.
 * @param {string} body The notification body content.
 * @param {string} type The type of notification.
 * @param {Record<string, string>} data Additional data to include in the notification payload.
 */
async function sendPushNotificationsAsync(
  users: admin.firestore.QueryDocumentSnapshot[],
  title: string,
  body: string,
  type: string,
  data: Record<string, string>
): Promise<void> {
  const batchSize = 100;
  const delayBetweenBatches = 500;

  for (let i = 0; i < users.length; i += batchSize) {
    const batch = users.slice(i, i + batchSize);

    const batchPromises = batch.map(async (userDoc) => {
      const userData = userDoc.data();
      const fcmToken = userData.fcmToken;

      if (!fcmToken) return;

      try {
        await admin.messaging().send({
          token: fcmToken,
          notification: {title, body},
          data: {
            type,
            ...data,
          },
        });
      } catch (error: unknown) {
        const err = error as { code: string };
        // معالجة التوكنات غير الصالحة
        if (err.code === "messaging/registration-token-not-registered" ||
          err.code === "messaging/invalid-registration-token") {
          await userDoc.ref.update({fcmToken: admin.firestore.FieldValue.delete()});
        }
        // تجاهل الأخطاء الأخرى
      }
    });

    await Promise.all(batchPromises);

    if (i + batchSize < users.length) {
      await new Promise((resolve) => setTimeout(resolve, delayBetweenBatches));
    }
  }
}

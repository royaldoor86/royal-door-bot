import * as admin from "firebase-admin";

export interface LoyaltyNotification {
  type: string;
  title: string;
  message: string;
  data?: Record<string, string | number | boolean>;
}

export function queueLoyaltyInboxNotification(
  transaction: FirebaseFirestore.Transaction,
  uid: string,
  notification: LoyaltyNotification,
): string {
  const notificationRef = admin.firestore()
    .collection("notifications")
    .doc(uid)
    .collection("items")
    .doc();
  const timestamp = admin.firestore.FieldValue.serverTimestamp();

  transaction.set(notificationRef, {
    title: notification.title,
    message: notification.message,
    body: notification.message,
    type: notification.type,
    data: notification.data ?? {},
    senderId: "system",
    channel: "in-app",
    isRead: false,
    read: false,
    timestamp,
    sentAt: timestamp,
  });
  return notificationRef.id;
}

export async function sendLoyaltyPush(
  uid: string,
  notification: LoyaltyNotification,
  notificationId?: string,
): Promise<void> {
  try {
    const userRef = admin.firestore().collection("users").doc(uid);
    const userSnapshot = await userRef.get();
    const user = userSnapshot.data() || {};
    const token = typeof user.fcmToken === "string" ? user.fcmToken.trim() : "";
    if (!token || user.pushNotificationsEnabled === false ||
        user.rewardNotificationsEnabled === false) return;

    const data = Object.fromEntries(
      Object.entries({
        type: notification.type,
        notificationId: notificationId ?? "",
        ...(notification.data ?? {}),
      }).map(([key, value]) => [key, String(value)]),
    );
    await admin.messaging().send({
      token,
      notification: {
        title: notification.title,
        body: notification.message,
      },
      android: {
        notification: {channelId: "high_importance_channel", sound: "default"},
      },
      data,
    });
  } catch (error) {
    const code = (error as {code?: string})?.code;
    if (code === "messaging/registration-token-not-registered" ||
        code === "messaging/invalid-registration-token") {
      await admin.firestore().collection("users").doc(uid).update({
        fcmToken: admin.firestore.FieldValue.delete(),
      }).catch(() => undefined);
      return;
    }
    console.error("Loyalty push notification failed", {uid, type: notification.type, error});
  }
}
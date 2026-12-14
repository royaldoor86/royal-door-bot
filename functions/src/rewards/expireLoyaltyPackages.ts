import * as functions from "firebase-functions";
import * as admin from "firebase-admin";
import {sendLoyaltyPush} from "./loyaltyNotifications";

export const expireLoyaltyPackages = functions
  .region("us-central1")
  .pubsub.schedule("0 */1 * * *")
  .timeZone("Asia/Baghdad")
  .onRun(async () => {
    const db = admin.firestore();
    const now = admin.firestore.Timestamp.now();
    const snapshot = await db.collectionGroup("active_rewards")
      .where("status", "==", "active")
      .get();

    let batch = db.batch();
    let changed = 0;
    let batchPackageCount = 0;
    let pendingPushes: Array<{
      uid: string;
      id: string;
      notification: {type: string; title: string; message: string; data: Record<string, string>};
    }> = [];

    const commitBatch = async () => {
      await batch.commit();
      await Promise.all(pendingPushes.map(({uid, id, notification}) =>
        sendLoyaltyPush(uid, notification, id)));
      pendingPushes = [];
      batch = db.batch();
      batchPackageCount = 0;
    };

    for (const doc of snapshot.docs) {
      const data = doc.data();
      const endTime = data.endTime?.toDate?.() as Date | undefined;
      const loyaltyPackageId = data.metadata?.loyaltyPackageId;
      if (!loyaltyPackageId || !endTime || now.toDate() < endTime) continue;

      const userRef = doc.ref.parent.parent;
      if (!userRef) continue;

      batch.set(userRef.collection("completed_rewards").doc(doc.id), {
        ...data,
        status: "completed",
        completedAt: admin.firestore.FieldValue.serverTimestamp(),
        finalizationReason: "endTime_reached",
      });
      batch.delete(doc.ref);
      const notificationRef = db.collection("notifications")
        .doc(userRef.id)
        .collection("items")
        .doc();
      const notification = {
        type: "package_finalized",
        title: "اكتملت باقة الولاء",
        message: `انتهت باقة ${String(data.packageName ?? "الولاء")}. تمت أرشفة نتائجها.`,
        data: {rewardId: doc.id, packageId: String(loyaltyPackageId)},
      };
      batch.set(notificationRef, {
        ...notification,
        body: notification.message,
        senderId: "system",
        channel: "in-app",
        isRead: false,
        read: false,
        timestamp: admin.firestore.FieldValue.serverTimestamp(),
        sentAt: admin.firestore.FieldValue.serverTimestamp(),
      });
      pendingPushes.push({uid: userRef.id, id: notificationRef.id, notification});
      changed++;
      batchPackageCount++;

      if (batchPackageCount >= 150) {
        await commitBatch();
      }
    }

    if (batchPackageCount > 0) await commitBatch();
    console.log(`Expired loyalty packages: ${changed}`);
    return null;
  });

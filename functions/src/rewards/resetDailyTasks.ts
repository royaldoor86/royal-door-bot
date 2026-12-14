import * as functions from "firebase-functions";
import * as admin from "firebase-admin";

// Scheduled Function: Reset daily tasks for all users every day at 3 AM UTC
export const resetDailyTasks = functions.pubsub.schedule("0 3 * * *").timeZone("UTC").onRun(async () => {
  const db = admin.firestore();
  const dailyTasksRef = db.collection("daily_tasks");
  const snapshot = await dailyTasksRef.get();
  const batch = db.batch();

  snapshot.forEach((doc) => {
    // إعادة تعيين جميع المهام إلى false
    const data = doc.data();
    const resetData: Record<string, boolean> = {};
    for (const key in data) {
      if (Object.prototype.hasOwnProperty.call(data, key)) {
        resetData[key] = false;
      }
    }
    batch.set(doc.ref, resetData, {merge: true});
  });

  await batch.commit();

  const now = admin.firestore.Timestamp.now();
  const cutoff = admin.firestore.Timestamp.fromMillis(
    now.toMillis() - 30 * 24 * 60 * 60 * 1000,
  );
  const expiredSessions = await db.collection("daily_task_ad_sessions")
    .where("expiresAt", "<", now)
    .get();
  const expiredLedgers = await db.collectionGroup("days")
    .where("lastUpdate", "<", cutoff)
    .get();
  const staleRefs = [
    ...expiredSessions.docs.map((doc) => doc.ref),
    ...expiredLedgers.docs.map((doc) => doc.ref),
  ];
  for (let offset = 0; offset < staleRefs.length; offset += 400) {
    const cleanupBatch = db.batch();
    for (const reference of staleRefs.slice(offset, offset + 400)) {
      cleanupBatch.delete(reference);
    }
    await cleanupBatch.commit();
  }

  console.log("تمت إعادة تعيين جميع المهام اليومية لكل المستخدمين");
  return null;
});

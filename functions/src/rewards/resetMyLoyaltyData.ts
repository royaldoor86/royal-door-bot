import * as functions from "firebase-functions";
import * as admin from "firebase-admin";

export const resetMyLoyaltyData = functions.region("us-central1").https.onCall(async (data, context) => {
  if (!context.auth) {
    throw new functions.https.HttpsError("unauthenticated", "يجب تسجيل الدخول أولاً");
  }

  const db = admin.firestore();
  const userRef = db.collection("users").doc(context.auth.uid);
  const activeRef = userRef.collection("active_rewards");
  const activeSnapshot = await activeRef.get();
  const activeDocs = activeSnapshot.docs;

  await db.runTransaction(async (transaction) => {
    for (const doc of activeDocs) {
      transaction.set(userRef.collection("completed_rewards").doc(doc.id), {
        ...doc.data(),
        status: "completed",
        completedAt: admin.firestore.FieldValue.serverTimestamp(),
        finalizationReason: "manual_reset",
      });
      transaction.delete(doc.ref);
    }

    transaction.update(userRef, {
      loyaltyGems: 0,
      loyaltyDinarBalance: 0,
    });
    transaction.update(userRef, {
      loyalty_gems: admin.firestore.FieldValue.delete(),
      loyalty_dinar_balance: admin.firestore.FieldValue.delete(),
      rewardGems: admin.firestore.FieldValue.delete(),
      rewardPoints: admin.firestore.FieldValue.delete(),
      rewardStars: admin.firestore.FieldValue.delete(),
      rewards_wallet_points: admin.firestore.FieldValue.delete(),
      rewards_wallet_stars: admin.firestore.FieldValue.delete(),
      harvest_wallet: admin.firestore.FieldValue.delete(),
      harvestWallet: admin.firestore.FieldValue.delete(),
      harvest_stars_wallet: admin.firestore.FieldValue.delete(),
      harvestStarsWallet: admin.firestore.FieldValue.delete(),
    });

    transaction.delete(userRef.collection("loyalty_status").doc("status"));
  });

  return {success: true, deletedPackages: activeDocs.length};
});

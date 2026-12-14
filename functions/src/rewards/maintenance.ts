import * as admin from "firebase-admin";
import * as functions from "firebase-functions";

export async function assertRewardsAvailable(): Promise<void> {
  const db = admin.firestore();
  const [systemSettings, rewardSettings] = await Promise.all([
    db.collection("system_settings").doc("global").get(),
    db.collection("settings").doc("reward_config").get(),
  ]);

  if (systemSettings.get("isMaintenanceMode") === true ||
      rewardSettings.get("is_maintenance") === true) {
    throw new functions.https.HttpsError(
      "failed-precondition",
      "نظام الولاء في وضع الصيانة حالياً",
    );
  }
}
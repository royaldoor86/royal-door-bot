import * as admin from "firebase-admin";
import {onRequest} from "firebase-functions/v2/https";
import {defineSecret} from "firebase-functions/params";
import {timingSafeEqual} from "crypto";

const POINTS_PER_DOLLAR = 100;
const cpaLeadPostbackPassword = defineSecret("CPALEAD_POSTBACK_PASSWORD");

const queryValue = (value: unknown): string => {
  if (Array.isArray(value)) return String(value[0] ?? "").trim();
  return String(value ?? "").trim();
};

const validPassword = (provided: string, expected: string): boolean => {
  if (!provided || !expected) return false;
  const providedBuffer = Buffer.from(provided);
  const expectedBuffer = Buffer.from(expected);
  return providedBuffer.length === expectedBuffer.length &&
    timingSafeEqual(providedBuffer, expectedBuffer);
};

export const cpaLeadPostback = onRequest(
  {region: "us-central1", secrets: [cpaLeadPostbackPassword]},
  async (request, response) => {
    if (request.method !== "GET") {
      response.status(405).send("GET required");
      return;
    }

    try {
    const subid = queryValue(request.query.subid);
    const leadId = queryValue(request.query.lead_id);
    const payout = Number(queryValue(request.query.payout));
    const password = queryValue(request.query.password);
    const expectedPassword = cpaLeadPostbackPassword.value();

    if (!validPassword(password, expectedPassword)) {
      response.status(403).send("Invalid postback password");
      return;
    }
    if (!subid || !leadId || !Number.isFinite(payout) || payout <= 0 || payout > 100000) {
      response.status(400).send("Invalid postback parameters");
      return;
    }

    const points = Math.floor(payout * POINTS_PER_DOLLAR);
    if (points < 1) {
      response.status(400).send("Payout is below the minimum reward");
      return;
    }

    // CPAlead's built-in tester uses a placeholder subid. Accept the test
    // request without crediting any account.
    if (subid === "test_subid" || subid.startsWith("test_")) {
      response.status(200).send("Test postback received");
      return;
    }

    const db = admin.firestore();
    const conversionRef = db.collection("cpalead_conversions").doc(leadId);
    const userRef = db.collection("users").doc(subid);
    let duplicate = false;

    await db.runTransaction(async (transaction) => {
      const conversionSnap = await transaction.get(conversionRef);
      if (conversionSnap.exists) {
        duplicate = true;
        return;
      }

      const userSnap = await transaction.get(userRef);
      if (!userSnap.exists) {
        throw new Error("USER_NOT_FOUND");
      }

      const userData = userSnap.data() ?? {};
      const userUpdate: Record<string, unknown> = {
        points: admin.firestore.FieldValue.increment(points),
      };
      // A confirmed CPAlead conversion completes the offerwall task when it
      // is the user's current Royal Task Center step.
      if (Number(userData.reward_task_step ?? 1) === 6) {
        userUpdate.reward_task_step = admin.firestore.FieldValue.increment(1);
        userUpdate.total_activity_count = admin.firestore.FieldValue.increment(1);
        userUpdate.vault_progress = admin.firestore.FieldValue.increment(1);
      }
      transaction.update(userRef, userUpdate);
      transaction.create(conversionRef, {
        userId: subid,
        leadId,
        payout,
        points,
        campaignId: queryValue(request.query.campaign_id),
        campaignName: queryValue(request.query.campaign_name),
        country: queryValue(request.query.country_iso),
        createdAt: admin.firestore.FieldValue.serverTimestamp(),
      });
    });

    response.status(200).send(duplicate ? "Duplicate lead ignored" : "OK");
    } catch (error) {
    if (error instanceof Error && error.message === "USER_NOT_FOUND") {
      response.status(404).send("Unknown subid: use the Firebase UID from the offerwall URL");
      return;
    }
    console.error("CPAlead postback failed", error);
    response.status(500).send("Internal Server Error");
    }
  },
);
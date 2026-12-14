import * as admin from "firebase-admin";
import * as crypto from "crypto";
import * as functions from "firebase-functions";
import {onCall, HttpsError, CallableRequest} from "firebase-functions/v2/https";
import {LoyaltyNotification, queueLoyaltyInboxNotification, sendLoyaltyPush} from "./loyaltyNotifications";

const REWARDED_AD_UNIT_ID = "ca-app-pub-1646604112484796/3748690193";
const SESSION_TTL_MS = 60 * 60 * 1000;
const SSV_KEYS_URL = "https://www.gstatic.com/admob/reward/verifier-keys.json";

type TaskCategory = Record<string, any>;
type RewardUpdate = Record<string, number>;

let cachedAdMobKeys: {expiresAt: number; keys: Map<number, string>} | null = null;

const defaultAdTasks: Record<string, unknown>[] = [
  {id: "ad_task_1", title: "المهمة 1: دعم المملكة", type: "star", reward: 5, order: 1},
  {id: "ad_task_2", title: "المهمة 2: كنز الياقوت", type: "point", reward: 5, order: 2},
  {id: "ad_task_3", title: "المهمة 3: هدية الملوك", type: "star", reward: 7, order: 3},
  {id: "ad_task_4", title: "المهمة 4: نقطة التاج", type: "point", reward: 7, order: 4},
  {id: "ad_task_5", title: "المهمة 5: وسام الاستحقاق", type: "star", reward: 10, order: 5},
  {id: "ad_task_6", title: "المهمة 6: الياقوت النادر", type: "point", reward: 10, order: 6},
  {id: "ad_task_7", title: "المهمة 7: ثروة القصر", type: "star", reward: 12, order: 7},
  {id: "ad_task_8", title: "المهمة 8: ماسة الامبراطور", type: "point", reward: 12, order: 8},
  {id: "ad_task_9", title: "المهمة 9: خبرة ملكية", type: "xp", reward: 15, order: 9},
  {id: "ad_task_10", title: "المهمة 10: الجائزة الكبرى", type: "xp", reward: 20, order: 10},
];

function taskCategoriesFrom(templateData: Record<string, any> | undefined): TaskCategory[] {
  return templateData && Array.isArray(templateData.tasks)
    ? templateData.tasks
    : [{category: "المهام الملكية اليومية", tasks: defaultAdTasks}];
}

function taskFromCategories(categories: TaskCategory[], taskId: string): Record<string, any> | null {
  for (const category of categories) {
    if (!Array.isArray(category.tasks)) continue;
    const found = category.tasks.find((task: Record<string, any>) => task.id === taskId);
    if (found) return found;
  }
  return defaultAdTasks.find((task) => task.id === taskId) as Record<string, any> | undefined ?? null;
}

function rewardUpdateForTask(task: Record<string, any>): RewardUpdate {
  const amount = (value: unknown) => Number(value);
  if (task.type === "star" || task.type === "point" || task.type === "xp") {
    const reward = amount(task.reward);
    if (!Number.isSafeInteger(reward) || reward <= 0) {
      throw new HttpsError("failed-precondition", "قيمة مكافأة المهمة غير صالحة");
    }
    return {[task.type === "star" ? "stars" : task.type === "point" ? "points" : "royalXP"]: reward};
  }
  if (task.type === "both") {
    const stars = amount(task.star_reward);
    const points = amount(task.point_reward);
    if (!Number.isSafeInteger(stars) || stars < 0 ||
        !Number.isSafeInteger(points) || points < 0 || stars + points <= 0) {
      throw new HttpsError("failed-precondition", "قيمة مكافأة المهمة غير صالحة");
    }
    return {stars, points};
  }
  throw new HttpsError("failed-precondition", "نوع مكافأة المهمة غير مدعوم");
}

function utcDayKey(date = new Date()): string {
  return date.toISOString().slice(0, 10);
}

export const createDailyTaskAdSession = onCall(
  {region: "us-central1", enforceAppCheck: true},
  async (request: CallableRequest) => {
  const uid = request.auth?.uid;
  if (!uid) {
    throw new HttpsError("unauthenticated", "يجب تسجيل الدخول");
  }
  const taskId = typeof request.data?.taskId === "string" ? request.data.taskId.trim() : "";
  if (!taskId) {
    throw new HttpsError("invalid-argument", "معرف المهمة (taskId) مطلوب");
  }

  const db = admin.firestore();
  const templateSnap = await db.collection("daily_tasks_templates").doc("ar").get();
  const categories = taskCategoriesFrom(templateSnap.data());
  const task = taskFromCategories(categories, taskId);
  if (!task) {
    throw new HttpsError("not-found", "المهمة غير موجودة في القالب");
  }
  const updates = rewardUpdateForTask(task);
  const taskList = categories.flatMap((category) => Array.isArray(category.tasks) ? category.tasks : []);
  const order = Number(task.order ?? 0);
  const previousTask = order > 1
    ? taskList.find((candidate: Record<string, any>) => Number(candidate.order) === order - 1)
    : undefined;
  if (order > 1 && !previousTask) {
    throw new HttpsError("failed-precondition", "ترتيب المهمة غير مكتمل في القالب");
  }

  const dayKey = utcDayKey();
  const sessionId = crypto.createHash("sha256")
    .update(`${uid}:${dayKey}:${taskId}`)
    .digest("hex");
  const sessionRef = db.collection("daily_task_ad_sessions").doc(sessionId);
  const tasksRef = db.collection("daily_tasks").doc(uid)
    .collection("days").doc(dayKey);
  const userRef = db.collection("users").doc(uid);
  const now = Date.now();

  await db.runTransaction(async (transaction) => {
    const [sessionSnap, tasksSnap, userSnap] = await Promise.all([
      transaction.get(sessionRef),
      transaction.get(tasksRef),
      transaction.get(userRef),
    ]);
    if (!userSnap.exists) throw new HttpsError("not-found", "حساب المستخدم غير موجود");

    const tasks = tasksSnap.exists ? tasksSnap.data() || {} : {};
    if (tasks[taskId] === true) {
      throw new HttpsError("already-exists", "تم استلام مكافأة هذه المهمة بالفعل");
    }
    if (previousTask && tasks[String(previousTask.id)] !== true) {
      throw new HttpsError("failed-precondition", "يجب إكمال المهمة السابقة أولاً");
    }

    const existing = sessionSnap.data();
    if (existing?.status === "pending" &&
      existing.expiresAt?.toMillis?.() > now) {
      return;
    }

    transaction.set(sessionRef, {
      type: "dailyTask",
      uid,
      taskId,
      title: String(task.title ?? ""),
      dayKey,
      order,
      previousTaskId: previousTask ? String(previousTask.id) : null,
      updates,
      status: "pending",
      createdAt: admin.firestore.FieldValue.serverTimestamp(),
      expiresAt: admin.firestore.Timestamp.fromMillis(now + SESSION_TTL_MS),
    });
  });

  return {sessionId};
  },
);

export const completeDailyTaskV2 = onCall(
  {region: "us-central1", enforceAppCheck: true},
  async (request: CallableRequest) => {
    if (!request.auth) throw new HttpsError("unauthenticated", "يجب تسجيل الدخول");
    throw new HttpsError(
      "failed-precondition",
      "تُمنح مكافأة المهمة بعد التحقق من إعلان المكافأة",
    );
  },
);

async function getAdMobPublicKeys(): Promise<Map<number, string>> {
  if (cachedAdMobKeys && cachedAdMobKeys.expiresAt > Date.now()) {
    return cachedAdMobKeys.keys;
  }
  const response = await fetch(SSV_KEYS_URL);
  if (!response.ok) throw new Error(`AdMob key server returned ${response.status}`);
  const payload = await response.json() as {keys?: Array<{keyId: number; pem: string}>};
  const keys = new Map<number, string>();
  for (const key of payload.keys || []) {
    if (Number.isSafeInteger(key.keyId) && typeof key.pem === "string") {
      keys.set(key.keyId, key.pem.replace(/\\n/g, "\n"));
    }
  }
  if (keys.size === 0) throw new Error("AdMob public key list is empty");
  cachedAdMobKeys = {keys, expiresAt: Date.now() + 12 * 60 * 60 * 1000};
  return keys;
}

async function verifyAdMobCallback(rawQuery: string): Promise<URLSearchParams> {
  const parts = rawQuery.split("&");
  if (parts.length < 3 || !parts[parts.length - 2].startsWith("signature=") ||
      !parts[parts.length - 1].startsWith("key_id=")) {
    throw new Error("Malformed AdMob signature parameters");
  }
  const signedQuery = parts.slice(0, -2).join("&");
  const params = new URLSearchParams(rawQuery);
  const signature = params.get("signature");
  const keyId = Number(params.get("key_id"));
  if (!signedQuery || !signature || !Number.isSafeInteger(keyId)) {
    throw new Error("Missing AdMob signature fields");
  }
  const pem = (await getAdMobPublicKeys()).get(keyId);
  if (!pem) throw new Error("Unknown AdMob signing key");
  const signatureBytes = Buffer.from(
    signature.replace(/-/g, "+").replace(/_/g, "/"),
    "base64",
  );
  const valid = crypto.verify(
    "sha256",
    Buffer.from(signedQuery, "utf8"),
    {key: pem, dsaEncoding: "der"},
    signatureBytes,
  );
  if (!valid) throw new Error("Invalid AdMob signature");
  return params;
}

export const adMobRewardSsv = functions.region("us-central1").https.onRequest(async (request, response) => {
  if (request.method !== "GET") {
    response.status(405).send("Method not allowed");
    return;
  }
  const rawQuery = request.originalUrl.split("?")[1] || "";
  let params: URLSearchParams;
  try {
    params = await verifyAdMobCallback(rawQuery);
  } catch (error) {
    console.warn("Rejected AdMob SSV signature", error);
    response.status(400).send("Invalid signature");
    return;
  }

  const uid = params.get("user_id") || "";
  const sessionId = params.get("custom_data") || "";
  const transactionId = params.get("transaction_id") || "";
  if (params.get("ad_unit") !== REWARDED_AD_UNIT_ID || !uid ||
      !/^[a-f0-9]{32,64}$/i.test(transactionId) || !/^[a-f0-9]{64}$/.test(sessionId)) {
    response.status(400).send("Invalid reward callback");
    return;
  }

  const db = admin.firestore();
  const sessionRef = db.collection("daily_task_ad_sessions").doc(sessionId);
  const initialSession = await sessionRef.get();
  if (!initialSession.exists) {
    response.status(400).send("Unknown reward session");
    return;
  }
  const sessionDayKey = String(initialSession.data()?.dayKey ?? "");
  const sessionType = String(initialSession.data()?.type ?? "dailyTask");
  if (!/^\d{4}-\d{2}-\d{2}$/.test(sessionDayKey)) {
    response.status(400).send("Invalid reward session");
    return;
  }
  if (!["dailyTask", "royalCenter"].includes(sessionType)) {
    response.status(400).send("Invalid reward session type");
    return;
  }
  const tasksRef = sessionType === "dailyTask"
    ? db.collection("daily_tasks").doc(uid).collection("days").doc(sessionDayKey)
    : null;
  const userRef = db.collection("users").doc(uid);
  const transactionRef = db.collection("admob_reward_transactions").doc(transactionId);
  let pushNotification: LoyaltyNotification | null = null;
  let pushNotificationId = "";
  try {
    const credited = await db.runTransaction(async (transaction) => {
      pushNotification = null;
      pushNotificationId = "";
      const [transactionSnap, sessionSnap, tasksSnap, userSnap] = await Promise.all([
        transaction.get(transactionRef),
        transaction.get(sessionRef),
        tasksRef ? transaction.get(tasksRef) : Promise.resolve(null),
        transaction.get(userRef),
      ]);
      if (transactionSnap.exists) return false;
      if (!sessionSnap.exists || !userSnap.exists) throw new Error("Unknown reward session");

      const session = sessionSnap.data() || {};
      const now = Date.now();
        if (session.uid !== uid || session.type !== sessionType || session.status !== "pending" ||
          session.dayKey !== sessionDayKey ||
            sessionType === "royalCenter" && sessionDayKey !== utcDayKey() ||
          !(session.expiresAt instanceof admin.firestore.Timestamp) ||
          session.expiresAt.toMillis() < now) {
        throw new Error("Expired or mismatched reward session");
      }

      const updates = session.updates as Record<string, number>;
      const userUpdates: Record<string, unknown> = {};
      for (const [field, amount] of Object.entries(updates)) {
        if (!["points", "stars", "royalXP"].includes(field) ||
            !Number.isSafeInteger(amount) || amount < 0) {
          throw new Error("Invalid reward payload");
        }
        userUpdates[field] = admin.firestore.FieldValue.increment(amount);
      }

      if (sessionType === "dailyTask") {
        const tasks = tasksSnap?.exists ? tasksSnap.data() || {} : {};
        if (tasks[session.taskId] === true ||
            (session.previousTaskId && tasks[session.previousTaskId] !== true)) {
          throw new Error("Task is already claimed or out of order");
        }
        transaction.set(tasksRef!, {
          [session.taskId]: true,
          lastUpdate: admin.firestore.FieldValue.serverTimestamp(),
        }, {merge: true});
      } else {
        const userData = userSnap.data() || {};
        const completedTasks = Array.isArray(userData.royal_tasks_completed)
          ? userData.royal_tasks_completed as string[]
          : [];
        const sameCycle = userData.royal_task_cycle_date === sessionDayKey;
        const effectiveCompleted = sameCycle ? completedTasks : [];
        if (effectiveCompleted.includes(String(session.taskType))) {
          throw new Error("Royal task is already claimed");
        }
        const nextCompleted = [...effectiveCompleted, String(session.taskType)];
        const cycleCompleted = nextCompleted.length >= 9;
        userUpdates.royal_tasks_completed = cycleCompleted ? [] : nextCompleted;
        const currentStep = sameCycle ? Number(userData.reward_task_step ?? 1) : 1;
        userUpdates.reward_task_step = cycleCompleted
          ? 1
          : session.taskType === "entertainment_video"
            ? 7
            : currentStep === Number(session.step)
              ? currentStep + 1
              : currentStep;
        userUpdates.royal_task_cycle_date = sessionDayKey;
        userUpdates.total_activity_count = admin.firestore.FieldValue.increment(1);
        userUpdates.vault_progress = admin.firestore.FieldValue.increment(1);
      }

      transaction.update(userRef, userUpdates);
      transaction.update(sessionRef, {
        status: "completed",
        transactionId,
        completedAt: admin.firestore.FieldValue.serverTimestamp(),
      });
      transaction.create(transactionRef, {
        uid,
        sessionId,
        taskId: session.taskId,
        amount: updates,
        timestamp: admin.firestore.FieldValue.serverTimestamp(),
      });
      const rewardLabels: Record<string, string> = {
        points: "نقطة",
        stars: "نجمة",
        royalXP: "خبرة",
      };
      const rewardText = Object.entries(updates)
        .map(([field, amount]) => `${amount} ${rewardLabels[field] ?? field}`)
        .join(" و ");
      pushNotification = {
        type: "reward_claimed",
        title: "وصلت مكافأة ولاء جديدة",
        message: `تمت إضافة ${rewardText} بعد التحقق من الإعلان.`,
        data: {taskId: String(session.taskId)},
      };
      pushNotificationId = queueLoyaltyInboxNotification(
        transaction,
        uid,
        pushNotification,
      );
      transaction.set(db.collection("daily_tasks_logs").doc(uid).collection("logs").doc(), {
        taskId: session.taskId,
        title: session.title || "",
        date: admin.firestore.FieldValue.serverTimestamp(),
        transactionId,
      });
      return true;
    });
    if (credited && pushNotification) {
      await sendLoyaltyPush(uid, pushNotification, pushNotificationId);
    }
    response.status(200).send("OK");
  } catch (error) {
    console.error("AdMob reward processing failed", error);
    response.status(500).send("Reward processing failed");
  }
});

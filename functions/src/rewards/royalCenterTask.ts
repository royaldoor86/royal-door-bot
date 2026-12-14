import * as admin from "firebase-admin";
import * as crypto from "crypto";
import {onCall, HttpsError, CallableRequest} from "firebase-functions/v2/https";

const taskRewards: Record<string, {step: number; field: string; amount: number}> = {
  video: {step: 1, field: "points", amount: 2},
  article: {step: 2, field: "stars", amount: 2},
  series: {step: 3, field: "royalXP", amount: 10},
  game_ad: {step: 4, field: "points", amount: 4},
  article_challenge: {step: 5, field: "stars", amount: 4},
  entertainment_video: {step: 6, field: "points", amount: 5},
  extra_ad: {step: 7, field: "points", amount: 2},
  daily_ad: {step: 8, field: "points", amount: 2},
  discover_ad: {step: 9, field: "points", amount: 2},
};

// The total number of steps in the journey
const TOTAL_STEPS = 9;
const adRewardTaskTypes = new Set([
  "video",
  "series",
  "game_ad",
  "entertainment_video",
  "extra_ad",
  "daily_ad",
  "discover_ad",
]);

export const ensureRoyalTaskCycleV2 = onCall(
  {region: "us-central1", enforceAppCheck: false},
  async (request: CallableRequest) => {
    if (!request.auth) {
      throw new HttpsError("unauthenticated", "يجب تسجيل الدخول");
    }

    const today = new Date().toISOString().slice(0, 10);
    const userRef = admin.firestore().collection("users").doc(request.auth.uid);
    let reset = false;

    await admin.firestore().runTransaction(async (transaction) => {
      const userSnap = await transaction.get(userRef);
      if (!userSnap.exists) {
        throw new HttpsError("not-found", "حساب المستخدم غير موجود");
      }

      const data = userSnap.data() ?? {};
      const cycleDate = String(data.royal_task_cycle_date ?? "");

      if (cycleDate !== today) {
        transaction.update(userRef, {
          royal_task_cycle_date: today,
          reward_task_step: 1, // Reset step for legacy compatibility
          royal_tasks_completed: [], // Reset completed tasks list
          royalArticleChallengeIds: [],
        });
        reset = true;
      }
    });

    return {success: true, reset, date: today};
  },
);

export const createRoyalTaskAdSession = onCall(
  {region: "us-central1", enforceAppCheck: true},
  async (request: CallableRequest) => {
    const uid = request.auth?.uid;
    if (!uid) throw new HttpsError("unauthenticated", "يجب تسجيل الدخول");
    const taskType = String(request.data?.taskType ?? "");
    const task = taskRewards[taskType];
    if (!task || !adRewardTaskTypes.has(taskType)) {
      throw new HttpsError("invalid-argument", "مهمة الإعلان غير صحيحة");
    }

    const db = admin.firestore();
    const userRef = db.collection("users").doc(uid);
    const dayKey = new Date().toISOString().slice(0, 10);
    const sessionId = crypto.createHash("sha256")
      .update(`royal:${uid}:${dayKey}:${taskType}`)
      .digest("hex");
    const sessionRef = db.collection("daily_task_ad_sessions").doc(sessionId);
    const now = Date.now();

    await db.runTransaction(async (transaction) => {
      const [userSnap, sessionSnap] = await Promise.all([
        transaction.get(userRef),
        transaction.get(sessionRef),
      ]);
      if (!userSnap.exists) throw new HttpsError("not-found", "حساب المستخدم غير موجود");
      const user = userSnap.data() || {};
      const completed = user.royal_task_cycle_date === dayKey &&
          Array.isArray(user.royal_tasks_completed)
        ? user.royal_tasks_completed as string[]
        : [];
      if (completed.includes(taskType)) {
        throw new HttpsError("already-exists", "لقد أكملت هذه المهمة بالفعل");
      }

      const currentSession = sessionSnap.data();
      if (currentSession?.status === "pending" &&
          currentSession.expiresAt?.toMillis?.() > now) {
        return;
      }

      transaction.set(sessionRef, {
        type: "royalCenter",
        uid,
        taskType,
        taskId: taskType,
        dayKey,
        step: task.step,
        updates: {[task.field]: task.amount},
        status: "pending",
        createdAt: admin.firestore.FieldValue.serverTimestamp(),
        expiresAt: admin.firestore.Timestamp.fromMillis(now + 60 * 60 * 1000),
      });
    });

    return {sessionId};
  },
);

const completeRoyalCenterTaskHandler = async (request: CallableRequest) => {
  if (!request.auth) {
    throw new HttpsError("unauthenticated", "يجب تسجيل الدخول");
  }

  const taskType = String(request.data?.taskType ?? "");
  const articleId = String(request.data?.articleId ?? "");
  const task = taskRewards[taskType];
  if (!task) {
    throw new HttpsError("invalid-argument", "المهمة غير صحيحة");
  }
  if (adRewardTaskTypes.has(taskType)) {
    throw new HttpsError(
      "failed-precondition",
      "مكافأة الإعلان تصدر بعد التحقق من خادم AdMob فقط",
    );
  }

  const db = admin.firestore();
  const userRef = db.collection("users").doc(request.auth.uid);
  let challengeInProgress = false;

  await db.runTransaction(async (transaction) => {
    const userSnap = await transaction.get(userRef);
    if (!userSnap.exists) {
      throw new HttpsError("not-found", "حساب المستخدم غير موجود");
    }
    const data = userSnap.data() ?? {};

    const today = new Date().toISOString().slice(0, 10);
    const cycleDate = String(data.royal_task_cycle_date ?? "");

    if (cycleDate !== today) {
      transaction.update(userRef, {
        royal_task_cycle_date: today,
        reward_task_step: 1,
        royal_tasks_completed: [],
        royalArticleChallengeIds: [],
      });
      // Instead of throwing, we just reset the data we're working with
      data.royal_tasks_completed = [];
      data.reward_task_step = 1;
    }

    const completedTasks = Array.isArray(data.royal_tasks_completed) ?
      data.royal_tasks_completed as string[] : [];

    // Non-sequential check: has this task already been done in this cycle?
    if (completedTasks.includes(taskType)) {
      throw new HttpsError("already-exists", "لقد أكملت هذه المهمة بالفعل في هذه الدورة، أكمل بقية المهام لتصفيرها مجدداً");
    }

    if (taskType === "article_challenge" && !articleId) {
      throw new HttpsError("invalid-argument", "معرف المقال مطلوب");
    }

    const completedArticles = Array.isArray(data.royalArticleChallengeIds) ?
      data.royalArticleChallengeIds as string[] : [];

    if (taskType === "article_challenge") {
      if (completedArticles.includes(articleId)) {
        throw new HttpsError("already-exists", "لقد قرأت هذا المقال بالفعل، اختر مقالاً آخر");
      }
      const nextArticles = [...completedArticles, articleId];
      if (nextArticles.length < 2) {
        challengeInProgress = true;
        transaction.update(userRef, {
          royalArticleChallengeIds: nextArticles,
        });
        return;
      }
    }

    // Add to completed tasks
    const nextCompletedTasks = [...completedTasks, taskType];

    // Update data
    const updates: Record<string, unknown> = {
      [task.field]: admin.firestore.FieldValue.increment(task.amount),
      total_activity_count: admin.firestore.FieldValue.increment(1),
      vault_progress: admin.firestore.FieldValue.increment(1),
    };

    // Legacy support for CPA Lead (Task 6)
    if (taskType === "entertainment_video") {
      updates.reward_task_step = 7;
    }

    if (nextCompletedTasks.length >= TOTAL_STEPS) {
      // Cycle completed! Reset list and step
      updates.royal_tasks_completed = [];
      updates.reward_task_step = 1;
    } else {
      updates.royal_tasks_completed = nextCompletedTasks;
      // Increment step if it matches (for legacy)
      if (Number(data.reward_task_step ?? 1) === task.step) {
        updates.reward_task_step = admin.firestore.FieldValue.increment(1);
      }
    }

    if (taskType === "article_challenge") {
      updates.royalArticleChallengeIds = [];
    }

    transaction.update(userRef, updates);
  });

  return {
    success: true,
    taskType,
    amount: challengeInProgress ? 0 : task.amount,
    message: challengeInProgress ?
      "تم تسجيل المقال الأول، اقرأ مقالاً مختلفاً لإكمال المهمة" : undefined,
  };
};

export const completeRoyalCenterTask = onCall(
  {region: "us-central1", enforceAppCheck: false},
  completeRoyalCenterTaskHandler,
);

export const completeRoyalCenterTaskV2 = onCall(
  {region: "us-central1", enforceAppCheck: false},
  completeRoyalCenterTaskHandler,
);

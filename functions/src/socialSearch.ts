import * as functions from "firebase-functions";
import * as admin from "firebase-admin";
import {royalIdKey} from "./royalIdKey";

const REGION = "us-central1";

interface MentionUserResult {
  uid: string;
  name: string;
  royalId: string;
  profilePic: string;
  mentionToken: string;
  isFriend: boolean;
}

// الأحرف المسموحة داخل توكن الإشارة @ (مطابق لمنطق التطبيق)
const SAFE_MENTION_TOKEN_RE =
  /^[A-Za-z0-9_ء-ي٠-٩\u0750-\u077F\uFB50-\uFDFF\uFE70-\uFEFF]+$/;

/**
 * بحث عن مستخدمين لإكمال @ في واجهة الإدخال.
 * يبحث بالاسم، الاسم المعروض، الآيدي الملكي، والرقم القصير.
 */
export const searchMentionUsers = functions.region(REGION).https.onCall(
  async (data, context) => {
    if (!context.auth) {
      throw new functions.https.HttpsError("unauthenticated", "يجب تسجيل الدخول");
    }

    const query = String(data?.query ?? "").trim();
    if (query.length > 64) {
      return {users: []};
    }

    const db = admin.firestore();
    const currentUid = context.auth.uid;
    const results = new Map<string, MentionUserResult>();

    // جلب قائمة أصدقاء المستخدم الحالي — الإكمال يعرض الأصدقاء فقط
    const currentUserSnap = await db.collection("users").doc(currentUid).get();
    const friendsRaw = currentUserSnap.data()?.friends;
    const friendIds = new Set<string>(
      Array.isArray(friendsRaw) ? friendsRaw.map((f) => String(f)) : [],
    );

    const addDoc = (doc: admin.firestore.DocumentSnapshot) => {
      if (!doc.exists || doc.id === currentUid) return;
      const d = doc.data() || {};
      const name = (d.name || d.displayName || "مستخدم").toString();
      const royalId = (d.royalId || d.shortId || "").toString();
      const profilePic = (d.profilePic || d.photo || d.profile_pic || "").toString();
      // توكن الإشارة: المعرف الملكي/القصير أولاً، ثم المفتاح المطبّع، ثم الاسم
      const candidates = [
        d.royalId, d.shortId, d.royalIdKey, d.shortIdKey,
      ].map((v) => String(v ?? ""));
      let mentionToken = "";
      for (const c of candidates) {
        if (c && SAFE_MENTION_TOKEN_RE.test(c)) {
          mentionToken = c;
          break;
        }
      }
      if (!mentionToken) mentionToken = name;
      results.set(doc.id, {
        uid: doc.id, name, royalId, profilePic, mentionToken,
        isFriend: friendIds.has(doc.id),
      });
    };

    const runQuery = async (q: admin.firestore.Query, limit = 25) => {
      try {
        const snap = await q.limit(limit).get();
        snap.docs.forEach(addDoc);
      } catch (_) {}
    };

    // عند عدم وجود استعلام: الأصدقاء أولاً، ثم باقي المستخدمين
    if (query.length === 0) {
      const friendDocs = Array.from(friendIds).slice(0, 30);
      if (friendDocs.length > 0) {
        const snaps = await db.getAll(
          ...friendDocs.map((id) => db.collection("users").doc(id)),
        );
        snaps.forEach(addDoc);
      }
      // إذا لم يكن للمستخدم أصدقاء، نعرض أسماء مستخدمين للبدء
      if (results.size === 0) {
        await runQuery(
          db.collection("users").orderBy("name").limit(15),
        );
      }
      const sorted = Array.from(results.values())
        .sort((a, b) => {
          if (a.isFriend !== b.isFriend) return a.isFriend ? -1 : 1;
          return a.name.localeCompare(b.name, "ar");
        });
      return {users: sorted.slice(0, 15)};
    }

    // تطابق دقيق للآيدي الملكي/القصير
    const key = royalIdKey(query);
    await Promise.all([
      runQuery(db.collection("users").where("royalIdKey", "==", key), 1),
      runQuery(db.collection("users").where("shortIdKey", "==", key), 1),
      runQuery(db.collection("users").where("royalId", "==", query), 1),
      runQuery(db.collection("users").where("shortId", "==", query), 1),
    ]);

    // بحث بالبادئة في الاسم والآيدي
    const upper = query.toUpperCase();
    const prefixEnd = query + "\uf8ff";
    await Promise.all([
      runQuery(
        db.collection("users")
          .where("name", ">=", query)
          .where("name", "<=", prefixEnd)
          .orderBy("name"),
        25,
      ),
      runQuery(
        db.collection("users")
          .where("displayName", ">=", query)
          .where("displayName", "<=", prefixEnd)
          .orderBy("displayName"),
        25,
      ),
      runQuery(
        db.collection("users")
          .where("royalId", ">=", query)
          .where("royalId", "<=", prefixEnd)
          .orderBy("royalId"),
        25,
      ),
      runQuery(
        db.collection("users")
          .where("royalIdKey", ">=", key)
          .where("royalIdKey", "<=", key + "\uf8ff")
          .orderBy("royalIdKey"),
        25,
      ),
      runQuery(
        db.collection("users")
          .where("shortIdKey", ">=", key)
          .where("shortIdKey", "<=", key + "\uf8ff")
          .orderBy("shortIdKey"),
        25,
      ),
    ]);

    // ترتيب النتائج: الأصدقاء أولاً، ثم تطابق الآيدي، ثم الاسم
    const sorted = Array.from(results.values()).sort((a, b) => {
      if (a.isFriend !== b.isFriend) return a.isFriend ? -1 : 1;
      const aId = a.royalId.toUpperCase().startsWith(upper) ? 0 : 1;
      const bId = b.royalId.toUpperCase().startsWith(upper) ? 0 : 1;
      if (aId !== bId) return aId - bId;
      return a.name.localeCompare(b.name, "ar");
    });

    return {users: sorted.slice(0, 15)};
  },
);

const HASHTAG_TOKEN_RE = /([#@])([A-Za-z0-9_ء-ي٠-٩\u0750-\u077F\uFB50-\uFDFF\uFE70-\uFEFF]+)/g;
const HASHTAG_TRAILING_RE = /[.,!?:;،؛]+$/;

// هاشتاقات افتراضية تظهر دائماً في اقتراحات #
const DEFAULT_HASHTAGS = ["royal", "royaldoor", "tiktok", "facebook", "instagram"];

function extractHashtagsFromText(text: string): string[] {
  const tags: string[] = [];
  const seen = new Set<string>();
  HASHTAG_TOKEN_RE.lastIndex = 0;
  let m: RegExpExecArray | null;
  while ((m = HASHTAG_TOKEN_RE.exec(text)) !== null) {
    if (m[1] !== "#") continue;
    const tag = m[2].replace(HASHTAG_TRAILING_RE, "").toLowerCase();
    if (tag && !seen.has(tag)) {
      seen.add(tag);
      tags.push(tag);
    }
  }
  return tags;
}

/**
 * إرجاع الهاشتاقات الشائعة من المنشورات والريلزات الأخيرة.
 */
export const getPopularHashtags = functions.region(REGION).https.onCall(
  async (data, context) => {
    if (!context.auth) {
      throw new functions.https.HttpsError("unauthenticated", "يجب تسجيل الدخول");
    }

    const query = String(data?.query ?? "").trim().toLowerCase();
    const db = admin.firestore();
    const counts = new Map<string, number>();

    const collect = (text: string, hashtags?: unknown) => {
      let tags: string[] = [];
      if (Array.isArray(hashtags)) {
        tags = hashtags.map((t) => String(t).toLowerCase());
      }
      if (tags.length === 0 && text) {
        tags = extractHashtagsFromText(text);
      }
      for (const tag of tags) {
        const cleaned = tag.replace(HASHTAG_TRAILING_RE, "");
        if (cleaned) counts.set(cleaned, (counts.get(cleaned) || 0) + 1);
      }
    };

    try {
      const postsSnap = await db.collection("posts")
        .orderBy("createdAt", "desc")
        .limit(150)
        .get();
      postsSnap.docs.forEach((doc) => {
        const d = doc.data() || {};
        collect(String(d.content || ""), d.hashtags);
      });
    } catch (_) {}

    try {
      const reelsSnap = await db.collection("reels")
        .orderBy("createdAt", "desc")
        .limit(100)
        .get();
      reelsSnap.docs.forEach((doc) => {
        const d = doc.data() || {};
        collect(String(d.caption || ""), d.hashtags);
      });
    } catch (_) {}

    let entries = Array.from(counts.entries())
      .map(([tag, count]) => ({tag, count}))
      .sort((a, b) => b.count - a.count);

    if (query.length > 0) {
      entries = entries.filter((e) => e.tag.includes(query));
    }

    // إضافة الهاشتاقات الافتراضية في المقدمة إذا لم تكن موجودة
    const defaults = DEFAULT_HASHTAGS
      .filter((t) => query.length === 0 || t.includes(query))
      .filter((t) => !entries.some((e) => e.tag === t))
      .map((t) => ({tag: t, count: counts.get(t) ?? 0}));
    entries = [...defaults, ...entries];

    return {hashtags: entries.slice(0, 20)};
  },
);

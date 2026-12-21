// Usage: GOOGLE_APPLICATION_CREDENTIALS=... node scripts/migrate_effects.js
// Optional: FIREBASE_DATABASE_URL=https://<project>.firebaseio.com
// يرحّل المجموعات القديمة إلى effects/{effectId} + effects_manifest/{effectId}
// مع الحفاظ على الروابط القديمة كـ downloadUrl fallback حتى لا تنكسر الواجهة.

const admin = require('firebase-admin');

if (!process.env.GOOGLE_APPLICATION_CREDENTIALS) {
  console.error('Set GOOGLE_APPLICATION_CREDENTIALS before running this migration.');
  process.exit(1);
}

admin.initializeApp({
  credential: admin.credential.applicationDefault(),
  databaseURL: process.env.FIREBASE_DATABASE_URL || undefined,
});

const db = admin.firestore();
let rtdb = null;
try {
  rtdb = admin.database();
} catch (e) {
  console.warn('Realtime Database unavailable, writing Firestore manifests only:', e.message);
}

const SOURCES = [
  { collection: 'gifts', kind: 'gift', urlFields: ['videoUrl', 'imageUrl', 'effectUrl'] },
  { collection: 'entry_effects', kind: 'entry_effect', urlFields: ['lottieUrl', 'videoUrl', 'imageUrl', 'effectUrl'] },
  { collection: 'hand_effects', kind: 'hand_effect', urlFields: ['videoUrl', 'imageUrl', 'effectUrl'] },
  { collection: 'room_themes', kind: 'room_theme', urlFields: ['videoUrl', 'imageUrl', 'effectUrl'] },
  { collection: 'frames', kind: 'frame', urlFields: ['videoUrl', 'imageUrl', 'effectUrl'] },
  { collection: 'profile_gifs', kind: 'profile_gif', urlFields: ['imageUrl', 'url', 'effectUrl'] },
  { collection: 'vehicles', kind: 'vehicle', urlFields: ['url', 'lottieUrl', 'videoUrl', 'imageUrl', 'effectUrl'] },
  { collection: 'titles', kind: 'title', urlFields: ['imageUrl', 'url', 'effectUrl'] },
  { collection: 'badges_templates', kind: 'badge', urlFields: ['icon', 'imageUrl', 'url', 'effectUrl'] },
  { collection: 'special_ids', kind: 'special_id', urlFields: ['imageUrl', 'url', 'effectUrl'] },
  { collection: 'voice_items', kind: 'voice_item', urlFields: ['imageUrl', 'url', 'audioUrl', 'effectUrl'] },
  { collection: 'covers_bubbles', kind: 'cover_bubble', urlFields: ['url', 'imageUrl', 'effectUrl'] },
  { collection: 'loyalty_packages', kind: 'loyalty_package', urlFields: ['imageUrl', 'url', 'effectUrl'] },
];

function toInt(value, fallback = 1) {
  const n = Number(value);
  return Number.isFinite(n) && n > 0 ? Math.floor(n) : fallback;
}

function cleanUrl(value) {
  const url = String(value || '').trim();
  return /^https?:\/\//i.test(url) ? url : '';
}

function assetFromUrl(url, preferredKey = '') {
  const clean = cleanUrl(url);
  if (!clean) return null;
  const path = clean.split('?')[0].toLowerCase();
  let formatKey = preferredKey;
  let mimeType = 'application/octet-stream';
  let hasAlpha = false;

  if (path.endsWith('.json') || path.includes('lottie')) {
    formatKey = formatKey || 'lottie';
    mimeType = 'application/json';
  } else if (path.endsWith('.webm')) {
    formatKey = formatKey || (path.includes('alpha') ? 'webm-vp9-alpha' : 'webm');
    mimeType = 'video/webm';
    hasAlpha = formatKey.includes('alpha');
  } else if (path.endsWith('.mp4') || path.endsWith('.mov') || path.endsWith('.m4v')) {
    formatKey = formatKey || 'hd';
    mimeType = path.endsWith('.mov') ? 'video/quicktime' : 'video/mp4';
  } else if (path.endsWith('.gif')) {
    formatKey = formatKey || 'animated';
    mimeType = 'image/gif';
  } else if (path.endsWith('.webp')) {
    formatKey = formatKey || 'animated';
    mimeType = 'image/webp';
  } else if (path.endsWith('.apng')) {
    formatKey = formatKey || 'animated';
    mimeType = 'image/apng';
  } else if (path.endsWith('.svg')) {
    formatKey = formatKey || 'vector';
    mimeType = 'image/svg+xml';
  } else if (path.endsWith('.png')) {
    formatKey = formatKey || 'poster';
    mimeType = 'image/png';
  } else if (path.endsWith('.jpg') || path.endsWith('.jpeg')) {
    formatKey = formatKey || 'poster';
    mimeType = 'image/jpeg';
  } else if (!formatKey) {
    formatKey = 'media';
  }

  return {
    formatKey,
    storagePath: '',
    downloadUrl: clean,
    mimeType,
    codec: '',
    width: 0,
    height: 0,
    durationMs: 0,
    sizeBytes: 0,
    sha256: '',
    hasAlpha,
    quality: 'md',
  };
}

function preferredKeyForField(field, kind) {
  if (field === 'lottieUrl') return 'lottie';
  if (field === 'videoUrl') return kind === 'gift' ? 'hd' : 'video';
  if (field === 'imageUrl') return 'poster';
  return '';
}

function buildFormats(data, urlFields, kind) {
  const formats = {};
  const fallbackOrder = [];
  const seen = new Set();

  for (const field of urlFields) {
    const values = Array.isArray(data[field]) ? data[field] : [data[field]];
    for (const value of values) {
      const url = cleanUrl(value);
      if (!url || seen.has(url)) continue;
      seen.add(url);
      let asset = assetFromUrl(url, preferredKeyForField(field, kind));
      if (!asset) continue;
      let key = asset.formatKey;
      let suffix = 2;
      while (formats[key]) {
        key = `${asset.formatKey}-${suffix++}`;
      }
      asset = { ...asset, formatKey: key };
      formats[key] = asset;
      fallbackOrder.push(key);
    }
  }

  // صورة مصغرة للهدايا/الفيديو عند توفرها
  const thumb = cleanUrl(data.thumbnailUrl || data.posterUrl || '');
  if (thumb && !seen.has(thumb)) {
    const asset = assetFromUrl(thumb, 'poster');
    if (asset) {
      let key = asset.formatKey;
      let suffix = 2;
      while (formats[key]) key = `${asset.formatKey}-${suffix++}`;
      formats[key] = { ...asset, formatKey: key };
      fallbackOrder.push(key);
    }
  }

  return { formats, fallbackOrder };
}

async function migrateCollection(source) {
  const { collection, kind, urlFields } = source;
  let lastDoc = null;
  let scanned = 0;
  let created = 0;
  let skipped = 0;

  while (true) {
    let query = db.collection(collection)
      .orderBy(admin.firestore.FieldPath.documentId())
      .limit(200);
    if (lastDoc) query = query.startAfter(lastDoc);

    const snap = await query.get();
    if (snap.empty) break;

    for (const doc of snap.docs) {
      scanned += 1;
      const data = doc.data() || {};
      const effectId = String(data.effectId || data.effect_id || doc.id).trim();
      if (!effectId) { skipped += 1; continue; }
      const version = toInt(data.effectVersion || data.effect_version || data.version || data.currentVersion, 1);
      const { formats, fallbackOrder } = buildFormats(data, urlFields, kind);
      if (Object.keys(formats).length === 0) { skipped += 1; continue; }

      const now = Date.now();
      const versionMap = {
        version,
        minAppVersion: 1,
        formats,
        fallbackOrder,
        createdAt: now,
      };
      const manifest = {
        effectId,
        currentVersion: version,
        updatedAt: now,
        versions: { [version.toString()]: versionMap },
        source: 'migration',
      };

      const effectRef = db.collection('effects').doc(effectId);
      const existing = await effectRef.get();
      if (existing.exists && existing.data()?.source === 'admin') {
        skipped += 1;
        continue;
      }

      await effectRef.set({
        id: effectId,
        kind,
        name: data.name || data.title || effectId,
        isActive: data.isActive !== false,
        currentVersion: version,
        manifest,
        formats,
        sourceCollection: collection,
        sourceId: doc.id,
        updatedAt: admin.firestore.FieldValue.serverTimestamp(),
      }, { merge: true });

      if (rtdb) {
        try {
          await rtdb.ref(`effects_manifest/${effectId}`).set(manifest);
        } catch (e) {
          console.warn(`RTDB write failed for ${effectId}:`, e.message);
        }
      }

      const needsSourceUpdate = !data.effectId || !data.effectVersion;
      if (needsSourceUpdate) {
        await doc.ref.set({
          effectId,
          effectVersion: version,
        }, { merge: true });
      }
      created += 1;
    }

    lastDoc = snap.docs[snap.docs.length - 1];
    if (snap.size < 200) break;
  }

  console.log(`${collection}: scanned=${scanned} created=${created} skipped=${skipped}`);
}

(async () => {
  for (const source of SOURCES) {
    await migrateCollection(source);
  }
  console.log('Effects migration completed.');
})().catch((error) => {
  console.error('Effects migration failed:', error);
  process.exitCode = 1;
});

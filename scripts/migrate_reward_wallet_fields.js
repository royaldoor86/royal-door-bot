// Usage: node scripts/migrate_reward_wallet_fields.js
// Requires: GOOGLE_APPLICATION_CREDENTIALS pointing to a Firebase service account JSON file

const admin = require('firebase-admin');

if (!process.env.GOOGLE_APPLICATION_CREDENTIALS) {
  console.error('Set GOOGLE_APPLICATION_CREDENTIALS before running this migration.');
  process.exit(1);
}

admin.initializeApp({credential: admin.credential.applicationDefault()});
const db = admin.firestore();

function numberValue(value) {
  if (typeof value === 'number' && Number.isFinite(value)) return value;
  if (typeof value === 'string') {
    const parsed = Number(value);
    if (Number.isFinite(parsed)) return parsed;
  }
  return 0;
}

async function migrateUsers() {
  let lastDoc = null;
  let processed = 0;

  while (true) {
    let query = db.collection('users').orderBy(admin.firestore.FieldPath.documentId()).limit(400);
    if (lastDoc) query = query.startAfter(lastDoc);

    const snapshot = await query.get();
    if (snapshot.empty) break;

    const batch = db.batch();
    let updates = 0;

    for (const doc of snapshot.docs) {
      const data = doc.data();
      const points = numberValue(
        data.rewardPoints ?? data.rewards_wallet_points ?? data.rewardGems ??
        data.harvest_points_wallet ?? data.harvest_wallet,
      );
      const stars = numberValue(
        data.rewardStars ?? data.rewards_wallet_stars ?? data.harvest_stars_wallet,
      );

      if (data.rewardPoints == null || data.rewardStars == null) {
        batch.set(doc.ref, {rewardPoints: points, rewardStars: stars}, {merge: true});
        updates += 1;
      }
    }

    if (updates > 0) await batch.commit();
    processed += snapshot.size;
    console.log(`Processed ${processed} users, updated ${updates} records.`);
    lastDoc = snapshot.docs[snapshot.docs.length - 1];
  }
}

migrateUsers()
  .then(() => console.log('Reward wallet migration completed.'))
  .catch((error) => {
    console.error('Reward wallet migration failed:', error);
    process.exitCode = 1;
  });
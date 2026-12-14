// Usage: node migrate_familyStars_to_familyCoins.js
// Requires: set GOOGLE_APPLICATION_CREDENTIALS to a service account JSON with Firestore access

const admin = require('firebase-admin');
const os = require('os');
const path = require('path');

const credentialsPath = process.env.GOOGLE_APPLICATION_CREDENTIALS;
if (!credentialsPath) {
  console.error('GOOGLE_APPLICATION_CREDENTIALS is not set. Set it to a Firebase service account JSON path before running this migration.');
  process.exit(1);
}
if (!require('fs').existsSync(path.resolve(credentialsPath))) {
  console.error(`Service account file was not found: ${path.resolve(credentialsPath)}`);
  process.exit(1);
}

admin.initializeApp({ credential: admin.credential.applicationDefault() });
const db = admin.firestore();

async function migrateBatch(lastDoc, batchSize = 500) {
  let query = db.collection('families')
    .orderBy(admin.firestore.FieldPath.documentId())
    .limit(batchSize);
  if (lastDoc) query = query.startAfter(lastDoc);

  const snapshot = await query.get();
  if (snapshot.empty) return 0;

  const batch = db.batch();
  let updates = 0;
  snapshot.docs.forEach(doc => {
    const data = doc.data();
    if (data.familyCoins == null && data.familyStars != null) {
      batch.update(doc.ref, { familyCoins: data.familyStars });
      updates += 1;
    }
  });

  if (updates > 0) await batch.commit();
  return {
    count: snapshot.size,
    lastDoc: snapshot.docs[snapshot.docs.length - 1],
  };
}

(async () => {
  console.log('Starting migration: familyStars -> familyCoins');
  let processed = 0;
  let lastDoc = null;
  while (true) {
    const result = await migrateBatch(lastDoc);
    if (result === 0) break;
    processed += result.count;
    lastDoc = result.lastDoc;
    console.log(`Processed batch of ${result.count} docs. Total=${processed}${os.EOL}`);
  }
  console.log('Migration completed. Total processed:', processed);
  process.exit(0);
})();

// Usage: node scripts/update_room_id_prices.js
// Updates `price` on every doc in `room_ids` according to its `category`.
// Auth: uses `gcloud auth print-access-token`.

const {execSync} = require('child_process');

const PROJECT_ID = 'royaldoor86-e6489';
const BASE = `https://firestore.googleapis.com/v1/projects/${PROJECT_ID}/databases/(default)/documents`;
const COLLECTION = 'room_ids';

const PRICE_BY_CATEGORY = {
  'مقترح': 10000,
  'الأفضل': 30000,
  'ملحمي': 15000,
  'نادر': 25000,
  'شائع': 20000,
  'ملكي': 350000,
};

function getAccessToken() {
  return execSync('gcloud auth print-access-token', {encoding: 'utf8'}).trim();
}

async function api(token, method, url, body) {
  const res = await fetch(url, {
    method,
    headers: {
      Authorization: `Bearer ${token}`,
      'Content-Type': 'application/json',
    },
    body: body ? JSON.stringify(body) : undefined,
  });
  const json = await res.json().catch(() => ({}));
  if (!res.ok) {
    throw new Error(`${method} ${url} -> ${res.status}: ${JSON.stringify(json.error || json)}`);
  }
  return json;
}

async function main() {
  const token = getAccessToken();

  const docs = [];
  let pageToken = '';
  do {
    const url = `${BASE}/${COLLECTION}?pageSize=300${pageToken ? `&pageToken=${pageToken}` : ''}`;
    const data = await api(token, 'GET', url);
    docs.push(...(data.documents || []));
    pageToken = data.nextPageToken || '';
  } while (pageToken);

  console.log(`Found ${docs.length} room_ids docs`);

  let updated = 0, skipped = 0, unknown = 0;
  for (const doc of docs) {
    const f = doc.fields || {};
    const docId = doc.name.split('/').pop();
    const category = f.category?.stringValue ?? '';
    const currentPrice = parseInt(f.price?.integerValue ?? f.price?.doubleValue ?? '0', 10);
    const targetPrice = PRICE_BY_CATEGORY[category];

    if (targetPrice == null) {
      unknown++;
      console.log(`? ${docId} value=${f.value?.stringValue} category='${category}' — no price rule, skipped`);
      continue;
    }
    if (currentPrice === targetPrice) {
      skipped++;
      continue;
    }

    await api(token, 'PATCH',
      `${BASE}/${COLLECTION}/${docId}?updateMask.fieldPaths=price`,
      {fields: {price: {integerValue: String(targetPrice)}}});
    updated++;
    console.log(`~ ${docId} '${f.value?.stringValue}' [${category}]: ${currentPrice} -> ${targetPrice}`);
  }

  console.log(`\nDone. Updated: ${updated}, Already correct: ${skipped}, Unknown category: ${unknown}`);
}

main().catch((e) => {
  console.error('FAILED:', e.message);
  process.exit(1);
});

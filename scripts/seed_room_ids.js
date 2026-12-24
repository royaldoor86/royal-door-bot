// Usage: node scripts/seed_room_ids.js
// Seeds vanity room IDs into Firestore `room_ids` collection.
// Schema matches AdminRoomIdsPage._saveId:
//   value, valueKey, imageUrl, price, currencyType, category,
//   showInStore, isSold, status, createdAt
//
// Auth: uses `gcloud auth print-access-token` (user account must be project owner/editor).
// Requires: gcloud CLI authenticated, Node 18+.

const {execSync} = require('child_process');

const PROJECT_ID = 'royaldoor86-e6489';
const BASE = `https://firestore.googleapis.com/v1/projects/${PROJECT_ID}/databases/(default)/documents`;
const COLLECTION = 'room_ids';

const PRICE = 10000;
const CURRENCY = 'points';

// valueKey — same normalization as royalIdKey in lib/core/royal_id_key.dart
// and functions/src/royalIdKey.ts: Arabic/Persian digits -> latin, uppercase.
function royalIdKey(value) {
  const arIndic = '٠١٢٣٤٥٦٧٨٩';
  const faDigits = '۰۱۲۳۴۵۶۷۸۹';
  let out = '';
  for (const ch of String(value ?? '').trim()) {
    const ai = arIndic.indexOf(ch);
    if (ai >= 0) { out += ai; continue; }
    const fd = faDigits.indexOf(ch);
    if (fd >= 0) { out += fd; continue; }
    out += ch;
  }
  return out.toUpperCase();
}

// Categories must match _categories in admin_room_ids_page.dart exactly.
const ROOM_IDS = [
  // ---- شائع ----
  {category: 'شائع', values: [
    '111222', '222333', '333444', '444555', '555666', '666777',
    '777888', '888999', '999000', '123123', '456456', '789789',
    '100100', '200200', '300300',
  ]},
  // ---- ملكي ----
  {category: 'ملكي', values: [
    '111111', '222222', '333333', '444444', '555555', '666666',
    '777777', '888888', '999999', '100000', '200000', '300000',
    '500000', '700000', '900000',
  ]},
  // ---- ملحمي ----
  {category: 'ملحمي', values: [
    '1111111', '2222222', '3333333', '7777777', '8888888', '9999999',
    '1234567', '7654321', '1122334', '1234321', '7654567', '9876789',
    '1000001', '2000002', '9000009',
  ]},
  // ---- نادر ----
  {category: 'نادر', values: [
    '11111', '22222', '33333', '55555', '77777', '88888',
    '99999', '12345', '54321', '10001', '20002', '90009',
    '11211', '22322', '99899',
  ]},
  // ---- الأفضل (spaces removed, duplicates removed) ----
  {category: 'الأفضل', values: [
    '1888888888', '111111111', '777777777', '999999999',
    '888888888', '666666666', '222222222', '123456789',
    '987654321', '100000001', '999000999',
  ]},
];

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

function fieldsToDoc(fields) {
  const doc = {};
  for (const [k, v] of Object.entries(fields)) {
    if (typeof v === 'string') doc[k] = {stringValue: v};
    else if (typeof v === 'number') doc[k] = Number.isInteger(v) ? {integerValue: String(v)} : {doubleValue: v};
    else if (typeof v === 'boolean') doc[k] = {booleanValue: v};
    else if (v && v.__ts) doc[k] = {timestampValue: new Date().toISOString()};
  }
  return doc;
}

async function main() {
  const token = getAccessToken();

  // Fetch all existing room_ids to avoid duplicates (by value and valueKey)
  const existingValues = new Set();
  const existingKeys = new Set();
  let pageToken = '';
  do {
    const url = `${BASE}/${COLLECTION}?pageSize=300${pageToken ? `&pageToken=${pageToken}` : ''}`;
    const data = await api(token, 'GET', url);
    for (const doc of data.documents || []) {
      const f = doc.fields || {};
      if (f.value?.stringValue) existingValues.add(f.value.stringValue);
      if (f.valueKey?.stringValue) existingKeys.add(f.valueKey.stringValue);
    }
    pageToken = data.nextPageToken || '';
  } while (pageToken);
  console.log(`Existing room_ids values: ${existingValues.size}`);

  let created = 0, skipped = 0;
  const skippedList = [];

  for (const group of ROOM_IDS) {
    for (const value of group.values) {
      const key = royalIdKey(value);
      if (existingValues.has(value) || existingKeys.has(key)) {
        skipped++;
        skippedList.push(`${value} (${group.category}) — موجود مسبقاً`);
        continue;
      }

      const body = {
        fields: fieldsToDoc({
          value,
          valueKey: key,
          imageUrl: '',
          price: PRICE,
          currencyType: CURRENCY,
          category: group.category,
          showInStore: true,
          isSold: false,
          status: 'store',
          createdAt: {__ts: true},
        }),
      };

      await api(token, 'POST', `${BASE}/${COLLECTION}`, body);
      existingValues.add(value);
      existingKeys.add(key);
      created++;
      console.log(`+ ${value} [${group.category}]`);
    }
  }

  console.log(`\nDone. Created: ${created}, Skipped (already exists): ${skipped}`);
  if (skippedList.length) {
    console.log('Skipped:');
    skippedList.forEach((s) => console.log('  - ' + s));
  }
}

main().catch((e) => {
  console.error('FAILED:', e.message);
  process.exit(1);
});

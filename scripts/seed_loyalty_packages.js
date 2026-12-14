// Usage: node scripts/seed_loyalty_packages.js
// Seeds the royal loyalty packages into Firestore `loyalty_packages`,
// matching the AdminLoyaltyPackagesPage._importRoyalPackages behavior:
// upsert by package name, sortOrder = list position, isActive = true.
//
// Auth: uses `gcloud auth print-access-token` (user account must be project owner/editor).
// Requires: gcloud CLI authenticated, Node 18+.

const {execSync} = require('child_process');

const PROJECT_ID = 'royaldoor86-e6489';
const BASE = `https://firestore.googleapis.com/v1/projects/${PROJECT_ID}/databases/(default)/documents`;

// Same data as _royalPackages in admin_loyalty_packages_page.dart
const ROYAL_PACKAGES = [
  {name: 'الدر', priceDinar: 25000, gems: 8333, dailyReward: 300, totalReward: 9009, color: '#FFD700'},
  {name: 'المرجان', priceDinar: 50000, gems: 16666, dailyReward: 600, totalReward: 18018, color: '#EF4444'},
  {name: 'العقيق', priceDinar: 100000, gems: 33333, dailyReward: 1201, totalReward: 36038, color: '#F97316'},
  {name: 'الكريستال', priceDinar: 150000, gems: 50000, dailyReward: 1801, totalReward: 54058, color: '#06B6D4'},
  {name: 'الزبرجد', priceDinar: 250000, gems: 83333, dailyReward: 3003, totalReward: 90097, color: '#10B981'},
  {name: 'اللؤلؤ', priceDinar: 500000, gems: 166666, dailyReward: 6006, totalReward: 180195, color: '#3B82F6'},
  {name: 'الفيروز', priceDinar: 750000, gems: 250000, dailyReward: 9009, totalReward: 270294, color: '#06B6D4'},
  {name: 'الماس', priceDinar: 1000000, gems: 333333, dailyReward: 12013, totalReward: 360391, color: '#A855F7'},
  {name: 'الزمرد', priceDinar: 1500000, gems: 500000, dailyReward: 18019, totalReward: 540588, color: '#10B981'},
  {name: 'الياقوت', priceDinar: 2000000, gems: 666666, dailyReward: 24026, totalReward: 720783, color: '#EC4899'},
  {name: 'الكوارتز', priceDinar: 75000, gems: 25000, dailyReward: 900, totalReward: 27029, color: '#FFD700'},
  {name: 'الاوبال', priceDinar: 125000, gems: 41666, dailyReward: 1501, totalReward: 45048, color: '#EF4444'},
  {name: 'العاج', priceDinar: 200000, gems: 66666, dailyReward: 2402, totalReward: 72077, color: '#F97316'},
  {name: 'الكهرمان', priceDinar: 300000, gems: 100000, dailyReward: 3603, totalReward: 108117, color: '#06B6D4'},
  {name: 'التورمالين', priceDinar: 400000, gems: 133333, dailyReward: 4805, totalReward: 144156, color: '#10B981'},
  {name: 'الرضوي', priceDinar: 600000, gems: 200000, dailyReward: 7207, totalReward: 216235, color: '#3B82F6'},
  {name: 'القمر', priceDinar: 850000, gems: 283333, dailyReward: 10211, totalReward: 306332, color: '#06B6D4'},
  {name: 'اللازورد', priceDinar: 1250000, gems: 416666, dailyReward: 15016, totalReward: 450489, color: '#A855F7'},
  {name: 'اللابرودايت', priceDinar: 1750000, gems: 583333, dailyReward: 21022, totalReward: 630685, color: '#10B981'},
];

// Known misspellings of package names already in Firestore -> correct name.
const NAME_ALIASES = {
  'الكرستال': 'الكريستال',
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

function strValue(name) {
  return {stringValue: name};
}

function buildFields(pkg, index, isNew) {
  const now = new Date().toISOString();
  const fields = {
    name: strValue(pkg.name),
    gems: {integerValue: String(pkg.gems)},
    priceDinar: {integerValue: String(pkg.priceDinar)},
    dailyReward: {integerValue: String(pkg.dailyReward)},
    totalReward: {integerValue: String(pkg.totalReward)},
    percentage: {integerValue: '0'},
    durationDays: {integerValue: '30'},
    contentType: strValue('text'),
    text: strValue(`باقة الولاء الملكية: ${pkg.name}`),
    imageUrl: {nullValue: null},
    color: strValue(pkg.color),
    isActive: {booleanValue: true},
    sortOrder: {integerValue: String(index + 1)},
    updatedAt: {timestampValue: now},
  };
  if (isNew) fields.createdAt = {timestampValue: now};
  return fields;
}

async function main() {
  const token = getAccessToken();

  const list = await api(token, 'GET', `${BASE}/loyalty_packages?pageSize=300`);
  const docs = list.documents || [];
  const byName = new Map();
  for (const doc of docs) {
    const name = doc.fields?.name?.stringValue;
    const id = doc.name.split('/').pop();
    if (name) byName.set(name, id);
    // index aliases too
    for (const [alias, correct] of Object.entries(NAME_ALIASES)) {
      if (name === alias && !byName.has(correct)) byName.set(correct, id);
    }
  }

  let added = 0;
  let updated = 0;
  for (let i = 0; i < ROYAL_PACKAGES.length; i++) {
    const pkg = ROYAL_PACKAGES[i];
    const existingId = byName.get(pkg.name);
    const fields = buildFields(pkg, i, !existingId);
    if (existingId) {
      await api(token, 'PATCH', `${BASE}/loyalty_packages/${existingId}`, {fields});
      updated++;
      console.log(`updated  ${pkg.name} (${existingId})`);
    } else {
      const created = await api(token, 'POST', `${BASE}/loyalty_packages`, {fields});
      added++;
      console.log(`created  ${pkg.name} (${created.name.split('/').pop()})`);
    }
  }
  console.log(`Done: ${added} created, ${updated} updated.`);
}

main().catch((e) => {
  console.error(e.message || e);
  process.exit(1);
});

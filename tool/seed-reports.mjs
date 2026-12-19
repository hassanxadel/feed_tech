// A business that bought and sold over the last two months, with partial payments, for trying the Excel export,
// "ملخص الشهر", "عملائي ومورديني", the order PDF and "سجّل دفعة" on the LOCAL EMULATORS ONLY:
//   firebase emulators:start --only auth,firestore,storage --project feedtech-prod
//   cd tool && node seed-reports.mjs
// Then sign in to the emulator app (flutter build web --dart-define=EMULATOR=true) with phone 01000000071 and
// password feed1234 (a test value, emulators only). Running it again rewrites the same documents.
//
// It talks only to 127.0.0.1 (the emulators' Admin-like access), so it cannot reach the live project.
import { readFileSync } from 'node:fs';
import { initializeTestEnvironment } from '@firebase/rules-unit-testing';
import { Timestamp, doc, setDoc } from 'firebase/firestore';

const PROJECT = 'feedtech-prod';
const AUTH = 'http://127.0.0.1:9099';
const PASSWORD = 'feed1234';
const loginName = (e164) => `${e164.slice(1)}@phone.feedtech.invalid`;

const env = await initializeTestEnvironment({ projectId: PROJECT, firestore: { host: '127.0.0.1', port: 8085, rules: readFileSync('../firestore.rules', 'utf8') } });

async function auth(path, body) {
  const res = await fetch(`${AUTH}/identitytoolkit.googleapis.com/v1/${path}`, {
    method: 'POST', headers: { 'content-type': 'application/json', authorization: 'Bearer owner' }, body: JSON.stringify(body),
  });
  const json = await res.json();
  if (!res.ok) throw new Error(`${path}: ${JSON.stringify(json)}`);
  return json;
}
/** The sign-in account of [e164] (made if missing), with the claim the backend gives a proved phone. */
async function account(e164) {
  const email = loginName(e164);
  const found = await auth(`projects/${PROJECT}/accounts:lookup`, { email: [email] });
  const uid = found.users?.[0]?.localId ?? (await auth('accounts:signUp?key=emulator', { email, password: PASSWORD })).localId;
  await auth(`projects/${PROJECT}/accounts:update`, { localId: uid, password: PASSWORD, customAttributes: JSON.stringify({ phoneVerified: true }) });
  return uid;
}

const at = (y, m, d, h = 10) => Timestamp.fromDate(new Date(y, m - 1, d, h));
const now = new Date();
const Y = now.getFullYear(), M = now.getMonth() + 1; // this month
const [PY, PM] = M === 1 ? [Y - 1, 12] : [Y, M - 1]; // last month
const businesses = [
  { key: 'me', phone: '+201000000071', company: 'الأمل للأعلاف والحبوب', kind: 'trader', role: 'both', area: 'السادات', gov: 'المنوفية' },
  { key: 'nile', phone: '+201000000072', company: 'النيل للحبوب', kind: 'supplier', role: 'sell', area: 'العاشر من رمضان', gov: 'الشرقية' },
  { key: 'reef', phone: '+201000000073', company: 'مصنع الريف للأعلاف', kind: 'factory', role: 'buy', area: 'بنها', gov: 'القليوبية' },
  { key: 'east', phone: '+201000000074', company: 'الشرق لتجارة الحبوب', kind: 'trader', role: 'both', area: 'برج العرب', gov: 'الإسكندرية' },
];
const B = {};
for (const b of businesses) B[b.key] = { ...b, uid: await account(b.phone) };

// [month: 0 last / 1 this, day, buyer, seller, product, origin, tons, price, status, payments [[day, amount, method]]]
const orders = [
  ['n1', 0, 3, 'me', 'nile', 'yellow_corn', 'برازيلي', 50, 12500, 'delivered', [[5, 250000, 'instapay'], [20, 150000, 'transfer']]],
  ['n2', 0, 10, 'me', 'east', 'soybean_meal_46', 'محلي', 20, 24000, 'confirmed', [[12, 480000, 'cash']]],
  ['n3', 0, 15, 'reef', 'me', 'yellow_corn', 'برازيلي', 30, 13200, 'delivered', [[25, 200000, 'cheque']]],
  ['n4', 0, 22, 'reef', 'me', 'bran', 'محلي', 15, 8000, 'cancelled', []],
  ['n5', 0, 27, 'me', 'nile', 'wheat_115', 'روسي', 25, 14000, 'new', []],
  ['d1', 1, 2, 'east', 'me', 'yellow_corn', 'أرجنتيني', 40, 13000, 'confirmed', [[4, 300000, 'instapay']]],
  ['d2', 1, 5, 'me', 'nile', 'yellow_corn', 'برازيلي', 60, 12800, 'delivered', [[10, 768000, 'transfer']]],
  ['d3', 1, 9, 'reef', 'me', 'soybean_meal_46', 'محلي', 10, 25500, 'new', []],
  ['d4', 1, 14, 'me', 'east', 'bran', 'محلي', 20, 7800, 'confirmed', []],
  ['d5', 1, 17, 'reef', 'me', 'wheat_115', 'أوكراني', 12, 14500, 'cancelled', []],
].filter((o) => o[1] === 0 || o[2] <= now.getDate()); // nothing after today
// Negotiations that did not become orders: [id, month, day, buyer, seller, product, last price, steps, status]
const talks = [
  ['x1', 0, 6, 'me', 'nile', 'soybean_meal_46', 24800, 3, 'declined'],
  ['x2', 1, 3, 'me', 'east', 'yellow_corn', 12900, 2, 'negotiating'],
  ['x3', 1, 8, 'reef', 'me', 'bran', 8200, 1, 'cancelled'],
].filter((t) => t[1] === 0 || t[2] <= now.getDate());

const writes = [];
const put = (path, data) => writes.push([path, data]);
const day = (month, d, h) => (month ? at(Y, M, d, h) : at(PY, PM, d, h));

for (const b of Object.values(B)) {
  put(`accounts/${b.uid}`, { accountStatus: 'active', activatedAt: at(PY, PM, 1), activatedBy: 'seed', expiresAt: null,
    statusUpdatedAt: at(PY, PM, 1), createdAt: at(PY, PM, 1) });
  put(`users/${b.uid}`, { company: b.company, name: `مسؤول ${b.company}`, area: b.area, gov: b.gov, kind: b.kind, kinds: [b.kind],
    role: b.role, years: 5, about: '', materials: ['yellow_corn'], logo: null, gallery: [], createdAt: at(PY, PM, 1) });
  put(`users/${b.uid}/private/contact`, { phone: b.phone });
}

function ad(id, seller, materialId, origin, price, qty, month, d) {
  const t = day(month, d, 8);
  put(`ads/${id}`, { sellerId: B[seller].uid, company: B[seller].company, sellerLogo: null, area: B[seller].area, gov: B[seller].gov,
    materialId, origin, specs: '', packaging: materialId === 'bran' ? 'delivered' : 'bulk', qty, minOrder: 10, hidePrice: false, price,
    payments: ['cash', 'transfer'], deliveryDays: 0, photos: [], notes: '', active: true, priceAt: t, publishedAt: t,
    expiresAt: Timestamp.fromMillis(t.toMillis() + 24 * 3600e3), createdAt: t });
}

for (const [id, month, d, buyer, seller, materialId, origin, qty, price, status, pays] of orders) {
  const o = `rpt_${id}`, n = `rpt_${id}_deal`, a = `rpt_${id}_ad`;
  const created = day(month, d, 12), confirmed = day(month, d + 1, 9);
  const parties = [B[buyer].uid, B[seller].uid];
  ad(a, seller, materialId, origin, price + 300, qty * 2, month, d);
  const deal = { buyerId: B[buyer].uid, sellerId: B[seller].uid, parties, buyerCompany: B[buyer].company, sellerCompany: B[seller].company,
    materialId, specs: '', price, qty, deliveryDate: day(month, d + 7), payment: 'cash', place: B[buyer].area, note: '', adId: a,
    status: 'agreed', lastBy: B[buyer].uid, orderId: o, createdAt: day(month, d, 9), updatedAt: created };
  put(`negotiations/${n}`, deal);
  put(`negotiations/${n}/steps/s1`, { by: B[buyer].uid, kind: 'offer', price: price - 200, qty, note: '', at: day(month, d, 9) });
  put(`negotiations/${n}/steps/s2`, { by: B[seller].uid, kind: 'counter', price, qty, note: '', at: day(month, d, 10) });
  put(`negotiations/${n}/steps/s3`, { by: B[buyer].uid, kind: 'accept', price, qty, note: '', at: day(month, d, 11) });
  const done = status === 'confirmed' || status === 'delivered';
  put(`orders/${o}`, { negotiationId: n, buyerId: B[buyer].uid, sellerId: B[seller].uid, parties, buyerCompany: B[buyer].company,
    sellerCompany: B[seller].company, materialId, specs: '', qty, price, total: qty * price, payment: 'cash',
    deliveryDate: day(month, d + 7), place: B[buyer].area, status, updatedBy: B[seller].uid, createdAt: created,
    updatedAt: status === 'new' ? created : confirmed, ...(done ? { confirmedAt: confirmed } : {}) });
  put(`orders/${o}/contacts/${B[buyer].uid}`, { phone: B[buyer].phone }); // the buyer's card comes with the order
  if (done) put(`orders/${o}/contacts/${B[seller].uid}`, { phone: B[seller].phone }); // the seller's, once confirmed
  const paid = pays.reduce((s, [, x]) => s + x, 0);
  put(`orderPayments/${o}_${B.me.uid}`, { owner: B.me.uid, orderId: o, orderAt: created,
    status: paid === 0 ? 'unpaid' : paid >= qty * price ? 'paid' : 'partial', paid,
    entries: pays.map(([pd, amount, method]) => ({ amount, at: day(month, pd, 13), method })),
    note: paid && paid < qty * price ? 'الباقي على دفعتين' : '', updatedAt: Timestamp.now() });
  // The other side's own record, which this business must never see.
  const other = buyer === 'me' ? seller : buyer;
  put(`orderPayments/${o}_${B[other].uid}`, { owner: B[other].uid, orderId: o, orderAt: created, status: 'unpaid', paid: 0, entries: [],
    note: 'سجل خاص بالطرف الآخر', updatedAt: Timestamp.now() });
}

for (const [id, month, d, buyer, seller, materialId, price, steps, status] of talks) {
  const n = `rpt_${id}`, a = `rpt_${id}_ad`;
  ad(a, seller, materialId, null, price + 500, 100, month, d);
  put(`negotiations/${n}`, { buyerId: B[buyer].uid, sellerId: B[seller].uid, parties: [B[buyer].uid, B[seller].uid],
    buyerCompany: B[buyer].company, sellerCompany: B[seller].company, materialId, specs: '', price, qty: 30,
    deliveryDate: day(month, d + 7), payment: 'cash', place: B[buyer].area, note: '', adId: a, status, lastBy: B[seller].uid,
    createdAt: day(month, d, 9), updatedAt: day(month, d, 9 + steps) });
  for (let s = 1; s <= steps; s++) {
    put(`negotiations/${n}/steps/s${s}`, { by: s % 2 ? B[buyer].uid : B[seller].uid, kind: s === 1 ? 'offer' : 'counter',
      price: price - 100 * (steps - s), qty: 30, note: '', at: day(month, d, 9 + s) });
  }
}

// Buy requests of this business, one a month.
const request = (id, month, d, materialId, budget, open) => put(`requests/rpt_${id}`, { buyerId: B.me.uid, company: B.me.company,
  area: B.me.area, gov: B.me.gov, materialId, origin: null, qty: 40, specs: '', packaging: 'bulk', budget,
  deliveryDate: day(month, d + 10), payment: 'cash', notes: '', open, createdAt: day(month, d, 9) });
request('r1', 0, 18, 'wheat_115', 14200, false);
request('r2', 1, Math.min(16, now.getDate()), 'bran', 8000, true);

await env.withSecurityRulesDisabled(async (c) => {
  const db = c.firestore();
  for (const [path, data] of writes) await setDoc(doc(db, path), data);
});
await env.cleanup();
console.log(`${writes.length} documents written on the emulators for ${B.me.company} (${B.me.uid}).`);
console.log(`Sign in with 01000000071 / ${PASSWORD}. Months: ${PY}-${PM} and ${Y}-${M}.`);

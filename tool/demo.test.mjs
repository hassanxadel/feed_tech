// The demo data for feedtech-prod, tested on the local emulators (never the live project):
//   firebase emulators:start --only auth,firestore --project feedtech-prod
//   cd tool && npm run test:demo
// 1. The app could have written every document itself: they are replayed through firestore.rules in the app's order.
// 2. seed → seed again → cleanup removes the demo and nothing else.
// It empties the emulator's data first, so seed the emulators again afterwards (seed.mjs --emulator).
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { after, before, test } from 'node:test';
import { initializeTestEnvironment } from '@firebase/rules-unit-testing';
import { Bytes, deleteField, doc, serverTimestamp, writeBatch } from 'firebase/firestore';
import { initializeApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { getFirestore } from 'firebase-admin/firestore';
import { STAFF, demoDocs, e164, loginName, uids, users } from './demo-data.mjs';
import { DAY, dayKey, products } from './market.mjs';

const projectId = 'feedtech-prod', contact = '+201325727681';
process.env.FIREBASE_AUTH_EMULATOR_HOST ??= '127.0.0.1:9099';
process.env.FIRESTORE_EMULATOR_HOST ??= '127.0.0.1:8085';
const [host, port] = process.env.FIRESTORE_EMULATOR_HOST.split(':');
const env = await initializeTestEnvironment({ projectId, firestore: { host, port: Number(port), rules: readFileSync('../firestore.rules', 'utf8') } });
initializeApp({ projectId });
const admin = getFirestore(), auth = getAuth();

const clear = async () => {
  await env.clearFirestore();
  await fetch(`http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}/emulator/v1/projects/${projectId}/accounts`, { method: 'DELETE', headers: { Authorization: 'Bearer owner' } });
};
before(clear);
after(async () => { await clear(); await env.cleanup(); });

/** Every document of the database: {path: fields}. */
async function all(from = admin, out = {}) {
  for (const c of await from.listCollections()) {
    for (const ref of await c.listDocuments()) {
      const d = await ref.get();
      if (d.exists) out[ref.path] = d.data();
      await all(ref, out);
    }
  }
  return out;
}
const json = (x) => JSON.parse(JSON.stringify(x));

test('the app could have written every demo document: firestore.rules accept them one action at a time', async () => {
  const docs = demoDocs(contact), now = serverTimestamp();
  const tomorrow = new Date(Date.now() + 23 * 3600e3);
  const dbs = Object.fromEntries(users.map((u) => [u.uid, env.authenticatedContext(u.uid,
    { email: loginName(u.phone), phoneVerified: true, firebase: { sign_in_provider: 'password' } }).firestore()]));
  dbs[STAFF] = env.authenticatedContext(STAFF, { role: 'manager', firebase: { sign_in_provider: 'password' } }).firestore();
  await admin.doc(`admins/${STAFF}`).set({ role: 'manager', name: 'x', disabled: false });
  // The seed's active records (a staff activation, with its log, in the dashboard): only those reach the market.
  for (const u of users) await admin.doc(`accounts/${u.uid}`).set(docs[`accounts/${u.uid}`]);

  const done = new Set();
  /** One action of [uid] in the app: a batch of [path, fields] (new) and [path, fields, 'update']. */
  const act = async (uid, ...writes) => {
    const b = writeBatch(dbs[uid]);
    for (const [path, data, update] of writes) { b[update ? 'update' : 'set'](doc(dbs[uid], path), data); done.add(path); }
    await b.commit().catch((e) => assert.fail(`${uid}: ${writes.map((w) => w[0]).join(', ')}\n${e.message}`));
  };
  const at = (prefix) => Object.keys(docs).filter((p) => p.startsWith(prefix)).map((p) => [p, docs[p]]);
  const fresh = (n) => ({ ...n, read: false, at: now });
  const note = (id) => [`notifications/${id}`, fresh(docs[`notifications/${id}`])];
  const without = (d, ...keys) => Object.fromEntries(Object.entries(d).filter(([k]) => !keys.includes(k)));

  for (const u of users) {
    // A new profile claims its phone in the same batch (one account per phone); not part of the demo set.
    await act(u.uid, [`users/${u.uid}`, without(docs[`users/${u.uid}`], 'verified', 'verifiedAt', 'adminLog')], [`users/${u.uid}/private/contact`, { phone: e164(u.phone) }],
      [`phoneIndex/${e164(u.phone)}`, { uid: u.uid, at: now }]);
    for (const [p, d] of at(`photos/${u.uid}_`)) await act(u.uid, [p, d]);
    for (const [p, d] of at(`users/${u.uid}/searches/`)) await act(u.uid, [p, d]);
    const v = docs[`verification/${u.uid}`]; // the papers and their pages, in one batch
    if (v) {
      await act(u.uid, [`verification/${u.uid}`, { status: 'pending', ...without(v, 'status', 'decidedAt', 'decidedBy', 'adminLog'), submittedAt: now }],
        ...at(`verification/${u.uid}/files/`).map(([p, d]) => [p, { ...d, bytes: Bytes.fromUint8Array(d.bytes), uploadedAt: now }]));
    }
  }
  for (const [p, d] of at('activity/')) {
    const log = p.split('/')[1], yes = d.action === 'verify', uid = d.target;
    await act(STAFF, [p, { ...d, at: now }], [`users/${uid}`, { verified: yes, verifiedAt: yes ? now : deleteField(), adminLog: log }, 'update'],
      [`verification/${uid}`, { status: yes ? 'approved' : 'rejected', decidedAt: now, decidedBy: STAFF,
        rejectReason: yes ? deleteField() : d.reason, adminLog: log }, 'update'], note(`${uid}_${log}`));
  }
  for (const [p, d] of at('ads/')) {
    const id = p.split('/')[1], first = docs[`priceHistory/${id}-1`];
    await act(d.sellerId, [p, { ...d, expiresAt: tomorrow }], ...(first ? [[`priceHistory/${id}-1`, first]] : []));
    if (docs[`priceHistory/${id}-2`]) await act(d.sellerId, [`priceHistory/${id}-2`, docs[`priceHistory/${id}-2`]]);
  }
  for (const [p, d] of at('prices/')) {
    const today = dayKey(new Date());
    assert.equal(Object.keys(d.days).length, 30);
    await act('demo01', [p, { days: { [today]: d.days[today] } }]);
  }
  for (const [p, d] of at('requests/')) await act(d.buyerId, [p, { ...d, open: true, deliveryDate: tomorrow }]);
  for (const [p, d] of at('priceRequests/')) {
    const id = p.split('/')[1];
    await act(d.buyerId, [p, { ...without(d, 'price', 'answeredAt'), status: 'asked', askedAt: now }], note(`${id}_asked`));
    if (d.price) await act(d.sellerId, [p, { price: d.price, status: 'answered', answeredAt: now }, 'update'], note(`${id}_answered`));
  }
  for (const [p, d] of at('negotiations/').filter(([x]) => x.split('/').length === 2)) {
    const id = p.split('/')[1];
    for (const [sp, s] of at(`${p}/steps/`)) {
      const step = sp.split('/')[3], same = { lastStep: step, updatedAt: now };
      const nego = s.kind === 'offer' ? [p, { ...without(d, 'orderId'), status: 'negotiating', price: s.price, lastBy: s.by, deliveryDate: tomorrow, ...same }]
        : s.kind === 'counter' ? [p, { price: s.price, qty: s.qty, lastBy: s.by, ...same }, 'update']
          : [p, { status: { accept: 'agreed', decline: 'declined' }[s.kind], ...same }, 'update'];
      await act(s.by, nego, [sp, { ...s, at: now }], note(`${id}_${step}`));
    }
    if (!d.orderId) continue;
    const op = `orders/${d.orderId}`, o = docs[op], mine = (uid) => [`${op}/contacts/${uid}`, { phone: e164(users.find((u) => u.uid === uid).phone) }];
    await act(d.buyerId, [op, { ...without(o, 'updatedBy'), status: 'new', deliveryDate: tomorrow, updatedAt: now }], [p, { orderId: d.orderId, updatedAt: now }, 'update'],
      mine(d.buyerId), note(`${d.orderId}_new`));
    const move = (by, status, ...more) => act(by, [op, { status, updatedBy: by, updatedAt: now }, 'update'], ...more, note(`${d.orderId}_${status}`));
    if (o.status !== 'new') await move(d.sellerId, 'confirmed', mine(d.sellerId));
    if (o.status === 'delivered') await move(d.buyerId, 'delivered');
  }
  for (const [p, d] of at('requests/')) if (!d.open) await act(d.buyerId, [p, { open: false }, 'update']);
  for (const [p, d] of at('notifications/')) if (d.to === d.from) await act(d.to, [p, fresh(d)]);

  assert.deepEqual([...done].filter((p) => !p.startsWith('phoneIndex/')).sort(),
    Object.keys(docs).filter((p) => !p.startsWith('accounts/')).sort());
  for (const u of users) assert.equal(docs[`accounts/${u.uid}`].accountStatus, 'active', `${u.uid} is active`);
  // The result is the same market, apart from the times, what was read, and the demo's contact number.
  const apart = (d) => Object.fromEntries(Object.entries(d).map(([k, v]) => [k, v instanceof Date || v?.toDate || ['read', 'phone', 'days'].includes(k) ? '·' : v]));
  for (const [p, d] of Object.entries(await all())) if (p !== `admins/${STAFF}` && !p.startsWith('accounts/') && !p.startsWith('phoneIndex/')) assert.deepEqual(apart(d), apart(docs[p]), p);
});

const run = (script, args = [], extra = {}) => {
  const r = spawnSync(process.execPath, [script, ...args], { encoding: 'utf8', env: { ...process.env, ...extra } });
  return { code: r.status, out: r.stdout + r.stderr };
};
const ok = (r) => { assert.equal(r.code, 0, r.out); return r.out; };
const seed = (...a) => run('seed-demo-prod.mjs', ['--emulator', ...a]), cleanup = (...a) => run('cleanup-demo-data.mjs', ['--emulator', ...a]);
const reviewer = (...a) => run('reviewer-account.mjs', ['--emulator', ...a]);

test('TC-REVIEW-001 App Store reviewer account: a dry run writes nothing; then active for a year, verified, phone proved', async () => {
  await clear();
  assert.match(reviewer().out, /Pass --password|REVIEWER_PASSWORD/); // no account yet, no password
  assert.match(reviewer('--password', 'short1').out, /8 characters/);
  assert.match(ok(reviewer('--password', 'Review2026x')), /Nothing written/);
  assert.deepEqual(await all(), {});
  assert.equal((await auth.listUsers()).users.length, 0);

  ok(reviewer('--apply', '--password', 'Review2026x'));
  const u = await auth.getUser('app-review');
  assert.equal(u.email, loginName('01000009090'));
  assert.equal(u.customClaims.phoneVerified, true);
  const a = (await admin.doc('accounts/app-review').get()).data();
  assert.equal(a.accountStatus, 'active');
  assert.ok(a.expiresAt.toDate() > new Date(Date.now() + 364 * 24 * 3600e3));
  assert.equal((await admin.doc('users/app-review').get()).get('verified'), true);
  assert.equal((await admin.doc('phoneIndex/+201000009090').get()).get('uid'), 'app-review');
  const docs = await all();
  assert.ok(Object.keys(docs).every((p) => docs[p].isTestData === undefined), 'nothing tagged as demo data');

  // Renewing needs no password and keeps it; a number that belongs to someone else is refused.
  ok(reviewer('--apply'));
  await admin.doc('phoneIndex/+201000009191').set({ uid: 'someone', at: new Date() });
  const r = reviewer('--apply', '--phone', '01000009191');
  assert.equal(r.code, 1);
  assert.match(r.out, /belongs to another account/);
  assert.equal((await admin.doc('users/app-review/private/contact').get()).get('phone'), '+201000009090');
});

test('seed, seed again and cleanup leave the catalogue, staff and real users exactly as they were', async () => {
  await clear();
  const put = (path, data) => admin.doc(path).set(data);
  await Promise.all(products.map((p) => put(`materials/${p.id}`, { name: p.name })));
  await put('banners/sell', { title: 'x' });
  await put('config/app', { notifications: 'app' });
  await put('admins/boss', { role: 'owner', name: 'boss' });
  await put('settings/app', { fee: 1800 });
  await put('activity/real', { by: 'boss', kind: 'admin', target: 'boss' });
  await auth.createUser({ uid: 'boss', email: 'boss@example.com', password: 'secret12' });
  await auth.createUser({ uid: 'real', email: loginName('01000000001'), password: '654321' });
  await put('users/real', { company: 'real', name: 'real', materials: ['bran'] });
  await put('users/real/private/contact', { phone: '+201000000001' });
  await put('photos/real_0', { owner: 'real', data: 'x' });
  await put('ads/real-ad', { sellerId: 'real', materialId: 'bran', price: 13000 });
  await put('prices/bran', { days: { [dayKey(new Date())]: 13000 } }); // the app's own average of real ads
  ok(reviewer('--apply', '--password', 'Review2026x')); // the App Store reviewer is not demo data
  const real = json(await all());
  const demoOnly = async () => Object.fromEntries(Object.entries(await all()).filter(([p]) => !(p in real)));
  const realNow = async () => Object.fromEntries(Object.entries(json(await all())).filter(([p]) => p in real));

  // Refused before anything is written.
  assert.match(seed().out, /Pass --pin/);
  const dir = mkdtempSync(join(tmpdir(), 'key-'));
  writeFileSync(join(dir, 'key.json'), JSON.stringify({ project_id: 'another-project' }));
  const live = { FIREBASE_AUTH_EMULATOR_HOST: '', FIRESTORE_EMULATOR_HOST: '', GOOGLE_APPLICATION_CREDENTIALS: join(dir, 'key.json') };
  for (const s of ['seed-demo-prod.mjs', 'cleanup-demo-data.mjs', 'reviewer-account.mjs']) {
    const r = run(s, [], live);
    assert.equal(r.code, 1);
    assert.match(r.out, /not for feedtech-prod/);
  }
  rmSync(dir, { recursive: true });
  assert.deepEqual(json(await all()), real);

  // The first run.
  ok(seed('--pin', '246810'));
  // The id of an expiry reminder ends with the ad's last moment, which is later on every run.
  const paths = (d) => Object.keys(d).map((p) => p.replace(/_\d{13}$/, '_end')).sort();
  const want = demoDocs(contact);
  delete want['prices/bran'];
  const first = await demoOnly();
  assert.deepEqual(paths(first), paths(want));
  for (const [p, d] of Object.entries(first)) assert.equal(d.isTestData, true, p);
  for (const u of users) assert.equal(first[`users/${u.uid}/private/contact`].phone, contact);
  assert.deepEqual(await realNow(), real);
  const signIn = (phone, password) => fetch(`http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=x`,
    { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ email: loginName(phone), password, returnSecureToken: true }) }).then((r) => r.json());
  for (const u of users) assert.equal((await signIn(u.phone, '246810')).localId, u.uid);

  // What a demo leaves behind: the app writes these without the tag.
  const during = async () => {
    await put('ads/live', { sellerId: 'demo05', materialId: 'ddgs', price: 17000 });
    await put('priceHistory/live', { sellerId: 'demo05', adId: 'live' });
    await put('photos/demo05_30', { owner: 'demo05', data: 'x' });
    await put('requests/live', { buyerId: 'demo01' });
    await put('users/demo01/private/push', { tokens: [] });
    await put('negotiations/live', { parties: ['demo01', 'demo05'] });
    await put('negotiations/live/steps/a', { by: 'demo01' });
    await put('orders/live', { parties: ['demo01', 'demo05'] });
    await put('orders/live/contacts/demo01', { phone: contact });
    await put('notifications/live', { to: 'demo05', from: 'real' });
    await put('moderation/demo03', { suspendReason: 'x' });
    await put('verification/demo03', { status: 'pending' });
    await put('verification/demo03/files/taxCard_1', { type: 'taxCard' });
    await admin.doc('prices/ddgs').update({ 'days.2026-01-01': 17000 });
  };
  const mixed = { 'negotiations/mixed': { parties: ['real', 'demo05'] }, 'negotiations/mixed/steps/a': { by: 'real' },
    'notifications/mixed': { to: 'real', from: 'demo05' }, 'activity/mixed': { by: 'boss', target: 'demo03' } };
  await during();
  for (const [p, d] of Object.entries(mixed)) await put(p, d);

  // Again, without a PIN: the same documents, none twice, the leftovers gone, the same PIN.
  ok(seed());
  assert.deepEqual(paths(await demoOnly()), paths({ ...want, ...mixed }));
  assert.equal((await admin.doc('prices/ddgs').get()).get('days')['2026-01-01'], undefined);
  assert.equal((await signIn('01000008001', '246810')).localId, 'demo01');
  assert.deepEqual(await realNow(), real);
  assert.equal((await auth.listUsers()).users.length, 13); // 10 demo, 2 real, the reviewer

  // An account deleted in the app during a demo: its documents are gone, a subcollection can be left.
  await auth.deleteUser('demo10');
  await admin.doc('users/demo10').delete();
  await during();

  const full = json(await all());
  const listed = ok(cleanup()); // a dry run unless --apply
  assert.deepEqual(json(await all()), full);
  assert.equal((await auth.listUsers()).users.length, 12);
  for (const p of Object.keys(full)) {
    assert.equal(listed.includes(`  ${p}\n`), !(p in real) && !(p in mixed), `dry run: ${p}`);
  }
  for (const p of ['negotiations/mixed', 'notifications/mixed', 'activity/mixed']) assert.match(listed, new RegExp(`${p}  \\(`));

  ok(cleanup('--apply'));
  assert.deepEqual(json(await all()), json({ ...real, ...mixed }));
  assert.deepEqual((await auth.listUsers()).users.map((u) => u.uid).sort(), ['app-review', 'boss', 'real']);
  ok(cleanup('--apply')); // nothing left is fine too
});

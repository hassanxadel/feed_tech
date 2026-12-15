// The one-time launch scripts on the emulators: what they change, and that a second run changes nothing.
//   firebase emulators:exec --only auth,firestore --project feedtech-prod "node --test rollout.test.mjs"   (from tool/)
import assert from 'node:assert/strict';
import { after, before, test } from 'node:test';
import { initializeApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { Timestamp, getFirestore } from 'firebase-admin/firestore';
import { kindsFor, migrateRoles } from './migrate-roles.mjs';
import { freeMonth, indexPhones, seedPlan, verifyPhones } from './rollout-subscriptions.mjs';

process.env.FIRESTORE_EMULATOR_HOST ??= '127.0.0.1:8085';
process.env.FIREBASE_AUTH_EMULATOR_HOST ??= '127.0.0.1:9099';
initializeApp({ projectId: 'feedtech-prod' }, 'rollout-test');
const app = (await import('firebase-admin/app')).getApp('rollout-test');
const db = getFirestore(app), auth = getAuth(app);
const run = Date.now().toString(36);
const id = (x) => `${x}_${run}`;
const quiet = { log: () => {} };
const phone = `+2010${String(Date.now()).slice(-8)}`;

before(async () => {
  const put = (p, d) => db.doc(p).set(d);
  await put(`users/${id('old')}`, { company: 'old', kind: 'factory', role: 'buy' });
  await put(`users/${id('older')}`, { company: 'older', role: 'sell' });
  await put(`users/${id('new')}`, { company: 'new', kind: 'trader', kinds: ['trader', 'factory'], role: 'both' });
  await put(`users/${id('demo')}`, { company: 'demo', kind: 'trader', isTestData: true });
  await put(`users/${id('paid')}`, { company: 'paid', kind: 'trader' });
  const acc = (expiresAt, status = 'active') => ({ accountStatus: status, activatedBy: 'migration', expiresAt });
  await put(`accounts/${id('old')}`, acc(null));
  await put(`accounts/${id('demo')}`, acc(null));
  await put(`accounts/${id('paid')}`, acc(Timestamp.fromDate(new Date('2027-03-01'))));
  await put(`accounts/${id('older')}`, acc(null, 'pending'));
  await db.doc('config/subscription').delete();
  await auth.createUser({ uid: id('phone'), email: `${phone.slice(1)}@phone.feedtech.invalid` });
  await auth.setCustomUserClaims(id('phone'), { keep: 1 });
  await auth.createUser({ uid: id('staff'), email: `staff_${run}@example.com` });
});
after(async () => {
  for (const c of ['users', 'accounts']) {
    for (const d of (await db.collection(c).get()).docs) if (d.id.includes(run)) await d.ref.delete();
  }
  await db.doc('config/subscription').delete();
  await db.doc(`phoneIndex/${phone}`).delete();
  await auth.deleteUsers([id('phone'), id('staff')]);
});

test('kinds come from the single kind, else from the role; a valid list is kept', () => {
  assert.deepEqual(kindsFor({ kind: 'factory', role: 'buy' }), ['factory']);
  assert.deepEqual(kindsFor({ role: 'sell' }), ['supplier']);
  assert.deepEqual(kindsFor({ role: 'both' }), ['trader']);
  assert.deepEqual(kindsFor({}), ['trader']);
  assert.equal(kindsFor({ kinds: ['trader', 'factory'] }), null);
  assert.deepEqual(kindsFor({ kind: 'supplier', kinds: ['bank'] }), ['supplier']);
});

test('migrate-roles adds kinds once, keeps kind and role, and a second run changes nothing', async () => {
  const mine = (r) => r.filter(([u]) => u.includes(run));
  assert.equal(mine(await migrateRoles(db, quiet)).length, 4, 'a dry run lists them');
  assert.equal((await db.doc(`users/${id('old')}`).get()).get('kinds'), undefined, 'and writes nothing');
  await migrateRoles(db, { apply: true, ...quiet });
  const old = (await db.doc(`users/${id('old')}`).get()).data(), older = (await db.doc(`users/${id('older')}`).get()).data();
  assert.deepEqual([old.kinds, old.kind, old.role], [['factory'], 'factory', 'buy']);
  assert.deepEqual([older.kinds, older.kind, older.role], [['supplier'], 'supplier', 'sell']);
  assert.deepEqual((await db.doc(`users/${id('new')}`).get()).get('kinds'), ['trader', 'factory']);
  assert.deepEqual(mine(await migrateRoles(db, { apply: true, ...quiet })), []);
});

test('the rollout: claims for phone accounts, one free month for active ones, the plan, phoneIndex; twice changes nothing', async () => {
  const now = new Date('2026-12-10T10:00:00Z');
  const phones = await verifyPhones(auth, { apply: true, ...quiet });
  assert.ok(phones.includes(id('phone')) && !phones.includes(id('staff')));
  assert.deepEqual((await auth.getUser(id('phone'))).customClaims, { keep: 1, phoneVerified: true });
  assert.ok(!(await verifyPhones(auth, { apply: true, ...quiet })).includes(id('phone')));

  const month = await freeMonth(db, { apply: true, now, ...quiet });
  assert.ok(month.includes(id('old')));
  assert.ok(!month.includes(id('demo')) && !month.includes(id('paid')) && !month.includes(id('older')));
  assert.equal((await db.doc(`accounts/${id('old')}`).get()).get('expiresAt').toDate().toISOString(), '2027-01-10T10:00:00.000Z');
  assert.equal((await db.doc(`accounts/${id('paid')}`).get()).get('expiresAt').toDate().toISOString(), '2027-03-01T00:00:00.000Z');
  assert.ok(!(await freeMonth(db, { apply: true, now, ...quiet })).includes(id('old')));

  assert.equal(await seedPlan(db, { apply: true, supportPhone: '+201000000000', ...quiet }), true);
  const plan = (await db.doc('config/subscription').get()).data();
  assert.deepEqual([plan.price, plan.currency, plan.months, plan.supportPhone], [1800, 'EGP', 1, '+201000000000']);
  assert.equal(plan.features.length, 8);
  assert.equal(await seedPlan(db, { apply: true, ...quiet }), false);

  assert.ok((await indexPhones(auth, db, { apply: true, ...quiet })).includes(phone));
  assert.equal((await db.doc(`phoneIndex/${phone}`).get()).get('uid'), id('phone'));
  assert.ok(!(await indexPhones(auth, db, { apply: true, ...quiet })).includes(phone));
});

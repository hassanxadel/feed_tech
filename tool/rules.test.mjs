// Security-rules tests for the admin dashboard: what an app user, the head manager, the owner, a disabled
// manager and a suspended business can and cannot do when they call Firestore / Storage directly.
//   firebase emulators:start --only auth,firestore,storage --project feedtech-fabe2
//   cd tool && npm run test:rules
// Uses its own document ids and removes them afterwards, so it can run next to seeded emulator data.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { after, before, describe, test } from 'node:test';
import { assertFails, assertSucceeds, initializeTestEnvironment } from '@firebase/rules-unit-testing';
import {
  Timestamp, collection, collectionGroup, deleteDoc, deleteField, doc, getDoc, getDocs, orderBy, query, serverTimestamp, setDoc,
  updateDoc, where, writeBatch,
} from 'firebase/firestore';
import { getBytes, ref, uploadString } from 'firebase/storage';

const run = Date.now().toString(36); // unique ids per run
const id = (x) => `${x}_${run}`;
const U1 = id('user'), U2 = id('pending'), SUS = id('suspended'), OWNER = id('owner'), MGR = id('manager'), OFF = id('offmanager');
const FAKE = id('fakeowner'); // has the claim but no staff profile

const env = await initializeTestEnvironment({
  projectId: 'feedtech-fabe2',
  firestore: { host: '127.0.0.1', port: 8085, rules: readFileSync('../firestore.rules', 'utf8') },
  storage: { host: '127.0.0.1', port: 9199, rules: readFileSync('../storage.rules', 'utf8') },
});
const as = (uid, claims = {}) => env.authenticatedContext(uid, { firebase: { sign_in_provider: 'password' }, ...claims });
const user = as(U1).firestore(), pending = as(U2).firestore(), suspended = as(SUS).firestore();
const owner = as(OWNER, { role: 'owner' }).firestore(), manager = as(MGR, { role: 'manager' }).firestore();
const offManager = as(OFF, { role: 'manager' }).firestore(), fakeOwner = as(FAKE, { role: 'owner' }).firestore();

/** A staff write with its activity entry in the same batch, as the dashboard does it. */
function logged(db, by, role, kind, action, target, write) {
  const b = writeBatch(db);
  const log = doc(collection(db, 'activity'));
  b.set(log, { by, byName: 'x', role, kind, action, target, targetName: 'x', at: serverTimestamp() });
  write(b, log.id);
  return b.commit();
}

before(async () => {
  await env.withSecurityRulesDisabled(async (c) => {
    const db = c.firestore();
    const put = (p, d) => setDoc(doc(db, p), d);
    await put(`admins/${OWNER}`, { role: 'owner', name: 'o', disabled: false });
    await put(`admins/${MGR}`, { role: 'manager', name: 'm', disabled: false });
    await put(`admins/${OFF}`, { role: 'manager', name: 'off', disabled: true });
    await put(`users/${U1}`, { company: 'one' });
    await put(`moderation/${U1}`, { papers: 'rejected', papersReason: 'old' });
    await put(`users/${U1}/private/contact`, { phone: '+201000000901' });
    await put(`users/${U2}`, { company: 'two' });
    await put(`moderation/${U2}`, { papers: 'sent', papersAt: Timestamp.now() });
    await put(`users/${U2}/private/contact`, { phone: '+201000000902' });
    await put(`users/${SUS}`, { company: 'three', suspended: true });
    await put(`moderation/${SUS}`, { suspendReason: 'x' });
    if (!(await getDoc(doc(db, 'settings/app'))).exists()) await put('settings/app', { fee: 1800, updatedAt: Timestamp.now() });
    await put(`activity/${id('acct')}`, { kind: 'account', action: 'suspend', target: SUS, by: OWNER, at: Timestamp.now() });
    await put(`activity/${id('verif')}`, { kind: 'verification', action: 'verify', target: U2, by: MGR, at: Timestamp.now() });
    await put(`subscriptions/${id('sub')}`, { uid: U2, months: 1, monthly: 1800, amount: 1800, cancelled: false });
    const st = c.storage();
    await uploadString(ref(st, `verification/${U2}/register`), 'paper', 'raw', { contentType: 'image/png' });
  });
});
after(async () => {
  // Leave the emulator as the seed made it: remove everything this run wrote.
  await env.withSecurityRulesDisabled(async (c) => {
    const db = c.firestore();
    const mine = (d) => d.id.includes(run) || JSON.stringify(d.data()).includes(run);
    for (const col of ['users', 'moderation', 'admins', 'activity', 'subscriptions', 'ads', 'notifications']) {
      for (const d of (await getDocs(collection(db, col))).docs.filter(mine)) {
        if (col === 'users') await deleteDoc(doc(db, `users/${d.id}/private/contact`));
        await deleteDoc(d.ref);
      }
    }
  });
  await env.cleanup();
});

describe('an app user calling the database directly gets nothing of the dashboard', () => {
  test('cannot read settings, subscriptions, activity or staff profiles', async () => {
    await assertFails(getDoc(doc(user, 'settings/app')));
    await assertFails(getDocs(collection(user, 'subscriptions')));
    await assertFails(getDocs(collection(user, 'activity')));
    await assertFails(getDocs(query(collection(user, 'activity'), where('kind', '==', 'verification'))));
    await assertFails(getDoc(doc(user, `admins/${OWNER}`)));
    await assertFails(getDocs(collection(user, 'admins')));
  });
  test('cannot read other businesses\' phone numbers', async () => {
    await assertFails(getDoc(doc(user, `users/${U2}/private/contact`)));
    await assertFails(getDocs(query(collectionGroup(user, 'private'), orderBy('phone'))));
    await assertSucceeds(getDoc(doc(user, `users/${U1}/private/contact`))); // their own
  });
  test("sees its own review record, not anyone else's, and cannot list who is waiting", async () => {
    await assertSucceeds(getDoc(doc(user, `moderation/${U1}`)));
    await assertFails(getDoc(doc(user, `moderation/${U2}`)));
    await assertFails(getDocs(query(collection(user, 'moderation'), where('papers', '==', 'sent'))));
  });
  test('cannot verify itself, write a reason, or lift a suspension', async () => {
    await assertFails(updateDoc(doc(user, `users/${U1}`), { verified: true }));
    await assertFails(updateDoc(doc(user, `moderation/${U1}`), { papers: 'approved' }));
    await assertFails(updateDoc(doc(user, `moderation/${U1}`), { papersReason: 'x' }));
    await assertFails(updateDoc(doc(suspended, `users/${SUS}`), { suspended: false }));
    await assertFails(updateDoc(doc(suspended, `moderation/${SUS}`), { suspendReason: deleteField() }));
    // Sending the papers again clears the old refusal reason.
    await assertFails(updateDoc(doc(user, `moderation/${U1}`), { papers: 'sent', papersAt: serverTimestamp() }));
    await assertSucceeds(setDoc(doc(user, `moderation/${U1}`),
      { papers: 'sent', papersAt: serverTimestamp(), papersReason: deleteField() }, { merge: true }));
  });
  test('cannot fake a staff action or change the fee', async () => {
    await assertFails(logged(user, U1, 'owner', 'verification', 'verify', U1, (b, log) => {
      b.update(doc(user, `users/${U1}`), { verified: true, adminLog: log });
      b.set(doc(user, `moderation/${U1}`), { papers: 'approved', adminLog: log }, { merge: true });
    }));
    await assertFails(setDoc(doc(user, 'settings/app'), { fee: 1, updatedAt: serverTimestamp() }));
  });
  test('a role claim without a staff profile is not enough', async () => {
    await assertFails(getDoc(doc(fakeOwner, 'settings/app')));
  });
  test('Storage: opens only its own papers, and only photos or PDFs', async () => {
    const st = as(U1).storage();
    await assertFails(getBytes(ref(st, `verification/${U2}/register`)));
    await assertSucceeds(uploadString(ref(st, `verification/${U1}/register`), 'x', 'raw', { contentType: 'application/pdf' }));
    await assertFails(uploadString(ref(st, `verification/${U1}/register`), 'x', 'raw', { contentType: 'text/html' }));
    await assertFails(uploadString(ref(st, `verification/${U1}/other`), 'x', 'raw', { contentType: 'image/png' }));
    await assertFails(uploadString(ref(st, `verification/${U2}/register`), 'x', 'raw', { contentType: 'image/png' }));
  });
});

describe('head manager: numbers and verification only', () => {
  test('reads the numbers and the verification log, not the rest of the log', async () => {
    await assertSucceeds(getDoc(doc(manager, 'settings/app')));
    await assertSucceeds(getDocs(collection(manager, 'subscriptions')));
    await assertSucceeds(getDocs(query(collection(manager, 'activity'), where('kind', '==', 'verification'))));
    await assertFails(getDocs(collection(manager, 'activity')));
    await assertFails(getDoc(doc(manager, `activity/${id('acct')}`)));
    await assertSucceeds(getDocs(query(collectionGroup(manager, 'private'), orderBy('phone'))));
    await assertSucceeds(getBytes(ref(as(MGR, { role: 'manager' }).storage(), `verification/${U2}/register`)));
    await assertSucceeds(getDocs(query(collection(manager, 'moderation'), where('papers', '==', 'sent'))));
  });
  test('verifies with a log entry, never without one, and the badge always matches the decision', async () => {
    const decide = (target, verified, papers, reason) => (b, log) => {
      b.update(doc(manager, `users/${U2}`), { verified, adminLog: log });
      b.set(doc(manager, `moderation/${U2}`), { papers, papersReason: reason ?? deleteField(), adminLog: log }, { merge: true });
    };
    await assertFails(updateDoc(doc(manager, `users/${U2}`), { verified: true }));
    await assertFails(logged(manager, MGR, 'manager', 'verification', 'verify', U1, decide(U2, true, 'approved'))); // log names another account
    await assertFails(logged(manager, MGR, 'manager', 'verification', 'verify', U2, decide(U2, true, 'rejected', 'x'))); // mismatch
    await assertFails(logged(manager, MGR, 'manager', 'verification', 'verify', U2, // badge without the decision
      (b, log) => b.update(doc(manager, `users/${U2}`), { verified: true, adminLog: log })));
    await assertSucceeds(logged(manager, MGR, 'manager', 'verification', 'reject', U2, decide(U2, false, 'rejected', 'غير واضحة')));
    await assertSucceeds(logged(manager, MGR, 'manager', 'verification', 'verify', U2, decide(U2, true, 'approved')));
  });
  test('cannot suspend, change the fee, record a subscription or read staff profiles', async () => {
    await assertFails(logged(manager, MGR, 'manager', 'account', 'suspend', U1, (b, log) => {
      b.update(doc(manager, `users/${U1}`), { suspended: true, adminLog: log });
      b.set(doc(manager, `moderation/${U1}`), { suspendReason: 'x', adminLog: log }, { merge: true });
    }));
    await assertFails(logged(manager, MGR, 'manager', 'settings', 'fee', 'settings',
      (b, log) => b.set(doc(manager, 'settings/app'), { fee: 1, updatedAt: serverTimestamp(), adminLog: log })));
    await assertFails(getDoc(doc(manager, `admins/${OWNER}`)));
    await assertSucceeds(getDoc(doc(manager, `admins/${MGR}`))); // their own profile
  });
  test('a disabled manager loses access at once', async () => {
    await assertFails(getDoc(doc(offManager, 'settings/app')));
    await assertFails(getDocs(collection(offManager, 'subscriptions')));
  });
});

describe('owner: everything, always logged', () => {
  test('changes the fee with a log entry only', async () => {
    await assertFails(setDoc(doc(owner, 'settings/app'), { fee: 2000, updatedAt: serverTimestamp() }));
    await assertSucceeds(logged(owner, OWNER, 'owner', 'settings', 'fee', 'settings',
      (b, log) => b.set(doc(owner, 'settings/app'), { fee: 1800, updatedAt: serverTimestamp(), adminLog: log })));
  });
  test('suspends and reactivates, and reads the whole log', async () => {
    const suspend = (on, reason) => (b, log) => {
      b.update(doc(owner, `users/${U1}`), { suspended: on, adminLog: log });
      b.set(doc(owner, `moderation/${U1}`), { suspendReason: reason ?? deleteField(), adminLog: log }, { merge: true });
    };
    await assertFails(logged(owner, OWNER, 'owner', 'account', 'suspend', U1, suspend(true))); // a reason is required
    await assertSucceeds(logged(owner, OWNER, 'owner', 'account', 'suspend', U1, suspend(true, 'test')));
    await assertSucceeds(logged(owner, OWNER, 'owner', 'account', 'reactivate', U1, suspend(false)));
    await assertSucceeds(getDocs(collection(owner, 'activity')));
  });
  test('records a subscription whose amount matches the plan', async () => {
    const sub = (amount) => (b, log) => b.set(doc(collection(owner, 'subscriptions')), {
      uid: U2, company: 'two', name: 'n', phone: '+20', gov: 'القاهرة', months: 3, monthly: 1800, amount,
      start: Timestamp.now(), end: Timestamp.fromMillis(Date.now() + 90 * 864e5), cancelled: false,
      createdBy: OWNER, createdAt: serverTimestamp(), adminLog: log,
    });
    await assertFails(logged(owner, OWNER, 'owner', 'subscription', 'add', U2, sub(1800)));
    await assertSucceeds(logged(owner, OWNER, 'owner', 'subscription', 'add', U2, sub(5400)));
  });
});

describe('a suspended business', () => {
  test('cannot post, but can still read', async () => {
    await assertFails(setDoc(doc(collection(suspended, 'ads')), { sellerId: SUS, materialId: 'bran', price: 1 }));
    await assertSucceeds(getDocs(query(collection(suspended, 'ads'), where('sellerId', '==', SUS))));
    await assertSucceeds(setDoc(doc(collection(pending, 'ads')), { sellerId: U2, materialId: 'bran', price: 1 })); // others can
  });
});

test('sanity: the run ids are unique', () => assert.notEqual(U1, U2));

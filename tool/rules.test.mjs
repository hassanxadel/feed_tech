// Security-rules tests: what an app user, the head manager, the owner, a disabled manager and a suspended
// business can and cannot do when they call Firestore / Storage directly, and the server-side form checks.
//   firebase emulators:start --only auth,firestore,storage --project feedtech-prod
//   cd tool && npm run test:rules
// Uses its own document ids and removes them afterwards, so it can run next to seeded emulator data.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { after, before, describe, test } from 'node:test';
import { assertFails, assertSucceeds, initializeTestEnvironment } from '@firebase/rules-unit-testing';
import {
  Bytes, Timestamp, arrayUnion, collection, collectionGroup, deleteDoc, deleteField, doc, getDoc, getDocs, increment, orderBy, query, serverTimestamp, setDoc,
  updateDoc, where, writeBatch,
} from 'firebase/firestore';
import { getBytes, ref, uploadString } from 'firebase/storage';

const run = Date.now().toString(36); // unique ids per run
const id = (x) => `${x}_${run}`;
const U1 = id('user'), U2 = id('pending'), SUS = id('suspended'), OWNER = id('owner'), MGR = id('manager'), OFF = id('offmanager');
const FAKE = id('fakeowner'); // has the claim but no staff profile

const env = await initializeTestEnvironment({
  projectId: 'feedtech-prod',
  firestore: { host: '127.0.0.1', port: 8085, rules: readFileSync('../firestore.rules', 'utf8') },
  storage: { host: '127.0.0.1', port: 9199, rules: readFileSync('../storage.rules', 'utf8') },
});
const as = (uid, claims = {}) => env.authenticatedContext(uid, { firebase: { sign_in_provider: 'password' }, ...claims });
// An app user as the app signs them in: phone 01000000901 → login name 201000000901@phone.feedtech.invalid.
// phoneVerified: the backend's claim once the phone was proved with a WhatsApp code.
const phoneUser = as(U1, { email: '201000000901@phone.feedtech.invalid', phoneVerified: true }).firestore();
const phoneSeller = as(U2, { email: '201000000902@phone.feedtech.invalid', phoneVerified: true }).firestore();
const hour = 3600e3;
/** A valid ad as the app writes it, with [over] replacing fields. */
const ad = (sellerId, over = {}) => ({
  sellerId, company: 'one', sellerLogo: null, area: 'السادات', gov: 'المنوفية', materialId: 'yellow_corn', origin: null,
  specs: '', packaging: 'bulk', qty: 100, minOrder: 10, hidePrice: false, price: 25000, payments: ['cash'], deliveryDays: 0,
  photos: [], notes: '', active: true, priceAt: serverTimestamp(), publishedAt: serverTimestamp(),
  expiresAt: Timestamp.fromMillis(Date.now() + 24 * hour), createdAt: serverTimestamp(), ...over,
});
const buyRequest = (buyerId, over = {}) => ({
  buyerId, company: 'one', area: 'السادات', gov: 'المنوفية', materialId: 'yellow_corn', origin: null, qty: 50, specs: '',
  packaging: 'bulk', budget: 25000, deliveryDate: Timestamp.fromMillis(Date.now() + 48 * hour), payment: 'cash', notes: '',
  open: true, createdAt: serverTimestamp(), ...over,
});
const user = as(U1, { phoneVerified: true }).firestore(), pending = as(U2).firestore(), suspended = as(SUS).firestore();
const owner = as(OWNER, { role: 'owner' }).firestore(), manager = as(MGR, { role: 'manager' }).firestore();
const offManager = as(OFF, { role: 'manager' }).firestore(), fakeOwner = as(FAKE, { role: 'owner' }).firestore();

// Verification papers as the app sends them (verification_store.dart): the request and its pages in one batch.
const PAPERS = { taxNumber: '123-456-789', registerNumber: '40213', pages: { taxCard: 1, commercialRegister: 1 } };
const page = (type, n, at = serverTimestamp(), size = 1000) => ({ type, page: n, bytes: Bytes.fromUint8Array(new Uint8Array(size)),
  width: 1600, height: 1200, sizeBytes: size, uploadedAt: at });
function sendPapers(db, uid, { request = {}, pages = [page('taxCard', 1), page('commercialRegister', 1)], ids } = {}) {
  const b = writeBatch(db);
  b.set(doc(db, `verification/${uid}`), { status: 'pending', ...PAPERS, submittedAt: serverTimestamp(), ...request });
  pages.forEach((p, i) => b.set(doc(db, `verification/${uid}/files/${ids?.[i] ?? `${p.type}_${p.page}`}`), p));
  return b.commit();
}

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
    await put(`users/${U1}`, { company: 'one', name: 'اسم' });
    await put(`verification/${U1}`, { status: 'rejected', taxNumber: '100', registerNumber: '200',
      pages: { taxCard: 1, commercialRegister: 1 }, submittedAt: Timestamp.now(), rejectReason: 'old' });
    await put(`users/${U1}/private/contact`, { phone: '+201000000901' });
    await put(`users/${U2}`, { company: 'two', name: 'اسم' });
    await put(`verification/${U2}`, { status: 'pending', ...PAPERS, submittedAt: Timestamp.now() });
    await put(`verification/${U2}/files/taxCard_1`, page('taxCard', 1, Timestamp.now()));
    await put(`users/${U2}/private/contact`, { phone: '+201000000902' });
    await put(`users/${SUS}`, { company: 'three', suspended: true });
    await put(`moderation/${SUS}`, { suspendReason: 'x' });
    for (const u of [U1, U2, SUS]) { // activated by staff, no end date
      await put(`accounts/${u}`, { accountStatus: 'active', activatedAt: Timestamp.now(), activatedBy: OWNER, expiresAt: null,
        statusUpdatedAt: Timestamp.now(), createdAt: Timestamp.now() });
    }
    if (!(await getDoc(doc(db, 'settings/app'))).exists()) await put('settings/app', { fee: 1800, updatedAt: Timestamp.now() });
    await put(`activity/${id('acct')}`, { kind: 'account', action: 'suspend', target: SUS, by: OWNER, at: Timestamp.now() });
    await put(`activity/${id('verif')}`, { kind: 'verification', action: 'verify', target: U2, by: MGR, at: Timestamp.now() });
    await put(`subscriptions/${id('sub')}`, { uid: U2, months: 1, monthly: 1800, amount: 1800, cancelled: false });
    const st = c.storage();
    await uploadString(ref(st, `verification/${U2}/taxCard_1.jpg`), 'paper', 'raw', { contentType: 'image/jpeg' });
  });
});
after(async () => {
  // Leave the emulator as the seed made it: remove everything this run wrote.
  await env.withSecurityRulesDisabled(async (c) => {
    const db = c.firestore();
    const mine = (d) => d.id.includes(run) || JSON.stringify(d.data()).includes(run);
    const subs = { users: ['private', 'searches', 'blocked'], negotiations: ['steps'], orders: ['contacts'], accounts: ['staff'],
      verification: ['files'] };
    for (const col of ['accounts', 'users', 'moderation', 'verification', 'admins', 'activity', 'subscriptions', 'ads', 'requests', 'notifications',
      'priceHistory', 'priceRequests', 'negotiations', 'orders', 'orderPayments', 'photos', 'prices', 'phoneIndex', 'phoneVerifications',
      'reports']) {
      for (const d of (await getDocs(collection(db, col))).docs.filter(mine)) {
        for (const sub of subs[col] ?? []) {
          for (const s of (await getDocs(collection(db, `${col}/${d.id}/${sub}`))).docs) await deleteDoc(s.ref);
        }
        await deleteDoc(d.ref);
      }
    }
  });
  await env.cleanup();
});

describe('account activation: nothing of the market before staff activate it', () => {
  const NEW = id('newbiz'), EXP = id('expired'), AD = id('gatead'), TOLD = id('told'), REF = id('refused');
  const fresh = as(NEW, { phoneVerified: true }).firestore(), late = as(EXP, { phoneVerified: true }).firestore();
  const month = 30 * 24 * hour;
  before(() => env.withSecurityRulesDisabled(async (c) => {
    const db = c.firestore();
    await setDoc(doc(db, `users/${NEW}`), { company: 'new', name: 'اسم' });
    await setDoc(doc(db, `users/${EXP}`), { company: 'late', name: 'اسم' });
    await setDoc(doc(db, `accounts/${EXP}`), { accountStatus: 'active', activatedAt: Timestamp.now(), activatedBy: OWNER,
      expiresAt: Timestamp.fromMillis(Date.now() - hour), statusUpdatedAt: Timestamp.now(), createdAt: Timestamp.now() });
    await setDoc(doc(db, `ads/${AD}`), ad(U2, { company: run }));
    for (const u of [TOLD, REF]) {
      await setDoc(doc(db, `users/${u}`), { company: u, name: 'اسم' });
      await setDoc(doc(db, `accounts/${u}`), { accountStatus: 'pending', createdAt: Timestamp.now(), statusUpdatedAt: Timestamp.now() });
    }
  }));
  test('a new business signs itself up as pending, and only as pending', async () => {
    const mine = { createdAt: serverTimestamp(), statusUpdatedAt: serverTimestamp() };
    await assertFails(setDoc(doc(as(NEW).firestore(), `accounts/${NEW}`), { accountStatus: 'pending', ...mine })); // phone not proved
    await assertFails(setDoc(doc(fresh, `accounts/${NEW}`), { accountStatus: 'active', ...mine }));
    await assertSucceeds(setDoc(doc(fresh, `accounts/${NEW}`), { accountStatus: 'pending', ...mine }));
    await assertSucceeds(getDoc(doc(fresh, `accounts/${NEW}`)));
    await assertSucceeds(getDoc(doc(fresh, `users/${NEW}`)));
  });
  test('pending and expired businesses read no market data, even calling the database directly', async () => {
    for (const db of [fresh, late]) {
      await assertFails(getDoc(doc(db, `ads/${AD}`)));
      await assertFails(getDocs(collection(db, 'ads')));
      await assertFails(getDocs(collection(db, 'requests')));
      await assertFails(getDoc(doc(db, `users/${U1}`)));
      await assertSucceeds(getDoc(doc(db, 'prices/yellow_corn'))); // البورصة: averages only, the free part
    }
    await assertSucceeds(getDoc(doc(user, `ads/${AD}`)));
  });
  test('nobody changes their own status or dates, or reads the staff note', async () => {
    await assertFails(updateDoc(doc(fresh, `accounts/${NEW}`), { accountStatus: 'active' }));
    await assertFails(updateDoc(doc(late, `accounts/${EXP}`), { expiresAt: Timestamp.fromMillis(Date.now() + month) }));
    await assertFails(updateDoc(doc(user, `accounts/${U1}`), { accountStatus: 'active', activatedBy: U1 }));
    await assertFails(getDoc(doc(fresh, `accounts/${NEW}/staff/note`)));
  });
  test('the head manager activates; only the owner suspends', async () => {
    await assertSucceeds(logged(manager, MGR, 'manager', 'activation', 'activate', NEW, (b, log) => b.set(doc(manager, `accounts/${NEW}`), {
      accountStatus: 'active', activatedAt: serverTimestamp(), activatedBy: MGR, expiresAt: Timestamp.fromMillis(Date.now() + month),
      statusUpdatedAt: serverTimestamp(), createdAt: Timestamp.now(), adminLog: log })));
    await assertSucceeds(getDoc(doc(fresh, `ads/${AD}`)));
    const suspend = (db, by, role) => logged(db, by, role, 'activation', 'suspend', NEW, (b, log) =>
      b.update(doc(db, `accounts/${NEW}`), { accountStatus: 'suspended', statusUpdatedAt: serverTimestamp(), adminLog: log }));
    await assertFails(suspend(manager, MGR, 'manager'));
    await assertSucceeds(suspend(owner, OWNER, 'owner'));
    await assertFails(getDoc(doc(fresh, `ads/${AD}`)));
    await assertSucceeds(setDoc(doc(manager, `accounts/${NEW}/staff/note`), { statusNote: 'x', by: MGR, at: serverTimestamp() }));
  });
  test('activating tells the business in the same batch, as the dashboard does; staff refuse only a waiting account', async () => {
    const activate = (db, by, role, uid) => logged(db, by, role, 'activation', 'activate', uid, (b, log) => {
      b.set(doc(db, `accounts/${uid}`), { accountStatus: 'active', activatedAt: serverTimestamp(), activatedBy: by,
        expiresAt: Timestamp.fromMillis(Date.now() + month), statusUpdatedAt: serverTimestamp(), adminLog: log }, { merge: true });
      b.set(doc(db, `notifications/${uid}_${log}`),
        { to: uid, from: by, type: 'activated', kind: 'account', target: uid, read: false, at: serverTimestamp() });
    });
    await assertSucceeds(activate(manager, MGR, 'manager', TOLD));
    const told = as(TOLD).firestore();
    assert.equal((await getDocs(query(collection(told, 'notifications'), where('to', '==', TOLD)))).size, 1);
    // A business cannot send the notice, to itself or to anyone.
    await assertFails(setDoc(doc(user, `notifications/${U2}_x`),
      { to: U2, from: U1, type: 'activated', kind: 'account', target: U2, read: false, at: serverTimestamp() }));
    const refuse = (db, by, role) => logged(db, by, role, 'activation', 'refuse', REF, (b, log) =>
      b.set(doc(db, `accounts/${REF}`), { accountStatus: 'rejected', statusUpdatedAt: serverTimestamp(), adminLog: log }, { merge: true }));
    await assertSucceeds(refuse(manager, MGR, 'manager'));
    await assertFails(logged(manager, MGR, 'manager', 'activation', 'refuse', U1, (b, log) => // an active account
      b.set(doc(manager, `accounts/${U1}`), { accountStatus: 'rejected', statusUpdatedAt: serverTimestamp(), adminLog: log }, { merge: true })));
  });
  test('a blocked business still finds its own records, so it can delete its account', async () => {
    const db = as(NEW).firestore(); // suspended by now
    for (const [c, f, op] of [['ads', 'sellerId', '=='], ['priceHistory', 'sellerId', '=='], ['requests', 'buyerId', '=='],
      ['priceRequests', 'parties', 'array-contains'], ['orders', 'parties', 'array-contains'], ['notifications', 'to', '=='],
      ['photos', 'owner', '==']]) {
      await assertSucceeds(getDocs(query(collection(db, c), where(f, op, NEW))));
    }
    await assertFails(getDocs(query(collection(db, 'ads'), where('sellerId', '==', U2))));
  });
  test('staff mark an account expired only once its date has passed', async () => {
    await assertSucceeds(updateDoc(doc(manager, `accounts/${EXP}`), { accountStatus: 'expired', statusUpdatedAt: serverTimestamp() }));
    await assertFails(updateDoc(doc(manager, `accounts/${U1}`), { accountStatus: 'expired', statusUpdatedAt: serverTimestamp() }));
  });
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
  test("sees its own papers, not anyone else's, and cannot list who is waiting", async () => {
    await assertSucceeds(getDoc(doc(user, `verification/${U1}`)));
    await assertFails(getDoc(doc(user, `verification/${U2}`)));
    await assertFails(getDoc(doc(user, `verification/${U2}/files/taxCard_1`)));
    await assertFails(getDocs(collection(user, `verification/${U2}/files`)));
    await assertFails(getDocs(query(collection(user, 'verification'), where('status', '==', 'pending'))));
    await assertFails(getDocs(query(collectionGroup(user, 'files'), where('type', '==', 'taxCard'))));
    await assertSucceeds(getDocs(collection(user, `verification/${U1}/files`))); // their own
  });
  test('cannot verify itself, write a decision, or lift a suspension', async () => {
    await assertFails(updateDoc(doc(user, `users/${U1}`), { verified: true }));
    await assertFails(updateDoc(doc(user, `verification/${U1}`), { status: 'approved' }));
    await assertFails(sendPapers(user, U1, { request: { status: 'approved' } }));
    await assertFails(sendPapers(user, U1, { request: { decidedBy: U1 } }));
    await assertFails(sendPapers(user, U1, { request: { rejectReason: 'x' } }));
    await assertFails(sendPapers(user, U1, { request: { verified: true } }));
    await assertFails(updateDoc(doc(suspended, `users/${SUS}`), { suspended: false }));
    await assertFails(updateDoc(doc(suspended, `moderation/${SUS}`), { suspendReason: deleteField() }));
  });
  test('sends papers again after a refusal: numbers, at most 2 pages each, at most 900 KB a page, all in one batch', async () => {
    await assertFails(sendPapers(user, U1, { request: { taxNumber: 'abc' } }));
    await assertFails(sendPapers(user, U1, { request: { registerNumber: '' } }));
    await assertFails(sendPapers(user, U1, { request: { pages: { taxCard: 3, commercialRegister: 1 } } }));
    await assertFails(sendPapers(user, U1, { request: { pages: { taxCard: 1, other: 1 } } }));
    await assertFails(sendPapers(user, U1, { pages: [page('taxCard', 2)] })); // a back the request does not announce
    await assertFails(sendPapers(user, U1, { pages: [page('other', 1)] }));
    await assertFails(sendPapers(user, U1, { pages: [page('taxCard', 1)], ids: ['commercialRegister_1'] }));
    await assertFails(sendPapers(user, U1, { pages: [page('taxCard', 1, serverTimestamp(), 921601)] })); // over 900 KB
    await assertFails(sendPapers(user, U1, { pages: [{ ...page('taxCard', 1), sizeBytes: 1 }] }));
    await assertFails(sendPapers(user, U1, { pages: [{ ...page('taxCard', 1), width: 4000 }] }));
    await assertSucceeds(sendPapers(user, U1, {
      request: { pages: { taxCard: 2, commercialRegister: 1 } },
      pages: [page('taxCard', 1, serverTimestamp(), 921600), page('taxCard', 2), page('commercialRegister', 1)] }));
    // A page on its own, later, is refused: staff never see a set that changed under them.
    await assertFails(setDoc(doc(user, `verification/${U1}/files/taxCard_1`), page('taxCard', 1)));
    await assertSucceeds(deleteDoc(doc(user, `verification/${U1}/files/taxCard_2`))); // a page no longer sent
  });
  test('cannot write papers for someone else', async () => {
    await assertFails(sendPapers(user, U2));
    await assertFails(setDoc(doc(user, `verification/${U2}/files/taxCard_1`), page('taxCard', 1)));
  });
  test('cannot fake a staff action or change the fee', async () => {
    await assertFails(logged(user, U1, 'owner', 'verification', 'verify', U1, (b, log) => {
      b.update(doc(user, `users/${U1}`), { verified: true, verifiedAt: serverTimestamp(), adminLog: log });
      b.set(doc(user, `verification/${U1}`), { status: 'approved', decidedAt: serverTimestamp(), decidedBy: U1,
        rejectReason: deleteField(), adminLog: log }, { merge: true });
    }));
    await assertFails(setDoc(doc(user, 'settings/app'), { fee: 1, updatedAt: serverTimestamp() }));
  });
  test('a role claim without a staff profile is not enough', async () => {
    await assertFails(getDoc(doc(fakeOwner, 'settings/app')));
  });
  test('Storage (papersInStorage): opens only its own papers, writes only its own JPEG pages', async () => {
    const st = as(U1).storage(), jpeg = { contentType: 'image/jpeg' };
    await assertFails(getBytes(ref(st, `verification/${U2}/taxCard_1.jpg`)));
    await assertSucceeds(uploadString(ref(st, `verification/${U1}/taxCard_1.jpg`), 'x', 'raw', jpeg));
    await assertFails(uploadString(ref(st, `verification/${U1}/taxCard_1.jpg`), 'x', 'raw', { contentType: 'application/pdf' }));
    await assertFails(uploadString(ref(st, `verification/${U1}/taxCard_3.jpg`), 'x', 'raw', jpeg));
    await assertFails(uploadString(ref(st, `verification/${U2}/taxCard_1.jpg`), 'x', 'raw', jpeg));
    await assertFails(uploadString(ref(st, `verification/${U1}/taxCard_1.jpg`), 'x'.repeat(921601), 'raw', jpeg)); // over 900 KB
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
    await assertSucceeds(getBytes(ref(as(MGR, { role: 'manager' }).storage(), `verification/${U2}/taxCard_1.jpg`)));
    await assertSucceeds(getDocs(query(collection(manager, 'verification'), where('status', '==', 'pending'))));
    await assertSucceeds(getDocs(collection(manager, `verification/${U2}/files`)));
  });
  test('verifies with a log entry, never without one, and the badge always matches the decision', async () => {
    const decide = (target, verified, status, reason, over = {}) => (b, log) => {
      b.update(doc(manager, `users/${U2}`), { verified, verifiedAt: verified ? serverTimestamp() : deleteField(), adminLog: log });
      b.set(doc(manager, `verification/${U2}`), { status, decidedAt: serverTimestamp(), decidedBy: MGR,
        rejectReason: reason ?? deleteField(), adminLog: log, ...over }, { merge: true });
    };
    await assertFails(updateDoc(doc(manager, `users/${U2}`), { verified: true }));
    await assertFails(logged(manager, MGR, 'manager', 'verification', 'verify', U1, decide(U2, true, 'approved'))); // log names another account
    await assertFails(logged(manager, MGR, 'manager', 'verification', 'verify', U2, decide(U2, true, 'rejected', 'x'))); // mismatch
    await assertFails(logged(manager, MGR, 'manager', 'verification', 'verify', U2, // badge without the decision
      (b, log) => b.update(doc(manager, `users/${U2}`), { verified: true, adminLog: log })));
    await assertFails(logged(manager, MGR, 'manager', 'verification', 'reject', U2, decide(U2, false, 'rejected'))); // no reason
    await assertFails(logged(manager, MGR, 'manager', 'verification', 'verify', U2, // signed as someone else
      decide(U2, true, 'approved', undefined, { decidedBy: OWNER })));
    await assertFails(logged(manager, MGR, 'manager', 'verification', 'verify', U2, // changes the papers
      decide(U2, true, 'approved', undefined, { taxNumber: '1' })));
    await assertSucceeds(logged(manager, MGR, 'manager', 'verification', 'reject', U2, decide(U2, false, 'rejected', 'صورة غير واضحة')));
    await assertSucceeds(logged(manager, MGR, 'manager', 'verification', 'verify', U2, decide(U2, true, 'approved')));
    await assertFails(sendPapers(pending, U2)); // verified: the badge stays tied to the papers staff checked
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
    await assertFails(setDoc(doc(collection(suspended, 'ads')), ad(SUS, { company: id('ad') })));
    await assertSucceeds(getDocs(query(collection(suspended, 'ads'), where('sellerId', '==', SUS))));
    await assertSucceeds(setDoc(doc(collection(pending, 'ads')), ad(U2, { company: 'two', notes: id('ad') }))); // others can
  });
});

describe('the server checks every form like the app does', () => {
  const tag = { notes: id('form') }; // marks the documents for clean-up
  test('ads: sensible numbers, a known packaging and payment, at most 24 hours, no extra fields', async () => {
    const add = (over) => setDoc(doc(collection(user, 'ads')), ad(U1, { ...tag, ...over }));
    await assertSucceeds(add({}));
    await assertSucceeds(add({ price: null, hidePrice: true }));
    await assertFails(add({ price: 25000, hidePrice: true })); // a hidden price is never stored
    await assertFails(add({ price: 5 }));
    await assertFails(add({ price: '25000' }));
    await assertFails(add({ qty: 0 }));
    await assertFails(add({ minOrder: 500 })); // more than the quantity
    await assertFails(add({ packaging: 'boxes' }));
    await assertFails(add({ payments: [] }));
    await assertFails(add({ payments: ['bitcoin'] }));
    await assertFails(add({ photos: ['1', '2', '3', '4', '5'] }));
    await assertFails(add({ notes: 'x'.repeat(501) }));
    await assertFails(add({ expiresAt: Timestamp.fromMillis(Date.now() + 72 * hour) }));
    await assertFails(add({ views: 1000 }));
    await assertFails(add({ sellerId: U2 }));
  });
  test('buyer requests: delivery not in the past, budget and quantity in range; only closing is an edit', async () => {
    const add = (over) => setDoc(doc(collection(user, 'requests')), buyRequest(U1, { ...tag, ...over }));
    await assertSucceeds(add({}));
    await assertFails(add({ deliveryDate: Timestamp.fromMillis(Date.now() - 72 * hour) }));
    await assertFails(add({ budget: 0 }));
    await assertFails(add({ qty: 1000001 }));
    await assertFails(add({ payment: 'card' }));
    const r = doc(collection(user, 'requests'));
    await assertSucceeds(setDoc(r, buyRequest(U1, tag)));
    await assertFails(updateDoc(r, { budget: 1 }));
    await assertSucceeds(updateDoc(r, { open: false }));
  });
  test('the contact phone is the sign-in phone; saved searches are checked', async () => {
    await assertSucceeds(setDoc(doc(phoneUser, `users/${U1}/private/contact`), { phone: '+201000000901' }));
    await assertFails(setDoc(doc(phoneUser, `users/${U1}/private/contact`), { phone: '+201099999999' }));
    await assertFails(setDoc(doc(phoneUser, `users/${U1}/private/other`), { phone: '+201000000901' }));
    await assertSucceeds(setDoc(doc(user, `users/${U1}/private/push`), { muted: ['offers'] }, { merge: true }));
    await assertFails(setDoc(doc(user, `users/${U1}/private/push`), { muted: ['everything'] }, { merge: true }));
    const search = (over) => setDoc(doc(collection(user, `users/${U1}/searches`)),
      { owner: U1, product: 'yellow_corn', words: ['ذره'], filters: {}, createdAt: serverTimestamp(), ...over });
    await assertSucceeds(search({}));
    await assertFails(search({ owner: U2 }));
    await assertFails(search({ words: Array(11).fill('x') }));
    await assertFails(setDoc(doc(collection(pending, `users/${U1}/searches`)), { owner: U2, product: '', filters: {} }));
  });
  test('profiles: names have a length, staff fields are off limits', async () => {
    await assertFails(updateDoc(doc(user, `users/${U1}`), { company: 'x' }));
    await assertFails(updateDoc(doc(user, `users/${U1}`), { about: 'x'.repeat(601) }));
    await assertFails(updateDoc(doc(user, `users/${U1}`), { kind: 'bank' }));
    await assertSucceeds(updateDoc(doc(user, `users/${U1}`), { about: 'نبيع الذرة', years: 5 }));
  });
});

// The same writes as lib/features/*/data/firebase_*_repository.dart, so a rule change cannot break the app.
describe("the app's own writes pass", () => {
  const buyer = phoneUser, seller = phoneSeller;
  test('sign-up: the profile and the private phone together', async () => {
    const U3 = id('new');
    const c = as(U3, { email: '201000000903@phone.feedtech.invalid', phoneVerified: true }).firestore();
    const b = writeBatch(c);
    b.set(doc(c, `users/${U3}`), { company: 'مصنع جديد', name: 'محمد', area: 'السادات', gov: 'المنوفية', kind: 'factory',
      kinds: ['factory', 'trader'], role: 'both', years: 0, about: '', materials: [], logo: null, gallery: [],
      createdAt: serverTimestamp() });
    b.set(doc(c, `users/${U3}/private/contact`), { phone: '+201000000903' });
    b.set(doc(c, 'phoneIndex/+201000000903'), { uid: U3, at: serverTimestamp() });
    await assertSucceeds(b.commit());
  });
  test('publish an ad with its price history, renew it, answer a price question', async () => {
    const a = doc(collection(seller, 'ads'));
    const history = (b, price, qty) => b.set(doc(collection(seller, 'priceHistory')),
      { adId: a.id, sellerId: U2, materialId: 'yellow_corn', price, qty, at: serverTimestamp() });
    const b = writeBatch(seller);
    b.set(a, ad(U2, { company: 'two' }));
    history(b, 25000, 100);
    b.update(doc(seller, `users/${U2}`), { materials: arrayUnion('yellow_corn') });
    await assertSucceeds(b.commit());
    const r = writeBatch(seller);
    r.update(a, { price: 24000, hidePrice: false, qty: 90, sellerLogo: null, priceAt: serverTimestamp(),
      publishedAt: serverTimestamp(), expiresAt: Timestamp.fromMillis(Date.now() + 24 * hour) });
    history(r, 24000, 90);
    await assertSucceeds(r.commit());
    const pr = `priceRequests/${a.id}_${U1}`;
    await assertSucceeds(setDoc(doc(buyer, pr), { adId: a.id, sellerId: U2, buyerId: U1, parties: [U1, U2], buyerCompany: 'one',
      sellerCompany: 'two', materialId: 'yellow_corn', status: 'asked', askedAt: serverTimestamp() }));
    await assertFails(updateDoc(doc(seller, pr), { price: 10, status: 'answered', answeredAt: serverTimestamp() }));
    await assertSucceeds(updateDoc(doc(seller, pr), { price: 24500, status: 'answered', answeredAt: serverTimestamp() }));
  });
  test('offer, counter-offer, accept, order, confirm, deliver (the Cloud Functions notify)', async () => {
    const d = await openDeal(seller, U2, { notify: false });
    await assertFails(respond(seller, U2, d, 'accept', { notify: false })); // nobody accepts their own offer
    await assertSucceeds(respond(buyer, U1, d, 'counter', { price: 24500, notify: false }));
    await assertSucceeds(respond(seller, U2, d, 'accept', { notify: false }));
    const o = doc(collection(buyer, 'orders')).id;
    await assertSucceeds(placeOrder(buyer, d, o, { notify: false }));
    await assertFails(move(buyer, U1, o, 'confirmed', { notify: false })); // only the seller confirms
    await assertFails(updateDoc(doc(seller, `orders/${o}`), { status: 'confirmed', updatedAt: serverTimestamp() })); // says who
    await assertSucceeds(move(seller, U2, o, 'confirmed', { notify: false, phone: '+201000000902' }));
    await assertSucceeds(move(buyer, U1, o, 'delivered', { notify: false }));
  });
});

// ── Deals as the app writes them, with the notification for the other side unless `notify` is false ──
const stranger = as(id('stranger'), { email: '201000000904@phone.feedtech.invalid' }).firestore();
const soonDay = () => Timestamp.fromMillis(Date.now() + 48 * hour);
const state = {}; // the last price and quantity of each deal, by its id
const note = (from, to, type, kind, target, extra) =>
  ({ to, from, type, kind, target, read: false, at: serverTimestamp(), ...extra });
const other = (uid) => (uid === U1 ? U2 : U1);
const figures = (from, { price, qty }, over = {}) =>
  ({ company: from === U1 ? 'one' : 'two', materialId: 'yellow_corn', price, qty, toBuyer: from === U2, ...over });

/** An open request of U1 or an ad of U2, written past the rules. Returns its id. */
async function publish(col, data) {
  const key = id(`${col}${Math.random().toString(36).slice(2, 8)}`);
  await env.withSecurityRulesDisabled((c) => setDoc(doc(c.firestore(), `${col}/${key}`), data));
  return key;
}
/** The first offer: U2 answers a request of U1, or U1 an ad of U2 ([from]). `over` changes the negotiation. */
function offerBatch(db, by, key, from, { notify = true, over = {} } = {}) {
  const d = doc(db, `negotiations/${key}`);
  const b = writeBatch(db);
  const step = doc(collection(db, `${d.path}/steps`));
  state[key] = { price: 25000, qty: 50 };
  b.set(d, { buyerId: U1, sellerId: U2, parties: [U1, U2], buyerCompany: 'one', sellerCompany: 'two', materialId: 'yellow_corn',
    specs: '', ...state[key], deliveryDate: soonDay(), payment: 'cash', place: 'السادات', note: '', ...from,
    status: 'negotiating', lastBy: by, ...(notify ? { lastStep: step.id } : {}), createdAt: serverTimestamp(),
    updatedAt: serverTimestamp(), ...over });
  b.set(step, { by, kind: 'offer', ...state[key], note: '', at: serverTimestamp() });
  if (notify) b.set(doc(db, `notifications/${key}_${step.id}`), note(by, other(by), 'offer', 'negotiation', key, figures(by, state[key])));
  return b.commit();
}
async function openDeal(db, by, opts) {
  const key = doc(collection(db, 'negotiations')).id;
  const from = by === U2 ? { requestId: await publish('requests', buyRequest(U1)) } : { adId: await publish('ads', ad(U2)) };
  await assertSucceeds(offerBatch(db, by, key, from, opts));
  return key;
}
const STATUS = { counter: 'negotiating', accept: 'agreed', decline: 'declined', cancel: 'cancelled' };
async function respond(db, by, key, kind, { price, notify = true, noteOver = {}, noteId, stepOver = {} } = {}) {
  const now = price ? { ...state[key], price } : state[key];
  const b = writeBatch(db);
  const step = doc(collection(db, `negotiations/${key}/steps`));
  b.update(doc(db, `negotiations/${key}`), { status: STATUS[kind], updatedAt: serverTimestamp(),
    ...(notify ? { lastStep: step.id } : {}), ...(kind === 'counter' ? { ...now, lastBy: by } : {}) });
  b.set(step, { by, kind, ...now, at: serverTimestamp(), ...stepOver });
  if (notify) {
    b.set(doc(db, `notifications/${noteId ?? `${key}_${step.id}`}`),
      { ...note(by, other(by), kind, 'negotiation', key, figures(by, now)), ...noteOver });
  }
  await b.commit();
  state[key] = now;
}
function placeOrder(db, key, orderId, { notify = true, over = {}, link = true } = {}) {
  const b = writeBatch(db);
  const { price, qty } = state[key];
  b.set(doc(db, `orders/${orderId}`), { negotiationId: key, buyerId: U1, sellerId: U2, parties: [U1, U2], buyerCompany: 'one',
    sellerCompany: 'two', materialId: 'yellow_corn', specs: '', qty, price, total: qty * price, payment: 'cash',
    deliveryDate: soonDay(), place: 'السادات', status: 'new', createdAt: serverTimestamp(), updatedAt: serverTimestamp(), ...over });
  if (link) b.update(doc(db, `negotiations/${key}`), { orderId, updatedAt: serverTimestamp() });
  b.set(doc(db, `orders/${orderId}/contacts/${U1}`), { phone: '+201000000901' });
  if (notify) b.set(doc(db, `notifications/${orderId}_new`), note(U1, U2, 'order-new', 'order', orderId, figures(U1, state[key])));
  return b.commit();
}
function move(db, by, orderId, status, { notify = true, phone } = {}) {
  const b = writeBatch(db);
  b.update(doc(db, `orders/${orderId}`), { status, updatedBy: by, updatedAt: serverTimestamp() });
  if (phone) b.set(doc(db, `orders/${orderId}/contacts/${by}`), { phone });
  if (notify) {
    b.set(doc(db, `notifications/${orderId}_${status}`),
      note(by, other(by), `order-${status}`, 'order', orderId, figures(by, { price: 24500, qty: 50 })));
  }
  return b.commit();
}

test("an order's contact card takes the account's own contact record, and no other number", async () => {
  const record = (phone) => env.withSecurityRulesDisabled((c) => setDoc(doc(c.firestore(), `users/${U1}/private/contact`), { phone }));
  const d = await openDeal(phoneSeller, U2);
  await respond(phoneUser, U1, d, 'accept');
  const o = id('orderC');
  await placeOrder(phoneUser, d, o);
  const card = (phone) => setDoc(doc(phoneUser, `orders/${o}/contacts/${U1}`), { phone });
  await record('+201325727681'); // demo accounts (tool/seed-demo-prod.mjs): only the Admin SDK can store another number
  try {
    await assertSucceeds(card('+201325727681'));
    await assertSucceeds(card('+201000000901')); // the sign-in phone, as older app versions send it
    await assertFails(card('+201099999999'));
    await assertFails(card('+201000000902')); // the other side's
  } finally {
    await record('+201000000901');
  }
  await assertFails(card('+201325727681'));
});

describe('a deal is exactly what both sides agreed to', () => {
  const buyer = phoneUser, seller = phoneSeller;
  const touch = (db, key, d) => updateDoc(doc(db, `negotiations/${key}`), { ...d, updatedAt: serverTimestamp() });
  test('accepting cannot change the price or the quantity', async () => {
    const d = await openDeal(seller, U2);
    await assertFails(touch(buyer, d, { status: 'agreed', price: 100 }));
    await assertFails(touch(buyer, d, { status: 'agreed', qty: 5000 }));
    await assertSucceeds(touch(buyer, d, { status: 'agreed' }));
  });
  test('a new price comes from the side that answers, under its own name', async () => {
    const d = await openDeal(seller, U2);
    await assertFails(touch(buyer, d, { price: 100 })); // still "by" the seller
    await assertFails(touch(seller, d, { price: 30000, lastBy: U2 })); // not the seller's turn
    await assertFails(touch(seller, d, { status: 'agreed' }));
    await assertSucceeds(touch(buyer, d, { price: 24500, qty: 50, lastBy: U1 }));
  });
  test('an offer needs an ad or an open request of the other side, and the real company name', async () => {
    const key = () => id(`deal${Math.random().toString(36).slice(2, 8)}`);
    const request = await publish('requests', buyRequest(U1)), myAd = await publish('ads', ad(U2));
    const closed = await publish('requests', buyRequest(U1, { open: false }));
    const otherRequest = await publish('requests', buyRequest(id('someone'), { company: id('x') }));
    for (const notify of [true, false]) {
      await assertFails(offerBatch(seller, U2, key(), {}, { notify })); // out of nowhere
      await assertFails(offerBatch(seller, U2, key(), { requestId: id('none') }, { notify }));
      await assertFails(offerBatch(seller, U2, key(), { requestId: closed }, { notify }));
      await assertFails(offerBatch(seller, U2, key(), { requestId: otherRequest }, { notify })); // another buyer's request
      await assertFails(offerBatch(seller, U2, key(), { adId: myAd }, { notify })); // their own ad, to a buyer they picked
      await assertFails(offerBatch(seller, U2, key(), { requestId: request }, { notify, over: { materialId: 'wheat' } }));
      await assertFails(offerBatch(seller, U2, key(), { requestId: request }, { notify, over: { sellerCompany: 'فيد تك' } }));
      await assertSucceeds(offerBatch(seller, U2, key(), { requestId: request }, { notify }));
      await assertSucceeds(offerBatch(buyer, U1, key(), { adId: myAd }, { notify }));
    }
  });
  test('the history only records what happened', async () => {
    const d = await openDeal(seller, U2);
    const step = (over) => setDoc(doc(collection(buyer, `negotiations/${d}/steps`)),
      { by: U1, kind: 'counter', price: 25000, qty: 50, at: serverTimestamp(), ...over });
    await assertFails(step({})); // no change with it
    await assertFails(step({ kind: 'accept' }));
    await assertFails(respond(buyer, U1, d, 'decline', { stepOver: { kind: 'accept' }, notify: false }));
    await assertFails(respond(buyer, U1, d, 'counter', { price: 24000, stepOver: { price: 20000 }, notify: false }));
  });
  test('one order per agreement', async () => {
    const d = await openDeal(seller, U2);
    await assertSucceeds(respond(buyer, U1, d, 'accept'));
    await assertFails(placeOrder(buyer, d, id('order0'), { link: false }));
    await assertFails(placeOrder(buyer, d, id('order0'), { over: { price: 100, total: 5000 } }));
    await assertFails(touch(buyer, d, { orderId: 'x' }));
    await assertSucceeds(placeOrder(buyer, d, id('order1')));
    await assertFails(placeOrder(buyer, d, id('order2')));
  });
});

describe('access model: the free part for every proved phone, the market for active accounts only', () => {
  const PEN = id('freepending'), OLD = id('freeexpired'), JUST = id('justexpired'), ACT = id('freeactive');
  const AD = id('freead'), REQ = id('freereq'), QUOTE = id('freequote');
  const pendingDb = as(PEN, { phoneVerified: true }).firestore(), expiredDb = as(OLD, { phoneVerified: true }).firestore();
  const justDb = as(JUST, { phoneVerified: true }).firestore(), activeDb = as(ACT, { phoneVerified: true }).firestore();
  const record = (status, ends) => ({ accountStatus: status, createdAt: Timestamp.now(), statusUpdatedAt: Timestamp.now(),
    ...(status === 'active' ? { activatedAt: Timestamp.now(), activatedBy: OWNER, expiresAt: ends } : {}) });
  before(() => env.withSecurityRulesDisabled(async (c) => {
    const db = c.firestore();
    for (const u of [PEN, OLD, JUST, ACT]) await setDoc(doc(db, `users/${u}`), { company: u, name: 'اسم' });
    await setDoc(doc(db, `accounts/${PEN}`), record('pending'));
    await setDoc(doc(db, `accounts/${OLD}`), record('expired'));
    await setDoc(doc(db, `accounts/${JUST}`), record('active', Timestamp.fromMillis(Date.now() + 10 * 60e3)));
    await setDoc(doc(db, `accounts/${ACT}`), record('active', Timestamp.fromMillis(Date.now() + 30 * 24 * hour)));
    await setDoc(doc(db, `ads/${AD}`), ad(U2, { company: run }));
    await setDoc(doc(db, `requests/${REQ}`), buyRequest(U2, { company: run }));
    await setDoc(doc(db, `priceRequests/${QUOTE}`), { adId: AD, sellerId: U2, buyerId: U1, parties: [U1, U2], status: 'asked', askedAt: Timestamp.now() });
    await setDoc(doc(db, `prices/${id('index')}`), { days: { '2026-12-01': 24000 } });
    await setDoc(doc(db, `banners/${id('banner')}`), { image: 'banners/x.jpg', order: 1, active: true });
  }));

  const market = (db) => [
    getDoc(doc(db, `ads/${AD}`)), getDocs(collection(db, 'ads')), getDocs(query(collection(db, 'ads'), where('materialId', '==', 'yellow_corn'))),
    getDoc(doc(db, `requests/${REQ}`)), getDocs(collection(db, 'requests')),
    getDoc(doc(db, `priceRequests/${QUOTE}`)), getDocs(collection(db, 'priceRequests')),
    getDocs(query(collection(db, 'priceHistory'), where('sellerId', '==', U2))),
    getDoc(doc(db, `users/${U2}`)), getDoc(doc(db, `photos/${U2}_logo`)),
  ];

  test('TC-RULES-ACT-01 pending and expired: the price index, catalogue, banners and own records; permission-denied on the market (get and list)', async () => {
    for (const db of [pendingDb, expiredDb]) {
      await assertSucceeds(getDoc(doc(db, `prices/${id('index')}`)));
      await assertSucceeds(getDocs(collection(db, 'prices')));
      await assertSucceeds(getDoc(doc(db, 'materials/yellow_corn')));
      await assertSucceeds(getDocs(collection(db, 'banners')));
      await assertSucceeds(getDoc(doc(db, 'config/subscription')));
      for (const read of market(db)) await assertFails(read);
    }
    await assertSucceeds(getDoc(doc(pendingDb, `users/${PEN}`)));
    await assertSucceeds(getDocs(query(collection(pendingDb, 'notifications'), where('to', '==', PEN))));
    await assertSucceeds(getDoc(doc(expiredDb, `accounts/${OLD}`)));
    // Without a proved phone, not even the price index.
    await assertFails(getDoc(doc(as(id('noproof')).firestore(), `prices/${id('index')}`)));
  });

  test('TC-RULES-ACT-02 pending and expired cannot post, offer, ask a price or save today\'s average; an active account can', async () => {
    const today = new Date(Date.now() + 2 * hour).toISOString().slice(0, 10);
    for (const [db, uid] of [[pendingDb, PEN], [expiredDb, OLD]]) {
      await assertFails(setDoc(doc(db, `ads/${id('post')}`), ad(uid, { company: uid })));
      await assertFails(setDoc(doc(db, `requests/${id('ask')}`), buyRequest(uid, { company: uid })));
      await assertFails(setDoc(doc(db, `priceRequests/${AD}_${uid}`), { adId: AD, sellerId: U2, buyerId: uid, parties: [uid, U2],
        buyerCompany: uid, status: 'asked', askedAt: serverTimestamp() }));
      await assertFails(setDoc(doc(db, `prices/${id('index')}`), { days: { [today]: 24100 } }, { merge: true }));
      // حسابي stays theirs: its own logo.
      await assertSucceeds(setDoc(doc(db, `photos/${uid}_logo`), { owner: uid, data: 'x', at: serverTimestamp() }));
    }
    for (const read of [getDoc(doc(activeDb, `ads/${AD}`)), getDocs(collection(activeDb, 'ads')), getDoc(doc(activeDb, `requests/${REQ}`)),
      getDocs(collection(activeDb, 'requests')), getDocs(query(collection(activeDb, 'priceHistory'), where('sellerId', '==', U2))),
      getDoc(doc(activeDb, `users/${U2}`)), getDocs(collection(activeDb, 'prices'))]) await assertSucceeds(read);
    await assertSucceeds(setDoc(doc(activeDb, `ads/${id('activepost')}`), ad(ACT, { company: ACT })));
    await assertSucceeds(setDoc(doc(activeDb, `requests/${id('activeask')}`), buyRequest(ACT, { company: ACT })));
    await assertSucceeds(setDoc(doc(activeDb, `prices/${id('index')}`), { days: { [today]: 24100 } }, { merge: true }));
  });

  test('TC-RULES-ACT-03 the moment the end passes, the market closes, with the status still "active"', async () => {
    await assertSucceeds(getDoc(doc(justDb, `ads/${AD}`)));
    await env.withSecurityRulesDisabled((c) => updateDoc(doc(c.firestore(), `accounts/${JUST}`), { expiresAt: Timestamp.fromMillis(Date.now() - 1000) }));
    await assertFails(getDoc(doc(justDb, `ads/${AD}`)));
    await assertFails(getDocs(collection(justDb, 'requests')));
    await assertFails(setDoc(doc(justDb, `ads/${id('late')}`), ad(JUST, { company: JUST })));
    await assertSucceeds(getDoc(doc(justDb, `prices/${id('index')}`)));
  });

  test('TC-RULES-ACT-05 staff still read everything', async () => {
    for (const db of [owner, manager]) {
      for (const read of [getDocs(collection(db, 'ads')), getDocs(collection(db, 'requests')), getDoc(doc(db, `accounts/${PEN}`)),
        getDocs(collection(db, 'prices')), getDoc(doc(db, `users/${PEN}`))]) await assertSucceeds(read);
    }
  });
});

describe('daily averages: today only, in the price range', () => {
  const P = `prices/${id('corn')}`, today = new Date(Date.now() + 2 * hour).toISOString().slice(0, 10);
  before(() => env.withSecurityRulesDisabled((c) => setDoc(doc(c.firestore(), P), { days: { '2026-12-01': 24000 } })));
  test('past days never change', async () => {
    await assertFails(updateDoc(doc(user, P), { 'days.2026-12-01': 1 }));
    await assertFails(updateDoc(doc(user, P), { 'days.2026-12-01': 23000 }));
    await assertFails(updateDoc(doc(user, P), { days: {} }));
    await assertFails(updateDoc(doc(user, P), { [`days.${today}`]: 1 }));
  });
  test("the app saves today's", async () => {
    await assertSucceeds(setDoc(doc(user, P), { days: { [today]: 24100 } }, { merge: true }));
    await assertSucceeds(setDoc(doc(user, `prices/${id('new')}`), { days: { [today]: 24100 } }, { merge: true }));
  });
  test("TC-RULES-ACT-06 one figure a day: once today's average is saved, another is refused", async () => {
    await assertFails(setDoc(doc(user, P), { days: { [today]: 24200 } }, { merge: true }));
    await assertFails(updateDoc(doc(user, P), { [`days.${today}`]: 24000 }));
  });
});

test('only a phone login counts as a phone number', async () => {
  const gmail = as(U1, { email: '201000000901@gmail.com' }).firestore();
  const lookalike = as(U1, { email: '201000000901@phone.feedtech.invalid.evil.com' }).firestore();
  await assertFails(setDoc(doc(gmail, `users/${U1}/private/contact`), { phone: '+201000000901' }));
  await assertFails(setDoc(doc(lookalike, `users/${U1}/private/contact`), { phone: '+201000000901' }));
  // The first ending. The domain belongs to someone else, who could receive a password reset there.
  const first = as(U1, { email: '201000000901@phone.feedtech.app' }).firestore();
  await assertFails(setDoc(doc(first, `users/${U1}/private/contact`), { phone: '+201000000901' }));
});

test('Storage: a disabled manager cannot open papers with an old sign-in', async () => {
  const paper = (uid, role) => getBytes(ref(as(uid, { role }).storage(), `verification/${U2}/taxCard_1.jpg`));
  await assertFails(paper(OFF, 'manager'));
  await assertFails(paper(FAKE, 'owner')); // no staff profile
  await assertSucceeds(paper(MGR, 'manager'));
});

test('a deleted order or negotiation reads as missing, not as an error', async () => {
  assert.equal((await assertSucceeds(getDoc(doc(user, `orders/${id('gone')}`)))).exists(), false);
  assert.equal((await assertSucceeds(getDoc(doc(user, `negotiations/${id('gone')}`)))).exists(), false);
});

describe('notifications written by phones (Spark plan)', () => {
  const buyer = phoneUser, seller = phoneSeller;
  const put = (db, key, n) => setDoc(doc(db, `notifications/${key}`), n);

  test('every move of a deal and an order tells the other side, in both directions', async () => {
    const d = await openDeal(buyer, U1); // the buyer offers on an ad
    await assertSucceeds(respond(seller, U2, d, 'counter', { price: 24800 }));
    await assertSucceeds(respond(buyer, U1, d, 'counter', { price: 24500 }));
    await assertSucceeds(respond(seller, U2, d, 'accept'));
    const o = id('orderN');
    await assertSucceeds(placeOrder(buyer, d, o));
    await assertSucceeds(move(seller, U2, o, 'confirmed', { phone: '+201000000902' }));
    await assertSucceeds(move(buyer, U1, o, 'delivered'));
    await assertSucceeds(respond(buyer, U1, await openDeal(seller, U2), 'decline'));
    await assertSucceeds(respond(seller, U2, await openDeal(seller, U2), 'cancel'));
    // The other side sees them, with the app's own query.
    const mine = await getDocs(query(collection(seller, 'notifications'), where('to', '==', U2), orderBy('at', 'desc')));
    const types = new Set(mine.docs.map((x) => x.get('type')));
    for (const t of ['offer', 'counter', 'order-new', 'order-delivered', 'decline']) assert.ok(types.has(t), t);
  });
  test('only with the change itself: not alone, not later, not twice', async () => {
    const d = await openDeal(seller, U2);
    const n = note(U2, U1, 'offer', 'negotiation', d, figures(U2, state[d]));
    await assertFails(put(seller, `${d}_x`, n));
    await assertFails(put(seller, id('any'), n));
    const { lastStep } = (await getDoc(doc(seller, `negotiations/${d}`))).data();
    await env.withSecurityRulesDisabled((c) => deleteDoc(doc(c.firestore(), `notifications/${d}_${lastStep}`)));
    await assertFails(put(seller, `${d}_${lastStep}`, n)); // the step is old by now
    // Two notifications for one step.
    const b = writeBatch(buyer);
    const step = doc(collection(buyer, `negotiations/${d}/steps`)), fig = figures(U1, { price: 24000, qty: 50 });
    b.update(doc(buyer, `negotiations/${d}`), { price: 24000, qty: 50, lastBy: U1, lastStep: step.id, updatedAt: serverTimestamp() });
    b.set(step, { by: U1, kind: 'counter', price: 24000, qty: 50, at: serverTimestamp() });
    b.set(doc(buyer, `notifications/${d}_${step.id}`), note(U1, U2, 'counter', 'negotiation', d, fig));
    b.set(doc(buyer, `notifications/${d}_${step.id}2`), note(U1, U2, 'counter', 'negotiation', d, fig));
    await assertFails(b.commit());
  });
  test('only to the other side, in their own name, with the real figures and no free text', async () => {
    const d = await openDeal(seller, U2);
    const counter = (noteOver, more) => respond(buyer, U1, d, 'counter', { price: 24000, noteOver, ...more });
    await assertFails(counter({ to: id('stranger') }));
    await assertFails(counter({ to: U1 }));
    await assertFails(counter({ from: U2 }));
    await assertFails(counter({ type: 'accept' }));
    await assertFails(counter({ type: 'verified' }));
    await assertFails(counter({ type: 'subscription' }));
    await assertFails(counter({ kind: 'order' }));
    await assertFails(counter({ price: 100 }));
    await assertFails(counter({ qty: 1 }));
    await assertFails(counter({ company: 'فيد تك' }));
    await assertFails(counter({ materialId: 'wheat' }));
    await assertFails(counter({ toBuyer: true }));
    await assertFails(counter({ read: true }));
    await assertFails(counter({ at: Timestamp.fromMillis(Date.now() + hour) }));
    await assertFails(counter({ title: 'مبروك', text: 'ادفع على هذا الرقم' }));
    await assertFails(counter({}, { noteId: id('own-id') }));
    await assertSucceeds(counter({}));
  });
  test('a stranger can tell nobody anything', async () => {
    const d = await openDeal(seller, U2), S = id('stranger');
    await assertFails(put(stranger, `${d}_x`, note(S, U1, 'offer', 'negotiation', d, figures(U2, state[d]))));
    await assertFails(put(stranger, id('s1'), { ...note(S, U1, 'request', 'request', 'r'), title: 'x', text: 'x' }));
    await assertFails(put(stranger, id('s2'), note(S, U1, 'offer', '', '', { text: 'x' })));
    await assertFails(put(stranger, `${U1}_z`, note(S, U1, 'verified', 'verification', U1)));
  });
  test('hidden prices: asking tells the seller, the one answer tells the buyer', async () => {
    const a = await publish('ads', ad(U2, { hidePrice: true, price: null })), key = `${a}_${U1}`;
    const ask = (noteOver = {}, over = {}) => {
      const b = writeBatch(buyer);
      b.set(doc(buyer, `priceRequests/${key}`), { adId: a, sellerId: U2, buyerId: U1, parties: [U1, U2], buyerCompany: 'one',
        sellerCompany: 'two', materialId: 'yellow_corn', status: 'asked', askedAt: serverTimestamp(), ...over });
      b.set(doc(buyer, `notifications/${key}_asked`),
        { ...note(U1, U2, 'price-request', 'priceRequest', key, { company: 'one', materialId: 'yellow_corn' }), ...noteOver });
      return b.commit();
    };
    await assertFails(ask({ to: id('stranger') }));
    await assertFails(ask({ text: 'x' }));
    await assertFails(ask({ company: 'فيد تك' }, { buyerCompany: 'فيد تك' }));
    await assertSucceeds(ask());
    const answer = (noteOver = {}) => {
      const b = writeBatch(seller);
      b.update(doc(seller, `priceRequests/${key}`), { price: 24500, status: 'answered', answeredAt: serverTimestamp() });
      b.set(doc(seller, `notifications/${key}_answered`),
        { ...note(U2, U1, 'price-reply', 'ad', a, { company: 'two', materialId: 'yellow_corn', price: 24500 }), ...noteOver });
      return b.commit();
    };
    await assertFails(answer({ price: 1 }));
    await assertSucceeds(answer());
    await assertFails(updateDoc(doc(seller, `priceRequests/${key}`), { price: 30000, status: 'answered', answeredAt: serverTimestamp() }));
  });
  test('reminders: each business writes its own, once', async () => {
    const self = (type, kind, target, over = {}) => ({ ...note(U1, U1, type, kind, target, { title: 'عنوان', text: 'نص' }), ...over });
    const R = id('req'), key = `${U1}_request_${R}`;
    assert.equal((await assertSucceeds(getDoc(doc(user, `notifications/${key}`)))).exists(), false); // not written yet
    await assertSucceeds(put(user, key, self('request', 'request', R)));
    await assertFails(put(user, key, self('request', 'request', R))); // a second time changes nothing
    await assertSucceeds(put(user, `${U1}_search_${R}`, self('search', 'ad', R)));
    await assertSucceeds(put(user, `${U1}_expiry_${R}_${Date.now()}`, self('expiry', 'myAds', R)));
    await assertFails(put(user, `${U2}_request_${R}`, self('request', 'request', R, { to: U2 })));
    await assertFails(put(user, id('free'), self('request', 'request', R)));
    await assertFails(put(user, `${U1}_verified_${R}`, self('verified', 'verification', U1)));
    await assertFails(put(user, `${U1}_request_big`, self('request', 'request', 'big', { text: 'x'.repeat(501) })));
    await assertFails(put(suspended, `${SUS}_request_${R}`, self('request', 'request', R, { to: SUS, from: SUS })));
  });
  test('staff decisions tell the business, with the reason on file', async () => {
    const TYPE = { verify: 'verified', reject: 'papers', revoke: 'revoked' };
    const decide = (db, by, role, action, reason, noteOver = {}) => logged(db, by, role, 'verification', action, U2, (b, log) => {
      b.update(doc(db, `users/${U2}`), { verified: action === 'verify',
        verifiedAt: action === 'verify' ? serverTimestamp() : deleteField(), adminLog: log });
      b.set(doc(db, `verification/${U2}`), { status: action === 'verify' ? 'approved' : 'rejected', decidedAt: serverTimestamp(),
        decidedBy: by, rejectReason: reason ?? deleteField(), adminLog: log }, { merge: true });
      b.set(doc(db, `notifications/${U2}_${log}`),
        { ...note(by, U2, TYPE[action], 'verification', U2, reason ? { reason } : {}), ...noteOver });
    });
    await assertSucceeds(decide(manager, MGR, 'manager', 'verify'));
    await assertFails(decide(manager, MGR, 'manager', 'revoke', 'غير صحيحة', { reason: 'آخر' }));
    await assertFails(decide(manager, MGR, 'manager', 'revoke', 'غير صحيحة', { type: 'verified' }));
    await assertFails(decide(manager, MGR, 'manager', 'revoke', 'غير صحيحة', { to: U1 }));
    await assertSucceeds(decide(manager, MGR, 'manager', 'revoke', 'غير صحيحة'));
    await assertSucceeds(decide(owner, OWNER, 'owner', 'verify'));
    await assertFails(decide(offManager, OFF, 'manager', 'revoke', 'x'));
  });
  test('the reader marks it read and changes nothing else; others cannot see it', async () => {
    const N = id('note');
    await env.withSecurityRulesDisabled((c) => setDoc(doc(c.firestore(), `notifications/${N}`), // as a Cloud Function writes it
      { to: U1, type: 'offer', title: 'عرض جديد', text: id('n'), kind: 'negotiation', target: 'x', read: false, at: Timestamp.now() }));
    await assertFails(getDoc(doc(pending, `notifications/${N}`)));
    await assertFails(getDocs(collection(pending, 'notifications')));
    await assertFails(updateDoc(doc(user, `notifications/${N}`), { text: 'changed' }));
    await assertSucceeds(updateDoc(doc(user, `notifications/${N}`), { read: true }));
  });
  test('TC-RULES-PUSH-01 "جرّب التنبيه": to myself only, before activation too, with a proved phone', async () => {
    const P = id('pushpending'), O = id('pushowner');
    await env.withSecurityRulesDisabled((c) => setDoc(doc(c.firestore(), `accounts/${P}`),
      { accountStatus: 'pending', createdAt: Timestamp.now(), statusUpdatedAt: Timestamp.now() }));
    const waiting = as(P, { phoneVerified: true }).firestore(), noPhone = as(O).firestore();
    const trial = (uid, over = {}) => ({ ...note(uid, uid, 'test', 'test', 'test', { title: 'تنبيه تجريبي', text: 'نص' }), ...over });
    await assertSucceeds(put(user, `${U1}_test_1`, trial(U1)));
    await assertSucceeds(put(waiting, `${P}_test_1`, trial(P)));
    await assertFails(put(waiting, `${P}_test_1`, trial(P))); // the same minute again
    await assertFails(put(noPhone, `${O}_test_1`, trial(O)));
    await assertFails(put(waiting, `${P}_test_2`, trial(P, { to: U1 })));
    await assertFails(put(waiting, `${U1}_test_2`, trial(P, { to: U1 })));
    await assertFails(put(waiting, `${P}_test_3`, trial(P, { kind: 'order' })));
    // Staff stop an account: its test notifications stop too.
    for (const [key, account, over] of [['stopped', 'suspended', {}], ['refused', 'rejected', {}], ['blocked', 'active', { suspended: true }]]) {
      const X = id(`push${key}`);
      await env.withSecurityRulesDisabled(async (c) => {
        await setDoc(doc(c.firestore(), `accounts/${X}`), { accountStatus: account, createdAt: Timestamp.now(), statusUpdatedAt: Timestamp.now(),
          ...(account === 'active' ? { expiresAt: Timestamp.fromMillis(Date.now() + 24 * hour) } : {}) });
        await setDoc(doc(c.firestore(), `users/${X}`), { company: X, name: 'اسم', ...over });
      });
      await assertFails(put(as(X, { phoneVerified: true }).firestore(), `${X}_test_1`, trial(X)));
    }
    // Only the test: a waiting account still writes no other kind.
    await assertFails(put(waiting, `${P}_request_1`, { ...trial(P), type: 'request', kind: 'request' }));
  });
  test('TC-RULES-PUSH-02 only the server says a notification was pushed', async () => {
    const trial = { ...note(U1, U1, 'test', 'test', 'test', { title: 'تنبيه', text: 'نص' }) };
    await assertFails(put(user, `${U1}_test_p1`, { ...trial, pushedAt: serverTimestamp() })); // it would never be sent
    await assertFails(put(user, `${U1}_test_p1`, { ...trial, pushedAt: null }));
    await assertSucceeds(put(user, `${U1}_test_p1`, trial));
    await assertFails(updateDoc(doc(user, `notifications/${U1}_test_p1`), { pushedAt: serverTimestamp() }));
    await env.withSecurityRulesDisabled((c) => updateDoc(doc(c.firestore(), `notifications/${U1}_test_p1`), { pushedAt: Timestamp.now() }));
    await assertFails(updateDoc(doc(user, `notifications/${U1}_test_p1`), { pushedAt: deleteField() })); // it would be sent again
    await assertSucceeds(updateDoc(doc(user, `notifications/${U1}_test_p1`), { read: true }));
  });
  test('TC-RULES-PUSH-04 "كمّل بياناتك": one, my own, about my own profile, and only its words change', async () => {
    const P = id('profilepending');
    await env.withSecurityRulesDisabled((c) => setDoc(doc(c.firestore(), `accounts/${P}`),
      { accountStatus: 'pending', createdAt: Timestamp.now(), statusUpdatedAt: Timestamp.now() }));
    const waiting = as(P, { phoneVerified: true }).firestore();
    const fill = (uid, over = {}) => ({ ...note(uid, uid, 'profile', 'profile', 'photo', { title: 'كمّل بياناتك', text: 'لسه ناقص: الصورة' }), ...over });
    const mine = `${P}_profile`;
    // Not another id, reader, kind, item or extra field; and nothing in another business's list.
    await assertFails(put(waiting, `${P}_profile_2`, fill(P)));
    await assertFails(put(waiting, `${U1}_profile`, fill(P, { to: U1 })));
    await assertFails(put(waiting, mine, fill(P, { to: U1 })));
    await assertFails(put(waiting, mine, fill(P, { from: U1 })));
    await assertFails(put(waiting, mine, fill(P, { kind: 'order' })));
    await assertFails(put(waiting, mine, fill(P, { target: 'https://example.com' })));
    await assertFails(put(waiting, mine, fill(P, { text: 'x'.repeat(501) })));
    await assertFails(put(waiting, mine, fill(P, { price: 1 })));
    await assertFails(put(waiting, mine, fill(P, { read: true })));
    await assertSucceeds(put(waiting, mine, fill(P)));
    await assertSucceeds(put(user, `${U1}_profile`, fill(U1)));
    await assertSucceeds(updateDoc(doc(user, `notifications/${U1}_profile`), { text: 'لسه ناقص: النبذة', target: 'about' })); // active, its phone proved long ago
    // What is missing changed: the words and what it opens, nothing else, and by nobody else.
    const ref = doc(waiting, `notifications/${mine}`);
    await assertSucceeds(updateDoc(ref, { text: 'لسه ناقص: المنتجات', target: 'products' }));
    await assertFails(updateDoc(ref, { target: 'elsewhere' }));
    await assertFails(updateDoc(ref, { title: 'غيره' }));
    await assertFails(updateDoc(ref, { text: 'نص', type: 'offer' }));
    await assertFails(updateDoc(ref, { text: 'نص', at: serverTimestamp() }));
    await assertFails(updateDoc(ref, { text: '' }));
    await assertFails(updateDoc(doc(user, `notifications/${mine}`), { text: 'نص' }));
    await assertFails(getDoc(doc(user, `notifications/${mine}`)));
    await assertFails(deleteDoc(doc(user, `notifications/${mine}`)));
    await assertSucceeds(updateDoc(ref, { read: true }));
    // Another notification of mine can still not be rewritten.
    await assertSucceeds(put(waiting, `${P}_test_9`, { ...note(P, P, 'test', 'test', 'test', { title: 'ت', text: 'ن' }) }));
    await assertFails(updateDoc(doc(waiting, `notifications/${P}_test_9`), { text: 'نص', target: 'photo' }));
    // Complete: gone.
    await assertSucceeds(deleteDoc(ref));
    // A stopped account writes none.
    const S = id('profilestopped');
    await env.withSecurityRulesDisabled((c) => setDoc(doc(c.firestore(), `accounts/${S}`),
      { accountStatus: 'suspended', createdAt: Timestamp.now(), statusUpdatedAt: Timestamp.now() }));
    await assertFails(put(as(S, { phoneVerified: true }).firestore(), `${S}_profile`, fill(S)));
  });
  test("TC-RULES-PUSH-03 push tokens: a business writes and reads its own; nobody else, staff neither, reads or writes them", async () => {
    const path = `users/${U1}/private/push`, token = { tokens: ['t1'], platform: 'android', at: serverTimestamp() };
    await assertSucceeds(setDoc(doc(user, path), token, { merge: true }));
    await assertSucceeds(getDoc(doc(user, path)));
    await assertSucceeds(setDoc(doc(user, path), { tokens: [] }, { merge: true })); // sign-out
    await assertFails(setDoc(doc(user, path), { tokens: ['x'.repeat(20001)] }, { merge: true }));
    await assertFails(setDoc(doc(user, path), { pushedAt: serverTimestamp() }, { merge: true }));
    for (const db of [phoneSeller, stranger, owner, manager]) {
      await assertFails(getDoc(doc(db, path)));
      await assertFails(setDoc(doc(db, path), token, { merge: true })); // it would send this business's news to them
      await assertFails(deleteDoc(doc(db, path)));
    }
    await assertFails(getDocs(collectionGroup(stranger, 'private')));
    // The dashboard's phone numbers still open.
    await assertSucceeds(getDoc(doc(manager, `users/${U2}/private/contact`)));
    await assertSucceeds(getDocs(query(collectionGroup(manager, 'private'), orderBy('phone'))));
  });
});

describe('photos cannot fill the free 1 GiB', () => {
  const photo = (over = {}) => ({ owner: U1, data: 'x'.repeat(1000), at: serverTimestamp(), ...over });
  const put = (db, key, p) => setDoc(doc(db, `photos/${key}`), p);
  test('at most 220 KB each, in 40 places and one logo per account', async () => {
    await assertSucceeds(put(user, `${U1}_0`, photo({ data: 'x'.repeat(300000) })));
    await assertFails(put(user, `${U1}_1`, photo({ data: 'x'.repeat(300001) })));
    await assertSucceeds(put(user, `${U1}_39`, photo()));
    await assertFails(put(user, `${U1}_40`, photo()));
    await assertFails(put(user, `${U1}_01`, photo()));
    await assertFails(put(user, id('random'), photo()));
    await assertSucceeds(put(user, `${U1}_logo`, photo()));
    await assertSucceeds(put(user, `${U1}_logo`, photo({ data: 'new' }))); // replaced in place
    await assertFails(put(user, `${U1}_2`, photo({ extra: 1 })));
  });
  test("nobody writes or deletes another account's photos", async () => {
    await assertFails(put(pending, `${U1}_5`, photo({ owner: U2 })));
    await assertFails(put(pending, `${U1}_0`, photo({ owner: U2 })));
    await assertFails(put(user, `${U1}_6`, photo({ owner: U2 })));
    await assertFails(deleteDoc(doc(pending, `photos/${U1}_0`)));
    await assertFails(put(suspended, `${SUS}_0`, photo({ owner: SUS })));
    await assertSucceeds(getDoc(doc(pending, `photos/${U1}_0`)));
    await assertSucceeds(deleteDoc(doc(user, `photos/${U1}_0`)));
    await assertSucceeds(deleteDoc(doc(user, `photos/${U1}_7`))); // already gone
  });
});

describe('switched-off features (papers, subscriptions) and the notification switch', () => {
  test('everyone signed in reads config/app, nobody changes it from an app', async () => {
    await assertSucceeds(getDoc(doc(user, 'config/app')));
    await assertFails(setDoc(doc(user, 'config/app'), { notifications: 'functions' }));
    await assertFails(setDoc(doc(owner, 'config/app'), { notifications: 'functions' }));
    await assertFails(getDoc(doc(env.unauthenticatedContext().firestore(), 'config/app')));
  });
  test('a business without papers or a subscription can do everything once staff activate it', async () => {
    const N = id('plain'), db = as(N, { email: '201000000905@phone.feedtech.invalid', phoneVerified: true }).firestore();
    const b = writeBatch(db); // the sign-up, as the app writes it
    b.set(doc(db, `users/${N}`), { company: 'شركة بلا أوراق', name: 'علي', area: 'السادات', gov: 'المنوفية', kind: 'trader',
      role: 'both', years: 0, about: '', materials: [], logo: null, gallery: [], createdAt: serverTimestamp() });
    b.set(doc(db, `users/${N}/private/contact`), { phone: '+201000000905' });
    b.set(doc(db, 'phoneIndex/+201000000905'), { uid: N, at: serverTimestamp() });
    b.set(doc(db, `accounts/${N}`), { accountStatus: 'pending', createdAt: serverTimestamp(), statusUpdatedAt: serverTimestamp() });
    await assertSucceeds(b.commit());
    assert.equal((await assertSucceeds(getDoc(doc(db, `verification/${N}`)))).exists(), false);
    await assertFails(setDoc(doc(db, `ads/${id('plainad')}`), ad(N, { company: 'شركة بلا أوراق' })));
    await assertSucceeds(logged(manager, MGR, 'manager', 'activation', 'activate', N, (bb, log) => bb.set(doc(manager, `accounts/${N}`), {
      accountStatus: 'active', activatedAt: serverTimestamp(), activatedBy: MGR, expiresAt: null, statusUpdatedAt: serverTimestamp(),
      createdAt: Timestamp.now(), adminLog: log })));
    await assertSucceeds(setDoc(doc(db, `ads/${id('plainad')}`), ad(N, { company: 'شركة بلا أوراق' })));
    await assertSucceeds(setDoc(doc(db, `requests/${id('plainreq')}`), buyRequest(N, { company: 'شركة بلا أوراق' })));
  });
  test('saved searches have a fixed shape and size', async () => {
    const same = { origin: null, packaging: null, gov: null, area: null, minPrice: null, maxPrice: 30000, minQty: null, maxQty: null,
      verifiedOnly: false, visiblePriceOnly: true };
    const save = (over = {}, f = {}) => setDoc(doc(collection(user, `users/${U1}/searches`)), { owner: U1, product: '', words: ['ذره'],
      ...same, filters: { query: 'ذرة', materialId: null, sort: 'price', ...same, ...f }, createdAt: serverTimestamp(), ...over });
    await assertSucceeds(save());
    await assertFails(save({ words: ['x'.repeat(301)] }));
    await assertFails(save({}, { query: 'x'.repeat(301) }));
    await assertFails(save({}, { junk: 'x' }));
    await assertFails(save({ minPrice: 'x'.repeat(1000) }));
  });
});

describe('subscriptions: a proved phone, "دفعت", the plan, and what only the backend touches', () => {
  const P = id('payer'), R = id('rejectedbiz');
  const payer = as(P, { email: '201000000906@phone.feedtech.invalid', phoneVerified: true }).firestore();
  const profile = (over = {}) => ({ company: 'شركة تدفع', name: 'علي', area: 'السادات', gov: 'المنوفية', kind: 'trader',
    kinds: ['trader'], role: 'both', years: 0, about: '', materials: [], logo: null, gallery: [], createdAt: serverTimestamp(), ...over });
  before(() => env.withSecurityRulesDisabled(async (c) => {
    const db = c.firestore();
    await setDoc(doc(db, `accounts/${P}`), { accountStatus: 'pending', createdAt: Timestamp.now(), statusUpdatedAt: Timestamp.now() });
    await setDoc(doc(db, `accounts/${R}`), { accountStatus: 'rejected', createdAt: Timestamp.now(), statusUpdatedAt: Timestamp.now() });
    await setDoc(doc(db, 'config/subscription'), { planName: 'اشتراك فيد تك الشهري', price: 1800, currency: 'EGP', months: 1,
      instapayUrl: 'https://ipn.eg/S/x', updatedAt: Timestamp.now() }, { merge: true });
  }));
  test('a profile needs a phone proved with a WhatsApp code', async () => {
    const unproved = as(P, { email: '201000000906@phone.feedtech.invalid' }).firestore();
    const signUp = (db) => writeBatch(db).set(doc(db, `users/${P}`), profile())
      .set(doc(db, 'phoneIndex/+201000000906'), { uid: P, at: serverTimestamp() }).commit();
    await assertFails(signUp(unproved));
    await assertFails(setDoc(doc(payer, `users/${P}`), profile())); // without claiming its phone in phoneIndex
    await assertSucceeds(signUp(payer));
    await assertFails(updateDoc(doc(unproved, `users/${P}`), { about: 'x' }));
    await assertSucceeds(updateDoc(doc(payer, `users/${P}`), { about: 'x' }));
  });
  test('a business is one, two or all three kinds, and nothing else', async () => {
    await assertSucceeds(updateDoc(doc(payer, `users/${P}`), { kinds: ['factory', 'trader', 'supplier'] }));
    await assertFails(updateDoc(doc(payer, `users/${P}`), { kinds: [] }));
    await assertFails(updateDoc(doc(payer, `users/${P}`), { kinds: ['bank'] }));
    await assertFails(updateDoc(doc(payer, `users/${P}`), { kinds: 'trader' }));
  });
  test('TC-RULES-ACT-04 "اطلب التفعيل على واتساب" stamps only activationRequestedAt, on its own record, never its status', async () => {
    await assertSucceeds(updateDoc(doc(payer, `accounts/${P}`), { activationRequestedAt: serverTimestamp() }));
    await assertFails(updateDoc(doc(payer, `accounts/${P}`), { activationRequestedAt: Timestamp.fromMillis(Date.now() - hour) }));
    await assertFails(updateDoc(doc(payer, `accounts/${P}`), { activationRequestedAt: serverTimestamp(), accountStatus: 'active' }));
    await assertFails(updateDoc(doc(payer, `accounts/${P}`), { activationRequestedAt: serverTimestamp(),
      expiresAt: Timestamp.fromMillis(Date.now() + 30 * 24 * hour) }));
    await assertFails(updateDoc(doc(payer, `accounts/${P}`), { accountStatus: 'active' }));
    await assertFails(updateDoc(doc(payer, `accounts/${P}`), { paymentClaimedAt: serverTimestamp() })); // the old "دفعت" is gone
    await assertFails(updateDoc(doc(payer, `accounts/${U1}`), { activationRequestedAt: serverTimestamp() })); // someone else's
    await assertFails(updateDoc(doc(as(R).firestore(), `accounts/${R}`), { activationRequestedAt: serverTimestamp() })); // refused
  });
  test('a waiting business reads the plan and the catalogue, its own profile, and nothing of the market', async () => {
    await assertSucceeds(getDoc(doc(payer, 'config/subscription')));
    await assertSucceeds(getDoc(doc(payer, 'materials/yellow_corn')));
    await assertSucceeds(getDoc(doc(payer, `users/${P}`)));
    await assertFails(getDoc(doc(payer, `users/${U1}`)));
    await assertFails(getDocs(collection(payer, 'ads')));
    await assertFails(setDoc(doc(payer, `ads/${id('payerad')}`), ad(P, { company: 'شركة تدفع' })));
    await assertFails(setDoc(doc(payer, `requests/${id('payerreq')}`), buyRequest(P, { company: 'شركة تدفع' })));
  });
  test('only the owner changes the plan, with a log entry and a sensible price', async () => {
    const plan = { planName: 'اشتراك فيد تك الشهري', price: 2000, currency: 'EGP', months: 1, instapayUrl: 'https://ipn.eg/S/x',
      instapayHandle: 'x@instapay', features: ['أ'], updatedAt: serverTimestamp() };
    const save = (db, by, role, over = {}) => logged(db, by, role, 'settings', 'plan', 'config', (b, log) =>
      b.set(doc(db, 'config/subscription'), { ...plan, ...over, adminLog: log }, { merge: true }));
    await assertFails(save(manager, MGR, 'manager'));
    await assertFails(setDoc(doc(user, 'config/subscription'), plan));
    await assertFails(save(owner, OWNER, 'owner', { price: 0 }));
    await assertFails(save(owner, OWNER, 'owner', { instapayUrl: 'javascript:alert(1)' }));
    await assertFails(save(owner, OWNER, 'owner', { junk: 1 }));
    await assertSucceeds(save(owner, OWNER, 'owner', { price: 1800 }));
  });
  test('WhatsApp codes, send counters, confirmation tokens and reminders are the backend\'s alone', async () => {
    for (const path of ['otpCodes/signup_201000000906', 'otpSends/201000000906', 'otpIps/x', 'otpTokens/x', 'reminders/x']) {
      for (const db of [payer, user, owner]) {
        await assertFails(getDoc(doc(db, path)));
        await assertFails(setDoc(doc(db, path), { attempts: 0 }));
      }
    }
  });
});

// Codes sent by hand (OTP_PROVIDER=manual, docs/MANUAL_OTP.md): the app asks while signed in anonymously, staff make
// the code, and the rules check every try. The same writes as lib/features/auth/data/manual_otp_service.dart and the
// dashboard (lib/admin/otp.dart).
describe('manual WhatsApp codes: asked anonymously, made by staff, checked by the rules', () => {
  const phones = [];
  const newPhone = () => {
    const p = `+2010${String(Math.floor(Math.random() * 1e8)).padStart(8, '0')}`;
    phones.push(p);
    return p;
  };
  const anon = (uid) => env.authenticatedContext(uid, { firebase: { sign_in_provider: 'anonymous' } }).firestore();
  // After the password step: the same uid, now signing in with its phone's hidden login name.
  const linked = (uid, phone) => as(uid, { email: `${phone.slice(1)}@phone.feedtech.invalid` }).firestore();
  const today = () => Math.floor((Date.now() + 7200e3) / 86400e3);
  const inMin = (m) => Timestamp.fromMillis(Date.now() + m * 60e3);
  const TOKEN = `tok_${run}_${'x'.repeat(30)}`;

  /** Asks for a code: the request and the phone's counter, in one batch. */
  async function ask(db, uid, phone, { as: asker = uid } = {}) {
    const prev = (await getDoc(doc(db, `otpPhones/${phone}`))).data();
    const mine = (await getDoc(doc(db, `otpAskers/${uid}`)).catch(() => null))?.data();
    const r = doc(collection(db, 'otpRequests'));
    await writeBatch(db)
      .set(r, { phone, uid: asker, createdAt: serverTimestamp(), status: 'pending' })
      .set(doc(db, `otpPhones/${phone}`), { last: r.id, lastAt: serverTimestamp(), day: today(),
        count: prev?.day === today() ? prev.count + 1 : 1 })
      .set(doc(db, `otpAskers/${uid}`), { lastAt: serverTimestamp(), day: today(), count: mine?.day === today() ? mine.count + 1 : 1 })
      .commit();
    return r.id;
  }
  /** Staff make the code, as the dashboard does. */
  const makeCode = (rid, phone, code = '482913') => writeBatch(manager)
    .set(doc(manager, `otpSecrets/${rid}`), { code, phone, expiresAt: inMin(30), attempts: 0, used: false, by: MGR, at: serverTimestamp() })
    .update(doc(manager, `otpRequests/${rid}`), { status: 'coded', expiresAt: inMin(30), codeAt: serverTimestamp() })
    .commit();
  /** One try: saved and counted, right or wrong. */
  const attempt = (db, uid, rid, code) => writeBatch(db)
    .set(doc(db, `otpAttempts/${rid}`), { code, n: increment(1), uid, at: serverTimestamp() }, { merge: true })
    .update(doc(db, `otpSecrets/${rid}`), { attempts: increment(1) })
    .commit();
  /** The proof, accepted only when the saved try has the code. */
  const claim = (db, uid, rid, phone) => writeBatch(db)
    .set(doc(db, `phoneVerifications/${uid}`), { phone, requestId: rid, verifiedAt: serverTimestamp() })
    .update(doc(db, `otpRequests/${rid}`), { status: 'verified', verifiedAt: serverTimestamp() })
    .update(doc(db, `otpSecrets/${rid}`), { used: true })
    .commit();
  const profile = { company: 'مصنع الكود', name: 'علي', area: 'السادات', gov: 'المنوفية', kind: 'trader', kinds: ['trader'],
    role: 'both', years: 0, about: '', materials: [], logo: null, gallery: [], createdAt: serverTimestamp() };
  /** The sign-up's last write: the profile, its contact, the phone claimed in phoneIndex, the pending account. */
  const signUp = (db, uid, phone) => writeBatch(db)
    .set(doc(db, `users/${uid}`), profile)
    .set(doc(db, `users/${uid}/private/contact`), { phone })
    .set(doc(db, `phoneIndex/${phone}`), { uid, at: serverTimestamp() })
    .set(doc(db, `accounts/${uid}`), { accountStatus: 'pending', createdAt: serverTimestamp(), statusUpdatedAt: serverTimestamp() })
    .commit();
  /** A proved phone, the whole way: asked, made, tried, claimed. */
  async function proved(uid, phone) {
    const a = anon(uid), rid = await ask(a, uid, phone);
    await makeCode(rid, phone);
    await attempt(a, uid, rid, '482913');
    await claim(a, uid, rid, phone);
    return rid;
  }

  after(() => env.withSecurityRulesDisabled(async (c) => {
    const db = c.firestore();
    for (const p of phones) {
      await deleteDoc(doc(db, `otpPhones/${p}`));
      await deleteDoc(doc(db, `phoneIndex/${p}`));
    }
    for (const col of ['otpRequests', 'otpSecrets', 'otpAttempts', 'phoneVerifications', 'otpAskers']) {
      for (const d of (await getDocs(collection(db, col))).docs) {
        if (d.id.includes(run) || JSON.stringify(d.data()).includes(run) || phones.includes(d.data().phone)) await deleteDoc(d.ref);
      }
    }
    await deleteDoc(doc(db, `adminDevices/${MGR}/tokens/${TOKEN}`));
  }));

  test('a client never reads a code, and only staff make one', async () => {
    const U = id('otpread'), a = anon(U), phone = newPhone();
    const rid = await assertSucceeds(ask(a, U, phone));
    await assertFails(setDoc(doc(a, `otpSecrets/${rid}`), { code: '123456', phone, expiresAt: inMin(30), attempts: 0, used: false,
      by: U, at: serverTimestamp() }));
    await assertSucceeds(makeCode(rid, phone));
    for (const db of [a, user, phoneUser]) {
      await assertFails(getDoc(doc(db, `otpSecrets/${rid}`)));
      await assertFails(getDocs(collection(db, 'otpSecrets')));
    }
    await assertSucceeds(getDoc(doc(manager, `otpSecrets/${rid}`)));
    // A code that is still valid cannot be swapped for another; one shorter than 6 digits never.
    await assertFails(makeCode(rid, phone, '000000'));
    const r2 = await ask(anon(id('otpread2')), id('otpread2'), newPhone());
    await assertFails(makeCode(r2, phones.at(-1), '12345'));
    // The asker sees its own request (the live status), nobody else's.
    await assertSucceeds(getDoc(doc(a, `otpRequests/${rid}`)));
    await assertFails(getDoc(doc(anon(id('stranger')), `otpRequests/${rid}`)));
    await assertFails(getDocs(collection(a, 'otpRequests')));
  });

  test('a wrong code fails and counts; the right one proves the phone, once', async () => {
    const U = id('otpok'), a = anon(U), phone = newPhone();
    const rid = await ask(a, U, phone);
    await assertFails(attempt(a, U, rid, '482913')); // no code made yet
    await makeCode(rid, phone);
    await assertSucceeds(attempt(a, U, rid, '111111'));
    await assertFails(claim(a, U, rid, phone));
    // Trying and claiming in one batch does not dodge the count: the claim reads the try saved before it.
    await assertFails(writeBatch(a)
      .set(doc(a, `otpAttempts/${rid}`), { code: '482913', n: increment(1), uid: U, at: serverTimestamp() }, { merge: true })
      .update(doc(a, `otpSecrets/${rid}`), { attempts: increment(1) })
      .set(doc(a, `phoneVerifications/${U}`), { phone, requestId: rid, verifiedAt: serverTimestamp() })
      .update(doc(a, `otpRequests/${rid}`), { status: 'verified', verifiedAt: serverTimestamp() })
      .commit());
    assert.equal((await assertSucceeds(getDoc(doc(a, `otpAttempts/${rid}`)))).data().n, 1); // tries left = 5 - n
    await assertSucceeds(attempt(a, U, rid, '482913'));
    await assertSucceeds(claim(a, U, rid, phone));
    // Used once: not again, not by another account, not for another phone.
    await assertFails(claim(a, U, rid, phone));
    const V = id('otpthief'), b = anon(V);
    await assertFails(attempt(b, V, rid, '482913'));
    await assertFails(setDoc(doc(b, `phoneVerifications/${V}`), { phone, requestId: rid, verifiedAt: serverTimestamp() }));
    await assertFails(attempt(a, U, rid, '482913'));
  });

  test('going back after the code and asking again proves the phone again, only with a new code', async () => {
    const U = id('otpagain'), a = anon(U), phone = newPhone(), other = newPhone();
    await proved(U, phone);
    // Without a new proof the record cannot be pointed elsewhere.
    await assertFails(setDoc(doc(a, `phoneVerifications/${U}`), { phone: other, requestId: 'x', verifiedAt: serverTimestamp() }));
    // The same number, 2 minutes on: a new request and code replace the proof.
    await env.withSecurityRulesDisabled((c) => updateDoc(doc(c.firestore(), `otpPhones/${phone}`), { lastAt: inMin(-3) }));
    await proved(U, phone);
    // Or another number ("غيّر رقم الموبايل").
    await proved(U, other);
    assert.equal((await getDoc(doc(a, `phoneVerifications/${U}`))).data().phone, other);
  });

  test('the 6th try is refused, even with the right code', async () => {
    const U = id('otpbrute'), a = anon(U), phone = newPhone();
    const rid = await ask(a, U, phone);
    await makeCode(rid, phone);
    for (const c of ['000001', '000002', '000003', '000004', '000005']) await assertSucceeds(attempt(a, U, rid, c));
    await assertFails(attempt(a, U, rid, '482913'));
    await assertFails(claim(a, U, rid, phone));
    // Writing the count by hand instead of +1 is refused too.
    await assertFails(writeBatch(a).set(doc(a, `otpAttempts/${rid}`), { code: '482913', n: 1, uid: U, at: serverTimestamp() })
      .update(doc(a, `otpSecrets/${rid}`), { attempts: 1 }).commit());
  });

  test('an expired code fails, even a right try saved in time', async () => {
    const U = id('otpold'), a = anon(U), phone = newPhone();
    const rid = await ask(a, U, phone);
    await makeCode(rid, phone);
    await assertSucceeds(attempt(a, U, rid, '482913'));
    await env.withSecurityRulesDisabled((c) => updateDoc(doc(c.firestore(), `otpSecrets/${rid}`), { expiresAt: inMin(-1) }));
    await assertFails(claim(a, U, rid, phone));
    await assertFails(attempt(a, U, rid, '482913'));
    // Staff may make a new one now; the old try goes with it, so the count starts again.
    await assertSucceeds(writeBatch(manager)
      .set(doc(manager, `otpSecrets/${rid}`), { code: '730155', phone, expiresAt: inMin(30), attempts: 0, used: false, by: MGR, at: serverTimestamp() })
      .delete(doc(manager, `otpAttempts/${rid}`)).commit());
    await assertSucceeds(attempt(a, U, rid, '730155'));
    await assertSucceeds(claim(a, U, rid, phone));
  });

  test('a request is for its asker only, for an Egyptian mobile, 2 minutes apart and 5 a day', async () => {
    const U = id('otpasker'), a = anon(U), phone = newPhone();
    await assertFails(ask(a, U, phone, { as: id('someoneelse') }));
    await assertFails(ask(a, U, '+201234'));
    await assertFails(ask(a, U, '+966512345678'));
    await assertFails(ask(env.unauthenticatedContext().firestore(), U, phone));
    await assertSucceeds(ask(a, U, phone));
    await assertFails(ask(a, U, phone)); // again within 2 minutes
    const two = newPhone(), set = (d) => env.withSecurityRulesDisabled((c) => setDoc(doc(c.firestore(), `otpPhones/${two}`), d));
    await set({ last: 'x', lastAt: Timestamp.fromMillis(Date.now() - 3 * 60e3), day: today(), count: 4 });
    await assertSucceeds(ask(a, U, two)); // the 5th today
    await set({ last: 'x', lastAt: Timestamp.fromMillis(Date.now() - 3 * 60e3), day: today(), count: 5 });
    await assertFails(ask(a, U, two)); // a 6th
    await set({ last: 'x', lastAt: Timestamp.fromMillis(Date.now() - 3 * 60e3), day: today() - 1, count: 5 });
    await assertSucceeds(ask(a, U, two)); // a new day
    // Only the newest request of a phone can be tried: an older one is closed.
    const three = newPhone(), first = await ask(a, U, three);
    await makeCode(first, three);
    await env.withSecurityRulesDisabled((c) => updateDoc(doc(c.firestore(), `otpPhones/${three}`), { last: 'newer',
      lastAt: Timestamp.fromMillis(Date.now() - 3 * 60e3) }));
    await assertFails(attempt(a, U, first, '482913'));
  });

  test('a profile needs phoneVerifications for the phone it signs in with', async () => {
    const U = id('otpprofile'), phone = newPhone();
    await assertFails(signUp(linked(U, phone), U, phone)); // nothing proved
    await proved(U, phone);
    const other = newPhone();
    await assertFails(signUp(linked(U, other), U, other)); // proved one phone, signed in with another
    const db = linked(U, phone);
    await assertFails(setDoc(doc(db, `users/${U}`), profile)); // without claiming the phone in phoneIndex
    await assertFails(signUp(anon(U), U, phone)); // still anonymous
    await assertSucceeds(signUp(db, U, phone));
    // A proved phone also opens the sign-up's other writes, such as the logo.
    await assertSucceeds(setDoc(doc(db, `photos/${U}_logo`), { owner: U, data: 'x', at: serverTimestamp() }));
  });

  test('a phone that already has an account is blocked', async () => {
    const U = id('otpfirst'), phone = newPhone();
    await proved(U, phone);
    await signUp(linked(U, phone), U, phone);
    const V = id('otpsecond'), b = anon(V);
    await assertFails(ask(b, V, phone));
    await assertSucceeds(getDoc(doc(b, `phoneIndex/${phone}`))); // so the app can say so first
    await assertFails(getDocs(collection(b, 'phoneIndex')));
    await assertFails(setDoc(doc(linked(V, phone), `phoneIndex/${phone}`), { uid: V, at: serverTimestamp() }));
  });

  test('an anonymous sign-in reaches nothing but its own code request', async () => {
    const a = anon(id('otpnosy'));
    for (const p of [`users/${U1}`, 'materials/yellow_corn', 'config/app', `accounts/${U1}`, `phoneVerifications/${U1}`]) {
      await assertFails(getDoc(doc(a, p)));
    }
    await assertFails(getDocs(collection(a, 'ads')));
    await assertFails(setDoc(doc(a, `users/${id('otpnosy')}`), profile));
    await assertFails(setDoc(doc(a, `accounts/${id('otpnosy')}`), { accountStatus: 'pending', createdAt: serverTimestamp(),
      statusUpdatedAt: serverTimestamp() }));
  });

  // Sign in with Google or Apple (docs/APPLE_SIGN_IN.md): its e-mail is Google's or Apple's (often a relay), so the
  // account's phone is the one it proves with a code under its own uid. Until then it reaches nothing of the
  // marketplace. Each test runs for both.
  const activate = (uid) => env.withSecurityRulesDisabled((c) => setDoc(doc(c.firestore(), `accounts/${uid}`),
    { accountStatus: 'active', activatedAt: serverTimestamp(), statusUpdatedAt: serverTimestamp(), createdAt: serverTimestamp() }));

  for (const [name, provider, mail] of [['Apple', 'apple.com', 'privaterelay.appleid.com'], ['Google', 'google.com', 'gmail.com']]) {
    const key = name.toLowerCase();
    const idp = (uid, email = `${uid}@${mail}`) =>
      env.authenticatedContext(uid, { firebase: { sign_in_provider: provider }, email }).firestore();

    test(`Sign in with ${name} without a phone: no profile, account, phone, papers or market, even if staff activate it`, async () => {
      const U = id(`${key}nophone`), phone = newPhone(), db = idp(U);
      await assertFails(signUp(db, U, phone));
      await assertFails(setDoc(doc(db, `users/${U}`), profile));
      await assertFails(setDoc(doc(db, `users/${U}/private/contact`), { phone }));
      await assertFails(setDoc(doc(db, `accounts/${U}`), { accountStatus: 'pending', createdAt: serverTimestamp(),
        statusUpdatedAt: serverTimestamp() }));
      await assertFails(setDoc(doc(db, `phoneIndex/${phone}`), { uid: U, at: serverTimestamp() }));
      await assertFails(sendPapers(db, U));
      await activate(U);
      await assertFails(getDoc(doc(db, `users/${U1}`))); // the market's profiles: members only
      await assertFails(setDoc(doc(db, `ads/${id(`${key}ad`)}`), ad(U)));
      await assertFails(setDoc(doc(db, `requests/${id(`${key}req`)}`), buyRequest(U)));
    });

    test(`Sign in with ${name} proves its phone like any sign-up, then signs up with that phone only`, async () => {
      const U = id(`${key}phone`), phone = newPhone(), db = idp(U);
      const rid = await ask(db, U, phone);
      await makeCode(rid, phone);
      await attempt(db, U, rid, '482913');
      await assertSucceeds(claim(db, U, rid, phone));
      const other = newPhone();
      await assertFails(signUp(db, U, other)); // proved one phone, claims another
      await assertSucceeds(signUp(db, U, phone));
      await assertSucceeds(updateDoc(doc(db, `users/${U}`), { about: 'مصنع' }));
      await activate(U);
      await assertSucceeds(getDoc(doc(db, `users/${U1}`)));
      // With the optional password added, the same account signs in with its phone too: the login name agrees.
      await assertSucceeds(updateDoc(doc(linked(U, phone), `users/${U}`), { about: 'مصنع أعلاف' }));
      await assertSucceeds(updateDoc(doc(idp(U, `${phone.slice(1)}@phone.feedtech.invalid`), `users/${U}`), { about: 'x' }));
    });

    test(`Sign in with ${name}: a password for another phone (linked outside the app) proves nothing`, async () => {
      const U = id(`${key}squat`), phone = newPhone(), other = newPhone();
      await proved(U, phone);
      await signUp(idp(U), U, phone);
      await activate(U);
      // Firebase Auth lets any client attach any login name; the rules count a phone only if it is the proved one.
      const viaIdp = idp(U, `${other.slice(1)}@phone.feedtech.invalid`), viaPassword = linked(U, other);
      for (const db of [viaIdp, viaPassword]) {
        await assertFails(updateDoc(doc(db, `users/${U}`), { about: 'x' }));
        await assertFails(setDoc(doc(db, `users/${U}/private/contact`), { phone: other }));
        await assertFails(setDoc(doc(db, `phoneIndex/${other}`), { uid: U, at: serverTimestamp() }));
      }
      // A Google or Apple token also loses the market. (Signed in with that password, it is still the same paid account
      // and profile: its owner gains nothing they did not have.)
      await assertFails(getDoc(doc(viaIdp, `users/${U1}`)));
      await assertFails(setDoc(doc(viaIdp, `ads/${id(`${key}squatad`)}`), ad(U)));
    });

    test(`Sign in with ${name} cannot claim a phone that already has an account`, async () => {
      const U = id(`${key}first`), phone = newPhone();
      await proved(U, phone);
      await signUp(linked(U, phone), U, phone);
      const V = id(`${key}second`), b = idp(V);
      await assertSucceeds(getDoc(doc(b, `phoneIndex/${phone}`))); // the app says so and offers to link it instead
      await assertFails(ask(b, V, phone));
      await assertFails(setDoc(doc(b, `phoneVerifications/${V}`), { phone, requestId: 'x', verifiedAt: serverTimestamp() }));
      await assertFails(setDoc(doc(b, `phoneIndex/${phone}`), { uid: V, at: serverTimestamp() }));
      await assertFails(signUp(b, V, phone));
    });
  }

  test('config/auth: the sign-in screen reads which buttons show before anyone signs in; only the console changes it', async () => {
    const out = env.unauthenticatedContext().firestore();
    await assertSucceeds(getDoc(doc(out, 'config/auth')));
    await assertFails(getDoc(doc(out, 'config/app')));
    await assertFails(setDoc(doc(owner, 'config/auth'), { google: true, apple: true }));
    await assertFails(setDoc(doc(user, 'config/auth'), { apple: true }));
  });

  test('staff devices for the push: each staff member their own, read by nobody else', async () => {
    const dev = (db, uid) => setDoc(doc(db, `adminDevices/${uid}/tokens/${TOKEN}`), { token: TOKEN, agent: 'Android Chrome',
      at: serverTimestamp() });
    await assertSucceeds(dev(manager, MGR));
    await assertSucceeds(getDoc(doc(manager, `adminDevices/${MGR}/tokens/${TOKEN}`)));
    await assertFails(dev(manager, OWNER));
    await assertFails(dev(user, U1));
    await assertFails(dev(offManager, OFF));
    await assertFails(getDoc(doc(owner, `adminDevices/${MGR}/tokens/${TOKEN}`)));
    await assertFails(getDoc(doc(user, `adminDevices/${MGR}/tokens/${TOKEN}`)));
  });

  test('staff close and clean up requests; the asker cannot', async () => {
    const U = id('otpclean'), a = anon(U), phone = newPhone(), rid = await ask(a, U, phone);
    await assertFails(updateDoc(doc(a, `otpRequests/${rid}`), { status: 'sent' }));
    await assertSucceeds(updateDoc(doc(manager, `otpRequests/${rid}`), { status: 'sent', sentAt: serverTimestamp() }));
    await makeCode(rid, phone);
    await assertFails(deleteDoc(doc(a, `otpRequests/${rid}`)));
    await assertFails(deleteDoc(doc(a, `otpSecrets/${rid}`)));
    await assertSucceeds(deleteDoc(doc(manager, `otpRequests/${rid}`)));
    await assertSucceeds(deleteDoc(doc(manager, `otpSecrets/${rid}`)));
  });
});

test('sanity: the run ids are unique', () => assert.notEqual(U1, U2));

// ── Payment records (lib/features/deals/domain/payment.dart) and the monthly report reminder ──
describe('payment records: each side keeps its own; the other side and strangers can neither read nor write it', () => {
  const buyer = phoneUser, seller = phoneSeller;
  const pay = (owner, orderId, over = {}) => ({ owner, orderId, orderAt: Timestamp.now(), status: 'partial', paid: 100000,
    entries: [{ amount: 100000, at: Timestamp.now(), method: 'instapay' }], note: 'شيك رقم 12', updatedAt: serverTimestamp(), ...over });
  async function anOrder(name) {
    const d = await openDeal(seller, U2, { notify: false });
    await respond(buyer, U1, d, 'accept', { notify: false });
    const o = id(name);
    await assertSucceeds(placeOrder(buyer, d, o, { notify: false }));
    return o;
  }

  test('the owner writes, reads and lists its own record; nobody else sees or touches it', async () => {
    const o = await anOrder('orderPay');
    const mine = doc(buyer, `orderPayments/${o}_${U1}`);
    await assertSucceeds(setDoc(mine, pay(U1, o)));
    await assertSucceeds(getDoc(mine));
    await assertSucceeds(getDocs(query(collection(buyer, 'orderPayments'), where('owner', '==', U1),
      where('orderAt', '>=', Timestamp.fromMillis(0)))));
    // The seller of the same order:
    await assertFails(getDoc(doc(seller, mine.path)));
    await assertFails(getDocs(query(collection(seller, 'orderPayments'), where('orderId', '==', o))));
    await assertFails(getDocs(query(collection(seller, 'orderPayments'), where('owner', '==', U1))));
    await assertFails(setDoc(doc(seller, mine.path), pay(U2, o)));
    await assertFails(updateDoc(doc(seller, mine.path), { note: 'changed' }));
    await assertFails(deleteDoc(doc(seller, mine.path)));
    // Someone outside the order, and the staff:
    await assertFails(getDoc(doc(stranger, mine.path)));
    await assertFails(getDoc(doc(owner, mine.path)));
    await assertFails(setDoc(doc(stranger, `orderPayments/${o}_${id('stranger')}`), pay(id('stranger'), o)));
    // The seller keeps its own record of the same order, which the buyer cannot read.
    await assertSucceeds(setDoc(doc(seller, `orderPayments/${o}_${U2}`), pay(U2, o, { status: 'unpaid', paid: 0, entries: [] })));
    await assertFails(getDoc(doc(buyer, `orderPayments/${o}_${U2}`)));
    await assertSucceeds(deleteDoc(mine)); // account deletion
  });

  test('a record is checked: its own id, an order of its owner, a known status, at most 50 payments, a short note', async () => {
    const o = await anOrder('orderPayCheck');
    const mine = doc(buyer, `orderPayments/${o}_${U1}`);
    await assertFails(setDoc(doc(buyer, `orderPayments/${o}_${U2}`), pay(U1, o))); // the id names the seller
    await assertFails(setDoc(mine, pay(U2, o)));
    await assertFails(setDoc(mine, pay(U1, o, { status: 'refunded' })));
    await assertFails(setDoc(mine, pay(U1, o, { paid: -5 })));
    await assertFails(setDoc(mine, pay(U1, o, { entries: Array.from({ length: 51 }, () => ({ amount: 1, at: Timestamp.now(), method: 'cash' })) })));
    await assertFails(setDoc(mine, pay(U1, o, { note: 'x'.repeat(501) })));
    await assertFails(setDoc(mine, pay(U1, o, { otherSide: U2 })));
    await assertFails(setDoc(mine, pay(U1, o, { updatedAt: Timestamp.fromMillis(0) })));
    await assertFails(setDoc(doc(buyer, `orderPayments/${id('noOrder')}_${U1}`), pay(U1, id('noOrder'))));
    await assertSucceeds(setDoc(mine, pay(U1, o, { entries: Array.from({ length: 50 }, () => ({ amount: 1, at: Timestamp.now(), method: 'cash' })) })));
  });

  test('the seller writes the confirmation day once, right after confirming, and nobody else', async () => {
    const o = await anOrder('orderConfirmedAt');
    const at = { confirmedAt: serverTimestamp() };
    await assertFails(updateDoc(doc(seller, `orders/${o}`), at)); // not confirmed yet
    await assertSucceeds(move(seller, U2, o, 'confirmed', { notify: false, phone: '+201000000902' }));
    await assertFails(updateDoc(doc(buyer, `orders/${o}`), at));
    await assertFails(updateDoc(doc(seller, `orders/${o}`), { confirmedAt: Timestamp.fromMillis(0) }));
    await assertFails(updateDoc(doc(seller, `orders/${o}`), { ...at, total: 1 }));
    await assertSucceeds(updateDoc(doc(seller, `orders/${o}`), at));
    await assertFails(updateDoc(doc(seller, `orders/${o}`), at)); // once
  });

  test('"تقرير شهر … جاهز للتحميل" goes to oneself only, with its own kind', async () => {
    const words = { title: 'تقرير شهر نوفمبر 2026 جاهز للتحميل', text: 'ملف إكسل بمشترياتك ومبيعاتك والمدفوع في نوفمبر 2026.' };
    await assertSucceeds(setDoc(doc(buyer, `notifications/${U1}_report_2026-11`), note(U1, U1, 'report', 'report', '2026-11', words)));
    await assertFails(setDoc(doc(buyer, `notifications/${U1}_report_2026-10`), note(U1, U1, 'report', 'order', '2026-10', words)));
    await assertFails(setDoc(doc(buyer, `notifications/${U2}_report_2026-11`), note(U1, U2, 'report', 'report', '2026-11', words)));
  });
});

describe('App Store guideline 1.2: reports, blocks, and content staff hide', () => {
  const buyer = phoneUser, seller = phoneSeller;
  const report = (db, reporter, type, target, over = {}) => setDoc(doc(db, `reports/${reporter}_${type}_${target}`),
    { reporter, type, target, owner: U2, reason: 'fraud', at: serverTimestamp(), status: 'open', ...over });

  test('a member reports once per thing under its own name; only the reporter and staff read it', async () => {
    const a = await publish('ads', ad(U2, { company: 'two' }));
    await assertFails(report(buyer, U2, 'ad', a)); // under someone else's name
    await assertFails(setDoc(doc(buyer, `reports/${U1}_ad_other`), { reporter: U1, type: 'ad', target: a, owner: U2, reason: 'fraud',
      at: serverTimestamp(), status: 'open' })); // the id must say who and what
    await assertFails(report(buyer, U1, 'ad', a, { status: 'hidden' }));
    await assertFails(report(buyer, U1, 'ad', a, { reason: 'because' }));
    await assertFails(report(buyer, U1, 'ad', a, { note: 'x'.repeat(501) }));
    await assertFails(report(buyer, U1, 'ad', a, { owner: U1 })); // reporting oneself
    await assertFails(report(buyer, U1, 'ad', a, { extra: 1 }));
    const nobody = id('noaccount');
    await assertFails(report(as(nobody).firestore(), nobody, 'ad', a)); // no active account
    await assertSucceeds(report(buyer, U1, 'ad', a, { note: 'سعر وهمي' }));
    await assertFails(report(buyer, U1, 'ad', a)); // a second time changes nothing
    await assertSucceeds(getDoc(doc(buyer, `reports/${U1}_ad_${a}`)));
    await assertFails(getDoc(doc(seller, `reports/${U1}_ad_${a}`))); // the reported business never learns who
    await assertFails(getDocs(collection(buyer, 'reports')));
    await assertSucceeds(getDocs(query(collection(manager, 'reports'), orderBy('at', 'desc'))));
  });

  test('staff hide a reported ad and close the report only with a log entry against its owner', async () => {
    const a = await publish('ads', ad(U2, { company: 'two' }));
    await assertSucceeds(report(buyer, U1, 'ad', a));
    const r = `reports/${U1}_ad_${a}`;
    const handled = (log) => ({ status: 'hidden', handledBy: MGR, handledAt: serverTimestamp(), adminLog: log });
    // Without the log, or logged against someone else: refused.
    await assertFails(updateDoc(doc(manager, `ads/${a}`), { hidden: true }));
    await assertFails(logged(manager, MGR, 'manager', 'moderation', 'hide', U1, (b, log) =>
      b.update(doc(manager, `ads/${a}`), { hidden: true, adminLog: log })));
    // The seller cannot hide or unhide it, a member cannot close a report, staff cannot change anything else.
    await assertFails(updateDoc(doc(seller, `ads/${a}`), { hidden: false }));
    await assertFails(updateDoc(doc(buyer, r), { status: 'dismissed' }));
    await assertFails(logged(manager, MGR, 'manager', 'moderation', 'hide', U2, (b, log) =>
      b.update(doc(manager, `ads/${a}`), { hidden: true, price: 1, adminLog: log })));
    await assertSucceeds(logged(manager, MGR, 'manager', 'moderation', 'hide', U2, (b, log) => {
      b.update(doc(manager, `ads/${a}`), { hidden: true, adminLog: log });
      b.update(doc(manager, r), handled(log));
    }));
    await assertFails(logged(manager, MGR, 'manager', 'moderation', 'dismiss', U2, (b, log) =>
      b.update(doc(manager, r), { ...handled(log), status: 'dismissed' }))); // decided once
    // A hidden ad takes no new offers or price questions; the seller keeps editing its own ad.
    await assertSucceeds(updateDoc(doc(seller, `ads/${a}`), { price: 24000, priceAt: serverTimestamp() }));
    const key = doc(collection(buyer, 'negotiations')).id;
    await assertFails(offerBatch(buyer, U1, key, { adId: a }, { notify: false }));
    await assertFails(setDoc(doc(buyer, `priceRequests/${a}_${U1}`), { adId: a, sellerId: U2, buyerId: U1, parties: [U1, U2],
      buyerCompany: 'one', sellerCompany: 'two', materialId: 'yellow_corn', status: 'asked', askedAt: serverTimestamp() }));
    // Staff can put it back, logged.
    await assertSucceeds(logged(manager, MGR, 'manager', 'moderation', 'unhide', U2, (b, log) =>
      b.update(doc(manager, `ads/${a}`), { hidden: false, adminLog: log })));
    await assertSucceeds(offerBatch(buyer, U1, key, { adId: a }, { notify: false }));
  });

  test('a business blocks another: private to it, and the blocked one sends it no offers or price questions', async () => {
    const block = (db, me, other, over = {}) => setDoc(doc(db, `users/${me}/blocked/${other}`), { at: serverTimestamp(), company: 'x', ...over });
    await assertFails(block(seller, U1, U2)); // in someone else's list
    await assertFails(block(buyer, U1, U1)); // oneself
    await assertFails(block(buyer, U1, U2, { at: Timestamp.fromMillis(0) }));
    await assertFails(block(buyer, U1, U2, { extra: true }));
    await assertSucceeds(block(buyer, U1, U2));
    await assertSucceeds(getDocs(collection(buyer, `users/${U1}/blocked`)));
    await assertFails(getDocs(collection(seller, `users/${U1}/blocked`))); // nobody learns who blocked them
    await assertFails(getDoc(doc(seller, `users/${U1}/blocked/${U2}`)));
    // U1 blocked U2: U2 cannot answer U1's request, nor U1's ads (U1 has none here); U1 can still reach U2 if it wants.
    const r = await publish('requests', buyRequest(U1));
    await assertFails(offerBatch(seller, U2, doc(collection(seller, 'negotiations')).id, { requestId: r }, { notify: false }));
    // Unblocking lets offers through again.
    await assertFails(deleteDoc(doc(seller, `users/${U1}/blocked/${U2}`)));
    await assertSucceeds(deleteDoc(doc(buyer, `users/${U1}/blocked/${U2}`)));
    await assertSucceeds(offerBatch(seller, U2, doc(collection(seller, 'negotiations')).id, { requestId: r }, { notify: false }));
  });

  test('a hidden request takes no offers; only the owner suspends an account from a report', async () => {
    const r = await publish('requests', buyRequest(U1, { company: 'one' }));
    await assertSucceeds(setDoc(doc(seller, `reports/${U2}_request_${r}`),
      { reporter: U2, type: 'request', target: r, owner: U1, reason: 'spam', at: serverTimestamp(), status: 'open' }));
    await assertSucceeds(logged(manager, MGR, 'manager', 'moderation', 'hide', U1, (b, log) =>
      b.update(doc(manager, `requests/${r}`), { hidden: true, adminLog: log })));
    await assertFails(offerBatch(seller, U2, doc(collection(seller, 'negotiations')).id, { requestId: r }, { notify: false }));
    // A manager may not suspend (owner only, as before); the owner suspends and closes the report in one batch.
    const rep = `reports/${U2}_request_${r}`;
    const suspend = (db, by, role) => logged(db, by, role, 'activation', 'suspend', U1, (b, log) => {
      b.set(doc(db, `accounts/${U1}`), { accountStatus: 'suspended', statusUpdatedAt: serverTimestamp(), adminLog: log }, { merge: true });
      b.update(doc(db, rep), { status: 'suspended', handledBy: by, handledAt: serverTimestamp(), adminLog: log });
    });
    await assertFails(suspend(manager, MGR, 'manager'));
    await assertSucceeds(suspend(owner, OWNER, 'owner'));
    await env.withSecurityRulesDisabled((c) => updateDoc(doc(c.firestore(), `accounts/${U1}`), { accountStatus: 'active' }));
  });
});

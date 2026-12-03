// Security-rules tests: what an app user, the head manager, the owner, a disabled manager and a suspended
// business can and cannot do when they call Firestore / Storage directly, and the server-side form checks.
//   firebase emulators:start --only auth,firestore,storage --project feedtech-fabe2
//   cd tool && npm run test:rules
// Uses its own document ids and removes them afterwards, so it can run next to seeded emulator data.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { after, before, describe, test } from 'node:test';
import { assertFails, assertSucceeds, initializeTestEnvironment } from '@firebase/rules-unit-testing';
import {
  Timestamp, arrayUnion, collection, collectionGroup, deleteDoc, deleteField, doc, getDoc, getDocs, orderBy, query, serverTimestamp, setDoc,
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
// An app user as the app signs them in: phone 01000000901 → login name 201000000901@phone.feedtech.app.
const phoneUser = as(U1, { email: '201000000901@phone.feedtech.app' }).firestore();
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
    await put(`users/${U1}`, { company: 'one', name: 'اسم' });
    await put(`moderation/${U1}`, { papers: 'rejected', papersReason: 'old' });
    await put(`users/${U1}/private/contact`, { phone: '+201000000901' });
    await put(`users/${U2}`, { company: 'two', name: 'اسم' });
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
    const subs = { users: ['private', 'searches'], negotiations: ['steps'], orders: ['contacts'] };
    for (const col of ['users', 'moderation', 'admins', 'activity', 'subscriptions', 'ads', 'requests', 'notifications',
      'priceHistory', 'priceRequests', 'negotiations', 'orders']) {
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
    await assertFails(uploadString(ref(st, `verification/${U1}/register`), 'x'.repeat(5 * 1024 * 1024 + 1), 'raw',
      { contentType: 'application/pdf' })); // over 5 MB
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
    await assertFails(setDoc(doc(collection(suspended, 'ads')), ad(SUS, { company: id('ad') })));
    await assertSucceeds(getDocs(query(collection(suspended, 'ads'), where('sellerId', '==', SUS))));
    await assertSucceeds(setDoc(doc(collection(pending, 'ads')), ad(U2, { company: id('ad') }))); // others can
  });
});

describe('the server checks every form like the app does', () => {
  const tag = { company: id('form') }; // marks the documents for clean-up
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
  const buyer = phoneUser, seller = as(U2, { email: '201000000902@phone.feedtech.app' }).firestore();
  const soon = Timestamp.fromMillis(Date.now() + 48 * hour);
  test('sign-up: the profile and the private phone together', async () => {
    const U3 = id('new');
    const c = as(U3, { email: '201000000903@phone.feedtech.app' }).firestore();
    const b = writeBatch(c);
    b.set(doc(c, `users/${U3}`), { company: 'مصنع جديد', name: 'محمد', area: 'السادات', gov: 'المنوفية', kind: 'factory',
      role: 'buy', years: 0, about: '', materials: [], logo: null, gallery: [], createdAt: serverTimestamp() });
    b.set(doc(c, `users/${U3}/private/contact`), { phone: '+201000000903' });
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
  test('offer, counter-offer, accept, order, confirm, deliver', async () => {
    const d = doc(collection(seller, 'negotiations'));
    const step = (db, by, kind, price, qty) => [doc(collection(db, `negotiations/${d.id}/steps`)),
      { by, kind, price, qty, at: serverTimestamp() }];
    const start = writeBatch(seller);
    start.set(d, { buyerId: U1, sellerId: U2, parties: [U1, U2], buyerCompany: 'one', sellerCompany: 'two',
      materialId: 'yellow_corn', specs: '', price: 25000, qty: 50, deliveryDate: soon, payment: 'cash', place: 'السادات',
      note: '', requestId: 'r', status: 'negotiating', lastBy: U2, createdAt: serverTimestamp(), updatedAt: serverTimestamp() });
    start.set(...step(seller, U2, 'offer', 25000, 50));
    await assertSucceeds(start.commit());
    const respond = (db, by, status, kind, extra = {}) => {
      const b = writeBatch(db);
      b.update(doc(db, d.path), { status, updatedAt: serverTimestamp(), ...extra });
      b.set(...step(db, by, kind, extra.price ?? 24500, extra.qty ?? 50));
      return b.commit();
    };
    await assertFails(respond(seller, U2, 'agreed', 'accept')); // nobody accepts their own offer
    await assertSucceeds(respond(buyer, U1, 'negotiating', 'counter', { price: 24500, qty: 50, lastBy: U1 }));
    await assertSucceeds(respond(seller, U2, 'agreed', 'accept'));
    const o = doc(collection(buyer, 'orders'));
    const place = writeBatch(buyer);
    place.set(o, { negotiationId: d.id, buyerId: U1, sellerId: U2, parties: [U1, U2], buyerCompany: 'one', sellerCompany: 'two',
      materialId: 'yellow_corn', specs: '', qty: 50, price: 24500, total: 1225000, payment: 'cash', deliveryDate: soon,
      place: 'السادات', status: 'new', createdAt: serverTimestamp(), updatedAt: serverTimestamp() });
    place.update(doc(buyer, d.path), { orderId: o.id, updatedAt: serverTimestamp() });
    place.set(doc(buyer, `orders/${o.id}/contacts/${U1}`), { phone: '+201000000901' });
    await assertSucceeds(place.commit());
    const move = (db, by, status, phone) => {
      const b = writeBatch(db);
      b.update(doc(db, o.path), { status, updatedBy: by, updatedAt: serverTimestamp() });
      if (phone) b.set(doc(db, `orders/${o.id}/contacts/${by}`), { phone });
      return b.commit();
    };
    await assertFails(move(buyer, U1, 'confirmed')); // only the seller confirms
    await assertFails(updateDoc(doc(seller, o.path), { status: 'confirmed', updatedAt: serverTimestamp() })); // says who
    await assertSucceeds(move(seller, U2, 'confirmed', '+201000000902'));
    await assertSucceeds(move(buyer, U1, 'delivered'));
  });
});

test('a deleted order or negotiation reads as missing, not as an error', async () => {
  assert.equal((await assertSucceeds(getDoc(doc(user, `orders/${id('gone')}`)))).exists(), false);
  assert.equal((await assertSucceeds(getDoc(doc(user, `negotiations/${id('gone')}`)))).exists(), false);
});

describe('notifications come only from the server', () => {
  const N = id('note');
  before(() => env.withSecurityRulesDisabled((c) => setDoc(doc(c.firestore(), `notifications/${N}`),
    { to: U1, type: 'offer', title: 'عرض جديد', text: id('n'), kind: 'negotiation', target: 'x', read: false, at: Timestamp.now() })));
  test('no app user can create one, for anyone', async () => {
    await assertFails(setDoc(doc(collection(user, 'notifications')),
      { to: U2, from: U1, type: 'offer', text: 'x', kind: '', target: '', read: false, at: serverTimestamp() }));
  });
  test('the owner marks it read, changes nothing else, and others cannot see it', async () => {
    await assertFails(getDoc(doc(pending, `notifications/${N}`)));
    await assertFails(updateDoc(doc(user, `notifications/${N}`), { text: 'changed' }));
    await assertSucceeds(updateDoc(doc(user, `notifications/${N}`), { read: true }));
  });
});

test('sanity: the run ids are unique', () => assert.notEqual(U1, U2));

// Sign in with Google, end to end against the Auth and Firestore emulators with the real firestore.rules: real
// sign-ins (the Auth emulator takes a made-up Google ID token), the same writes as the app
// (lib/features/auth/data/manual_otp_service.dart, lib/features/profile/data/firebase_profile_repository.dart).
// Only ever against the emulators: `firebase emulators:start --only auth,firestore,storage`, then
// `cd tool && node --test google-flow.test.mjs`.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { after, test } from 'node:test';
import { initializeTestEnvironment } from '@firebase/rules-unit-testing';
import { initializeApp } from 'firebase/app';
import {
  GoogleAuthProvider, connectAuthEmulator, createUserWithEmailAndPassword, getAuth, linkWithCredential, signInWithCredential,
  signInWithEmailAndPassword, signOut,
} from 'firebase/auth';
import {
  Timestamp, collection, connectFirestoreEmulator, deleteDoc, doc, getDoc, getDocs, getFirestore, increment, serverTimestamp,
  setDoc, updateDoc, writeBatch,
} from 'firebase/firestore';

const run = `gf${Date.now().toString(36)}`;
const env = await initializeTestEnvironment({
  projectId: 'feedtech-prod',
  firestore: { host: '127.0.0.1', port: 8085, rules: readFileSync('../firestore.rules', 'utf8') },
});
const app = initializeApp({ projectId: 'feedtech-prod', apiKey: 'emulator-only' }, run);
const auth = getAuth(app), db = getFirestore(app);
connectAuthEmulator(auth, 'http://127.0.0.1:9099', { disableWarnings: true });
connectFirestoreEmulator(db, '127.0.0.1', 8085);

const phones = [];
const newPhone = () => {
  const p = `+2011${String(Math.floor(Math.random() * 1e8)).padStart(8, '0')}`;
  phones.push(p);
  return p;
};
const loginName = (phone) => `${phone.slice(1)}@phone.feedtech.invalid`;
/** A Google account as the Auth emulator takes it: the same `sub` is the same Google account. */
const google = (who) => GoogleAuthProvider.credential(JSON.stringify({ sub: `${who}-${run}`, email: `${who}.${run}@gmail.com`,
  email_verified: true, name: 'سارة أحمد' }));
const today = () => Math.floor((Date.now() + 7200e3) / 86400e3);
const refused = (p) => assert.rejects(p, (e) => e.code === 'permission-denied');
const admin = (f) => env.withSecurityRulesDisabled((c) => f(c.firestore()));

/** "اطلب كود التفعيل": the request and the counters, as ManualOtpService.request writes them. */
async function ask(phone) {
  const uid = auth.currentUser.uid;
  assert.equal((await getDoc(doc(db, `phoneIndex/${phone}`))).exists(), false, 'the app asks only for a free number');
  const r = doc(collection(db, 'otpRequests'));
  await writeBatch(db)
    .set(r, { phone, uid, createdAt: serverTimestamp(), status: 'pending' })
    .set(doc(db, `otpPhones/${phone}`), { last: r.id, lastAt: serverTimestamp(), day: today(), count: 1 })
    .set(doc(db, `otpAskers/${uid}`), { lastAt: serverTimestamp(), day: today(), count: 1 })
    .commit();
  return r.id;
}
/** Staff make the code in the dashboard. */
const makeCode = (rid, phone) => admin((a) => writeBatch(a)
  .set(doc(a, `otpSecrets/${rid}`), { code: '482913', phone, expiresAt: Timestamp.fromMillis(Date.now() + 30 * 60e3),
    attempts: 0, used: false, by: 'staff', at: serverTimestamp() })
  .update(doc(a, `otpRequests/${rid}`), { status: 'coded', expiresAt: Timestamp.fromMillis(Date.now() + 30 * 60e3) })
  .commit());
/** The code typed: the try, then the proof (ManualOtpService.verify). */
async function verify(rid, phone) {
  const uid = auth.currentUser.uid;
  await writeBatch(db)
    .set(doc(db, `otpAttempts/${rid}`), { code: '482913', n: increment(1), uid, at: serverTimestamp() }, { merge: true })
    .update(doc(db, `otpSecrets/${rid}`), { attempts: increment(1) })
    .commit();
  await writeBatch(db)
    .set(doc(db, `phoneVerifications/${uid}`), { phone, requestId: rid, verifiedAt: serverTimestamp() })
    .update(doc(db, `otpRequests/${rid}`), { status: 'verified', verifiedAt: serverTimestamp() })
    .update(doc(db, `otpSecrets/${rid}`), { used: true })
    .commit();
}
/** The profile's last step (FirebaseProfileRepository.create), with the name Google gave. */
const signUp = (phone) => {
  const uid = auth.currentUser.uid;
  return writeBatch(db)
    .set(doc(db, `users/${uid}`), { company: 'مصنع جوجل', name: auth.currentUser.displayName, area: 'السادات', gov: 'المنوفية',
      kinds: ['factory', 'trader'], kind: 'factory', role: 'both', years: 0, about: '', materials: [], logo: null, gallery: [],
      createdAt: serverTimestamp() })
    .set(doc(db, `users/${uid}/private/contact`), { phone })
    .set(doc(db, `phoneIndex/${phone}`), { uid, at: serverTimestamp() })
    .set(doc(db, `accounts/${uid}`), { accountStatus: 'pending', createdAt: serverTimestamp(), statusUpdatedAt: serverTimestamp() })
    .commit();
};
const uids = [];

after(async () => {
  await admin(async (a) => {
    for (const p of phones) {
      await deleteDoc(doc(a, `otpPhones/${p}`));
      await deleteDoc(doc(a, `phoneIndex/${p}`));
    }
    for (const u of uids) {
      for (const p of [`users/${u}/private/contact`, `users/${u}`, `accounts/${u}`, `phoneVerifications/${u}`, `otpAskers/${u}`]) {
        await deleteDoc(doc(a, p));
      }
    }
    for (const col of ['otpRequests', 'otpSecrets', 'otpAttempts']) {
      for (const d of (await getDocs(collection(a, col))).docs) {
        if (phones.includes(d.data().phone) || uids.includes(d.data().uid)) await deleteDoc(d.ref);
      }
    }
  });
  await signOut(auth);
  await env.cleanup();
});

test('a new Google account: nothing before its phone, then the code, the profile with Google\'s name, pending', async () => {
  const phone = newPhone();
  const { user } = await signInWithCredential(auth, google('new'));
  uids.push(user.uid);
  assert.equal(user.email, `new.${run}@gmail.com`, 'no login name: the phone step comes first');
  assert.deepEqual(user.providerData.map((p) => p.providerId), ['google.com']);
  await refused(signUp(phone));
  await refused(setDoc(doc(db, `phoneVerifications/${user.uid}`), { phone, requestId: 'x', verifiedAt: serverTimestamp() }));

  const rid = await ask(phone);
  await makeCode(rid, phone);
  await verify(rid, phone);
  await signUp(phone);
  const me = (await getDoc(doc(db, `users/${user.uid}`))).data();
  assert.equal(me.name, 'سارة أحمد');
  assert.deepEqual(me.kinds, ['factory', 'trader']);
  assert.equal((await getDoc(doc(db, `accounts/${user.uid}`))).data().accountStatus, 'pending');
  await refused(getDocs(collection(db, 'ads')), 'the market waits for activation');
  await signOut(auth);
});

test('a number that already has an account: Google joins that account, never a second one', async () => {
  const phone = newPhone();
  // The phone's own account, signed up with phone + password before.
  const owner = (await createUserWithEmailAndPassword(auth, loginName(phone), 'feed1234')).user;
  uids.push(owner.uid);
  await admin(async (a) => {
    await setDoc(doc(a, `phoneVerifications/${owner.uid}`), { phone, requestId: 'r', verifiedAt: Timestamp.now() });
    await setDoc(doc(a, `phoneIndex/${phone}`), { uid: owner.uid, at: Timestamp.now() });
    await setDoc(doc(a, `users/${owner.uid}`), { company: 'شركة الرقم', name: 'صاحب الرقم' });
  });
  await signOut(auth);

  const cred = google('linker');
  const fresh = (await signInWithCredential(auth, cred)).user;
  assert.equal((await getDoc(doc(db, `phoneIndex/${phone}`))).exists(), true, 'the app sees the number is taken');
  await refused(setDoc(doc(db, `phoneIndex/${phone}`), { uid: fresh.uid, at: serverTimestamp() }));

  // moveTo: the fresh sign-in has nothing yet and is deleted, the phone's password signs in, Google is linked.
  await fresh.delete();
  const back = (await signInWithEmailAndPassword(auth, loginName(phone), 'feed1234')).user;
  await linkWithCredential(back, cred);
  assert.deepEqual(back.providerData.map((p) => p.providerId).sort(), ['google.com', 'password']);
  await signOut(auth);

  // Google now opens the phone's account, with its login name, so the rules know its phone.
  const again = (await signInWithCredential(auth, cred)).user;
  assert.equal(again.uid, owner.uid);
  assert.equal(again.email, loginName(phone));
  const token = await again.getIdTokenResult();
  assert.equal(token.signInProvider, 'google.com');
  await updateDoc(doc(db, `users/${owner.uid}`), { about: 'دخلت بجوجل' });
  await signOut(auth);
});

test('closed half-way: Google opens the same account at the phone step, still blocked, and finishes', async () => {
  const phone = newPhone();
  const first = (await signInWithCredential(auth, google('resume'))).user;
  uids.push(first.uid);
  const rid = await ask(phone);
  await signOut(auth); // the app is closed before the code arrives

  const back = (await signInWithCredential(auth, google('resume'))).user;
  assert.equal(back.uid, first.uid, 'the same account');
  assert.equal((await getDoc(doc(db, `phoneVerifications/${back.uid}`))).exists(), false, 'PhoneGate: the phone step again');
  await refused(signUp(phone));
  await makeCode(rid, phone);
  await verify(rid, phone);
  await signUp(phone);
  assert.equal((await getDoc(doc(db, `users/${back.uid}/private/contact`))).data().phone, phone);
});

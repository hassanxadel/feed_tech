// The App Store reviewer's account in feedtech-prod (docs/APP_STORE.md, "App Review"): an active, verified business
// that signs in with a phone number and a password, with one ad and one buy request of its own.
// Not demo data: no isTestData tag and not a demo uid, so cleanup-demo-data.mjs never removes it (demo.test.mjs checks).
//
//   node reviewer-account.mjs                    only prints what it would write
//   node reviewer-account.mjs --apply            creates it (needs a password) or renews it: a year from today, and its
//                                                ad listed for 24 hours again. Run it on the day you submit for review.
//   REVIEWER_PASSWORD='...'                      the password to set (or --password ...): 8+ characters, letters and digits
//   --phone 01xxxxxxxxx                          another number (default 01000009090)
//   --emulator                                   the local emulators. Key and project: top of demo-admin.mjs
import { auth, db, fail, flag, opt, where } from './demo-admin.mjs';
import { e164, loginName, uids } from './demo-data.mjs';
import { DAY, govOf, now } from './market.mjs';

const UID = 'app-review';
const phone = opt('phone') ?? '01000009090', APPLY = flag('apply');
const password = opt('password') ?? process.env.REVIEWER_PASSWORD;
if (uids.includes(UID)) fail(`${UID} is a demo account id: the demo cleanup would delete it.`);
if (!/^01[0125][0-9]{8}$/.test(phone)) fail(`${phone} is not an Egyptian mobile number (01xxxxxxxxx).`);
// The app's own rule (Validate.strongPassword in lib/core/utils/validators.dart).
if (password !== undefined && !(password.length >= 8 && /[A-Za-z]/.test(password) && /[0-9]/.test(password))) {
  fail('The password needs 8 characters or more, with letters and digits.');
}

// One account per phone: this number must be free, or already ours.
const login = await auth.getUserByEmail(loginName(phone)).catch(() => null);
if (login && login.uid !== UID) fail(`${phone} already signs in to another account (${login.uid}). Choose another --phone.`);
const index = await db.doc(`phoneIndex/${e164(phone)}`).get();
if (index.exists && index.get('uid') !== UID) fail(`${phone} already belongs to another account (${index.get('uid')}). Choose another --phone.`);
const mine = await auth.getUser(UID).catch(() => null);
if (!mine && !password) fail('The account does not exist yet: set REVIEWER_PASSWORD (or pass --password) to create it.');
// The account's own number changed: free the old one.
const was0 = (await db.doc(`users/${UID}/private/contact`).get()).get('phone');
const old = was0 && was0 !== e164(phone) && (await db.doc(`phoneIndex/${was0}`).get()).get('uid') === UID ? was0 : null;

const area = 'السادات', gov = govOf(area), company = 'FeedTech App Review';
const was = await db.doc(`users/${UID}`).get();
const docs = {
  [`users/${UID}`]: {
    company, name: 'App Review', area, gov, kind: 'trader', role: 'both', years: 5, gallery: [],
    about: 'حساب تجريبي لفريق مراجعة متجر آبل (App Store review). إعلاناته وطلباته للتجربة فقط: لا تتعامل عليها.',
    materials: ['yellow_corn', 'soybean_meal_46', 'wheat_115'],
    createdAt: was.get('createdAt') ?? now, verified: true, verifiedAt: was.get('verifiedAt') ?? now,
  },
  [`users/${UID}/private/contact`]: { phone: e164(phone) },
  [`phoneIndex/${e164(phone)}`]: { uid: UID, at: index.get('at') ?? now },
  // Active for a year, as if staff had activated it (the daily job ends it only after expiresAt).
  [`accounts/${UID}`]: { accountStatus: 'active', createdAt: was.get('createdAt') ?? now, activatedAt: now, activatedBy: 'app-review',
    expiresAt: new Date(now.getTime() + 365 * DAY), statusUpdatedAt: now },
  [`ads/${UID}-corn`]: {
    sellerId: UID, company, sellerLogo: null, area, gov, materialId: 'yellow_corn', origin: 'برازيلي',
    specs: 'رطوبة 14% كحد أقصى، نسبة كسر قليلة', packaging: 'bulk', qty: 50, minOrder: 10, hidePrice: false, price: 14100,
    payments: ['cash', 'transfer'], deliveryDays: 0, photos: [], notes: 'إعلان تجريبي لمراجعة متجر آبل: لا تتعامل عليه.',
    active: true, priceAt: now, publishedAt: now, expiresAt: new Date(now.getTime() + DAY), createdAt: now,
  },
  [`requests/${UID}-wheat`]: {
    buyerId: UID, company, area, gov, materialId: 'wheat_115', origin: 'روسي', qty: 30, specs: '', packaging: null, budget: 16300,
    deliveryDate: new Date(now.getFullYear(), now.getMonth(), now.getDate() + 7), payment: 'cash',
    notes: 'طلب تجريبي لمراجعة متجر آبل: لا ترسل عليه عرضاً.', open: true, createdAt: now,
  },
};

console.log(`\nProject: ${where}\nReviewer account ${UID}: ${mine ? 'exists' : 'new'}, phone ${phone}${password ? ', new password' : ''}`);
Object.keys(docs).forEach((p) => console.log(`  ${p}`));
if (old) console.log(`  phoneIndex/${old} (the old number, freed)`);
if (!APPLY) { console.log('\nNothing written. Run again with --apply to write it.\n'); process.exit(0); }

const user = { email: loginName(phone), displayName: 'App Review', disabled: false, ...(password ? { password } : {}) };
if (mine) await auth.updateUser(UID, user); else await auth.createUser({ uid: UID, ...user });
// The proved-phone claim the rules ask of an account (firestore.rules, phoneVerified()), next to any it has.
await auth.setCustomUserClaims(UID, { ...(mine?.customClaims ?? {}), phoneVerified: true });
const batch = db.batch();
for (const [p, d] of Object.entries(docs)) batch.set(db.doc(p), d);
if (old) batch.delete(db.doc(`phoneIndex/${old}`));
await batch.commit();
console.log(`\n✓ Done. Sign in with phone ${phone} and ${password ? 'the password you set' : 'the same password'}.`
  + ' Active until ' + docs[`accounts/${UID}`].expiresAt.toISOString().slice(0, 10) + '. The ad runs 24 hours.\n');
process.exit(0);

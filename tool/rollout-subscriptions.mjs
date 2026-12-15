// One time, when WhatsApp codes and the monthly subscription go live. Three steps, each safe to run again:
//   1. every phone account made before WhatsApp codes gets the phoneVerified claim: the new firestore.rules refuse
//      profile writes without it (the backend gives it to new accounts)
//   2. every active business with no end date gets one free month (expiresAt = today + 1 month), then pays like
//      everyone else; demo accounts (isTestData) keep no end date
//   3. config/subscription, the plan, is created if missing (the owner edits it later in the dashboard)
//   4. every phone account gets its phoneIndex/{+20…} entry: with codes sent by hand (docs/MANUAL_OTP.md) the rules
//      refuse a second account for a number listed there (new accounts write their own)
//
// Order: run it BEFORE deploying the new firestore.rules (docs/PRODUCTION.md). A signed-in phone picks up the
// claim at its next token refresh (within the hour), or at once after signing in again.
// Live project: same service-account key as tool/admins.mjs (see the top of that file), then in PowerShell:
//   cd tool
//   node rollout-subscriptions.mjs                          lists what it would do, writes nothing
//   node rollout-subscriptions.mjs --apply --support 01XXXXXXXXX
// --support  the customer-service WhatsApp number in the plan (optional; without it messages say "reply here")
// --emulator  the local emulators   --project <id>  default: the project in lib/firebase_options.dart
import { pathToFileURL } from 'node:url';
import { FieldValue, Timestamp } from 'firebase-admin/firestore';
import { plusMonths } from '../backend/src/util.mjs';

const PHONE_LOGIN = /^\d+@phone\.feedtech\.invalid$/;

export const defaultPlan = (supportPhone = '') => ({
  planName: 'اشتراك فيد تك الشهري',
  price: 1800,
  currency: 'EGP',
  months: 1,
  features: [
    'نشر إعلانات بلا حدود في السوق',
    'طلبات الشراء وطلبات الأسعار',
    'المطابقة الذكية بين المشترين والبائعين',
    'التفاوض (عرض، عرض مقابل، قبول) وإدارة الطلبيات كاملة',
    'بطاقة تواصل المشتري أو البائع (اتصال وواتساب) بعد التأكيد',
    'تحليل الأسعار بالمتوسط اليومي وتاريخ الأسعار',
    'البحث المحفوظ والتنبيهات الفورية',
    'شارة الشركة الموثّقة',
  ],
  instapayUrl: 'https://ipn.eg/S/hassanxadel48/instapay/7omJnS',
  instapayHandle: 'hassanxadel48@instapay',
  headerImage: 'https://feedtech-prod.web.app/wa/plan.png',
  supportPhone,
  supportEmail: '',
});

/** Step 1. Returns the uids it gave (or would give) the claim. */
export async function verifyPhones(auth, { apply = false, log = console.log } = {}) {
  const done = [];
  let page;
  do {
    page = await auth.listUsers(1000, page?.pageToken);
    for (const u of page.users) {
      if (!PHONE_LOGIN.test(u.email ?? '') || u.customClaims?.phoneVerified === true) continue;
      done.push(u.uid);
      if (apply) await auth.setCustomUserClaims(u.uid, { ...(u.customClaims ?? {}), phoneVerified: true });
    }
  } while (page.pageToken);
  log(`1. phoneVerified claim: ${done.length} phone accounts.`);
  return done;
}

/** Step 2. Returns the uids that get (or would get) the free month. */
export async function freeMonth(db, { apply = false, now = new Date(), log = console.log } = {}) {
  const active = await db.collection('accounts').where('accountStatus', '==', 'active').get();
  const open = active.docs.filter((a) => a.get('expiresAt') == null);
  const users = open.length ? await db.getAll(...open.map((a) => db.doc(`users/${a.id}`))) : [];
  const until = plusMonths(now, 1);
  const todo = open.filter((a, i) => users[i].get('isTestData') !== true);
  log(`2. one free month, until ${until.toISOString().slice(0, 10)}: ${todo.length} businesses`
    + ` (${open.length - todo.length} demo accounts left without an end).`);
  for (let i = 0; i < todo.length; i += 400) {
    const b = db.batch();
    for (const a of todo.slice(i, i + 400)) {
      b.update(a.ref, { expiresAt: Timestamp.fromDate(until), statusUpdatedAt: FieldValue.serverTimestamp() });
    }
    if (apply) await b.commit();
  }
  return todo.map((a) => a.id);
}

/** Step 3. True when the plan was (or would be) created. */
export async function seedPlan(db, { apply = false, supportPhone = '', log = console.log } = {}) {
  const ref = db.doc('config/subscription');
  if ((await ref.get()).exists) {
    log('3. config/subscription exists: left as it is.');
    return false;
  }
  log(`3. config/subscription: created with 1,800 EGP / month${supportPhone ? `, support ${supportPhone}` : ''}.`);
  if (apply) await ref.set({ ...defaultPlan(supportPhone), updatedAt: FieldValue.serverTimestamp() });
  return true;
}

/** Step 4. Returns the phones that get (or would get) their entry. */
export async function indexPhones(auth, db, { apply = false, log = console.log } = {}) {
  const all = [];
  let page;
  do {
    page = await auth.listUsers(1000, page?.pageToken);
    for (const u of page.users) if (PHONE_LOGIN.test(u.email ?? '')) all.push({ phone: `+${u.email.split('@')[0]}`, uid: u.uid });
  } while (page.pageToken);
  const refs = all.map((p) => db.doc(`phoneIndex/${p.phone}`));
  const have = refs.length ? await db.getAll(...refs) : [];
  const todo = all.filter((_, i) => !have[i].exists);
  log(`4. phoneIndex: ${todo.length} phone accounts (${all.length - todo.length} already listed).`);
  for (let i = 0; apply && i < todo.length; i += 400) {
    const b = db.batch();
    for (const p of todo.slice(i, i + 400)) b.create(db.doc(`phoneIndex/${p.phone}`), { uid: p.uid, at: FieldValue.serverTimestamp() });
    await b.commit();
  }
  return todo.map((p) => p.phone);
}

if (import.meta.url === pathToFileURL(process.argv[1]).href) {
  const { connect, fail, flag, opt } = await import('./admin-connect.mjs');
  const support = opt('support') ?? '';
  if (support && !/^01[0125]\d{8}$/.test(support)) fail('--support needs an Egyptian mobile: 11 digits that start with 01.');
  const { db, auth, project } = connect();
  const apply = flag('apply');
  console.log(`\n${project}:`);
  await verifyPhones(auth, { apply });
  await freeMonth(db, { apply });
  await seedPlan(db, { apply, supportPhone: support ? `+2${support}` : '' });
  await indexPhones(auth, db, { apply });
  console.log(apply ? '\n✓ Done.\n' : '\nNothing written. Run again with --apply to write it.\n');
  process.exit(0);
}

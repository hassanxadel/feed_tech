// Fills Firestore with realistic Egyptian demo data: the 20-product catalogue, sellers and factories,
// ads published today with 30 days of price history, requests, negotiations, orders, price requests,
// notifications and the home banners. For the admin dashboard: a year of sign-ups and market history,
// subscriptions, businesses waiting for verification (with sample papers on the Storage emulator), past
// decisions in the activity log, and the monthly fee (settings/app).
//
//   cd tool && npm install && node seed.mjs              (the live project)
//   cd tool && node seed.mjs --emulator                 (local emulators: firebase emulators:start)
//   cd tool && node seed.mjs --prod                     (PRODUCTION: only the catalogue and home banners,
//                                                        no demo data; see docs/PRODUCTION.md)
//
// Live project: first create both test accounts in the app (phone 01000000001 = buyer, 01000000002 =
// seller, PIN 123456) and finish sign-up. The emulator run creates them itself.
//
// Emulator only: also creates two dashboard accounts (tool/admins.mjs), test passwords below (EMU_STAFF).
//
// Only demo data is replaced (the seller_/buyer_/member_ companies and the two test accounts, and everything
// between them, plus subscriptions and log entries written by this script). Real users' profiles, ads, requests and deals are kept and moved to the new product ids.
//
// How it writes without an admin key: it signs in anonymously, opens a temporary rule that lets only that
// sign-in read/write, writes the data, and ALWAYS restores firestore.rules.
import { execFileSync, execSync } from 'node:child_process';
import { readFileSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { initializeApp } from 'firebase/app';
import {
  connectAuthEmulator, createUserWithEmailAndPassword, getAuth, signInAnonymously, signInWithEmailAndPassword, signOut,
} from 'firebase/auth';
import {
  Timestamp, collection, connectFirestoreEmulator, doc, getDoc, getDocs, getFirestore, setDoc, writeBatch,
} from 'firebase/firestore';

const here = dirname(fileURLToPath(import.meta.url));
const root = join(here, '..');
const EMU = process.argv.includes('--emulator');
const PROD = process.argv.includes('--prod');
const BUYER_PHONE = '+201000000001';
const SELLER_PHONE = '+201000000002';
const TEST_PIN = '123456';
const loginName = (e164) => `${e164.slice(1)}@phone.feedtech.invalid`;
// Dashboard accounts on the local emulators only (never the live project). The owner skips the first-login
// password change; the manager gets it, to test that screen.
const EMU_STAFF = [
  { role: 'owner', email: 'owner@feedtech.test', name: 'سامي فؤاد', password: 'Owner-Test-2026!', keep: true },
  { role: 'manager', email: 'manager@feedtech.test', name: 'منى رشدي', password: 'Manager-Temp-2026!', keep: false },
];
const FEE = 1800; // the monthly subscription fee (EGP) until the owner changes it in the dashboard

// ── Firebase (web config read from lib/firebase_options.dart, or firebase_options_prod.dart) ──
if (PROD && EMU) throw new Error('Use --prod or --emulator, not both.');
const opts = readFileSync(join(root, PROD ? 'lib/firebase_options_prod.dart' : 'lib/firebase_options.dart'), 'utf8');
if (!opts.includes('FirebaseOptions web')) {
  throw new Error('lib/firebase_options_prod.dart is still the placeholder. Run flutterfire configure first (docs/PRODUCTION.md).');
}
const web = opts.slice(opts.indexOf('FirebaseOptions web'));
const val = (k) => web.match(new RegExp(`${k}: '([^']+)'`))[1];
const PROJECT = val('projectId');
const BUCKET = val('storageBucket');
const app = initializeApp({ apiKey: val('apiKey'), appId: val('appId'), projectId: val('projectId'), authDomain: val('authDomain') });
const db = getFirestore(app);
const auth = getAuth(app);
if (EMU) {
  connectAuthEmulator(auth, 'http://127.0.0.1:9099', { disableWarnings: true });
  connectFirestoreEmulator(db, '127.0.0.1', 8085);
}

/** Puts rules in place: a temporary file on the emulator / live project, or firestore.rules when null. */
async function useRules(content) {
  if (EMU) {
    const res = await fetch(`http://127.0.0.1:8085/emulator/v1/projects/${PROJECT}:securityRules`, {
      method: 'PUT',
      body: JSON.stringify({ rules: { files: [{ name: 'firestore.rules', content: content ?? readFileSync(join(root, 'firestore.rules'), 'utf8') }] } }),
    });
    if (!res.ok) throw new Error(`emulator rules: ${res.status} ${await res.text()}`);
    return;
  }
  if (content) {
    writeFileSync(join(here, 'seed.rules'), content);
    writeFileSync(join(here, 'firebase.seed.json'), JSON.stringify({ firestore: { rules: 'seed.rules' } }));
  }
  execSync(`firebase deploy --only firestore:rules --project ${PROJECT}${content ? ` --config "${join(here, 'firebase.seed.json')}"` : ''}`,
    { cwd: root, stdio: 'inherit' });
}

// ── Places: read from the app's own list so there is one source ─────────────
const placesSrc = readFileSync(join(root, 'lib/core/constants/egypt_places.dart'), 'utf8');
const places = {};
for (const m of placesSrc.matchAll(/'([^']+)':\s*\[([^\]]*)\]/g)) places[m[1]] = [...m[2].matchAll(/'([^']+)'/g)].map((x) => x[1]);
const govOf = (city) => places[city] ? city : (Object.entries(places).find(([, c]) => c.includes(city))?.[0] ?? '');

// ── Deterministic randomness, dates ─────────────────────────────────────────
let seed = 20261130;
const rand = () => { seed |= 0; seed = (seed + 0x6d2b79f5) | 0; let t = Math.imul(seed ^ (seed >>> 15), 1 | seed); t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t; return ((t ^ (t >>> 14)) >>> 0) / 4294967296; };
const pick = (a) => a[Math.floor(rand() * a.length)];
const now = new Date();
const dayStart = (d) => new Date(now.getFullYear(), now.getMonth(), now.getDate() - d);
const daysAhead = (d) => new Date(now.getFullYear(), now.getMonth(), now.getDate() + d);
const hoursAgo = (h) => new Date(now.getTime() - h * 3600e3);
const ts = (d) => Timestamp.fromDate(d);
const dayKey = (d) => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
const r50 = (x) => Math.round(x / 50) * 50;
const money = (x) => x.toLocaleString('en');
const DAY = 24 * 3600e3;
/** [d] plus [n] calendar months, keeping the day inside the month (as lib/admin/stats.dart). */
const plusMonths = (d, n) => {
  const f = new Date(d.getFullYear(), d.getMonth() + n, 1);
  const last = new Date(f.getFullYear(), f.getMonth() + 1, 0).getDate();
  return new Date(f.getFullYear(), f.getMonth(), Math.min(d.getDate(), last), d.getHours(), d.getMinutes());
};

// ── Catalogue: the product is the grade; prices are mid-November 2026 references per origin/type ──
// packaging: how it is usually sold (صب أرضه = bulk, معبأ أرضه = bagged, معبأ واصل = delivered).
const products = [
  ['yellow_corn', 'ذرة صفراء', 'corn', { 'أرجنتيني': 14100, 'برازيلي': 14100, 'أوكراني': 13600, 'أمريكي': 13900 }, 'bulk'],
  ['corn_flakes', 'كورن فليك', 'corn', { 'ذرة أرجنتيني': 15600 }, 'bulk'],
  ['soybeans', 'بذرة الصويا', 'soy', { 'أمريكي': 26500 }, 'bulk'],
  ['soybean_meal_44', 'كسب صويا 44%', 'meal', { 'محلي': 24200 }, 'bulk'],
  ['soybean_meal_46', 'كسب صويا 46%', 'meal', { 'محلي': 25200 }, 'bulk'],
  ['soybean_meal_47', 'كسب صويا 47%', 'meal', { 'مستورد': 25200 }, 'bulk'],
  ['full_fat_soy', 'صويا فول فات', 'soy', { 'بذرة مستوردة': 27800, 'بذرة محلية': 27300 }, 'bagged'],
  ['high_fat_soy_43', 'صويا هاي فات 43%', 'soy', { 'بذرة مستوردة': 26800, 'بذرة محلية': 26300 }, 'bagged'],
  ['wheat_115', 'قمح 11.5%', 'wheat', { 'أوكراني': 16200, 'روسي': 16300 }, 'bulk'],
  ['wheat_125', 'قمح 12.5%', 'wheat', { 'أوكراني': 16400, 'روسي': 16500 }, 'bulk'],
  ['sunflower_meal_36', 'كسب عباد 36%', 'meal', { 'مستورد': 20000 }, 'bagged'],
  ['ddgs', 'دي دي جي (DDGS)', 'meal', { 'أمريكي': 17500 }, 'bagged'],
  ['bran', 'ردة', 'bran', { 'محلي': 13000 }, 'delivered'],
  ['gluten', 'جلوتين', 'meal', { 'محلي': 42500, 'مستورد': 44000 }, 'bagged'],
  ['flour', 'دقيق', 'flour', { '24': 19700, '27': 20100 }, 'delivered'],
  ['soybean_oil', 'زيت صويا', 'oil', { 'خام': 76000, 'منزوع': 77000, 'مكرر': 82000 }, 'bulk'],
  ['glutofeed', 'جلوتوفيد', 'meal', { 'محلي': 15200 }, 'bagged'],
  ['olein_oil', 'زيت أولين', 'oil', { 'RBD': 70000 }, 'bulk'],
  ['corn_oil', 'زيت ذرة', 'oil', { 'مكرر': 90000 }, 'bulk'],
  ['sunflower_oil', 'زيت عباد', 'oil', { 'مكرر': 98000 }, 'bulk'],
].map(([id, name, icon, refs, packaging], i) => ({ id, name, icon, refs, packaging, order: i + 1, origins: Object.keys(refs) }));
const P = Object.fromEntries(products.map((p) => [p.id, p]));

// Old product ids (before this catalogue) → new ones, for real users' data.
const migrateId = (id, specs) => id === 'soybean_meal'
  ? ({ 44: 'soybean_meal_44', 48: 'soybean_meal_47' }[specs?.protein] ?? 'soybean_meal_46')
  : id;

// Prices were ~2.5% higher a month ago and have eased since (the 14 Nov bulletin shows −200 on most).
const trend = {};
for (const p of products) {
  const f = [];
  f[29] = 1.025 + (rand() - 0.5) * 0.01;
  for (let d = 28; d >= 0; d--) f[d] = f[d + 1] - 0.025 / 29 + (rand() - 0.5) * 0.006;
  trend[p.id] = f.map((x) => x / f[0]);
}

// ── Companies ───────────────────────────────────────────────────────────────
const owners = ['محمد السيد', 'أحمد عبد الرحمن', 'محمود فتحي', 'حسن إبراهيم', 'خالد منصور', 'مصطفى عادل', 'عمرو سعيد',
  'إبراهيم الشافعي', 'طارق عبد العزيز', 'سامح نبيل', 'وليد حمدي', 'ياسر جمال', 'هشام رشاد', 'علي عبد الله', 'كريم صلاح'];
const sellers = [
  ['النيل للحبوب والأعلاف', 'السادات', ['yellow_corn', 'wheat_115', 'bran']],
  ['الشرق لتجارة الحبوب', 'العاشر من رمضان', ['yellow_corn', 'corn_flakes', 'wheat_125']],
  ['المتحدة للزيوت والأكساب', 'برج العرب', ['soybean_oil', 'soybean_meal_46', 'sunflower_oil']],
  ['الأهرام للخامات', '6 أكتوبر', ['soybean_meal_44', 'gluten', 'glutofeed']],
  ['الوادي الأخضر للتجارة', 'العبور', ['yellow_corn', 'ddgs', 'sunflower_meal_36']],
  ['السلام للأعلاف والحبوب', 'السادات', ['soybean_meal_46', 'full_fat_soy', 'bran']],
  ['الإسكندرية للصويا', 'برج العرب', ['soybeans', 'soybean_meal_47', 'high_fat_soy_43']],
  ['المصرية لتجارة الذرة', 'العاشر من رمضان', ['yellow_corn', 'corn_flakes', 'corn_oil']],
  ['الفجر للخامات الزراعية', '6 أكتوبر', ['bran', 'flour', 'wheat_115']],
  ['الرواد للاستيراد والتصدير', 'العبور', ['soybeans', 'olein_oil', 'ddgs']],
  ['الخير للحبوب', 'السادات', ['yellow_corn', 'wheat_125', 'flour']],
  ['الصفوة لكسب الصويا', 'برج العرب', ['soybean_meal_44', 'soybean_meal_46', 'soybean_meal_47']],
  ['العربي للتجارة والتوريدات', 'العاشر من رمضان', ['sunflower_meal_36', 'gluten', 'soybean_oil']],
  ['البركة للخامات', 'العبور', ['glutofeed', 'bran', 'full_fat_soy']],
  ['المستقبل للأعلاف', '6 أكتوبر', ['high_fat_soy_43', 'flour', 'corn_oil']],
  ['الحرمين للحبوب', 'السادات', ['wheat_115', 'wheat_125', 'yellow_corn']],
  ['الجوهرة للاستيراد', 'برج العرب', ['olein_oil', 'sunflower_oil', 'soybean_oil']],
  ['الريادة لتجارة الذرة', 'العبور', ['yellow_corn', 'corn_flakes', 'ddgs']],
].map(([company, area, sells], i) => {
  const kind = company.includes('تجارة') ? 'trader' : 'supplier'; // traders buy and sell
  return { id: `seller_${String(i + 1).padStart(2, '0')}`, company, area, gov: govOf(area), kind, role: kind === 'trader' ? 'both' : 'sell',
    verified: i % 2 === 0, phone: `+2010000001${String(i + 10)}`, sells };
});
const buyers = [
  ['مصنع الريف للأعلاف', 'السادات'], ['مصنع الفيروز للأعلاف', 'العاشر من رمضان'], ['مصنع الأمل لأعلاف الدواجن', 'العبور'],
  ['مصنع الصقر للأعلاف', '6 أكتوبر'], ['مصنع البحيرة للأعلاف', 'برج العرب'], ['مصنع الشروق للأعلاف', 'قويسنا'],
  ['مصنع الندى لأعلاف المواشي', 'بلبيس'], ['مصنع الواحة للأعلاف', 'الشيخ زايد'], ['مصنع الحصاد للأعلاف', 'بنها'],
  ['مصنع الضحى للأعلاف السمكية', 'كفر الشيخ'],
].map(([company, area], i) => ({ id: `buyer_${String(i + 1).padStart(2, '0')}`, company, area, gov: govOf(area), kind: 'factory', role: 'buy',
  verified: i % 3 === 0, phone: `+2010000002${String(i + 10)}` }));

// Businesses that signed up without trading yet: they fill the sign-up and governorate numbers.
const memberNames = ['الهدى', 'النصر', 'الأمانة', 'الربيع', 'الفتح', 'الشفاء', 'اليسر', 'الإخلاص', 'الصفا', 'المروة',
  'التقوى', 'الرحمة', 'النجاح', 'الإيمان', 'السعادة', 'الوفاء', 'الكرامة', 'الأمل الجديد', 'الريان', 'المنار'];
const members = Object.entries(places).filter(([, cities]) => cities.length).slice(0, memberNames.length).map(([gov, cities], i) => {
  const kind = ['factory', 'factory', 'trader', 'supplier'][i % 4];
  const company = kind === 'factory' ? `مصنع ${memberNames[i]} للأعلاف` : kind === 'trader' ? `${memberNames[i]} لتجارة الحبوب` : `${memberNames[i]} للتوريدات`;
  return { id: `member_${String(i + 1).padStart(2, '0')}`, company, area: cities[0], gov, kind,
    role: { factory: 'buy', trader: 'both', supplier: 'sell' }[kind], phone: `+2010000003${String(i + 10)}` };
});

// Papers: who is waiting in the dashboard queue, who was refused (and why); [days ago, file variant].
const papersPlan = {
  seller_02: ['sent', 0.1, 'sideways'], seller_06: ['sent', 1], buyer_02: ['sent', 3], buyer_05: ['sent', 5], member_03: ['sent', 9],
  seller_04: ['rejected', 12, null, 'صورة المستند غير واضحة'], buyer_03: ['rejected', 20, null, 'المستند منتهي الصلاحية'],
};

// ── Writer ──────────────────────────────────────────────────────────────────
const ops = [];
const papersOnFile = []; // businesses whose papers get sample files
const put = (path, data) => ops.push([path, data]);
const newId = (col) => doc(collection(db, col)).id;

async function commitAll(list) {
  for (let i = 0; i < list.length; i += 400) {
    const b = writeBatch(db);
    for (const [p, d] of list.slice(i, i + 400)) d === null ? b.delete(doc(db, p)) : b.set(doc(db, p), d);
    await b.commit();
    process.stdout.write(`  ${Math.min(i + 400, list.length)}/${list.length}\r`);
  }
  console.log();
}

/** Deletes demo data and moves real users' data to the new catalogue. [demo] = demo user ids. */
async function cleanUp(demo) {
  const isDemo = (id) => demo.has(id);
  const del = [], fix = [];
  const each = async (col, fn) => { for (const d of (await getDocs(collection(db, col))).docs) await fn(d); };
  const sub = async (ref, name) => (await getDocs(collection(ref, name))).docs.map((x) => x.ref.path);
  // Old demo collections and derived data are rebuilt from scratch.
  for (const col of ['listings', 'rfqs', 'deals', 'dailyPrices', 'prices', 'materials', 'banners', '_seed']) {
    await each(col, async (d) => { for (const s of ['offers', 'quotes']) del.push(...await sub(d.ref, s)); del.push(d.ref.path); });
  }
  await each('users', async (d) => {
    if (/^(seller|buyer|member)_/.test(d.id) || isDemo(d.id)) del.push(`moderation/${d.id}`); // rewritten below
    if (/^(seller|buyer|member)_/.test(d.id)) { del.push(...await sub(d.ref, 'private'), d.ref.path); return; }
    if (isDemo(d.id)) return; // the test accounts are rewritten
    // The papers status and staff reasons moved from the public profile to the private moderation/{uid}.
    const { papers, papersAt, papersReason, suspendReason, ...u } = d.data();
    const review = Object.fromEntries(Object.entries({ papers, papersAt, papersReason, suspendReason }).filter(([, v]) => v !== undefined));
    if (Object.keys(review).length) fix.push([`moderation/${d.id}`, review]);
    fix.push([d.ref.path, { ...u, gov: u.gov ?? govOf(u.area ?? ''), materials: [...new Set((u.materials ?? []).map((m) => migrateId(m)))] }]);
  });
  await each('ads', async (d) => {
    const a = d.data();
    if (isDemo(a.sellerId)) return del.push(d.ref.path);
    fix.push([d.ref.path, { ...a, materialId: migrateId(a.materialId, a.specs), gov: a.gov ?? govOf(a.area ?? '') }]);
  });
  await each('priceHistory', async (d) => {
    const h = d.data();
    if (isDemo(h.sellerId)) return del.push(d.ref.path);
    if (h.materialId === 'soybean_meal') fix.push([d.ref.path, { ...h, materialId: 'soybean_meal_46' }]);
  });
  await each('requests', async (d) => {
    const r = d.data();
    if (isDemo(r.buyerId)) return del.push(d.ref.path);
    fix.push([d.ref.path, { ...r, materialId: migrateId(r.materialId, r.specs), gov: r.gov ?? govOf(r.area ?? '') }]);
  });
  for (const [col, kids] of [['negotiations', 'steps'], ['orders', 'contacts'], ['priceRequests', null]]) {
    await each(col, async (d) => {
      const x = d.data();
      if ((x.parties ?? []).every(isDemo)) { if (kids) del.push(...await sub(d.ref, kids)); return del.push(d.ref.path); }
      if (x.materialId) fix.push([d.ref.path, { ...x, materialId: migrateId(x.materialId, x.specs) }]);
    });
  }
  await each('notifications', async (d) => { if (isDemo(d.data().to)) del.push(d.ref.path); });
  // Dashboard demo data written by this script (real staff actions in the log are kept).
  await each('subscriptions', async (d) => { if (d.data().createdBy === 'seed') del.push(d.ref.path); });
  await each('activity', async (d) => { if (d.data().by === 'seed') del.push(d.ref.path); });
  console.log(`  deleting ${del.length} demo documents, updating ${fix.length} real ones`);
  await commitAll([...del.map((p) => [p, null]), ...fix]);
}

// ── Data ────────────────────────────────────────────────────────────────────
/** What every project needs, the production one included: the products and our own home banners. */
function catalogue() {
  for (const p of products) put(`materials/${p.id}`, { name: p.name, icon: p.icon, order: p.order, origins: p.origins });
  // Home banners (FeedTech's own; paid banners can be added the same way). Images are on the Hosting site.
  [
    ['banners/prices.jpg', 'كل أسعار الأعلاف في جيبك', 'متوسط سعر 20 منتجاً يومياً', 'شاهد الأسعار', 'app:prices', 'حبوب ذرة صفراء'],
    ['banners/request.jpg', 'اطلب مرة واحدة والعروض تصلك', 'اكتب طلبك وتصلك الأسعار', 'اطلب بضاعة', 'app:request', 'أجولة حبوب في مخزن'],
    ['banners/sell.jpg', 'اعرض بضاعتك لكل المصانع', 'يراه المشترون في كل المحافظات', 'اعرض بضاعتك', 'app:sell', 'شاحنة تنقل الحبوب'],
  ].forEach(([image, title, sub, button, link, alt], i) => put(`banners/b${i + 1}`, { image, title, sub, button, link, alt, order: i + 1, active: true }));
}

function build(buyerUid, sellerUid) {
  const testBuyer = { id: buyerUid, company: 'مصنع النور للأعلاف', area: 'السادات', gov: 'المنوفية', kind: 'factory', role: 'buy', phone: BUYER_PHONE,
    name: 'الحاج محمود عبد الله', years: 18, about: 'مصنع أعلاف دواجن ومواشي بطاقة 200 طن يومياً. نشتري ذرة صفراء وكسب صويا وردة بشكل يومي.' };
  const testSeller = { id: sellerUid, company: 'الدلتا لكسب الصويا', area: 'العاشر من رمضان', gov: 'الشرقية', kind: 'supplier', role: 'sell', verified: true,
    phone: SELLER_PHONE, name: 'م. أحمد سالم', years: 12, sells: ['soybean_meal_46', 'soybean_meal_44', 'full_fat_soy', 'soybeans'],
    about: 'مصنع استخلاص زيت وكسب صويا. نورّد كسب صويا 44% و46% وصويا فول فات لمصانع الأعلاف في الدلتا والقاهرة.' };
  const all = [...sellers, ...buyers, ...members, testBuyer, testSeller];
  const company = Object.fromEntries(all.map((c) => [c.id, c]));

  catalogue();

  const log = (entry, at) => put(`activity/${newId('activity')}`, { by: 'seed', ...entry, at: ts(at) });
  for (const c of all) {
    c.name ??= pick(owners);
    // Traders and factories in the market joined 7 to 12 months ago; the others over the whole year.
    c.createdAt = c.id.startsWith('member_') ? dayStart(1 + Math.floor(Math.pow(rand(), 1.2) * 330)) : dayStart(200 + Math.floor(rand() * 160));
    const plan = papersPlan[c.id];
    const sentAt = plan ? new Date(now.getTime() - plan[1] * DAY) : new Date(c.createdAt.getTime() + (2 + rand() * 10) * DAY);
    put(`users/${c.id}`, {
      name: c.name, company: c.company, area: c.area, gov: c.gov, kind: c.kind, role: c.role,
      ...(c.verified ? { verified: true } : {}),
      materials: c.sells ?? [], gallery: [], about: c.about ?? '', years: c.years ?? 3 + Math.floor(rand() * 25),
      createdAt: ts(c.createdAt),
    });
    put(`users/${c.id}/private/contact`, { phone: c.phone });
    // The review record (private to the business and staff). The test buyer has none, to show the invitation.
    if (plan) put(`moderation/${c.id}`, { papers: plan[0], papersAt: ts(sentAt), ...(plan[3] ? { papersReason: plan[3] } : {}) });
    else if (c.verified) put(`moderation/${c.id}`, { papers: 'approved', papersAt: ts(sentAt) });
    // Past decisions, as the dashboard writes them.
    const decidedAt = new Date(sentAt.getTime() + (3 + rand() * 30) * 3600e3);
    if (c.verified) {
      log({ byName: 'منى رشدي', role: 'manager', kind: 'verification', action: 'verify', target: c.id, targetName: c.company }, decidedAt);
    } else if (plan?.[0] === 'rejected') {
      log({ byName: 'منى رشدي', role: 'manager', kind: 'verification', action: 'reject', target: c.id, targetName: c.company, reason: plan[3] },
        new Date(Math.min(decidedAt.getTime(), now.getTime() - 3600e3)));
    }
  }
  papersOnFile.push(...all.filter((c) => c.verified || papersPlan[c.id]).map((c) => ({ uid: c.id, sideways: papersPlan[c.id]?.[2] === 'sideways' })));

  // Ads: published today (still live), with a price for most of the last 30 days behind them.
  const ads = [];
  const addAd = (sellerId, materialId, o = {}) => {
    const p = P[materialId];
    const id = newId('ads');
    const origin = o.origin ?? pick(p.origins);
    const offset = o.offset ?? (rand() - 0.5) * 0.025;
    const published = o.published ?? hoursAgo(0.3 + rand() * 7);
    const qty = o.qty ?? (p.icon === 'oil' ? 20 + 10 * Math.floor(rand() * 8) : 50 + 25 * Math.floor(rand() * 18));
    const priceOn = (d) => r50(p.refs[origin] * trend[materialId][d] * (1 + offset) + (rand() - 0.5) * 150);
    const history = [];
    for (let d = 29; d >= 1; d--) {
      if (rand() > 0.85) continue;
      history.push({ at: new Date(dayStart(d).getTime() + (8 + rand() * 6) * 3600e3), price: priceOn(d) });
    }
    const today = o.price ?? priceOn(0);
    history.push({ at: published, price: today });
    const packaging = o.packaging ?? (rand() < 0.75 ? p.packaging : pick(['bulk', 'bagged', 'delivered']));
    const hide = o.hide === true;
    const ad = {
      sellerId, company: company[sellerId].company, sellerLogo: null, area: company[sellerId].area, gov: company[sellerId].gov,
      materialId, origin, specs: o.specs ?? '', packaging, qty, minOrder: o.minOrder ?? pick([5, 10, 10, 25]),
      hidePrice: hide, price: hide ? null : today,
      payments: o.payments ?? ['cash', ...(rand() < 0.7 ? ['transfer'] : []), ...(rand() < 0.3 ? ['deferred'] : [])],
      deliveryDays: packaging === 'delivered' ? (o.deliveryDays ?? pick([0, 1, 1, 2, 3])) : 0,
      photos: [], notes: o.notes ?? '', active: true,
      priceAt: ts(published), publishedAt: ts(published), expiresAt: ts(new Date(published.getTime() + DAY)),
      createdAt: ts(new Date(Math.max(company[sellerId].createdAt.getTime(), dayStart(30 + Math.floor(rand() * 200)).getTime()))),
    };
    put(`ads/${id}`, ad);
    if (!hide) for (const h of history) put(`priceHistory/${newId('priceHistory')}`, { adId: id, sellerId, materialId, price: h.price, qty, at: ts(h.at) });
    ads.push({ id, ad, history: hide ? [] : history });
    return { id, ad };
  };
  const specsFor = { meal: 'رطوبة 12%، نظيف، معه شهادة تحليل', corn: 'رطوبة 14% كحد أقصى، نسبة كسر قليلة', wheat: 'نظيف من الشوائب، رطوبة 12%', oil: 'حموضة منخفضة، التسليم في تنكات' };
  sellers.forEach((s, i) => s.sells.forEach((m, j) => addAd(s.id, m, {
    specs: rand() < 0.5 ? (specsFor[P[m].icon] ?? '') : '',
    hide: (i === 3 && j === 1) || (i === 9 && j === 1) || (i === 13 && j === 0), // gluten, olein, glutofeed: "السعر عند الطلب"
  })));
  const S = sellerUid, B = buyerUid;
  const sellerAd46 = addAd(S, 'soybean_meal_46', { origin: 'محلي', qty: 300, minOrder: 10, payments: ['cash', 'transfer', 'deferred'], packaging: 'bulk',
    offset: -0.004, published: hoursAgo(1), specs: 'بروتين 46%، رطوبة 12%، ألياف 5%', notes: 'التحميل من المصنع في العاشر من رمضان، ومعه شهادة تحليل.' });
  addAd(S, 'soybean_meal_44', { origin: 'محلي', qty: 150, packaging: 'bulk', published: hoursAgo(21), specs: 'بروتين 44%، رطوبة 12.5%' }); // expires in 3 hours
  const hiddenAd = addAd(S, 'full_fat_soy', { origin: 'بذرة مستوردة', qty: 80, packaging: 'bagged', hide: true, published: hoursAgo(2) });
  addAd(S, 'soybeans', { origin: 'أمريكي', qty: 120, minOrder: 25, payments: ['cash', 'transfer'], packaging: 'bulk', published: hoursAgo(30) }); // expired

  // Daily averages per product: each priced ad's latest price as of that day, if set within 48 hours.
  for (const p of products) {
    const days = {};
    for (let d = 29; d >= 0; d--) {
      const asOf = d === 0 ? now : new Date(dayStart(d - 1).getTime() - 1);
      const prices = [];
      for (const a of ads.filter((x) => x.ad.materialId === p.id)) {
        const h = a.history.filter((x) => x.at <= asOf).pop();
        if (h && asOf - h.at <= 2 * DAY && (d > 0 || asOf < new Date(a.ad.expiresAt.toMillis()))) prices.push(h.price);
      }
      if (prices.length) days[dayKey(dayStart(d))] = Math.round(prices.reduce((x, y) => x + y, 0) / prices.length / 10) * 10;
    }
    put(`prices/${p.id}`, { days });
  }

  // Requests, negotiations (with their full history), orders, price requests, notifications.
  const noteTitle = {
    offer: 'عرض جديد على إعلانك', counter: 'رد بسعر جديد', accept: 'تم قبول العرض', request: 'طلب شراء جديد',
    'price-request': 'طلب سعر على إعلانك', 'price-reply': 'وصلك السعر', 'order-new': 'طلبية جديدة', 'order-confirmed': 'تم تأكيد طلبيتك',
  };
  const note = (to, from, type, text, kind, target, read, hours) => put(`notifications/${newId('notifications')}`, {
    to, from, type, title: type === 'offer' && to === B ? 'عرض جديد على طلبك' : noteTitle[type], text, kind, target, read, at: ts(hoursAgo(hours)),
  });
  const request = (buyerId, materialId, qty, budget, inDays, payment, o = {}) => {
    const id = newId('requests');
    const c = company[buyerId];
    put(`requests/${id}`, {
      buyerId, company: c.company, area: c.area, gov: c.gov, materialId, origin: o.origin ?? null, qty, specs: o.specs ?? '',
      packaging: o.packaging ?? P[materialId].packaging, budget, deliveryDate: ts(daysAhead(inDays)), payment, notes: o.notes ?? '',
      open: o.open ?? true, createdAt: ts(hoursAgo(o.hoursAgo ?? 5)),
    });
    return id;
  };
  // steps: [[by, kind, price, qty, hoursAgo]]
  const negotiation = (buyerId, sellerId, materialId, steps, o = {}) => {
    const id = newId('negotiations');
    let price = steps[0][2], qty = steps[0][3], lastBy = steps[0][0], status = 'negotiating';
    for (const [by, kind, p, q] of steps) {
      if (kind === 'counter' || kind === 'offer') { price = p; qty = q; lastBy = by; }
      if (kind === 'accept') status = 'agreed';
      if (kind === 'decline') status = 'declined';
      if (kind === 'cancel') status = 'cancelled';
    }
    put(`negotiations/${id}`, {
      buyerId, sellerId, parties: [buyerId, sellerId], buyerCompany: company[buyerId].company, sellerCompany: company[sellerId].company,
      materialId, specs: o.specs ?? '', price, qty, deliveryDate: ts(daysAhead(o.inDays ?? 3)), payment: o.payment ?? 'cash',
      place: o.place ?? company[buyerId].area, note: '', ...(o.requestId ? { requestId: o.requestId } : {}), ...(o.adId ? { adId: o.adId } : {}),
      ...(o.orderId ? { orderId: o.orderId } : {}), status, lastBy, createdAt: ts(hoursAgo(steps[0][4])), updatedAt: ts(hoursAgo(steps[steps.length - 1][4])),
    });
    for (const [by, kind, p, q, h] of steps) put(`negotiations/${id}/steps/${newId('steps')}`, { by, kind, price: p, qty: q, note: '', at: ts(hoursAgo(h)) });
    return id;
  };
  const order = (negoId, buyerId, sellerId, materialId, qty, price, status, o = {}) => {
    const id = o.id;
    put(`orders/${id}`, {
      negotiationId: negoId, buyerId, sellerId, parties: [buyerId, sellerId], buyerCompany: company[buyerId].company,
      sellerCompany: company[sellerId].company, materialId, specs: '', qty, price, total: qty * price, payment: o.payment ?? 'transfer',
      deliveryDate: ts(o.delivery ?? daysAhead(3)), place: company[buyerId].area, status,
      createdAt: ts(hoursAgo(o.hoursAgo ?? 30)), updatedAt: ts(hoursAgo((o.hoursAgo ?? 30) - 2)),
    });
    put(`orders/${id}/contacts/${buyerId}`, { phone: company[buyerId].phone });
    if (status !== 'new') put(`orders/${id}/contacts/${sellerId}`, { phone: company[sellerId].phone });
    return id;
  };
  const sellersOf = (m) => sellers.filter((s) => s.sells.includes(m));
  const priceOf = (sellerId, m) => ads.find((a) => a.ad.sellerId === sellerId && a.ad.materialId === m)?.ad.price ?? P[m].refs[P[m].origins[0]];

  // Test buyer: 70 t soybean meal 46% — three offers to compare.
  const meal = sellersOf('soybean_meal_46');
  const r1 = request(B, 'soybean_meal_46', 70, 25100, 2, 'transfer', { notes: 'مطلوب شهادة تحليل مع الشحنة', hoursAgo: 9, specs: 'رطوبة 12% كحد أقصى' });
  [[meal[0], 25250, 6, false], [meal[1], 25000, 4, false], [meal[2], 25450, 2, true]].forEach(([s, p, h, unread]) => {
    const n = negotiation(B, s.id, 'soybean_meal_46', [[s.id, 'offer', p, 70, h]], { requestId: r1, inDays: 2, payment: 'transfer' });
    note(B, s.id, 'offer', `${s.company} أرسل لك عرضاً: 70 طن كسب صويا 46% بسعر ${money(p)} جنيه للطن`, 'negotiation', n, !unread, h);
  });
  // Test buyer: 100 t yellow corn (any origin) — the buyer countered, waiting for the seller.
  const corn = sellersOf('yellow_corn');
  const r2 = request(B, 'yellow_corn', 100, 13900, 7, 'cash', { hoursAgo: 30 });
  negotiation(B, corn[0].id, 'yellow_corn', [[corn[0].id, 'offer', 14050, 100, 26], [B, 'counter', 13850, 100, 20]], { requestId: r2, inDays: 7 });
  // Test buyer agreed on a bran ad; the order is still to be completed.
  const branSeller = sellersOf('bran')[0];
  const branAd = ads.find((a) => a.ad.sellerId === branSeller.id && a.ad.materialId === 'bran');
  const nb = negotiation(B, branSeller.id, 'bran', [[B, 'offer', branAd.ad.price - 200, 40, 7], [branSeller.id, 'accept', branAd.ad.price - 200, 40, 3]],
    { adId: branAd.id, inDays: 4 });
  note(B, branSeller.id, 'accept', `${branSeller.company} وافق على ${money(branAd.ad.price - 200)} جنيه للطن لـ ردة. أكملوا الطلبية`, 'negotiation', nb, false, 3);
  // Test buyer asked the price of a hidden-price ad (glutofeed) and got an answer.
  const glutofeedAd = ads.find((a) => a.ad.materialId === 'glutofeed' && a.ad.hidePrice);
  const qB = `${glutofeedAd.id}_${B}`;
  put(`priceRequests/${qB}`, { adId: glutofeedAd.id, sellerId: glutofeedAd.ad.sellerId, buyerId: B, parties: [B, glutofeedAd.ad.sellerId],
    buyerCompany: testBuyer.company, sellerCompany: glutofeedAd.ad.company, materialId: 'glutofeed', status: 'answered', price: 15100,
    askedAt: ts(hoursAgo(5)), answeredAt: ts(hoursAgo(4)) });
  note(B, glutofeedAd.ad.sellerId, 'price-reply', `${glutofeedAd.ad.company} أرسل لك سعر جلوتوفيد: 15,100 جنيه للطن`, 'priceRequest', qB, false, 4);

  // Test seller: requests to quote, a counter-offer and an offer on the ad to answer, a price request.
  const r3 = request(buyers[0].id, 'soybean_meal_44', 50, 24000, 3, 'cash', { hoursAgo: 4 });
  const r4 = request(buyers[2].id, 'full_fat_soy', 30, 27500, 7, 'transfer', { hoursAgo: 11, origin: 'بذرة مستوردة' });
  note(S, buyers[0].id, 'request', `${buyers[0].company} يطلب 50 طن كسب صويا 44%. أرسل عرضك`, 'request', r3, false, 4);
  note(S, buyers[2].id, 'request', `${buyers[2].company} يطلب 30 طن صويا فول فات. أرسل عرضك`, 'request', r4, false, 11);
  const r5 = request(buyers[1].id, 'soybean_meal_46', 40, 25000, 2, 'deferred', { hoursAgo: 20 });
  const n5 = negotiation(buyers[1].id, S, 'soybean_meal_46', [[S, 'offer', 25150, 40, 18], [buyers[1].id, 'counter', 24950, 40, 2]],
    { requestId: r5, inDays: 2, payment: 'deferred' });
  note(S, buyers[1].id, 'counter', `${buyers[1].company} يقترح 24,950 جنيه للطن على كسب صويا 46%`, 'negotiation', n5, false, 2);
  const n6 = negotiation(buyers[3].id, S, 'soybean_meal_46', [[buyers[3].id, 'offer', 24900, 40, 1]], { adId: sellerAd46.id, inDays: 3 });
  note(S, buyers[3].id, 'offer', `${buyers[3].company} أرسل لك عرضاً: 40 طن كسب صويا 46% بسعر 24,900 جنيه للطن`, 'negotiation', n6, false, 1);
  const qS = `${hiddenAd.id}_${buyers[4].id}`;
  put(`priceRequests/${qS}`, { adId: hiddenAd.id, sellerId: S, buyerId: buyers[4].id, parties: [buyers[4].id, S],
    buyerCompany: buyers[4].company, sellerCompany: testSeller.company, materialId: 'full_fat_soy', status: 'asked', askedAt: ts(hoursAgo(1)) });
  note(S, buyers[4].id, 'price-request', `${buyers[4].company} يطلب سعر صويا فول فات. أرسل له سعرك`, 'priceRequest', qS, false, 1);

  // Orders: confirmed between the test accounts, a new one for the seller to confirm, a delivered one for the buyer.
  const o1 = newId('orders');
  const n7 = negotiation(B, S, 'soybean_meal_46', [[B, 'offer', 25000, 40, 52], [S, 'counter', 25150, 40, 50], [B, 'accept', 25150, 40, 49]],
    { adId: sellerAd46.id, orderId: o1, payment: 'transfer' });
  order(n7, B, S, 'soybean_meal_46', 40, 25150, 'confirmed', { id: o1, hoursAgo: 48, delivery: daysAhead(2) });
  note(B, S, 'order-confirmed', `${testSeller.company} أكّد الطلبية. رقم هاتفه يظهر لك الآن`, 'order', o1, true, 45);
  const o2 = newId('orders');
  const n8 = negotiation(buyers[8].id, S, 'soybean_meal_44', [[buyers[8].id, 'offer', 24000, 25, 8], [S, 'counter', 24150, 25, 6], [buyers[8].id, 'accept', 24150, 25, 5]],
    { orderId: o2 });
  order(n8, buyers[8].id, S, 'soybean_meal_44', 25, 24150, 'new', { id: o2, hoursAgo: 4, payment: 'cash' });
  note(S, buyers[8].id, 'order-new', `${buyers[8].company} أرسل طلبية: 25 طن كسب صويا 44%. أكّدها`, 'order', o2, false, 4);
  const r0 = request(B, 'yellow_corn', 60, 14300, 1, 'transfer', { open: false, hoursAgo: 14 * 24, origin: 'برازيلي' });
  const kheir = sellers.find((s) => s.company === 'الخير للحبوب');
  const o3 = newId('orders');
  const n9 = negotiation(B, kheir.id, 'yellow_corn', [[kheir.id, 'offer', 14450, 60, 14 * 24 - 2], [B, 'counter', 14300, 60, 14 * 24 - 5], [kheir.id, 'accept', 14300, 60, 14 * 24 - 6]],
    { requestId: r0, orderId: o3, payment: 'transfer' });
  order(n9, B, kheir.id, 'yellow_corn', 60, 14300, 'delivered', { id: o3, hoursAgo: 13 * 24, delivery: dayStart(12) });

  // Other market activity (not shown to the test accounts, but makes the market realistic).
  [
    [buyers[4].id, 'yellow_corn', 150, 13800, 5, 'cash', { origin: 'أوكراني' }],
    [buyers[5].id, 'bran', 30, 12900, 3, 'cash', {}],
    [buyers[6].id, 'wheat_115', 80, 16200, 2, 'transfer', { origin: 'روسي' }],
    [buyers[7].id, 'soybean_meal_46', 60, 25100, 4, 'transfer', {}],
    [buyers[9].id, 'sunflower_meal_36', 20, 19900, 7, 'deferred', {}],
  ].forEach(([b, m, q, budget, d, pay, o], i) => {
    const rid = request(b, m, q, budget, d, pay, { hoursAgo: 3 + i * 7, ...o });
    const s = sellersOf(m)[i % 2];
    negotiation(b, s.id, m, [[s.id, 'offer', r50(budget * 1.01), q, 2 + i * 6]], { requestId: rid, inDays: d, payment: pay });
  });
  const o4 = newId('orders');
  const n10 = negotiation(buyers[5].id, corn[2].id, 'yellow_corn', [[buyers[5].id, 'offer', 13700, 120, 100], [corn[2].id, 'accept', 13700, 120, 98]], { orderId: o4 });
  order(n10, buyers[5].id, corn[2].id, 'yellow_corn', 120, 13700, 'delivered', { id: o4, hoursAgo: 96, delivery: dayStart(2) });
  const o5 = newId('orders');
  const n11 = negotiation(buyers[7].id, meal[2].id, 'soybean_meal_46', [[meal[2].id, 'offer', priceOf(meal[2].id, 'soybean_meal_46'), 30, 60], [buyers[7].id, 'accept', priceOf(meal[2].id, 'soybean_meal_46'), 30, 58]],
    { orderId: o5 });
  order(n11, buyers[7].id, meal[2].id, 'soybean_meal_46', 30, priceOf(meal[2].id, 'soybean_meal_46'), 'cancelled', { id: o5, hoursAgo: 56 });

  // A year of closed requests, offers and orders between the demo companies (growing month by month),
  // so the dashboard's monthly charts have a history. Not shown to the test accounts.
  let pastOrders = 0;
  for (let m = 11; m >= 1; m--) {
    const n = 2 + Math.round((11 - m) * 0.7 + rand() * 3);
    for (let k = 0; k < n; k++) {
      const b = pick(buyers), mat = pick(products), s = pick(sellersOf(mat.id).length ? sellersOf(mat.id) : sellers);
      const when = new Date(now.getFullYear(), now.getMonth() - m, 1 + Math.floor(rand() * 27), 9 + Math.floor(rand() * 8));
      const h = (now - when) / 3600e3;
      const qty = mat.icon === 'oil' ? 10 + 5 * Math.floor(rand() * 6) : 20 + 10 * Math.floor(rand() * 10);
      const price = r50(mat.refs[mat.origins[0]] * (0.96 + rand() * 0.06));
      const rid = request(b.id, mat.id, qty, r50(price * 0.99), 3, pick(['cash', 'transfer', 'deferred']), { open: false, hoursAgo: h });
      const agreed = rand() < 0.65;
      const oid = agreed ? newId('orders') : null;
      const nid = negotiation(b.id, s.id, mat.id, [[s.id, 'offer', price, qty, h - 3], [b.id, agreed ? 'accept' : 'decline', price, qty, h - 8]],
        { requestId: rid, ...(oid ? { orderId: oid } : {}) });
      if (oid) { order(nid, b.id, s.id, mat.id, qty, price, rand() < 0.85 ? 'delivered' : 'cancelled', { id: oid, hoursAgo: h - 10 }); pastOrders++; }
    }
  }

  // Subscriptions paid at the fee (renewals continue the running one; some businesses stop renewing).
  let subs = 0;
  const subscribe = (c, start, months, o = {}) => {
    const end = plusMonths(start, months);
    const paidAt = new Date(Math.min(start.getTime(), now.getTime()) - rand() * 6 * 3600e3);
    const logId = newId('activity');
    put(`subscriptions/${newId('subscriptions')}`, {
      uid: c.id, company: c.company, name: c.name, phone: c.phone, gov: c.gov, months, start: ts(start), end: ts(end),
      monthly: FEE, amount: FEE * months, cancelled: o.cancelled === true, createdBy: 'seed', createdAt: ts(paidAt), adminLog: logId,
    });
    put(`activity/${logId}`, { by: 'seed', byName: 'سامي فؤاد', role: 'owner', kind: 'subscription', action: 'add', target: c.id,
      targetName: c.company, amount: FEE * months, months, at: ts(paidAt) });
    if (o.cancelled) {
      log({ byName: 'سامي فؤاد', role: 'owner', kind: 'subscription', action: 'cancel', target: c.id, targetName: c.company, reason: 'سُجّل بالخطأ' },
        new Date(paidAt.getTime() + 2 * 3600e3));
    }
    subs++;
    return end;
  };
  for (const c of [...sellers, ...buyers, ...members]) {
    if (rand() < 0.3) continue; // never subscribed
    let start = new Date(c.createdAt.getTime() + (1 + rand() * 25) * DAY + 10 * 3600e3);
    while (start < now) {
      const end = subscribe(c, start, pick([1, 1, 1, 1, 3, 3, 6, 12]));
      if (end > now || rand() < 0.18) break; // running, or stopped renewing
      start = rand() < 0.2 ? new Date(end.getTime() + (2 + rand() * 10) * DAY) : end;
    }
  }
  subscribe(testSeller, new Date(now.getTime() - 40 * DAY), 3); // active
  subscribe(testBuyer, new Date(now.getTime() - 75 * DAY), 1); // ended last month
  subscribe(sellers[0], new Date(now.getTime() - 2 * DAY), 1, { cancelled: true }); // a mistake, cancelled

  return { ads: ads.length, history: ads.reduce((n, a) => n + a.history.length, 0), pastOrders, subs };
}

/** Uploads the sample papers (tool/samples, watermarked "test data") to the Storage emulator. */
async function uploadPapers() {
  const put1 = async (uid, key, file, type) => {
    const name = encodeURIComponent(`verification/${uid}/${key}`);
    const res = await fetch(`http://127.0.0.1:9199/v0/b/${BUCKET}/o?uploadType=media&name=${name}`, {
      method: 'POST', headers: { Authorization: 'Bearer owner', 'Content-Type': type }, body: readFileSync(join(here, 'samples', file)),
    });
    if (!res.ok) throw new Error(`storage emulator: ${res.status} ${await res.text()}`);
  };
  for (const [i, p] of papersOnFile.entries()) {
    await put1(p.uid, 'register', p.sideways ? 'register-sideways.jpg' : 'register.jpg', 'image/jpeg');
    await put1(p.uid, 'taxCard', i % 2 ? 'tax-card.jpg' : 'tax-card.pdf', i % 2 ? 'image/jpeg' : 'application/pdf');
  }
  return papersOnFile.length;
}

/** The two test accounts' uids: created on the emulator, or found by the phone saved at sign-up. */
async function testAccounts() {
  if (EMU) {
    const uid = async (phone) => {
      try { return (await createUserWithEmailAndPassword(auth, loginName(phone), TEST_PIN)).user.uid; } catch {
        return (await signInWithEmailAndPassword(auth, loginName(phone), TEST_PIN)).user.uid;
      }
    };
    const found = { [BUYER_PHONE]: await uid(BUYER_PHONE), [SELLER_PHONE]: await uid(SELLER_PHONE) };
    await signOut(auth);
    return found;
  }
  const found = {};
  for (const u of (await getDocs(collection(db, 'users'))).docs) {
    const phone = (await getDoc(doc(db, `users/${u.id}/private/contact`))).data()?.phone;
    if (phone === BUYER_PHONE || phone === SELLER_PHONE) found[phone] = u.id;
  }
  for (const phone of [BUYER_PHONE, SELLER_PHONE]) {
    if (!found[phone]) throw new Error(`No account for ${phone} yet. Create it in the app (PIN ${TEST_PIN}) and finish sign-up, then run again.`);
  }
  return found;
}

// ── Run ─────────────────────────────────────────────────────────────────────
console.log(EMU ? 'Seeding the local emulators'
  : PROD ? `PRODUCTION project ${PROJECT}: catalogue and banners only` : `Seeding the LIVE test project ${PROJECT}`);
const accounts = EMU ? await testAccounts() : null;
const seeder = (await signInAnonymously(auth)).user.uid;
console.log('1/4 Opening a temporary write window for this script…');
await useRules(`rules_version = '2';
service cloud.firestore {
  match /databases/{database}/documents {
    // TEMPORARY (seed script only): just this one sign-in may read and write.
    match /{document=**} { allow read, write: if request.auth != null && request.auth.uid == '${seeder}'; }
  }
}
`);
try {
  for (let i = 0; ; i++) { // new rules can take a few seconds to apply
    try { await setDoc(doc(db, '_seed/ping'), { at: Timestamp.now() }); break; } catch (e) {
      if (i > 20) throw e;
      await new Promise((r) => setTimeout(r, 3000));
    }
  }
  if (EMU && process.argv.includes('--legacy')) {
    // Emulator check of the migration: a "real" user with an ad saved in the old format must be kept and moved.
    await commitAll([
      ['users/real_user_1', { name: 'سيد عطية', company: 'الصفا للتوريدات', area: 'السادات', role: 'sell', materials: ['soybean_meal'], createdAt: ts(hoursAgo(80)) }],
      ['ads/legacy_ad_1', { sellerId: 'real_user_1', company: 'الصفا للتوريدات', area: 'السادات', materialId: 'soybean_meal', specs: { protein: 44, origin: 'محلي' },
        qty: 100, minOrder: 10, price: 24000, payments: ['cash'], delivers: false, deliveryDays: 0, photos: [], notes: '', active: true,
        priceAt: ts(hoursAgo(50)), createdAt: ts(hoursAgo(50)) }],
    ]);
  }
  if (PROD) {
    // Real users only: never demo companies, test accounts or made-up prices.
    console.log('2/4 Writing the catalogue and home banners…');
    catalogue();
    // The free plan has no Cloud Functions, so the app writes the notifications. Change it to 'functions' after
    // deploying them (docs/PRODUCTION.md); running this again keeps that.
    if (!(await getDoc(doc(db, 'config/app'))).exists()) put('config/app', { notifications: 'app' });
    put('_seed/ping', null);
    await commitAll(ops);
    console.log(`3/4 ${products.length} products and 3 banners written`);
  } else {
    const found = accounts ?? await testAccounts();
    const demo = new Set([found[BUYER_PHONE], found[SELLER_PHONE], ...sellers.map((s) => s.id), ...buyers.map((b) => b.id)]);
    console.log('2/4 Removing old demo data, keeping real users…');
    await cleanUp(demo);
    console.log('3/4 Writing demo data…');
    const stats = build(found[BUYER_PHONE], found[SELLER_PHONE]);
    // The fee the owner may already have changed in the dashboard is kept.
    if (!(await getDoc(doc(db, 'settings/app'))).exists()) put('settings/app', { fee: FEE, updatedAt: ts(now) });
    await commitAll(ops);
    console.log(`   ${products.length} products, ${stats.ads} ads, ${stats.history} price updates, ${sellers.length} sellers, ${buyers.length} factories, `
      + `${members.length} other businesses + 2 test accounts, ${stats.pastOrders} past orders, ${stats.subs} subscriptions`);
    if (EMU) console.log(`   sample papers for ${await uploadPapers()} businesses on the Storage emulator`);
    else console.log('   (papers: no files on the live project; Storage needs the Blaze plan, see docs/ADMIN.md)');
  }
} finally {
  console.log('4/4 Restoring the real security rules…');
  await useRules(null);
}
if (EMU) {
  console.log('Dashboard accounts (emulator):');
  for (const s of EMU_STAFF) {
    execFileSync('node', ['admins.mjs', 'create', '--emulator', '--role', s.role, '--email', s.email, '--name', s.name,
      '--password', s.password, ...(s.keep ? ['--keep-password'] : [])], { cwd: here, stdio: 'inherit' });
  }
}
process.exit(0);

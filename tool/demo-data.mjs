// The demo market for feedtech-prod: 10 invented businesses and everything between them, as plain documents
// {path: fields} in the shapes the app writes. seed-demo-prod.mjs stores them, cleanup-demo-data.mjs removes them,
// demo.test.mjs replays them through firestore.rules.
//
// Ids are fixed, so a second run replaces the same documents. Times count back from now, so a run also starts the
// ads' 24 hours again.
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import search from '../functions/search.js';
import text from '../functions/text.js';
import { DAY, P, dayKey, dayStart, daysAhead, govOf, hoursAgo, now, products, r50, root, samplePage, trend } from './market.mjs';

const { dayLabel, perTon, searchTokens, tons } = text;

/** On every demo document. The app's own documents never have it (firestore.rules refuse unknown fields). */
export const TAG = { isTestData: true };
/** The author of the demo entries in the activity log: not a real staff account. */
export const STAFF = 'demo-staff';

// kind: factory buys, trader buys and sells, supplier sells. badge: yes | waiting | no. joined: days ago.
// deals: what it trades, as the profile shows it (sellers also get every product they advertise).
export const users = [
  { company: 'قنديل الغيط للأعلاف', name: 'الحاج سعيد عبد المنعم', kind: 'factory', area: 'الزقازيق', badge: 'yes', joined: 94, years: 22,
    trades: ['yellow_corn', 'soybean_meal_46', 'wheat_115', 'gluten'], gallery: ['silos-1', 'corn-2'],
    about: 'مصنع أعلاف دواجن بطاقة 180 طن يومياً. نشتري ذرة صفراء وكسب صويا وقمحاً كل أسبوع، والدفع عند الاستلام أو بتحويل بنكي.' },
  { company: 'شمس الطمي للأعلاف', name: 'م. هالة فؤاد', kind: 'factory', area: 'المنصورة', badge: 'yes', joined: 86, years: 14,
    trades: ['soybean_meal_44', 'soybean_meal_46', 'soybean_oil', 'full_fat_soy'], gallery: ['tanks', 'silos-2'],
    about: 'مصنع أعلاف مواشي وأسماك في المنصورة. نشتري كسب صويا وزيت صويا وصويا فول فات بعقود شهرية، ونطلب شهادة تحليل مع كل شحنة.' },
  { company: 'مزارع ريشة وعرف للدواجن', name: 'د. كريم الشناوي', kind: 'factory', area: 'وادي النطرون', badge: 'no', joined: 41, years: 9,
    trades: ['yellow_corn', 'bran', 'full_fat_soy'], gallery: ['farm-white', 'farm-chicks'],
    about: 'مزارع دجاج تسمين بسعة 120 ألف طائر في الدورة. نخلط العلف في المزرعة ونشتري الذرة والردة والصويا مباشرة.' },
  { company: 'مزارع بيضة الفجر', name: 'منال عبد الحميد', kind: 'factory', area: 'العياط', badge: 'waiting', joined: 12, years: 6,
    trades: ['yellow_corn', 'bran', 'full_fat_soy'], gallery: ['farm-hens', 'farm-white'],
    about: 'مزرعة دجاج بيّاض بسعة 60 ألف دجاجة. نحتاج ردة وذرة وصويا فول فات كل أسبوع، والتسليم في المزرعة بالعياط.' },
  { company: 'مرساة القمح للاستيراد', name: 'أشرف البدري', kind: 'supplier', area: 'ميناء دمياط', badge: 'yes', joined: 91, years: 17,
    trades: [], gallery: ['silos-2', 'wheat'],
    about: 'نستورد الذرة والقمح وبذرة الصويا من أوكرانيا وروسيا والأمريكتين، والتسليم من صوامعنا في ميناء دمياط.' },
  { company: 'الطاحونة الزرقاء للخامات', name: 'محمود رزق', kind: 'supplier', area: 'السادات', badge: 'yes', joined: 88, years: 11,
    trades: [], gallery: ['soy-meal', 'silos-1'],
    about: 'كسب صويا وردة وجلوتين وجلوتوفيد من مخازننا في مدينة السادات. وزن بسكول معتمد وشهادة تحليل لكل دفعة.' },
  { company: 'قطرة كهرمان للزيوت', name: 'نادر حليم', kind: 'supplier', area: 'برج العرب الجديدة', badge: 'yes', joined: 73, years: 19,
    trades: [], gallery: ['oil-3', 'tanks'],
    about: 'زيوت صويا وعباد وذرة وأولين للمصانع، خام ومكررة، في تنكات من 20 طناً. ونورّد كسب عباد مستورداً.' },
  { company: 'ميزان الكيلة للأعلاف', name: 'عماد الصعيدي', kind: 'trader', area: 'المنيا الجديدة', badge: 'yes', joined: 64, years: 13,
    trades: ['ddgs'], gallery: ['trucks'],
    about: 'تجارة خامات الأعلاف في الصعيد من المنيا إلى أسيوط. نشتري من الموانئ ونوصّل للمزارع والمصانع بسياراتنا.' },
  { company: 'جوال وميزان', name: 'حسام مرسي', kind: 'trader', area: 'البدرشين', badge: 'waiting', joined: 27, years: 5,
    trades: [], gallery: ['corn-1'],
    about: 'بيع بالجوال وبالطن لمزارع الجيزة: ردة وذرة وصويا. أقل طلبية 5 أطنان، والتوصيل في اليوم نفسه.' },
  { company: 'نخلة وشكارة', name: 'الحاج رمضان سيد', kind: 'trader', area: 'بني سويف', badge: 'no', joined: 5, years: 8,
    trades: [], gallery: ['bran'],
    about: 'مخزن خامات أعلاف في بني سويف: كسب صويا وردة وصويا فول فات، نقداً أو آجل للعملاء الدائمين.' },
].map((u, i) => {
  const n = String(i + 1).padStart(2, '0');
  return { ...u, uid: `demo${n}`, phone: `010000080${n}`, gov: govOf(u.area), role: { factory: 'buy', trader: 'both', supplier: 'sell' }[u.kind] };
});
export const uids = users.map((u) => u.uid);
/** The hidden login name of a local phone number (lib/features/profile/data/firebase_profile_repository.dart). */
export const e164 = (phone) => `+2${phone}`;
export const loginName = (phone) => `2${phone}@phone.feedtech.invalid`;
const U = Object.fromEntries(users.map((u) => [u.uid, u]));

// ── Ads: [seller, product, origin, tons, price against the reference in %, published hours ago, first listed days ago, more] ──
const ads = [
  ['demo05', 'yellow_corn', 'أوكراني', 900, -0.4, 1.2, 38, { minOrder: 25, notes: 'وصلت المركب هذا الأسبوع، والتحميل يومياً من 8 صباحاً.' }],
  ['demo05', 'yellow_corn', 'برازيلي', 600, 0.4, 1.3, 21, { minOrder: 25 }],
  ['demo05', 'wheat_115', 'روسي', 450, 0.0, 21.1, 33, { minOrder: 25 }], // ends within 3 hours
  ['demo05', 'wheat_125', 'أوكراني', 300, 0.6, 2.4, 33, { minOrder: 25 }],
  ['demo05', 'soybeans', 'أمريكي', 500, -0.8, 0.6, 2, { minOrder: 50 }],
  ['demo05', 'ddgs', 'أمريكي', 220, 0.3, 7.5, 16, { minOrder: 10 }],
  ['demo06', 'soybean_meal_46', 'محلي', 350, 0.2, 0.9, 45, { photos: ['soy-meal', 'silos-1'], payments: ['cash', 'transfer', 'deferred'],
    specs: 'بروتين 46%، رطوبة 12%، ألياف 5%', notes: 'شهادة تحليل لكل دفعة، ووزن بسكول معتمد.' }],
  ['demo06', 'soybean_meal_44', 'محلي', 280, -0.3, 1.1, 45, { specs: 'بروتين 44%، رطوبة 12.5%' }],
  ['demo06', 'bran', 'محلي', 160, 0.4, 21.6, 30, { deliveryDays: 1 }], // ends within 3 hours
  ['demo06', 'gluten', 'محلي', 60, 0, 2.0, 18, { hide: true, minOrder: 5 }],
  ['demo06', 'glutofeed', 'محلي', 140, 0.7, 3.1, 18, {}],
  ['demo06', 'corn_flakes', 'ذرة أرجنتيني', 90, -0.5, 9.2, 1.5, {}],
  ['demo07', 'soybean_oil', 'خام', 120, -0.4, 1.6, 52, { minOrder: 20, specs: 'حموضة أقل من 1%' }],
  ['demo07', 'soybean_oil', 'مكرر', 80, 0, 1.7, 52, { hide: true, minOrder: 20 }],
  ['demo07', 'sunflower_oil', 'مكرر', 60, 0.3, 2.2, 40, { minOrder: 20, photos: ['sunflower-seeds', 'oil-1'] }],
  ['demo07', 'corn_oil', 'مكرر', 40, -0.6, 2.8, 40, { minOrder: 10 }],
  ['demo07', 'olein_oil', 'RBD', 100, 0.5, 12.4, 24, { minOrder: 20 }],
  ['demo07', 'sunflower_meal_36', 'مستورد', 180, -0.5, 0.8, 1.2, {}],
  ['demo08', 'yellow_corn', 'أرجنتيني', 250, 1.1, 1.0, 35, { packaging: 'delivered', deliveryDays: 2, notes: 'التوصيل إلى المنيا وأسيوط وبني سويف.' }],
  ['demo08', 'soybean_meal_46', 'محلي', 120, 1.0, 1.4, 35, { packaging: 'delivered', deliveryDays: 2 }],
  ['demo08', 'full_fat_soy', 'بذرة مستوردة', 70, -0.4, 2.6, 22, {}],
  ['demo08', 'flour', '24', 110, 0.3, 20.5, 22, { deliveryDays: 2 }], // ends within 4 hours
  ['demo08', 'gluten', 'مستورد', 35, 0.5, 5.4, 9, { minOrder: 5 }],
  ['demo09', 'bran', 'محلي', 45, -0.9, 0.5, 20, { deliveryDays: 0, minOrder: 5 }],
  ['demo09', 'soybean_meal_47', 'مستورد', 60, 0.6, 1.9, 20, { minOrder: 5 }],
  ['demo09', 'high_fat_soy_43', 'بذرة محلية', 30, 0.2, 2.9, 7, { minOrder: 5 }],
  ['demo09', 'yellow_corn', 'أمريكي', 75, 0.9, 0.4, 0.8, { packaging: 'bagged', minOrder: 5 }],
  ['demo10', 'soybean_meal_44', 'محلي', 50, 1.2, 1.5, 4, { minOrder: 5, payments: ['cash', 'deferred'] }],
  ['demo10', 'full_fat_soy', 'بذرة محلية', 25, 0, 3.4, 3.5, { hide: true, minOrder: 5 }],
  ['demo10', 'bran', 'محلي', 40, 0.8, 0.7, 4, { deliveryDays: 1, minOrder: 5, payments: ['cash', 'deferred'] }],
  // Out of the market: their owners see "منتهي" and a button to renew them.
  ['demo05', 'soybean_meal_47', 'مستورد', 200, 0.5, 50, 29, {}],
  ['demo06', 'soybean_meal_47', 'مستورد', 90, 0.2, 74, 40, {}],
  ['demo07', 'soybean_oil', 'منزوع', 60, 0.1, 31, 50, { minOrder: 20 }],
  ['demo08', 'wheat_125', 'روسي', 130, 0.9, 98, 30, {}],
  ['demo09', 'ddgs', 'أمريكي', 25, 1.4, 45, 17, {}],
  ['demo10', 'yellow_corn', 'أوكراني', 40, 1.5, 29, 4.5, {}],
].map(([seller, product, origin, qty, pct, hours, listed, o], i) => ({ ...o, id: `demo-ad-${String(i + 1).padStart(2, '0')}`, seller, product, origin, qty, hours,
  listed, price: r50(P[product].refs[origin] * (1 + pct / 100)) }));
const adOf = (seller, product, origin) => ads.find((a) => a.seller === seller && a.product === product && (!origin || a.origin === origin));

const photosOf = { yellow_corn: ['corn-1', 'corn-2'], corn_flakes: ['corn-flakes'], soybeans: ['soybeans-1'], soybean_meal_44: ['soy-meal'],
  soybean_meal_46: ['soy-meal'], soybean_meal_47: ['soy-meal'], full_fat_soy: ['soybeans-2', 'high-fat-soy'], high_fat_soy_43: ['high-fat-soy'],
  wheat_115: ['wheat'], wheat_125: ['wheat'], sunflower_meal_36: ['sunflower-meal'], ddgs: ['ddgs'], bran: ['bran'], gluten: ['gluten'],
  flour: ['flour'], soybean_oil: ['oil-2', 'oil-1'], glutofeed: ['glutofeed'], olein_oil: ['oil-2'], corn_oil: ['oil-3'], sunflower_oil: ['oil-1'] };
const specsOf = { meal: 'رطوبة 12%، نظيف، معه شهادة تحليل', corn: 'رطوبة 14% كحد أقصى، نسبة كسر قليلة', wheat: 'نظيف من الشوائب، رطوبة 12%',
  oil: 'حموضة منخفضة، التسليم في تنكات', soy: 'نظيف، رطوبة 11%', bran: 'ردة ناعمة، رطوبة 13%', flour: 'معبأ في أجولة 50 كجم' };

// ── Buy requests: [id, buyer, product, origin, tons, budget, delivery in days, payment, hours ago, more] ──
const requests = [
  ['r01', 'demo01', 'soybean_meal_46', null, 70, 25100, 3, 'transfer', 9, { specs: 'رطوبة 12% كحد أقصى', notes: 'مطلوب شهادة تحليل مع الشحنة.' }],
  ['r02', 'demo01', 'yellow_corn', null, 150, 13900, 6, 'cash', 26, {}],
  ['r03', 'demo02', 'soybean_meal_44', null, 50, 24100, 4, 'deferred', 7, {}],
  ['r04', 'demo02', 'wheat_115', 'روسي', 80, 16250, 5, 'transfer', 30, {}],
  ['r05', 'demo03', 'yellow_corn', 'أوكراني', 60, 13650, 2, 'cash', 3, { notes: 'السعر المطلوب من الميناء.' }],
  ['r06', 'demo04', 'full_fat_soy', null, 25, 27500, 7, 'transfer', 50, {}],
  ['r07', 'demo03', 'bran', null, 20, 13000, 3, 'cash', 62, { packaging: 'delivered' }],
  ['r08', 'demo08', 'ddgs', 'أمريكي', 40, 17500, 8, 'transfer', 20, {}],
  ['r09', 'demo02', 'soybean_oil', 'خام', 20, 76500, -11, 'transfer', 17 * 24, { closed: true }],
  ['r10', 'demo04', 'yellow_corn', null, 40, 14000, -6, 'cash', 13 * 24, { closed: true }],
].map(([id, buyer, product, origin, qty, budget, inDays, payment, hours, o]) => ({ ...o, id: `demo-${id}`, buyer, product, origin, qty, budget, inDays, payment, hours }));

// ── Negotiations: steps are [who, what, price per ton, hours ago]; order: [status reached, hours ago of each move] ──
const ukr = adOf('demo05', 'yellow_corn', 'أوكراني').price, sm46 = adOf('demo06', 'soybean_meal_46').price, crude = adOf('demo07', 'soybean_oil', 'خام').price;
const wheat = adOf('demo05', 'wheat_115').price, fullFat = adOf('demo08', 'full_fat_soy').price;
const deals = [
  // An offer waiting for an answer.
  { buyer: 'demo01', seller: 'demo06', request: 'demo-r01', steps: [['demo06', 'offer', 25250, 6]], note: 'جاهز للتحميل غداً، ومعه شهادة تحليل.' },
  { buyer: 'demo01', seller: 'demo08', request: 'demo-r01', steps: [['demo08', 'offer', 25450, 2.5]], note: 'السعر واصل حتى المصنع.' },
  { buyer: 'demo02', seller: 'demo06', ad: adOf('demo06', 'soybean_meal_46'), qty: 40, inDays: 3, payment: 'transfer', steps: [['demo02', 'offer', sm46 - 250, 2]] },
  // A counter-offer.
  { buyer: 'demo01', seller: 'demo05', request: 'demo-r02', steps: [['demo05', 'offer', 14050, 22], ['demo01', 'counter', 13850, 5]] },
  { buyer: 'demo03', seller: 'demo05', ad: adOf('demo05', 'yellow_corn', 'أوكراني'), qty: 60, inDays: 2, payment: 'cash',
    steps: [['demo03', 'offer', ukr - 250, 4], ['demo05', 'counter', ukr - 100, 1.5]] },
  { buyer: 'demo02', seller: 'demo07', ad: adOf('demo07', 'soybean_oil', 'خام'), qty: 20, inDays: 5, payment: 'transfer',
    steps: [['demo02', 'offer', crude - 1200, 28], ['demo07', 'counter', crude - 200, 25], ['demo02', 'counter', crude - 600, 3]] },
  // Accepted, the buyer has not completed the order yet.
  { buyer: 'demo04', seller: 'demo10', ad: adOf('demo10', 'bran'), qty: 20, inDays: 2, payment: 'cash',
    steps: [['demo04', 'offer', 12950, 10], ['demo10', 'accept', 12950, 4.5]] },
  // Declined.
  { buyer: 'demo02', seller: 'demo10', request: 'demo-r03', steps: [['demo10', 'offer', 24700, 6], ['demo02', 'decline', 24700, 5.2]] },
  { buyer: 'demo04', seller: 'demo09', ad: adOf('demo09', 'bran'), qty: 15, inDays: 1, payment: 'deferred',
    steps: [['demo04', 'offer', 12300, 33], ['demo09', 'decline', 12300, 31]] },
  // Order placed, waiting for the seller.
  { buyer: 'demo01', seller: 'demo05', ad: adOf('demo05', 'wheat_115'), qty: 100, inDays: 4, payment: 'transfer',
    steps: [['demo01', 'offer', wheat - 200, 15], ['demo05', 'counter', wheat - 50, 12], ['demo01', 'accept', wheat - 50, 4]], order: ['new', 3.5] },
  { buyer: 'demo08', seller: 'demo05', request: 'demo-r08', steps: [['demo05', 'offer', 17500, 18], ['demo08', 'accept', 17500, 8]], order: ['new', 7] },
  // Confirmed: each side sees the other's phone.
  { buyer: 'demo01', seller: 'demo06', ad: adOf('demo06', 'soybean_meal_46'), qty: 60, inDays: 2, payment: 'transfer',
    steps: [['demo01', 'offer', 25000, 56], ['demo06', 'counter', 25150, 53], ['demo01', 'accept', 25150, 51]], order: ['confirmed', 50, 47] },
  { buyer: 'demo02', seller: 'demo08', ad: adOf('demo08', 'full_fat_soy'), qty: 25, inDays: 1, payment: 'deferred',
    steps: [['demo02', 'offer', fullFat - 300, 34], ['demo08', 'accept', fullFat - 300, 30]], order: ['confirmed', 29, 26] },
  // Delivered.
  { buyer: 'demo02', seller: 'demo07', request: 'demo-r09', steps: [['demo07', 'offer', 77500, 16 * 24], ['demo02', 'counter', 76800, 15.5 * 24], ['demo07', 'accept', 76800, 15 * 24]],
    order: ['delivered', 14.8 * 24, 14.5 * 24, 11 * 24] },
  { buyer: 'demo04', seller: 'demo05', request: 'demo-r10', steps: [['demo05', 'offer', 13950, 12 * 24], ['demo04', 'accept', 13950, 11.5 * 24]],
    order: ['delivered', 11 * 24, 10 * 24, 6 * 24] },
];

// ── Questions about hidden prices: [ad, buyer, asked hours ago, answer, answered hours ago] ──
const gluten = adOf('demo06', 'gluten').id, refined = adOf('demo07', 'soybean_oil', 'مكرر').id, localSoy = adOf('demo10', 'full_fat_soy').id;
const priceRequests = [
  [gluten, 'demo01', 1.9, 42300, 1.2], [gluten, 'demo02', 1.5],
  [refined, 'demo02', 1.6, 81500, 0.9], [refined, 'demo08', 1.4, 81800, 0.8],
  [localSoy, 'demo04', 3.2, 27200, 2.1], [localSoy, 'demo03', 1.1],
];

// ── Staff decisions: [business, action, days ago, reason] ──
const decisions = [
  ['demo02', 'reject', 84, 'صورة المستند غير واضحة'], ['demo01', 'verify', 92], ['demo05', 'verify', 89], ['demo06', 'verify', 86], ['demo02', 'verify', 80],
  ['demo07', 'verify', 70], ['demo08', 'reject', 62, 'الاسم في المستند لا يطابق اسم الشركة'], ['demo08', 'verify', 58],
];

const searches = [
  ['demo01', 'demo-search-1', 14, { materialId: 'yellow_corn', maxPrice: 14100 }],
  ['demo02', 'demo-search-2', 30, { materialId: 'soybeans', verifiedOnly: true }],
  ['demo04', 'demo-search-3', 9, { query: 'ردة', maxPrice: 13200 }],
];

/** A picture of tool/demo-assets, as the app stores photos. */
const picture = (name) => readFileSync(name === 'trucks' ? join(root, 'web/banners/sell.jpg') // Unsplash, web/banners/CREDITS.txt
  : join(root, 'tool/demo-assets', name.startsWith('demo') ? `logos/${name}.png` : `photos/${name}.jpg`)).toString('base64');

/** Every document, without the tag. [contact]: the number (+20…) on all contact cards. */
export function demoDocs(contact) {
  const docs = {};
  const put = (path, data) => { if (docs[path]) throw new Error(`written twice: ${path}`); docs[path] = data; };
  // Read: what is older than a working day.
  const note = (id, to, from, type, kind, target, hours, extra) =>
    put(`notifications/${id}`, { to, from, type, kind, target, ...extra, read: hours > 8, at: hoursAgo(hours) });

  // Verification papers as the app sends them (one page each, the sample papers), and their review.
  const papers = (uid, at, review = {}) => {
    const n = uid.slice(-2);
    put(`verification/${uid}`, { status: 'pending', taxNumber: `${n}4-718-2${n}`, registerNumber: `3${n}17`,
      pages: { taxCard: 1, commercialRegister: 1 }, submittedAt: at, ...review });
    for (const [type, file] of [['taxCard', 'tax-card.jpg'], ['commercialRegister', 'register.jpg']]) {
      put(`verification/${uid}/files/${type}_1`, { type, page: 1, ...samplePage(file), uploadedAt: at });
    }
  };

  // Photos: each account's own places, as the app numbers them.
  const places = {};
  const photo = (uid, name) => {
    const place = places[uid] = (places[uid] ?? -1) + 1;
    put(`photos/${uid}_${place}`, { owner: uid, data: picture(name), at: hoursAgo(24) });
    return `${uid}_${place}.demo`;
  };
  for (const u of users) {
    put(`photos/${u.uid}_logo`, { owner: u.uid, data: picture(u.uid), at: dayStart(u.joined) });
    const mine = ads.filter((a) => a.seller === u.uid).map((a) => a.product);
    put(`users/${u.uid}`, { company: u.company, name: u.name, area: u.area, gov: u.gov, kind: u.kind, role: u.role, years: u.years, about: u.about,
      materials: [...new Set([...mine, ...u.trades])], logo: `${u.uid}_logo.demo`, gallery: u.gallery.map((p) => photo(u.uid, p)),
      createdAt: new Date(dayStart(u.joined).getTime() + 11 * 3600e3) });
    put(`users/${u.uid}/private/contact`, { phone: contact });
    // Activated for a year, as staff would: without this record an account is pending, and the market is closed to it.
    put(`accounts/${u.uid}`, { accountStatus: 'active', activatedAt: now, activatedBy: STAFF, expiresAt: new Date(now.getTime() + 365 * DAY),
      statusUpdatedAt: now, createdAt: dayStart(u.joined) });
    if (u.badge === 'waiting') papers(u.uid, hoursAgo(20));
  }
  decisions.forEach(([uid, action, days, reason], i) => {
    const log = `demo-log-${i + 1}`, at = new Date(dayStart(days).getTime() + 13 * 3600e3);
    put(`activity/${log}`, { by: STAFF, byName: 'فريق التوثيق (تجريبي)', role: 'manager', kind: 'verification', action, target: uid,
      targetName: U[uid].company, ...(reason ? { reason } : {}), at });
    note(`${uid}_${log}`, uid, STAFF, action === 'verify' ? 'verified' : 'papers', 'verification', uid, (now - at) / 3600e3, reason ? { reason } : {});
    if (action !== 'verify') return; // every refused one was verified later
    Object.assign(docs[`users/${uid}`], { verified: true, verifiedAt: at, adminLog: log });
    papers(uid, new Date(at.getTime() - 2 * DAY), { status: 'approved', decidedAt: at, decidedBy: STAFF, adminLog: log });
  });

  for (const [i, a] of ads.entries()) {
    const s = U[a.seller], p = P[a.product], published = hoursAgo(a.hours);
    const packaging = a.packaging ?? p.packaging;
    const pics = a.photos ?? [photosOf[a.product][i % photosOf[a.product].length]];
    put(`ads/${a.id}`, { sellerId: a.seller, company: s.company, sellerLogo: `${a.seller}_logo.demo`, area: s.area, gov: s.gov, materialId: a.product,
      origin: a.origin, specs: a.specs ?? specsOf[p.icon], packaging, qty: a.qty, minOrder: a.minOrder ?? 10, hidePrice: a.hide === true,
      price: a.hide ? null : a.price, payments: a.payments ?? (i % 3 ? ['cash', 'transfer'] : ['cash', 'transfer', 'deferred']),
      deliveryDays: packaging === 'delivered' ? a.deliveryDays ?? 1 : 0, photos: pics.map((x) => photo(a.seller, x)), notes: a.notes ?? '', active: true,
      priceAt: published, publishedAt: published, expiresAt: new Date(published.getTime() + DAY), createdAt: hoursAgo(Math.max(a.hours, a.listed * 24)) });
    if (a.hide) continue;
    const history = (n, price, at) => put(`priceHistory/${a.id}-${n}`, { adId: a.id, sellerId: a.seller, materialId: a.product, price, qty: a.qty, at });
    history(1, a.price, published);
    if (i % 3 === 0 && a.listed > 3) history(2, r50(a.price * trend[a.product][3]), hoursAgo(a.hours + 72));
    const left = 24 - a.hours;
    if (left > 0 && left <= 4) { // the app's own reminder (lib/features/notifications/domain/reminders.dart)
      const hours = Math.floor(left);
      note(`${a.seller}_expiry_${a.id}_${published.getTime() + DAY}`, a.seller, a.seller, 'expiry', 'myAds', a.id, 0.1, { title: 'إعلانك ينتهي قريباً',
        text: `إعلان ${p.name}: باقي ${hours === 2 ? 'ساعتين' : `${hours} ساعات`} ثم يختفي من السوق. جدّده بضغطة ليظل ظاهراً للمشترين.` });
    }
  }

  // 30 days of averages that end exactly at today's average of the live ads (statsOf in market_rules.dart).
  for (const p of products) {
    const live = ads.filter((a) => a.product === p.id && !a.hide && a.hours < 24).map((a) => a.price);
    const avg = live.reduce((x, y) => x + y, 0) / live.length;
    put(`prices/${p.id}`, { days: Object.fromEntries(trend[p.id].map((f, d) => [dayKey(dayStart(d)), Math.round(avg * f / 10) * 10]).reverse()) });
  }

  for (const r of requests) {
    const b = U[r.buyer], delivery = daysAhead(r.inDays);
    put(`requests/${r.id}`, { buyerId: r.buyer, company: b.company, area: b.area, gov: b.gov, materialId: r.product, origin: r.origin, qty: r.qty,
      specs: r.specs ?? '', packaging: r.packaging ?? null, budget: r.budget, deliveryDate: delivery, payment: r.payment, notes: r.notes ?? '',
      open: !r.closed, createdAt: hoursAgo(r.hours) });
    for (const s of users) { // everyone who sells it
      if (r.closed || s.role === 'buy' || s.uid === r.buyer || !docs[`users/${s.uid}`].materials.includes(r.product)) continue;
      note(`${s.uid}_request_${r.id}`, s.uid, s.uid, 'request', 'request', r.id, Math.max(0.1, r.hours - 0.2), { title: `طلب شراء جديد: ${P[r.product].name}`,
        text: `${b.company} يطلب ${tons(r.qty)} ${P[r.product].name}${r.origin ? ` ${r.origin}` : ''} في ${b.area}، التسليم ${dayLabel(delivery)}. اضغط لترسل عرضك.` });
    }
  }

  for (const [uid, id, days, f] of searches) {
    const same = { origin: null, packaging: null, gov: null, area: null, minPrice: null, maxPrice: f.maxPrice ?? null, minQty: null, maxQty: null,
      verifiedOnly: f.verifiedOnly ?? false, visiblePriceOnly: false };
    const saved = { owner: uid, product: f.materialId ?? '', words: searchTokens(f.query ?? ''), ...same,
      filters: { query: f.query ?? '', materialId: f.materialId ?? null, ...same, sort: 'price' }, createdAt: hoursAgo(days * 24) };
    put(`users/${uid}/searches/${id}`, saved);
    for (const a of ads) { // listed since then, within the 3 days the app looks back
      const ad = docs[`ads/${a.id}`], hours = Math.max(a.hours, a.listed * 24);
      if (a.seller === uid || hours > 72 || a.hours >= 24
        || !search.savedSearchFits(saved, ad, { productName: P[a.product].name, sellerVerified: U[a.seller].badge === 'yes' })) continue;
      note(`${uid}_search_${a.id}`, uid, uid, 'search', 'ad', a.id, hours - 0.1, { title: 'إعلان جديد يناسب بحثك',
        text: `${ad.company}: ${P[a.product].name} ${tons(ad.qty)} ${ad.price === null ? 'السعر عند الطلب' : `بسعر ${perTon(ad.price)}`} في ${ad.area}.` });
    }
  }

  for (const [adId, buyer, asked, price, answered] of priceRequests) {
    const ad = docs[`ads/${adId}`], id = `${adId}_${buyer}`, { materialId, sellerId } = ad;
    put(`priceRequests/${id}`, { adId, sellerId, buyerId: buyer, parties: [buyer, sellerId], buyerCompany: U[buyer].company, sellerCompany: ad.company,
      materialId, status: price ? 'answered' : 'asked', askedAt: hoursAgo(asked), ...(price ? { price, answeredAt: hoursAgo(answered) } : {}) });
    note(`${id}_asked`, sellerId, buyer, 'price-request', 'priceRequest', id, asked, { company: U[buyer].company, materialId });
    if (price) {
      note(`${id}_answered`, buyer, sellerId, 'price-reply', 'ad', adId, answered, { company: ad.company, materialId, price });
      docs[`notifications/${id}_asked`].read = true; // answered, so seen
    }
  }

  deals.forEach((d, i) => {
    const n = String(i + 1).padStart(2, '0'), id = `demo-deal-${n}`;
    const orderId = `${(36 ** 5 + (i + 1) * 104729123).toString(36)}-demo`; // the app shows the first 6 characters as the order number
    const r = requests.find((x) => x.id === d.request);
    const materialId = r?.product ?? d.ad.product, qty = r?.qty ?? d.qty, parties = [d.buyer, d.seller];
    const companies = { buyerCompany: U[d.buyer].company, sellerCompany: U[d.seller].company };
    const last = d.steps.at(-1), price = last[2];
    const terms = { deliveryDate: daysAhead(r?.inDays ?? d.inDays), payment: r?.payment ?? d.payment, place: U[d.buyer].area };
    const specs = r ? r.specs ?? '' : docs[`ads/${d.ad.id}`].specs;
    const tell = (key, by, type, kind, target, p, hours, seen) => {
      const to = by === d.buyer ? d.seller : d.buyer;
      note(key, to, by, type, kind, target, hours, { company: U[by].company, materialId, price: p, qty, toBuyer: to === d.buyer });
      if (seen) docs[`notifications/${key}`].read = true;
    };
    d.steps.forEach(([by, kind, p, hours], k) => {
      put(`negotiations/${id}/steps/s${k + 1}`, { by, kind, price: p, qty, ...(kind === 'offer' ? { note: d.note ?? '' } : {}), at: hoursAgo(hours) });
      tell(`${id}_s${k + 1}`, by, kind, 'negotiation', id, p, hours, k < d.steps.length - 1 || d.order); // answered, so seen
    });
    const status = { accept: 'agreed', decline: 'declined' }[last[1]] ?? 'negotiating';
    const lastBy = d.steps.findLast((s) => s[1] === 'offer' || s[1] === 'counter')[0];
    put(`negotiations/${id}`, { buyerId: d.buyer, sellerId: d.seller, parties, ...companies, materialId, specs, price, qty, ...terms, note: d.note ?? '',
      ...(r ? { requestId: r.id } : { adId: d.ad.id }), status, lastBy, lastStep: `s${d.steps.length}`, createdAt: hoursAgo(d.steps[0][3]),
      updatedAt: hoursAgo(d.order ? d.order[1] : last[3]), ...(d.order ? { orderId } : {}) });
    if (!d.order) return;
    const [reached, ...hours] = d.order;
    const moves = ['new', 'confirmed', 'delivered'].slice(0, hours.length);
    const mover = { new: d.buyer, confirmed: d.seller, delivered: d.buyer };
    put(`orders/${orderId}`, { negotiationId: id, buyerId: d.buyer, sellerId: d.seller, parties, ...companies, materialId, specs, qty, price, total: qty * price,
      ...terms, status: reached, ...(reached === 'new' ? {} : { updatedBy: mover[reached] }), createdAt: hoursAgo(hours[0]), updatedAt: hoursAgo(hours.at(-1)) });
    put(`orders/${orderId}/contacts/${d.buyer}`, { phone: contact });
    if (reached !== 'new') put(`orders/${orderId}/contacts/${d.seller}`, { phone: contact });
    moves.forEach((m, k) => tell(`${orderId}_${m}`, mover[m], `order-${m}`, 'order', orderId, price, hours[k], k < moves.length - 1));
  });
  return docs;
}

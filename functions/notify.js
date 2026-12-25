// Notifications, created only here (database triggers and schedules), never by the app.
// Each one is an in-app notification (notifications/{id}); pushNotification in index.js sends it to the phone
// unless the user switched that topic off. kind + target open the right screen (screenFor in
// lib/features/notifications/presentation/notifications_screen.dart).
const { onDocumentCreated, onDocumentUpdated, onDocumentWritten } = require('firebase-functions/v2/firestore');
const { onSchedule } = require('firebase-functions/v2/scheduler');
const { getFirestore, FieldValue, Timestamp } = require('firebase-admin/firestore');
const { perTon, tons, fmt, dayLabel } = require('./text');
const { savedSearchFits } = require('./search');
const { functionsNotify, productName } = require('./lookup');

const db = getFirestore();
const HOUR = 3600e3;

// ── Helpers ─────────────────────────────────────────────────────────────────────────────────────

/** Writes one notification per recipient (at most 500 per batch). Never notifies anyone about their own action. */
async function notify(recipients, n, actor = null) {
  if (!(await functionsNotify())) return; // the phones write them
  const to = [...new Set(recipients)].filter((uid) => uid && uid !== actor);
  for (let i = 0; i < to.length; i += 450) {
    const b = db.batch();
    for (const uid of to.slice(i, i + 450)) {
      b.set(db.collection('notifications').doc(), {
        to: uid, type: n.type, title: n.title, text: n.text, kind: n.kind, target: n.target ?? '',
        // What the phone's lock screen names (push-payload.js); the text above is for inside the app.
        company: n.company ?? '', materialId: n.materialId ?? '', toBuyer: n.toBuyer ?? false,
        read: false, at: FieldValue.serverTimestamp(),
      });
    }
    await b.commit();
  }
}

const other = (d, uid) => (uid === d.buyerId ? d.sellerId : d.buyerId);
const companyOf = (d, uid) => (uid === d.buyerId ? d.buyerCompany : d.sellerCompany) || 'الطرف الآخر';

// ── Seller: a new buyer request for a product they sell ─────────────────────────────────────────

exports.onRequestCreated = onDocumentCreated('requests/{id}', async (event) => {
  const r = event.data?.data();
  if (!r) return;
  const sellers = await db.collection('users').where('materials', 'array-contains', r.materialId).get();
  const product = await productName(r.materialId);
  const origin = r.origin ? ` ${r.origin}` : '';
  await notify(sellers.docs.filter((d) => d.get('role') !== 'buy').map((d) => d.id), {
    type: 'request', kind: 'request', target: event.params.id,
    title: `طلب شراء جديد: ${product}`,
    text: `${r.company || 'مشترٍ'} يطلب ${tons(r.qty)} ${product}${origin} في ${r.area}، التسليم ${dayLabel(r.deliveryDate)}. `
      + 'اضغط لترسل عرضك.',
  }, r.buyerId);
});

// ── Both sides of a negotiation: offer, counter-offer, accepted, declined, cancelled ────────────
// Every move adds a step (negotiations/{id}/steps) written in the same batch as the change, so the step
// says who acted; the negotiation already holds the result.

exports.onDealStep = onDocumentCreated('negotiations/{id}/steps/{step}', async (event) => {
  const s = event.data?.data();
  if (!s) return;
  const d = (await db.doc(`negotiations/${event.params.id}`).get()).data();
  if (!d) return;
  const who = companyOf(d, s.by);
  const to = other(d, s.by);
  const product = await productName(d.materialId);
  const deal = `${tons(s.qty ?? d.qty)} ${product}`;
  const toBuyer = to === d.buyerId;
  const n = { kind: 'negotiation', target: event.params.id, company: who, materialId: d.materialId, toBuyer };
  switch (s.kind) {
    case 'offer':
      Object.assign(n, toBuyer
        ? { type: 'offer', title: 'عرض جديد على طلبك', text: `${who} يعرض ${deal} بسعر ${perTon(s.price)}. اضغط لترى العرض وترد عليه.` }
        : { type: 'offer', title: 'عرض جديد على إعلانك', text: `${who} يعرض ${perTon(s.price)} لشراء ${deal}. اضغط لترد عليه.` });
      break;
    case 'counter':
      Object.assign(n, { type: 'counter', title: 'رد بسعر جديد', text: `${who} يقترح ${perTon(s.price)} لـ ${deal}. اضغط لتقبل أو ترد.` });
      break;
    case 'accept':
      Object.assign(n, {
        type: 'accept', title: 'تم قبول العرض',
        text: `${who} وافق على ${perTon(d.price)} لـ ${deal}. ` + (toBuyer ? 'أكمل الطلبية الآن.' : 'سيرسل لك المشتري الطلبية.'),
      });
      break;
    case 'decline':
      Object.assign(n, { type: 'decline', title: 'تم رفض العرض', text: `${who} رفض العرض على ${deal}. يمكنك البحث عن عروض أخرى.` });
      break;
    case 'cancel':
      Object.assign(n, { type: 'cancel', title: 'أُلغي التفاوض', text: `${who} أنهى التفاوض على ${deal}.` });
      break;
    default:
      return;
  }
  await notify([to], n, s.by);
});

// ── Hidden prices: a buyer asks, the seller answers ────────────────────────────────────────────

exports.onPriceRequestCreated = onDocumentCreated('priceRequests/{id}', async (event) => {
  const r = event.data?.data();
  if (!r) return;
  const product = await productName(r.materialId);
  await notify([r.sellerId], {
    type: 'price-request', kind: 'priceRequest', target: event.params.id, company: r.buyerCompany, materialId: r.materialId,
    title: 'طلب سعر على إعلانك',
    text: `${r.buyerCompany || 'مشترٍ'} يسأل عن سعر ${product}. اضغط لترسل له السعر.`,
  }, r.buyerId);
});

exports.onPriceRequestAnswered = onDocumentUpdated('priceRequests/{id}', async (event) => {
  const before = event.data?.before.data(), r = event.data?.after.data();
  if (!r || before?.status === 'answered' || r.status !== 'answered') return;
  const product = await productName(r.materialId);
  await notify([r.buyerId], {
    type: 'price-reply', kind: 'ad', target: r.adId, company: r.sellerCompany, materialId: r.materialId,
    title: 'وصلك السعر',
    text: `${r.sellerCompany || 'البائع'}: سعر ${product} ${perTon(r.price)}. اضغط لترى الإعلان وترسل عرضك.`,
  }, r.sellerId);
});

// ── Orders ─────────────────────────────────────────────────────────────────────────────────────

exports.onOrderCreated = onDocumentCreated('orders/{id}', async (event) => {
  const o = event.data?.data();
  if (!o) return;
  const product = await productName(o.materialId);
  await notify([o.sellerId], {
    type: 'order-new', kind: 'order', target: event.params.id, company: o.buyerCompany, materialId: o.materialId,
    title: 'طلبية جديدة',
    text: `${o.buyerCompany || 'المشتري'} أرسل طلبية ${tons(o.qty)} ${product} بإجمالي ${fmt(o.total)} جنيه، `
      + `التسليم ${dayLabel(o.deliveryDate)}. اضغط لتأكيدها.`,
  }, o.buyerId);
});

exports.onOrderUpdated = onDocumentUpdated('orders/{id}', async (event) => {
  const before = event.data?.before.data(), o = event.data?.after.data();
  if (!o || before?.status === o.status) return;
  const product = await productName(o.materialId);
  const what = `طلبية ${tons(o.qty)} ${product}`;
  // updatedBy says who moved it; orders saved before it existed tell both sides.
  const by = o.updatedBy ?? null;
  const who = by ? companyOf(o, by) : 'أحد الطرفين';
  const n = { kind: 'order', target: event.params.id, company: who, materialId: o.materialId };
  switch (o.status) {
    case 'confirmed':
      Object.assign(n, { type: 'order-confirmed', title: 'تم تأكيد طلبيتك', text: `${who} أكد ${what}. يمكنك الآن رؤية رقم هاتفه للتنسيق.` });
      break;
    case 'delivered':
      Object.assign(n, { type: 'order-delivered', title: 'تم تسليم الطلبية', text: `سجّل ${who} أن ${what} تم تسليمها.` });
      break;
    case 'cancelled':
      Object.assign(n, { type: 'order-cancelled', title: 'أُلغيت الطلبية', text: `${who} ألغى ${what}.` });
      break;
    default:
      return;
  }
  await notify(by ? [other(o, by)] : [o.buyerId, o.sellerId], n, by);
});

// ── Verification result ────────────────────────────────────────────────────────────────────────

exports.onReviewDecided = onDocumentUpdated('moderation/{uid}', async (event) => {
  const before = event.data?.before.data() ?? {}, m = event.data?.after.data();
  if (!m || before.papers === m.papers || !['approved', 'rejected'].includes(m.papers)) return;
  const reason = m.papersReason ? ` السبب: ${m.papersReason}.` : '';
  const n = m.papers === 'approved'
    ? { type: 'verified', title: 'مبروك! تم توثيق حسابك', text: 'أصبحت علامة "موثّق" تظهر بجانب اسمك وعلى إعلاناتك وعروضك.' }
    : before.papers === 'approved'
      ? { type: 'papers', title: 'أُزيلت علامة "موثّق"', text: `أُزيلت علامة التوثيق من حسابك.${reason} يمكنك رفع المستندات مرة أخرى من حسابك.` }
      : { type: 'papers', title: 'لم نتمكن من توثيق حسابك', text: `راجعنا مستنداتك ولم نتمكن من توثيق حسابك.${reason} أعد رفع المستندات من حسابك.` };
  await notify([event.params.uid], { ...n, kind: 'verification', target: event.params.uid });
});

// ── Account activation ─────────────────────────────────────────────────────────────────────────

/** The business, when staff activate its account (again). Not the existing accounts the migration script activated. */
exports.onAccountActivated = onDocumentWritten('accounts/{uid}', async (event) => {
  const before = event.data?.before.data(), a = event.data?.after.data();
  if (a?.accountStatus !== 'active' || before?.accountStatus === 'active' || a.activatedBy === 'migration') return;
  await notify([event.params.uid], {
    type: 'activated', kind: 'account', target: event.params.uid,
    title: 'تم تفعيل حسابك', text: 'تم تفعيل حسابك بنجاح، يمكنك الآن تسجيل الدخول.',
  });
});

/** Daily: active accounts past their end become expired. The rules already block them from that moment;
 *  this keeps the status (and the dashboard's lists) right without anyone opening the dashboard. */
exports.expireAccounts = onSchedule({ schedule: 'every day 00:05', timeZone: 'Africa/Cairo' }, async () => {
  const now = Timestamp.now();
  // shortcut: filters the end date here, not in the query (that needs a composite index); fine for thousands of accounts.
  const active = await db.collection('accounts').where('accountStatus', '==', 'active').get();
  const late = active.docs.filter((d) => d.get('expiresAt') && d.get('expiresAt').toMillis() <= now.toMillis());
  for (let i = 0; i < late.length; i += 450) {
    const b = db.batch();
    for (const d of late.slice(i, i + 450)) b.update(d.ref, { accountStatus: 'expired', statusUpdatedAt: FieldValue.serverTimestamp() });
    await b.commit();
  }
});

// ── New ads: saved searches that fit ───────────────────────────────────────────────────────────

exports.notifySavedSearches = onDocumentCreated('ads/{id}', async (event) => {
  const ad = event.data?.data();
  if (!ad) return;
  const saved = await db.collectionGroup('searches').where('product', 'in', [ad.materialId, '']).get();
  if (saved.empty) return;
  const [name, seller] = await Promise.all([productName(ad.materialId), db.doc(`users/${ad.sellerId}`).get()]);
  const ctx = { productName: name, sellerVerified: seller.get('verified') === true };
  const owners = saved.docs.filter((d) => savedSearchFits(d.data(), ad, ctx)).map((d) => d.get('owner'));
  const price = ad.price == null ? 'السعر عند الطلب' : `بسعر ${perTon(ad.price)}`;
  await notify(owners, {
    type: 'search', kind: 'ad', target: event.params.id,
    title: 'إعلان جديد يناسب بحثك',
    text: `${ad.company || 'بائع'}: ${name} ${tons(ad.qty)} ${price} في ${ad.area}.`,
  }, ad.sellerId);
});

// ── Reminders (every hour) ─────────────────────────────────────────────────────────────────────

/** Sellers, 4 hours before an ad leaves the market (adLife and expiryWarning in market_rules.dart). */
exports.remindExpiringAds = onSchedule({ schedule: 'every 60 minutes', timeZone: 'Africa/Cairo' }, async () => {
  const now = Date.now();
  const soon = await db.collection('ads')
    .where('expiresAt', '>', Timestamp.fromMillis(now))
    .where('expiresAt', '<=', Timestamp.fromMillis(now + 4 * HOUR)).get();
  for (const a of soon.docs) {
    const ad = a.data();
    // Once per 24 hours of life: renewing moves expiresAt, which allows a new reminder.
    if (ad.active === false || ad.remindedFor?.isEqual?.(ad.expiresAt)) continue;
    const hours = Math.max(1, Math.round((ad.expiresAt.toMillis() - now) / HOUR));
    await notify([ad.sellerId], {
      type: 'expiry', kind: 'myAds', target: a.id,
      title: 'إعلانك ينتهي قريباً',
      text: `إعلان ${await productName(ad.materialId)} يختفي من السوق خلال ${hours === 1 ? 'ساعة' : `${hours} ساعات`}. `
        + 'جدّده بضغطة ليظل ظاهراً للمشترين.',
    });
    await a.ref.update({ remindedFor: ad.expiresAt });
  }
});

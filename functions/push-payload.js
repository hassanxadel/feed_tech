// What a phone notification says and how it is sent to iPhone, Android and the web. The one place for it: the Cloud
// Function (index.js, Blaze) requires this file, and the free Apps Script sender has it pasted beside
// tool/apps-script/push-sender.gs (docs/NOTIFICATIONS.md). So plain JavaScript only: no other require, no Node.

const APP_URL = 'https://feedtech-prod.web.app';

// Title and what to do, per type (titles as in lib/features/notifications/domain/notification_text.dart). The lock
// screen is seen by anyone near the phone: it names the other company and the product, never a price, a quantity, a
// reason or a phone number. Those are in the app.
const PUSH_WORDS = {
  'offer': ['عرض جديد على إعلانك', 'اضغط لترى العرض وترد عليه.'],
  'counter': ['رد بسعر جديد', 'اضغط لترى السعر وترد عليه.'],
  'accept': ['تم قبول العرض', 'اضغط لتكمل.'],
  'decline': ['تم رفض العرض', 'يمكنك البحث عن عروض أخرى.'],
  'cancel': ['أُلغي التفاوض', 'اضغط لترى التفاصيل.'],
  'price-request': ['طلب سعر على إعلانك', 'اضغط لترسل له السعر.'],
  'price-reply': ['وصلك السعر', 'اضغط لترى السعر وترسل عرضك.'],
  'order-new': ['طلبية جديدة', 'اضغط لتأكيدها.'],
  'order-confirmed': ['تم تأكيد طلبيتك', 'يمكنك الآن رؤية رقم هاتفه للتنسيق.'],
  'order-delivered': ['تم تسليم الطلبية', 'اضغط لترى التفاصيل.'],
  'order-cancelled': ['أُلغيت الطلبية', 'اضغط لترى التفاصيل.'],
  'activated': ['تم تفعيل حسابك', 'أهلاً بك في سوق فيد تك.'],
  'renewed': ['تم تمديد تفعيل حسابك', 'اضغط لترى التفاصيل.'],
  'renew-soon': ['حسابك هيحتاج إعادة تفعيل بعد 3 أيام', 'كلّمنا على واتساب.'],
  'renew-today': ['حسابك محتاج إعادة تفعيل النهارده', 'كلّمنا على واتساب.'],
  'verified': ['مبروك! تم توثيق حسابك', 'أصبحت علامة "موثّق" تظهر بجانب اسمك.'],
  'revoked': ['أُزيلت علامة "موثّق"', 'اضغط لترى التفاصيل.'],
  'papers': ['لم نتمكن من توثيق حسابك', 'اضغط لترى التفاصيل.'],
};

/** Without anything that could be a phone number: 9 digits or more (Western or Arabic), however they are spaced. */
function noPhone(s) {
  return String(s || '')
    .replace(/[+(]?[0-9٠-٩۰-۹](?:[\s().\-]*[0-9٠-٩۰-۹]){8,}/g, '')
    .replace(/\s+/g, ' ').trim();
}

/** Title and body of notification [n] (a notifications/{id} document). [product]: the name of its materialId. */
function pushText(n, product) {
  const words = PUSH_WORDS[n.type];
  // What a business's own phone reminds it of (a new request or ad, an ad about to end, the monthly report, the test)
  // has its words in it: what every member of the market sees, or the business's own.
  if (!words) return { title: noPhone(n.title) || 'فيد تك', body: noPhone(n.text).slice(0, 180) };
  const about = [n.company, product].map(noPhone).filter(Boolean).join(': ');
  return {
    title: n.type === 'offer' && n.toBuyer ? 'عرض جديد على طلبك' : words[0],
    body: (about ? about + '. ' : '') + words[1],
  };
}

/** The switch in حسابي › التنبيهات a type belongs to (pushTopics in lib/features/notifications/domain). */
function topicOf(type) {
  if (type === 'test') return ''; // asked for just now: never muted
  if (type === 'request') return 'requests';
  if (['offer', 'counter', 'accept', 'decline', 'cancel'].includes(type)) return 'offers';
  if (type === 'price-request' || type === 'price-reply') return 'prices';
  if (String(type).startsWith('order')) return 'orders';
  if (type === 'expiry') return 'ads';
  if (type === 'search') return 'searches';
  return 'account'; // activated, renewed, verified, papers, report
}

/**
 * The devices to send [n] to: none when it was read in the app already, or its topic is off, or it is "كمّل بياناتك"
 * (type profile), which is for inside the app only. [push]: private/push. Only
 * the 10 added last: its owner writes the list, and thousands of made-up ones would use up the day's sends for everyone,
 * the sign-up codes too.
 */
function pushTokens(n, push) {
  const p = push || {};
  return n.read || n.type === 'profile' || (p.muted || []).includes(topicOf(n.type)) ? [] : (p.tokens || []).slice(-10);
}

/** The FCM message for one device: valid both for the HTTP v1 API and for the Admin SDK. */
function pushMessage(token, id, n, product) {
  // Opens the right screen when tapped (screenFor in lib/features/notifications/presentation).
  const data = { kind: String(n.kind || ''), target: String(n.target || ''), id: String(id) };
  const query = Object.keys(data).map((k) => k + '=' + encodeURIComponent(data[k])).join('&');
  return {
    token,
    notification: pushText(n, product),
    data,
    // The channel MainActivity creates; the icon and its color are in AndroidManifest.xml.
    android: { priority: 'high', notification: { channelId: 'feedtech', sound: 'default', tag: data.id } },
    apns: {
      headers: { 'apns-push-type': 'alert', 'apns-priority': '10' },
      // shortcut: the icon shows 1 for "something new", not how many; count the unread ones if users ask for it.
      payload: { aps: { sound: 'default', badge: 1, 'mutable-content': 1 } },
    },
    webpush: {
      headers: { Urgency: 'high' },
      notification: { icon: '/icons/Icon-192.png', badge: '/icons/badge-96.png', tag: data.id, lang: 'ar', dir: 'rtl' },
      fcmOptions: { link: APP_URL + '/?' + query }, // FCM refuses a link that is not https
    },
  };
}

/** Whether FCM's error means this device is gone. Never for a refused message or a wrong key: its tokens still work. */
function deadToken(error) {
  return /UNREGISTERED|registration-token-not-registered|invalid-registration-token|not a valid FCM registration token/i
    .test(String(error || ''));
}

if (typeof module !== 'undefined') module.exports = { PUSH_WORDS, pushText, topicOf, pushTokens, pushMessage, deadToken };

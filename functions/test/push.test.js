// node --test (from functions/): what a phone notification says and carries, for both senders.
const test = require('node:test');
const assert = require('node:assert/strict');
const { readFileSync } = require('node:fs');
const { dirname } = require('node:path');
// Not exported by the package, so by its place on disk.
const { validateMessage } = require(`${dirname(require.resolve('firebase-admin/messaging'))}/messaging-internal.js`);
const { PUSH_WORDS, pushText, topicOf, pushTokens, pushMessage, deadToken } = require('../push-payload');

const offer = { to: 'ali', type: 'offer', kind: 'negotiation', target: 'd1', company: 'الدلتا للأعلاف', materialId: 'yellow_corn',
  price: 24000, qty: 50, toBuyer: false, read: false };
const message = (n = offer) => pushMessage('t1', 'd1_s1', n, 'ذرة صفراء');

test('TC-PUSH-01 the iPhone, Android and web fields of a message', () => {
  const m = message();
  assert.deepEqual(m.apns.headers, { 'apns-push-type': 'alert', 'apns-priority': '10' });
  assert.deepEqual(m.apns.payload.aps, { sound: 'default', badge: 1, 'mutable-content': 1 });
  assert.deepEqual(m.android, { priority: 'high', notification: { channelId: 'feedtech', sound: 'default', tag: 'd1_s1' } });
  assert.equal(m.webpush.headers.Urgency, 'high');
  assert.deepEqual([m.webpush.notification.lang, m.webpush.notification.dir], ['ar', 'rtl']);
  // FCM refuses the whole message for a link that is not https: then nobody would get anything.
  const link = new URL(m.webpush.fcmOptions.link);
  assert.equal(link.protocol, 'https:');
  assert.deepEqual(Object.fromEntries(link.searchParams), { kind: 'negotiation', target: 'd1', id: 'd1_s1' });
  assert.deepEqual(m.data, { kind: 'negotiation', target: 'd1', id: 'd1_s1' });
  for (const v of Object.values(message({ type: 'test' }).data)) assert.equal(typeof v, 'string', 'FCM takes only strings');
  validateMessage(m); // the Admin SDK's own check: throws if the Cloud Function could not send it
});

test('TC-PUSH-02 Arabic title and body: what happened, with whom, about which product', () => {
  assert.deepEqual(message().notification,
    { title: 'عرض جديد على إعلانك', body: 'الدلتا للأعلاف: ذرة صفراء. اضغط لترى العرض وترد عليه.' });
  assert.equal(message({ ...offer, toBuyer: true }).notification.title, 'عرض جديد على طلبك');
  assert.equal(pushText({ type: 'order-new', company: 'النيل' }, 'كسب صويا').body, 'النيل: كسب صويا. اضغط لتأكيدها.');
  assert.equal(pushText({ type: 'offer' }).body, 'اضغط لترى العرض وترد عليه.', 'an old one without a company');
  // A reminder this business's own phone wrote has its words already.
  assert.deepEqual(pushText({ type: 'request', title: 'طلب شراء جديد: ردة', text: 'النيل يطلب 50 طن ردة في طنطا.' }),
    { title: 'طلب شراء جديد: ردة', body: 'النيل يطلب 50 طن ردة في طنطا.' });
});

test('TC-PUSH-03 nothing private on the lock screen: no price, quantity, reason or phone number', () => {
  for (const type of Object.keys(PUSH_WORDS)) {
    const { title, body } = pushText({ ...offer, type, title: 'ت', text: 'بإجمالي 1,200,000 جنيه', reason: 'السجل منتهٍ' }, 'ذرة صفراء');
    assert.ok(title && body, type);
    assert.doesNotMatch(`${title} ${body}`, /جنيه|طن|24|50|1,200|السجل|ادفع|اشتراك/, type);
  }
  for (const phone of ['01012345678', '+20 101 234 5678', '010-1234-5678', '(010) 12345678', '٠١٠١٢٣٤٥٦٧٨', '00201012345678']) {
    for (const n of [{ ...offer, company: `الدلتا ${phone}` }, { type: 'request', title: `طلب ${phone}`, text: `اتصل ${phone} الآن` }]) {
      const { title, body } = pushText(n, 'ذرة صفراء');
      assert.doesNotMatch(`${title} ${body}`, /[0-9٠-٩]/, phone);
    }
  }
  assert.equal(pushText({ type: 'search', title: 'إعلان', text: 'ذرة 200 طن بسعر 24,500 جنيه' }).body, 'ذرة 200 طن بسعر 24,500 جنيه');
});

test('TC-PUSH-04 each type follows its switch; the test notification follows none', () => {
  // The switches of the settings screen, as firestore.rules lists them.
  const rules = readFileSync(`${__dirname}/../../firestore.rules`, 'utf8');
  const topics = rules.match(/function pushTopics\(\) \{ return (\[.*?\]);/)[1];
  for (const type of [...Object.keys(PUSH_WORDS), 'request', 'search', 'expiry', 'report']) {
    assert.ok(topics.includes(`'${topicOf(type)}'`), `${type} → ${topicOf(type)}`);
  }
  assert.deepEqual(pushTokens(offer, { tokens: ['a', 'b'] }), ['a', 'b']);
  assert.deepEqual(pushTokens(offer, { tokens: ['a'], muted: ['offers'] }), []);
  assert.deepEqual(pushTokens({ ...offer, read: true }, { tokens: ['a'] }), []);
  assert.deepEqual(pushTokens({ type: 'test' }, { tokens: ['a'], muted: ['account', 'offers'] }), ['a']);
  assert.deepEqual(pushTokens({ type: 'profile' }, { tokens: ['a'] }), []); // "كمّل بياناتك" never rings a phone
  assert.deepEqual(pushTokens(offer, undefined), []);
  // A list stuffed with made-up devices costs 10 sends, not thousands.
  const many = Array.from({ length: 5000 }, (_, i) => `t${i}`);
  assert.deepEqual(pushTokens(offer, { tokens: many }), many.slice(-10));
});

test('TC-PUSH-05 only a device that is really gone is forgotten', () => {
  assert.ok(deadToken('{"error":{"code":404,"status":"NOT_FOUND","details":[{"errorCode":"UNREGISTERED"}]}}'));
  assert.ok(deadToken('messaging/registration-token-not-registered Requested entity was not found.'));
  assert.ok(deadToken('messaging/invalid-argument The registration token is not a valid FCM registration token'));
  assert.ok(!deadToken('messaging/invalid-argument Invalid value at webpush.fcm_options.link'));
  assert.ok(!deadToken('{"error":{"code":403,"status":"PERMISSION_DENIED"}}'));
  assert.ok(!deadToken(undefined) && !deadToken(''));
});

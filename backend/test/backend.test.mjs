// Backend tests against the Auth and Firestore emulators:
//   cd backend && npm run test:emulators
// Every test makes its own phone numbers and accounts, and moves its own clock.

import assert from 'node:assert/strict';
import { before, describe, test } from 'node:test';
import { initializeApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { Timestamp, getFirestore } from 'firebase-admin/firestore';
import { handle } from '../src/app.mjs';
import { memorySender, messagesFor, whatsAppSender } from '../src/messages.mjs';
import { LIMITS } from '../src/otp.mjs';
import { loginName, plusMonths } from '../src/util.mjs';

process.env.FIRESTORE_EMULATOR_HOST ??= '127.0.0.1:8085';
process.env.FIREBASE_AUTH_EMULATOR_HOST ??= '127.0.0.1:9099';
const AUTH = `http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}/identitytoolkit.googleapis.com/v1`;
const app = initializeApp({ projectId: 'feedtech-prod' }, 'backend-test');
const db = getFirestore(app), auth = getAuth(app);

const T0 = Date.parse('2026-12-10T08:30:00Z'); // 10:30 in Cairo
const DAY = 86400e3;
let n = 0;
/** A fresh Egyptian mobile per call: 010 + 8 digits. */
const newPhone = () => `010${String((Date.now() % 1e5) * 100 + (n++ % 100)).padStart(8, '0')}`;

function deps() {
  const sender = memorySender();
  const d = {
    db, auth, sender, secret: 'test-secret-that-is-long-enough-1234567890', cronSecret: 'cron-secret',
    messages: messagesFor(sender), clock: T0, origins: { app: ['https://app.test'], admin: ['https://admin.test'] },
  };
  d.now = () => d.clock;
  return d;
}
async function call(d, method, path, body, headers = {}, ip = `ip-${n++}`) {
  const r = await handle(d, { method, path, headers, body: body ? JSON.stringify(body) : '', ip, query: {} });
  return { status: r.status, json: r.body ? JSON.parse(r.body) : null, headers: r.headers };
}
const lastCode = (d) => d.sender.sent.filter((m) => m.template === 'feedtech_otp').at(-1).values[0];

async function signIn(email, password) {
  const r = await fetch(`${AUTH}/accounts:signInWithPassword?key=fake`, {
    method: 'POST', body: JSON.stringify({ email, password, returnSecureToken: true }), headers: { 'Content-Type': 'application/json' },
  });
  return (await r.json()).idToken;
}
const claimsOf = (idToken) => JSON.parse(Buffer.from(idToken.split('.')[1], 'base64url').toString());

/** The OTP steps up to a token, through the HTTP surface. */
async function verified(d, phone, purpose = 'signup', ip) {
  assert.equal((await call(d, 'POST', '/otp/send', { phone, purpose }, {}, ip)).status, 200);
  const v = await call(d, 'POST', '/otp/verify', { phone, code: lastCode(d), purpose });
  assert.equal(v.status, 200);
  return v.json.otpToken;
}
/** A business that finished sign-up: account, profile, pending record. */
async function business(d, { name = 'محمود', company = 'مصنع النور' } = {}) {
  const phone = newPhone();
  const token = await verified(d, phone);
  await call(d, 'POST', '/account/create', { otpToken: token, password: 'abc12345' });
  const user = await auth.getUserByEmail(loginName(`+2${phone}`));
  await db.doc(`users/${user.uid}`).set({ name, company, gov: 'المنوفية', kinds: ['factory'] });
  d.clock += 61e3; // past the 60-second gap, so the same phone can get another code
  return { uid: user.uid, phone: `+2${phone}` };
}
async function staff(role, { disabled = false } = {}) {
  const email = `${role}-${n++}-${Date.now()}@staff.test`;
  const u = await auth.createUser({ email, password: 'staff-pass-1' });
  if (role !== 'none') await auth.setCustomUserClaims(u.uid, { role });
  await db.doc(`admins/${u.uid}`).set({ role, name: `staff ${role}`, disabled });
  return { authorization: `Bearer ${await signIn(email, 'staff-pass-1')}` };
}

before(async () => {
  await db.doc('config/subscription').set({
    planName: 'اشتراك فيد تك الشهري', price: 1800, currency: 'EGP', months: 1,
    instapayUrl: 'https://ipn.eg/S/hassanxadel48/instapay/7omJnS', instapayHandle: 'hassanxadel48@instapay',
    supportPhone: '+201000000000', headerImage: 'https://feedtech-prod.web.app/wa/plan.png',
  });
});

describe('OTP and account creation', () => {
  test('a verified phone gets a pending account with the phoneVerified claim and a custom token', async () => {
    const d = deps(), phone = newPhone();
    const token = await verified(d, phone);
    const r = await call(d, 'POST', '/account/create', { otpToken: token, password: 'feed2026x' });
    assert.equal(r.status, 200);
    const user = await auth.getUserByEmail(loginName(`+2${phone}`));
    assert.equal(user.customClaims.phoneVerified, true);
    assert.equal((await db.doc(`accounts/${user.uid}`).get()).data().accountStatus, 'pending');
    const s = await fetch(`${AUTH}/accounts:signInWithCustomToken?key=fake`, {
      method: 'POST', body: JSON.stringify({ token: r.json.customToken, returnSecureToken: true }), headers: { 'Content-Type': 'application/json' },
    });
    assert.equal(claimsOf((await s.json()).idToken).phoneVerified, true);
    const code = (await db.doc(`otpCodes/signup_2${phone}`).get()).exists;
    assert.equal(code, false, 'the code is gone once used');
  });

  test('only a hash of the code is stored', async () => {
    const d = deps(), phone = newPhone();
    await call(d, 'POST', '/otp/send', { phone, purpose: 'signup' });
    const stored = (await db.doc(`otpCodes/signup_2${phone}`).get()).data();
    assert.ok(!JSON.stringify(stored).includes(lastCode(d)));
    assert.equal(stored.hash.length, 64);
  });

  test('sign-up refuses a registered phone; reset refuses an unknown one', async () => {
    const d = deps();
    const b = await business(d);
    assert.equal((await call(d, 'POST', '/otp/send', { phone: b.phone, purpose: 'signup' })).json.error, 'already-registered');
    assert.equal((await call(d, 'POST', '/otp/send', { phone: newPhone(), purpose: 'reset' })).json.error, 'no-account');
  });

  test('a code expires after 5 minutes', async () => {
    const d = deps(), phone = newPhone();
    await call(d, 'POST', '/otp/send', { phone, purpose: 'signup' });
    d.clock += LIMITS.codeTtl;
    const r = await call(d, 'POST', '/otp/verify', { phone, code: lastCode(d), purpose: 'signup' });
    assert.deepEqual([r.status, r.json.error], [410, 'expired']);
  });

  test('five wrong tries end the code, even the right one after', async () => {
    const d = deps(), phone = newPhone();
    await call(d, 'POST', '/otp/send', { phone, purpose: 'signup' });
    const right = lastCode(d), wrong = right === '000000' ? '111111' : '000000';
    for (let left = 4; left >= 1; left--) {
      const r = await call(d, 'POST', '/otp/verify', { phone, code: wrong, purpose: 'signup' });
      assert.deepEqual([r.json.error, r.json.attemptsLeft], ['wrong-code', left]);
    }
    assert.equal((await call(d, 'POST', '/otp/verify', { phone, code: wrong, purpose: 'signup' })).json.error, 'too-many-attempts');
    assert.equal((await call(d, 'POST', '/otp/verify', { phone, code: right, purpose: 'signup' })).json.error, 'expired');
  });

  test('a code works once, and so does its token', async () => {
    const d = deps(), phone = newPhone();
    await call(d, 'POST', '/otp/send', { phone, purpose: 'signup' });
    const code = lastCode(d);
    const v = await call(d, 'POST', '/otp/verify', { phone, code, purpose: 'signup' });
    assert.equal(v.status, 200);
    assert.equal((await call(d, 'POST', '/otp/verify', { phone, code, purpose: 'signup' })).json.error, 'expired');
    assert.equal((await call(d, 'POST', '/account/create', { otpToken: v.json.otpToken, password: 'abc12345' })).status, 200);
    const again = await call(d, 'POST', '/account/create', { otpToken: v.json.otpToken, password: 'abc12345' });
    assert.deepEqual([again.status, again.json.error], [401, 'token-used']);
  });

  test('a code or token for one purpose does not serve the other', async () => {
    const d = deps();
    const b = await business(d);
    await call(d, 'POST', '/otp/send', { phone: b.phone, purpose: 'reset' });
    const code = lastCode(d);
    assert.equal((await call(d, 'POST', '/otp/verify', { phone: b.phone, code, purpose: 'signup' })).json.error, 'expired');
    const v = await call(d, 'POST', '/otp/verify', { phone: b.phone, code, purpose: 'reset' });
    const r = await call(d, 'POST', '/account/create', { otpToken: v.json.otpToken, password: 'abc12345' });
    assert.deepEqual([r.status, r.json.error], [403, 'wrong-purpose']);
  });

  test('a token expires after 10 minutes, and a forged one is refused', async () => {
    const d = deps();
    const token = await verified(d, newPhone());
    d.clock += LIMITS.tokenTtl;
    assert.equal((await call(d, 'POST', '/account/create', { otpToken: token, password: 'abc12345' })).json.error, 'token-expired');
    const [body] = token.split('.');
    const forged = `${body}.${Buffer.from('x'.repeat(32)).toString('base64url')}`;
    assert.equal((await call(d, 'POST', '/account/create', { otpToken: forged, password: 'abc12345' })).json.error, 'bad-token');
  });

  test('sends are limited: 60 s apart, 3 per phone per hour, 10 per IP per hour', async () => {
    const d = deps(), phone = newPhone(), ip = `10.1.${n++}.1`;
    await call(d, 'POST', '/otp/send', { phone, purpose: 'signup' }, {}, ip);
    const soon = await call(d, 'POST', '/otp/send', { phone, purpose: 'signup' }, {}, ip);
    assert.deepEqual([soon.status, soon.json.error, soon.json.retryAfter], [429, 'wait', 60]);
    d.clock += 61e3;
    await call(d, 'POST', '/otp/send', { phone, purpose: 'signup' }, {}, ip);
    d.clock += 61e3;
    await call(d, 'POST', '/otp/send', { phone, purpose: 'signup' }, {}, ip);
    d.clock += 61e3;
    assert.equal((await call(d, 'POST', '/otp/send', { phone, purpose: 'signup' }, {}, ip)).json.error, 'too-many-sends');
    d.clock += 3600e3;
    assert.equal((await call(d, 'POST', '/otp/send', { phone, purpose: 'signup' }, {}, ip)).status, 200, 'an hour later it works again');

    const ip2 = `10.2.${n++}.1`;
    for (let i = 0; i < LIMITS.perIpHour; i++) {
      assert.equal((await call(d, 'POST', '/otp/send', { phone: newPhone(), purpose: 'signup' }, {}, ip2)).status, 200);
    }
    assert.equal((await call(d, 'POST', '/otp/send', { phone: newPhone(), purpose: 'signup' }, {}, ip2)).json.error, 'too-many-sends');
  });

  test('bad input is refused: phone, purpose, code, password, JSON', async () => {
    const d = deps();
    assert.equal((await call(d, 'POST', '/otp/send', { phone: '0123', purpose: 'signup' })).json.error, 'bad-phone');
    assert.equal((await call(d, 'POST', '/otp/send', { phone: newPhone(), purpose: 'other' })).json.error, 'bad-purpose');
    assert.equal((await call(d, 'POST', '/otp/verify', { phone: newPhone(), code: '12ab', purpose: 'signup' })).json.error, 'bad-code');
    const token = await verified(d, newPhone());
    for (const weak of ['short1', 'onlyletters', '12345678']) {
      assert.equal((await call(d, 'POST', '/account/create', { otpToken: token, password: weak })).json.error, 'weak-password');
    }
    const r = await handle(d, { method: 'POST', path: '/otp/send', headers: {}, body: '{nope', ip: 'x', query: {} });
    assert.equal(JSON.parse(r.body).error, 'bad-json');
  });

  test('a failed WhatsApp send leaves no code behind', async () => {
    const d = deps(), phone = newPhone();
    d.sender.fail = true;
    assert.deepEqual((await call(d, 'POST', '/otp/send', { phone, purpose: 'signup' })).json, { error: 'send-failed' });
    assert.equal((await db.doc(`otpCodes/signup_2${phone}`).get()).exists, false);
  });

  test('reset sets the new password and signs every phone out', async () => {
    const d = deps();
    const b = await business(d);
    const before = (await auth.getUser(b.uid)).tokensValidAfterTime;
    const token = await verified(d, b.phone, 'reset');
    await new Promise((r) => setTimeout(r, 1100)); // sign-out times are kept to the second
    assert.equal((await call(d, 'POST', '/account/reset-password', { otpToken: token, newPassword: 'new-pass-9' })).status, 200);
    assert.ok(await signIn(loginName(b.phone), 'new-pass-9'));
    assert.equal(await signIn(loginName(b.phone), 'abc12345'), undefined);
    assert.notEqual((await auth.getUser(b.uid)).tokensValidAfterTime, before);
  });
});

describe('welcome message', () => {
  test('sent once, with the name and the plan, after the profile exists', async () => {
    const d = deps();
    const b = await business(d, { name: 'سارة' });
    const id = await signIn(loginName(b.phone), 'abc12345');
    const h = { authorization: `Bearer ${id}` };
    assert.deepEqual((await call(d, 'POST', '/account/welcome', {}, h)).json, { sent: true });
    assert.deepEqual((await call(d, 'POST', '/account/welcome', {}, h)).json, { sent: false });
    const w = d.sender.sent.filter((m) => m.template === 'feedtech_welcome');
    assert.equal(w.length, 1);
    assert.deepEqual(w[0].values, ['https://feedtech-prod.web.app/wa/plan.png', 'سارة', '1,800',
      'https://ipn.eg/S/hassanxadel48/instapay/7omJnS', 'hassanxadel48@instapay', '01000000000']);
  });

  test('a failed send is tried again next time', async () => {
    const d = deps();
    const b = await business(d);
    const h = { authorization: `Bearer ${await signIn(loginName(b.phone), 'abc12345')}` };
    d.sender.fail = true;
    assert.equal((await call(d, 'POST', '/account/welcome', {}, h)).status, 502);
    d.sender.fail = false;
    assert.deepEqual((await call(d, 'POST', '/account/welcome', {}, h)).json, { sent: true });
  });
});

describe('staff decisions', () => {
  test('only an enabled owner or head manager may decide', async () => {
    const d = deps();
    const b = await business(d);
    const id = await signIn(loginName(b.phone), 'abc12345');
    for (const [h, status] of [[{}, 401], [{ authorization: `Bearer ${id}` }, 403], [await staff('manager', { disabled: true }), 403], [await staff('none'), 403]]) {
      for (const a of ['activate', 'renew', 'reject']) {
        assert.equal((await call(d, 'POST', `/admin/${a}`, { uid: b.uid }, h)).status, status, `${a} ${status}`);
      }
    }
    assert.equal((await db.doc(`accounts/${b.uid}`).get()).data().accountStatus, 'pending');
  });

  test('activate: active for one month, payment, log, notification, WhatsApp', async () => {
    const d = deps();
    const b = await business(d);
    const h = await staff('manager'), t = d.clock;
    const r = await call(d, 'POST', '/admin/activate', { uid: b.uid }, h);
    assert.equal(r.status, 200);
    assert.equal(r.json.whatsapp, 'sent');
    const a = (await db.doc(`accounts/${b.uid}`).get()).data();
    assert.equal(a.accountStatus, 'active');
    assert.equal(a.expiresAt.toMillis(), plusMonths(new Date(t), 1).getTime());
    const subs = await db.collection('subscriptions').where('uid', '==', b.uid).get();
    assert.deepEqual([subs.size, subs.docs[0].data().amount, subs.docs[0].data().monthly], [1, 1800, 1800]);
    const log = (await db.doc(`activity/${a.adminLog}`).get()).data();
    assert.deepEqual([log.kind, log.action, log.target], ['activation', 'activate', b.uid]);
    assert.equal((await db.doc(`notifications/${b.uid}_${a.adminLog}`).get()).data().type, 'activated');
    assert.equal(d.sender.sent.at(-1).template, 'feedtech_account_active');
    assert.equal((await call(d, 'POST', '/admin/activate', { uid: b.uid }, h)).json.error, 'wrong-status');
  });

  test('renew adds a month to a running subscription, or starts today after it ended', async () => {
    const d = deps();
    const b = await business(d);
    const h = await staff('owner'), t = d.clock;
    await call(d, 'POST', '/admin/activate', { uid: b.uid }, h);
    const end1 = plusMonths(new Date(t), 1);
    await call(d, 'POST', '/admin/renew', { uid: b.uid }, h);
    assert.equal((await db.doc(`accounts/${b.uid}`).get()).data().expiresAt.toMillis(), plusMonths(end1, 1).getTime());
    d.clock = plusMonths(end1, 1).getTime() + 5 * DAY; // ended five days ago
    await call(d, 'POST', '/admin/renew', { uid: b.uid }, h);
    assert.equal((await db.doc(`accounts/${b.uid}`).get()).data().expiresAt.toMillis(), plusMonths(new Date(d.clock), 1).getTime());
    assert.equal((await db.collection('subscriptions').where('uid', '==', b.uid).get()).size, 3);
  });

  test('reject: rejected, logged with the reason, polite message', async () => {
    const d = deps();
    const b = await business(d);
    const r = await call(d, 'POST', '/admin/reject', { uid: b.uid, reason: 'رقم غير صحيح' }, await staff('manager'));
    assert.equal(r.status, 200);
    const a = (await db.doc(`accounts/${b.uid}`).get()).data();
    assert.equal(a.accountStatus, 'rejected');
    assert.equal((await db.doc(`activity/${a.adminLog}`).get()).data().reason, 'رقم غير صحيح');
    assert.equal(d.sender.sent.at(-1).template, 'feedtech_account_rejected');
  });

  test('a failed WhatsApp send does not undo the activation', async () => {
    const d = deps();
    const b = await business(d);
    d.sender.fail = true;
    const r = await call(d, 'POST', '/admin/activate', { uid: b.uid }, await staff('owner'));
    assert.deepEqual([r.status, r.json.whatsapp], [200, 'failed']);
    assert.equal((await db.doc(`accounts/${b.uid}`).get()).data().accountStatus, 'active');
  });
});

describe('daily job', () => {
  async function activeUntil(d, ends) {
    const b = await business(d);
    await db.doc(`accounts/${b.uid}`).set({ accountStatus: 'active', expiresAt: Timestamp.fromMillis(ends) }, { merge: true });
    return b;
  }
  const cron = (d, h = { 'x-cron-secret': 'cron-secret' }) => call(d, 'GET', '/cron/daily', null, h);

  test('needs the secret, and waits for 10:00 Cairo', async () => {
    const d = deps();
    assert.equal((await cron(d, {})).status, 401);
    assert.equal((await cron(d, { 'x-cron-secret': 'wrong' })).status, 401);
    d.clock = Date.parse('2026-12-10T07:30:00Z'); // 09:30 Cairo
    assert.equal((await cron(d)).json.skipped, 'before 10:00 Cairo');
  });

  test('3-day and same-day reminders go out once each, however often it runs', async () => {
    const d = deps();
    const soon = await activeUntil(d, T0 + 3 * DAY), today = await activeUntil(d, T0 + 6 * 3600e3), later = await activeUntil(d, T0 + 10 * DAY);
    await cron(d);
    await cron(d);
    const to = (b) => d.sender.sent.filter((m) => m.template === 'feedtech_renew_reminder' && m.to === b.phone).length;
    assert.deepEqual([to(soon), to(today), to(later)], [1, 1, 0]);
    assert.equal((await db.collection('notifications').where('to', '==', soon.uid).where('type', '==', 'renew-soon').get()).size, 1);
    assert.equal((await db.collection('notifications').where('to', '==', today.uid).where('type', '==', 'renew-today').get()).size, 1);
  });

  test('an ended subscription becomes expired and its live ads leave the market', async () => {
    const d = deps();
    const b = await activeUntil(d, T0 - DAY);
    await db.doc(`ads/ad-${b.uid}`).set({ sellerId: b.uid, expiresAt: Timestamp.fromMillis(T0 + 7 * DAY) });
    await cron(d);
    assert.equal((await db.doc(`accounts/${b.uid}`).get()).data().accountStatus, 'expired');
    assert.equal((await db.doc(`ads/ad-${b.uid}`).get()).data().expiresAt.toMillis(), d.clock);
  });
});

describe('papers notice', () => {
  /** What the dashboard writes for a verification decision (firestore.rules check it there). */
  async function decided(uid, status, reason) {
    const log = db.collection('activity').doc();
    await log.set({ by: 'staff', kind: 'verification', action: status === 'approved' ? 'verify' : 'reject', target: uid, at: new Date() });
    await db.doc(`verification/${uid}`).set({ status, decidedBy: 'staff', adminLog: log.id, ...(reason ? { rejectReason: reason } : {}) });
    return log.id;
  }

  test('a saved approval or refusal is told on WhatsApp once, with the reason; only staff may ask', async () => {
    const d = deps(), b = await business(d), h = await staff('manager');
    let log = await decided(b.uid, 'approved');
    assert.equal((await call(d, 'POST', '/admin/papers-notice', { uid: b.uid, log }, await staff('none'))).status, 403);
    assert.deepEqual((await call(d, 'POST', '/admin/papers-notice', { uid: b.uid, log }, h)).json, { ok: true, whatsapp: 'sent' });
    assert.deepEqual((await call(d, 'POST', '/admin/papers-notice', { uid: b.uid, log }, h)).json, { ok: true, whatsapp: 'already-sent' });
    const stale = log;
    log = await decided(b.uid, 'rejected', 'صورة غير واضحة');
    assert.equal((await call(d, 'POST', '/admin/papers-notice', { uid: b.uid, log: stale }, h)).status, 409);
    assert.equal((await call(d, 'POST', '/admin/papers-notice', { uid: b.uid, log }, h)).status, 200);
    const sent = d.sender.sent.filter((m) => m.to === b.phone).map((m) => [m.template, m.values]);
    assert.deepEqual(sent.slice(-2), [
      ['feedtech_papers_verified', ['محمود', '01000000000']],
      ['feedtech_papers_rejected', ['محمود', 'صورة غير واضحة', '01000000000']],
    ]);
  });
});

describe('transport', () => {
  test('CORS: the app site on account routes, the admin site on staff routes, nobody else', async () => {
    const d = deps();
    const o = (path, origin) => handle(d, { method: 'OPTIONS', path, headers: { origin }, body: '', ip: 'x', query: {} });
    assert.equal((await o('/otp/send', 'https://app.test')).headers['Access-Control-Allow-Origin'], 'https://app.test');
    assert.equal((await o('/otp/send', 'https://evil.test')).headers['Access-Control-Allow-Origin'], undefined);
    assert.equal((await o('/admin/activate', 'https://admin.test')).headers['Access-Control-Allow-Origin'], 'https://admin.test');
    assert.equal((await o('/admin/activate', 'https://app.test')).headers['Access-Control-Allow-Origin'], undefined);
  });

  test('WhatsApp: the authentication template with its copy-code button, and only to allowed numbers while testing', async () => {
    const calls = [];
    const fetchImpl = async (url, init) => (calls.push({ url, body: JSON.parse(init.body) }), { ok: true, json: async () => ({}) });
    const m = messagesFor(whatsAppSender({ token: 't', phoneNumberId: '123', allowedTo: ['+201011111111'], fetchImpl }));
    await m.otp('+201011111111', '123456');
    assert.equal(calls[0].url, 'https://graph.facebook.com/v23.0/123/messages');
    assert.deepEqual(calls[0].body.template, {
      name: 'feedtech_otp', language: { code: 'ar' },
      components: [
        { type: 'body', parameters: [{ type: 'text', text: '123456' }] },
        { type: 'button', sub_type: 'url', index: '0', parameters: [{ type: 'text', text: '123456' }] },
      ],
    });
    assert.equal(calls[0].body.to, '201011111111');
    await assert.rejects(m.otp('+201022222222', '123456'), { code: 'recipient-not-allowed' });
    assert.equal(calls.length, 1);
  });
});

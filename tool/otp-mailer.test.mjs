// The Apps Script that makes sign-up codes (apps-script/otp-mailer.gs), run as written against the Firestore
// emulator: Apps Script's services are stood in for here (Firebase Cloud Messaging and Gmail only record).
//   firebase emulators:exec --only firestore --project feedtech-prod "node --test otp-mailer.test.mjs"   (from tool/)
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { randomUUID } from 'node:crypto';
import { readFileSync } from 'node:fs';
import vm from 'node:vm';
import { after, test } from 'node:test';
import { initializeApp } from 'firebase-admin/app';
import { Timestamp, getFirestore } from 'firebase-admin/firestore';

process.env.FIRESTORE_EMULATOR_HOST ??= '127.0.0.1:8085';
const project = 'otp-mailer-test'; // its own emulator project: nothing else is touched
const db = getFirestore(initializeApp({ projectId: project }, 'otp-mailer-test'));
const pushes = [], emails = [];

// Apps Script's UrlFetchApp waits for the answer; a child process makes the emulator call the same way.
const child = `let s='';process.stdin.on('data',d=>s+=d).on('end',async()=>{const r=JSON.parse(s);
const res=await fetch(r.url,{method:r.method,headers:r.headers,body:r.body});
process.stdout.write(JSON.stringify({status:res.status,text:await res.text()}))})`;
const answer = (status, text) => ({ getResponseCode: () => status, getContentText: () => text });
const UrlFetchApp = {
  fetch(url, o) {
    if (url.startsWith('https://fcm.test/')) {
      const m = JSON.parse(o.payload).message;
      pushes.push(m);
      return m.token.startsWith('gone') ? answer(404, '{"error":{"status":"NOT_FOUND","details":["UNREGISTERED"]}}') : answer(200, '{}');
    }
    const headers = { ...o.headers, ...(o.contentType ? { 'Content-Type': o.contentType } : {}) };
    const out = execFileSync(process.execPath, ['-e', child], {
      input: JSON.stringify({ url, method: o.method.toUpperCase(), headers, body: o.payload }),
    });
    const r = JSON.parse(out);
    return answer(r.status, r.text);
  },
};
const ctx = vm.createContext({
  UrlFetchApp,
  MailApp: { sendEmail: (m) => emails.push(m) },
  Utilities: {
    getUuid: randomUUID,
    formatDate: (d, tz) => new Intl.DateTimeFormat('en-GB', { timeZone: tz, hour: '2-digit', minute: '2-digit' }).format(d),
  },
  console,
});
vm.runInContext(readFileSync(new URL('./apps-script/otp-mailer.gs', import.meta.url), 'utf8'), ctx);
const cfg = {
  project,
  firestore: `http://${process.env.FIRESTORE_EMULATOR_HOST}/v1`,
  fcm: 'https://fcm.test/v1',
  token: 'owner', // the emulator's admin access
  email: 'staff@example.test',
  dashboard: 'https://admin.example.test',
};
const run = () => ctx.processRequests_(cfg);
const get = async (p) => (await db.doc(p).get()).data();

after(() =>
  fetch(`http://${process.env.FIRESTORE_EMULATOR_HOST}/emulator/v1/projects/${project}/databases/(default)/documents`, {
    method: 'DELETE',
  }));

test('a new request: its code, "emailed", one push per staff phone, one email; a second run does nothing', async () => {
  const now = Timestamp.now(), dayAgo = Timestamp.fromMillis(Date.now() - 25 * 3600e3);
  const ask = (id, d) => db.doc(`otpRequests/${id}`).set({ uid: 'u1', status: 'pending', createdAt: now, ...d });
  await ask('new', { phone: '+201012345678' });
  await ask('coded', { phone: '+201112345678', status: 'coded' }); // staff already on it
  await ask('stale', { phone: '+201212345678', createdAt: dayAgo });
  await ask('odd', { phone: '+441234567890' });
  await db.doc('otpAttempts/new').set({ code: '000000', n: 3, uid: 'u1' }); // tries on an older code
  await db.doc('adminDevices/s1/tokens/tokA:APA91b-test').set({ token: 'tokA:APA91b-test' });
  await db.doc('adminDevices/s2/tokens/gone:APA91b-test').set({ token: 'gone:APA91b-test' });

  assert.equal(run(), 1);

  const r = await get('otpRequests/new'), s = await get('otpSecrets/new');
  assert.equal(r.status, 'emailed');
  assert.ok(r.codeAt, 'codeAt set');
  const left = r.expiresAt.toMillis() - Date.now();
  assert.ok(left > 29 * 60e3 && left <= 30 * 60e3, `good for 30 minutes (${left})`);
  assert.match(s.code, /^\d{6}$/);
  assert.deepEqual([s.phone, s.attempts, s.used, s.by], ['+201012345678', 0, false, 'apps-script']);
  assert.equal(s.expiresAt.toMillis(), r.expiresAt.toMillis());
  assert.equal(await get('otpAttempts/new'), undefined, 'the tries start again');
  for (const id of ['coded', 'stale', 'odd']) {
    assert.notEqual((await get(`otpRequests/${id}`)).status, 'emailed', id);
    assert.equal(await get(`otpSecrets/${id}`), undefined, id);
  }

  assert.deepEqual(pushes.map((p) => p.token).sort(), ['gone:APA91b-test', 'tokA:APA91b-test']);
  for (const p of pushes) {
    assert.deepEqual([p.data.kind, p.data.id, p.data.phone], ['otp', 'new', '01012345678']);
    assert.equal(p.webpush.headers.Urgency, 'high');
    assert.equal(p.notification, undefined, 'data only: the worker shows it');
  }
  assert.equal(await get('adminDevices/s2/tokens/gone:APA91b-test'), undefined, 'a phone that left is removed');
  assert.ok(await get('adminDevices/s1/tokens/tokA:APA91b-test'));

  assert.equal(emails.length, 1);
  assert.equal(emails[0].to, 'staff@example.test');
  assert.equal(emails[0].subject, 'FeedTech OTP: 01012345678');
  assert.ok(emails[0].body.includes(s.code));
  assert.ok(emails[0].body.includes('https://wa.me/201012345678?text='));
  assert.ok(emails[0].body.includes('https://admin.example.test/otp-requests/new'));

  assert.equal(run(), 0);
  assert.equal(pushes.length, 2);
  assert.equal(emails.length, 1);
  assert.equal((await get('otpSecrets/new')).code, s.code);
});

test('codes are 6 digits, each digit about equally likely', () => {
  const counts = Array(10).fill(0);
  for (let i = 0; i < 2000; i++) {
    const c = ctx.newCode_();
    assert.match(c, /^\d{6}$/);
    for (const d of c) counts[d]++;
  }
  for (const n of counts) assert.ok(n > 1000 && n < 1400, `digit counts ${counts}`); // 1200 each on average
});

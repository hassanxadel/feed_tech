// The Apps Script that sends phone notifications on the free plan (apps-script/push-sender.gs), run as written against
// the Firestore emulator; Firebase Cloud Messaging only records here.
//   firebase emulators:exec --only firestore --project feedtech-prod "node --test push-sender.test.mjs"   (from tool/)
import assert from 'node:assert/strict';
import { after, beforeEach, test } from 'node:test';
import { initializeApp } from 'firebase-admin/app';
import { FieldValue, Timestamp, getFirestore } from 'firebase-admin/firestore';
import { appsScript } from './apps-script-env.mjs';

process.env.FIRESTORE_EMULATOR_HOST ??= '127.0.0.1:8085';
const project = 'push-sender-test'; // its own emulator project: nothing else is touched
const db = getFirestore(initializeApp({ projectId: project }, 'push-sender-test'));
const props = new Map();
let sent = [], busy = false;
const ctx = appsScript(['otp-mailer.gs', 'push-sender.gs', '../functions/push-payload.js'], {
  fcm: (m) => {
    if (busy) return [503, '{"error":{"status":"UNAVAILABLE"}}'];
    sent.push(m);
    if (m.token.startsWith('gone')) return [404, '{"error":{"status":"NOT_FOUND","details":[{"errorCode":"UNREGISTERED"}]}}'];
    if (m.token.startsWith('odd')) return [400, '{"error":{"status":"INVALID_ARGUMENT","message":"Invalid value at webpush"}}'];
    return [200, '{}'];
  },
  PropertiesService: { getScriptProperties: () => ({ getProperty: (k) => props.get(k) ?? null, setProperty: (k, v) => props.set(k, v) }) },
  console: { ...console, error: () => {} },
});
const cfg = { project, firestore: `http://${process.env.FIRESTORE_EMULATOR_HOST}/v1`, fcm: 'https://fcm.test/v1', token: 'owner' };
const run = () => {
  sent = [];
  ctx.runPushes_(cfg);
  return sent.map((m) => `${m.token} ${m.data.id}`).sort();
};
const clear = () => fetch(`http://${process.env.FIRESTORE_EMULATOR_HOST}/emulator/v1/projects/${project}/databases/(default)/documents`,
  { method: 'DELETE' });
const offer = { to: 'ali', from: 'sara', type: 'offer', kind: 'negotiation', target: 'd1', company: 'الدلتا للأعلاف',
  materialId: 'yellow_corn', price: 24000, qty: 50, toBuyer: false, read: false };
const note = (id, d = {}) => db.doc(`notifications/${id}`).set({ ...offer, at: FieldValue.serverTimestamp(), ...d });
const pushed = async (id) => (await db.doc(`notifications/${id}`).get()).get('pushedAt') !== undefined;
const tokens = async (uid) => (await db.doc(`users/${uid}/private/push`).get()).get('tokens');

beforeEach(async () => {
  await clear();
  props.clear();
  props.set('PUSH_FROM', new Date().toISOString());
  busy = false;
  await db.doc('materials/yellow_corn').set({ name: 'ذرة صفراء' });
  await db.doc('config/app').set({ notifications: 'appsScript' });
  await db.doc('users/ali/private/push').set({ tokens: ['aliPhone', 'aliWeb'], muted: ['prices'] });
});
after(clear);

test('TC-PUSH-06 every device of the reader gets it once; what was read, muted or has no device is left', async () => {
  await note('n1');
  await note('read', { read: true });
  await note('muted', { type: 'price-request', kind: 'priceRequest' });
  await note('nobody', { to: 'omar' });
  assert.deepEqual(run(), ['aliPhone n1', 'aliWeb n1']);
  assert.deepEqual([sent[0].notification.title, sent[0].notification.body],
    ['عرض جديد على إعلانك', 'الدلتا للأعلاف: ذرة صفراء. اضغط لترى العرض وترد عليه.']);
  assert.deepEqual(sent[0].data, { kind: 'negotiation', target: 'd1', id: 'n1' });
  assert.ok(await pushed('n1'));
  for (const id of ['read', 'muted', 'nobody']) assert.equal(await pushed(id), false, id);
  assert.deepEqual(run(), [], 'the next run looks back a little and sends nothing again');
});

test('TC-PUSH-07 two senders on the same notification: only one sends it', async () => {
  await note('n1');
  const from = props.get('PUSH_FROM');
  // The other run claims it after this one has read it.
  const real = ctx.call_;
  let raced = false;
  ctx.call_ = (c, method, url, body) => {
    if (url.endsWith(':batchWrite') && !raced) {
      raced = true;
      real(c, 'post', url, { writes: [{ transform: { document: body.writes[0].transform.document,
        fieldTransforms: [{ fieldPath: 'pushedAt', setToServerValue: 'REQUEST_TIME' }] } }] });
    }
    return real(c, method, url, body);
  };
  try {
    sent = [];
    ctx.sendPushes_(cfg, from);
  } finally {
    ctx.call_ = real;
  }
  assert.ok(raced);
  assert.deepEqual(sent, []);
});

test('TC-PUSH-08 a device that is gone is forgotten; one whose message was refused is kept', async () => {
  await db.doc('users/ali/private/push').set({ tokens: ['aliPhone', 'gone1', 'odd1'], muted: ['ads'] });
  await note('n1');
  await note('n2');
  assert.equal(run().length, 6);
  assert.deepEqual(await tokens('ali'), ['aliPhone', 'odd1']);
  assert.deepEqual((await db.doc('users/ali/private/push').get()).get('muted'), ['ads'], 'the switches stay');
});

test('TC-PUSH-09 Firebase busy: the next run tries again, then not any more', async () => {
  await note('n1');
  busy = true;
  assert.deepEqual(run(), []);
  assert.equal(await pushed('n1'), false);
  busy = false;
  assert.deepEqual(run(), ['aliPhone n1', 'aliWeb n1']);
  assert.deepEqual(run(), []);
});

test('TC-PUSH-10 config/app says who sends', async () => {
  for (const [who, sends] of [['functions', false], ['off', false], ['app', true], ['appsScript', true]]) {
    await db.doc('config/app').set({ notifications: who });
    await note(`by-${who}`);
    assert.equal(run().includes(`aliPhone by-${who}`), sends, who);
    assert.equal(await pushed(`by-${who}`), sends, who);
    await db.doc(`notifications/by-${who}`).delete();
  }
  await db.doc('config/app').delete(); // the default
  await note('default');
  assert.deepEqual(run(), ['aliPhone default', 'aliWeb default']);
});

test('TC-PUSH-11 the first run starts from now; after a long stop only the last hour is sent', async () => {
  const ago = (min) => Timestamp.fromMillis(Date.now() - min * 60e3);
  await note('old', { at: ago(30) });
  props.clear();
  assert.deepEqual(run(), []);
  assert.ok(props.get('PUSH_FROM'), 'and remembers where it was, even with nothing to send');
  props.set('PUSH_FROM', ago(24 * 60).toDate().toISOString());
  await note('older', { at: ago(90) });
  assert.deepEqual(run(), ['aliPhone old', 'aliWeb old']);
});

test('TC-PUSH-12 a busy minute: every page is read, and one person gets at most 5 of a page', async () => {
  const b = db.batch(), at = Timestamp.now(); // all in the same moment
  for (let i = 0; i < 250; i++) b.set(db.doc(`notifications/m${i}`), { ...offer, to: `u${i}`, at });
  for (let i = 0; i < 250; i++) b.set(db.doc(`users/u${i}/private/push`), { tokens: [`t${i}`] });
  await b.commit();
  assert.equal(new Set(run()).size, 250);
  assert.deepEqual(run(), []);
  for (let i = 0; i < 8; i++) await note(`burst${i}`, { at: Timestamp.now() });
  assert.equal(run().length, 10, '5 for each of two devices');
  assert.deepEqual(run(), []);
});

test('TC-PUSH-13 a daily budget: past it nothing is pushed, so the sign-up codes keep their web calls', async () => {
  const day = (ms = 0) => new Date(Date.now() - ms).toISOString().slice(0, 10);
  props.set('PUSH_SENT', `${day()} 11997`);
  await note('n1');
  assert.equal(run().length, 2);
  assert.equal(props.get('PUSH_SENT'), `${day()} 11999`);
  await note('n2'); // two devices, one send left
  assert.deepEqual(run(), []);
  props.set('PUSH_SENT', `${day(24 * 3600e3)} 12000`); // yesterday's
  await note('n3');
  assert.deepEqual(run(), ['aliPhone n3', 'aliWeb n3']);
  assert.equal(props.get('PUSH_SENT'), `${day()} 2`);
});

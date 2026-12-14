// Shared by seed-demo-prod.mjs and cleanup-demo-data.mjs: the connection to the production project, and the search
// for everything that belongs to the demo.
//
// Live project: needs a service-account key. It is a SECRET: keep it outside this folder, never commit it.
//   Firebase console → feedtech-prod → Project settings → Service accounts → Generate new private key, then in PowerShell:
//   $env:GOOGLE_APPLICATION_CREDENTIALS = "C:\keys\feedtech-prod-key.json"
// --emulator      the local emulators (no key needed); other ports: FIREBASE_AUTH_EMULATOR_HOST, FIRESTORE_EMULATOR_HOST
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { applicationDefault, initializeApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { getFirestore } from 'firebase-admin/firestore';
import { uids } from './demo-data.mjs';
import { root } from './market.mjs';

const args = process.argv.slice(2);
export const opt = (k) => { const i = args.indexOf(`--${k}`); return i < 0 ? undefined : args[i + 1]; };
export const flag = (k) => args.includes(`--${k}`);
export const fail = (msg) => { console.error(`\n✗ ${msg}\n`); process.exit(1); };

// The production project, the one in lib/firebase_options.dart.
const project = readFileSync(join(root, 'lib/firebase_options.dart'), 'utf8').match(/projectId: '([^']+)'/)?.[1];
if (!project) fail('No project id in lib/firebase_options.dart.');
const EMU = flag('emulator');
if (EMU) {
  process.env.FIREBASE_AUTH_EMULATOR_HOST ??= '127.0.0.1:9099';
  process.env.FIRESTORE_EMULATOR_HOST ??= '127.0.0.1:8085';
} else {
  if (process.env.FIREBASE_AUTH_EMULATOR_HOST || process.env.FIRESTORE_EMULATOR_HOST) {
    fail('FIREBASE_AUTH_EMULATOR_HOST or FIRESTORE_EMULATOR_HOST is set. Pass --emulator, or close this window and open a new one.');
  }
  const key = process.env.GOOGLE_APPLICATION_CREDENTIALS;
  if (!key) fail('Set GOOGLE_APPLICATION_CREDENTIALS to your service-account key first (see the top of tool/demo-admin.mjs).');
  let of;
  try { of = JSON.parse(readFileSync(key, 'utf8')).project_id; } catch { fail(`Cannot read the key file ${key}.`); }
  if (of !== project) fail(`This key is for "${of}", not for ${project}.`);
}
initializeApp({ projectId: project, ...(EMU ? {} : { credential: applicationDefault() }) });
export const auth = getAuth();
export const db = getFirestore();
export const where = `${project}${EMU ? ' (emulator)' : ''}`;

export const demoLogins = async () => (await auth.getUsers(uids.map((uid) => ({ uid })))).users;

/**
 * What belongs to the demo, as {mine: [reference], kept: [[path, why]]}.
 * mine: every tagged document, and what the demo accounts did in the app afterwards (the rules refuse a tag there):
 * their own documents, and deals where both sides are demo accounts.
 * kept: untagged documents of a real user or a real staff member that mention a demo account.
 */
export async function findDemo() {
  const demo = new Set(uids), mine = new Map(), kept = new Map();
  const add = (d) => mine.set(d.ref.path, d.ref);
  const query = async (collection, field, op, value, each = add) =>
    (await db.collection(collection).where(field, op, value).select('isTestData', 'parties').get()).docs.forEach(each);

  for (const c of await db.listCollections()) await query(c.id, 'isTestData', '==', true);
  await query('ads', 'sellerId', 'in', uids);
  await query('priceHistory', 'sellerId', 'in', uids);
  await query('requests', 'buyerId', 'in', uids);
  await query('photos', 'owner', 'in', uids);
  await query('notifications', 'to', 'in', uids);
  for (const c of ['priceRequests', 'negotiations', 'orders']) {
    await query(c, 'parties', 'array-contains-any', uids, (d) =>
      d.get('isTestData') === true || d.get('parties').every((p) => demo.has(p)) ? add(d) : kept.set(d.ref.path, 'a deal with a real user'));
  }
  for (const d of await db.getAll(...uids.flatMap((u) => [db.doc(`moderation/${u}`), db.doc(`verification/${u}`)]))) if (d.exists) add(d);
  for (const [c, field, why] of [['notifications', 'from', 'sent to a real user'], ['activity', 'target', 'a real staff decision'],
    ['subscriptions', 'uid', 'recorded by real staff']]) {
    await query(c, field, 'in', uids, (d) => { if (!mine.has(d.ref.path)) kept.set(d.ref.path, why); });
  }

  // Subcollections: deleting a document leaves them behind. An account deleted in the app has no document any more.
  for (const u of await db.getAll(...uids.map((u) => db.doc(`users/${u}`)))) if (u.exists) add(u);
  const parents = [...mine.values()].filter((r) => ['negotiations', 'orders'].includes(r.parent.id));
  for (const ref of [...parents, ...uids.flatMap((u) => [db.doc(`users/${u}`), db.doc(`verification/${u}`)])]) {
    for (const c of await ref.listCollections()) (await c.select().get()).docs.forEach(add);
  }
  return { mine: [...mine.values()], kept: [...kept] };
}

/** Deletes the references, in batches under the 500 limit. */
export async function remove(refs) {
  for (let i = 0; i < refs.length; i += 400) {
    const batch = db.batch();
    refs.slice(i, i + 400).forEach((r) => batch.delete(r));
    await batch.commit();
  }
}

/** "ads 36, users/…/private 10": how many documents of each kind. */
export function counts(paths) {
  const n = {};
  for (const p of paths) { const [a, , b] = p.split('/'); const k = b ? `${a}/…/${b}` : a; n[k] = (n[k] ?? 0) + 1; }
  return Object.entries(n).sort().map(([k, v]) => `  ${String(v).padStart(4)}  ${k}`).join('\n');
}

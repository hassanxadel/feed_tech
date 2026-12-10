// One time, when account activation goes live: every business that signed up before it gets an activation record
// (accounts/{uid}), so nobody already using the app is locked out.
//   - active, with no end date (expiresAt null)
//   - a business suspended the old way (users/{uid}.suspended) becomes `suspended`; the old flag is removed and its
//     reason moves to the staff note (accounts/{uid}/staff/note), which only staff read.
// Businesses that already have a record are left as they are, so running it twice changes nothing.
//
// Run it BEFORE deploying the new firestore.rules: from then on a business without a record counts as pending.
// Live project: same service-account key as tool/admins.mjs (see the top of that file), then in PowerShell:
//   cd tool
//   node activate-existing.mjs            lists what it would do, writes nothing
//   node activate-existing.mjs --apply    writes it
// --emulator  the local emulators   --project <id>  default: the project in lib/firebase_options.dart
import { readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { applicationDefault, initializeApp } from 'firebase-admin/app';
import { FieldValue, getFirestore } from 'firebase-admin/firestore';

const args = process.argv.slice(2);
const opt = (k) => { const i = args.indexOf(`--${k}`); return i >= 0 ? args[i + 1] : undefined; };
const flag = (k) => args.includes(`--${k}`);
const fail = (msg) => { console.error(`\n✗ ${msg}\n`); process.exit(1); };
const root = join(dirname(fileURLToPath(import.meta.url)), '..');

const EMU = flag('emulator'), APPLY = flag('apply');
const project = opt('project')
  ?? readFileSync(join(root, 'lib/firebase_options.dart'), 'utf8').match(/projectId: '([^']+)'/)?.[1];
if (!project) fail('No project id. Pass --project <id>.');
if (EMU) process.env.FIRESTORE_EMULATOR_HOST ??= '127.0.0.1:8085';
else if (!process.env.GOOGLE_APPLICATION_CREDENTIALS) {
  fail('Set GOOGLE_APPLICATION_CREDENTIALS to your service-account key first (see the top of tool/admins.mjs).');
}
initializeApp({ projectId: project, ...(EMU ? {} : { credential: applicationDefault() }) });
const db = getFirestore();

const [users, accounts, moderation, contacts] = await Promise.all([
  db.collection('users').get(),
  db.collection('accounts').get(),
  db.collection('moderation').get(),
  db.collectionGroup('private').get(),
]);
const has = new Set(accounts.docs.map((d) => d.id));
const reasons = new Map(moderation.docs.map((d) => [d.id, d.get('suspendReason')]));
const phones = new Map(contacts.docs.filter((d) => d.id === 'contact').map((d) => [d.ref.parent.parent.id, d.get('phone')]));

const todo = users.docs.filter((u) => !has.has(u.id));
console.log(`\n${project}: ${users.size} businesses, ${has.size} already have a record, ${todo.length} to set.\n`);

let b = db.batch(), n = 0;
const flush = async () => { if (APPLY && n) await b.commit(); b = db.batch(); n = 0; };
for (const u of todo) {
  const suspended = u.get('suspended') === true, reason = reasons.get(u.id);
  console.log(`${suspended ? 'suspended' : 'active   '}  ${phones.get(u.id) ?? '—'}  ${u.get('company') || u.get('name') || u.id}`);
  b.set(db.doc(`accounts/${u.id}`), {
    accountStatus: suspended ? 'suspended' : 'active',
    createdAt: u.get('createdAt') ?? FieldValue.serverTimestamp(),
    activatedAt: FieldValue.serverTimestamp(),
    activatedBy: 'migration', // the Cloud Function sends no "activated" notice for these
    expiresAt: null,
    statusUpdatedAt: FieldValue.serverTimestamp(),
  });
  n++;
  if (suspended) {
    b.update(u.ref, { suspended: FieldValue.delete() });
    if (reason) {
      b.set(db.doc(`accounts/${u.id}/staff/note`), { statusNote: `سبب الإيقاف: ${reason}`, by: 'migration', at: FieldValue.serverTimestamp() });
      b.update(db.doc(`moderation/${u.id}`), { suspendReason: FieldValue.delete() });
    }
    n += reason ? 3 : 1;
  }
  if (n >= 400) await flush();
}
await flush();
console.log(APPLY ? `\n✓ Done: ${todo.length} records written.\n` : '\nNothing written. Run again with --apply to write it.\n');
process.exit(0);

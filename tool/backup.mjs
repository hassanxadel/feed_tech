// A copy of the whole Firestore database in one encrypted file (docs/BACKUP.md). GitHub Actions makes one every night
// (.github/workflows/backup.yml); the free plan has no managed export.
//
//   node backup.mjs backup --out feedtech.ftbk            reads every document into the file
//   node backup.mjs restore feedtech.ftbk --emulator      lists what the file holds; nothing is written
//   node backup.mjs restore feedtech.ftbk --emulator --apply      writes it into the local emulators
//   node backup.mjs restore feedtech.ftbk --production --apply    writes it into feedtech-prod (docs/BACKUP.md first)
//
// BACKUP_PASSPHRASE opens the file. Production key: GOOGLE_APPLICATION_CREDENTIALS (top of demo-admin.mjs).
// A restore writes each saved document back as it was; it deletes nothing, so documents made since stay.
import { createCipheriv, createDecipheriv, randomBytes, scryptSync } from 'node:crypto';
import { readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { gunzipSync, gzipSync } from 'node:zlib';
import { DocumentReference, FieldPath, GeoPoint, Timestamp } from 'firebase-admin/firestore';
import { db, fail, flag, opt, where } from './demo-admin.mjs';
import { root } from './market.mjs';

const MAGIC = Buffer.from('FTBK1');
const pass = process.env.BACKUP_PASSPHRASE;
if (!pass || pass.length < 16) fail('Set BACKUP_PASSPHRASE (16 characters or more) first.');
const keyOf = (salt) => scryptSync(pass, salt, 32, { N: 1 << 15, r: 8, p: 1, maxmem: 64 << 20 });

function seal(plain) {
  const salt = randomBytes(16), iv = randomBytes(12), c = createCipheriv('aes-256-gcm', keyOf(salt), iv);
  const body = Buffer.concat([c.update(gzipSync(plain)), c.final()]);
  return Buffer.concat([MAGIC, salt, iv, c.getAuthTag(), body]);
}
function open(file) {
  if (!file.subarray(0, 5).equals(MAGIC)) fail('This is not a FeedTech backup file.');
  const salt = file.subarray(5, 21), iv = file.subarray(21, 33), tag = file.subarray(33, 49);
  const d = createDecipheriv('aes-256-gcm', keyOf(salt), iv).setAuthTag(tag);
  try { return gunzipSync(Buffer.concat([d.update(file.subarray(49)), d.final()])); } catch { return fail('Wrong BACKUP_PASSPHRASE, or the file is damaged.'); }
}

// Firestore values that JSON cannot hold keep their type in a {__t} object (the app's documents never use "__t").
const enc = (v) => v instanceof Timestamp ? { __t: 'ts', s: v.seconds, n: v.nanoseconds }
  : v instanceof GeoPoint ? { __t: 'geo', lat: v.latitude, lng: v.longitude }
  : v instanceof DocumentReference ? { __t: 'ref', p: v.path }
  : v instanceof Uint8Array ? { __t: 'bytes', b: Buffer.from(v).toString('base64') }
  : typeof v === 'number' && !Number.isFinite(v) ? { __t: 'num', v: String(v) }
  : Array.isArray(v) ? v.map(enc)
  : v && typeof v === 'object' ? Object.fromEntries(Object.entries(v).map(([k, x]) => [k, enc(x)]))
  : v;
const dec = (v) => Array.isArray(v) ? v.map(dec)
  : !v || typeof v !== 'object' ? v
  : v.__t === 'ts' ? new Timestamp(v.s, v.n)
  : v.__t === 'geo' ? new GeoPoint(v.lat, v.lng)
  : v.__t === 'ref' ? db.doc(v.p)
  : v.__t === 'bytes' ? Buffer.from(v.b, 'base64')
  : v.__t === 'num' ? Number(v.v)
  : Object.fromEntries(Object.entries(v).map(([k, x]) => [k, dec(x)]));

/** Subcollection names: every nested match in firestore.rules (the app can write nowhere else). */
const nestedNames = (rules) => [...new Set([...rules.matchAll(/^ {6,}match \/(\w+)\/\{|match \/\{path=\*\*\}\/(\w+)\//gm)]
  .map((m) => m[1] ?? m[2]))].sort();

async function backup(out) {
  const top = (await db.listCollections()).map((c) => db.collection(c.id));
  const sub = nestedNames(readFileSync(join(root, 'firestore.rules'), 'utf8')).map((n) => db.collectionGroup(n));
  // Counting costs a read per 1,000 documents: stop before a copy eats the free 50,000 reads a day.
  let total = 0;
  for (const q of [...top, ...sub]) total += (await q.count().get()).data().count;
  const max = Number(process.env.BACKUP_MAX_DOCS ?? 30000);
  if (total > max) fail(`${total} documents: more than BACKUP_MAX_DOCS (${max}). Raise it only if the day's free reads allow (docs/BACKUP.md).`);

  const docs = {};
  for (const q of [...top, ...sub]) {
    for (let last = null; ;) { // pages of 300: photos are up to 300 KB each
      const page = await (last ? q.orderBy(FieldPath.documentId()).startAfter(last) : q.orderBy(FieldPath.documentId())).limit(300).get();
      page.docs.forEach((d) => { docs[d.ref.path] = enc(d.data()); });
      if (page.size < 300) break;
      last = page.docs.at(-1);
    }
  }
  const paths = Object.keys(docs);
  writeFileSync(out, seal(JSON.stringify({ format: 'feedtech-backup', version: 1, project: where, at: new Date().toISOString(), docs })));
  console.log(`✓ ${paths.length} documents from ${where} → ${out}`);
}

async function restore(file) {
  if (!flag('emulator') && !flag('production')) fail('Say where to: --emulator (the local emulators) or --production (feedtech-prod).');
  const saved = JSON.parse(open(readFileSync(file)));
  if (saved.format !== 'feedtech-backup') fail('This is not a FeedTech backup file.');
  const paths = Object.keys(saved.docs).sort();
  const per = {};
  paths.forEach((p) => { const c = p.split('/')[0]; per[c] = (per[c] ?? 0) + 1; });
  console.log(`\nBackup of ${saved.project} at ${saved.at}: ${paths.length} documents\n`
    + Object.entries(per).map(([c, n]) => `  ${c.padEnd(22)} ${n}`).join('\n') + `\n\nInto: ${where}`);
  if (!flag('apply')) { console.log('\nNothing written. Run again with --apply to write them.\n'); return; }
  for (let i = 0; i < paths.length;) { // a request holds at most 10 MiB
    const batch = db.batch();
    for (let bytes = 0, n = 0; i < paths.length && n < 400 && bytes < 6e6; i++, n++) {
      batch.set(db.doc(paths[i]), dec(saved.docs[paths[i]]));
      bytes += JSON.stringify(saved.docs[paths[i]]).length;
    }
    await batch.commit();
  }
  console.log(`\n✓ ${paths.length} documents written. Nothing was deleted.\n`);
}

const [what, file] = process.argv.slice(2);
if (what === 'backup') await backup(opt('out') ?? fail('Pass --out <file>.'));
else if (what === 'restore' && file && !file.startsWith('--')) await restore(file);
else fail('Usage: node backup.mjs backup --out <file> | restore <file> (--emulator | --production) [--apply]');
process.exit(0);

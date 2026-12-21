// The nightly backup (backup.mjs, docs/BACKUP.md) on the local emulators: every document comes back exactly, with its
// types; the file is unreadable without the passphrase; a restore writes nothing without --apply and deletes nothing.
// Clears the Firestore emulator, like demo.test.mjs.  cd tool && node --test backup.test.mjs
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { mkdtempSync, readFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { after, test } from 'node:test';
import { initializeApp } from 'firebase-admin/app';
import { GeoPoint, Timestamp, getFirestore } from 'firebase-admin/firestore';

const projectId = 'feedtech-prod';
process.env.FIRESTORE_EMULATOR_HOST ??= '127.0.0.1:8085';
initializeApp({ projectId });
const db = getFirestore();
const dir = mkdtempSync(join(tmpdir(), 'backup-')), file = join(dir, 'b.ftbk');
const PASS = 'a-test-passphrase-1234';
const clear = () => fetch(`http://${process.env.FIRESTORE_EMULATOR_HOST}/emulator/v1/projects/${projectId}/databases/(default)/documents`, { method: 'DELETE' });
after(async () => { await clear(); rmSync(dir, { recursive: true }); });

const run = (args, pass = PASS) => {
  const r = spawnSync(process.execPath, ['backup.mjs', ...args, '--emulator'], { encoding: 'utf8', env: { ...process.env, BACKUP_PASSPHRASE: pass } });
  return { code: r.status, out: r.stdout + r.stderr };
};
const ok = (r) => { assert.equal(r.code, 0, r.out); return r.out; };

async function all(from = db, out = {}) {
  for (const c of await from.listCollections()) {
    for (const ref of await c.listDocuments()) {
      const d = await ref.get();
      if (d.exists) out[ref.path] = d.data();
      await all(ref, out);
    }
  }
  return out;
}

test('TC-BACKUP-001 backup and restore: every document and value type comes back; encrypted; dry run by default', async () => {
  await clear();
  const at = new Timestamp(1766300000, 123456000);
  await db.doc('users/bk1').set({ company: 'secret-marker-company', at, place: new GeoPoint(30.04, 31.23), other: db.doc('users/bk2'),
    raw: Buffer.from([0, 1, 254, 255]), list: [1, 'two', { three: at }], nested: { deep: { n: 2.5, none: null, yes: true } } });
  await db.doc('users/bk1/blocked/bk2').set({ at, company: 'x' });
  await db.doc('users/bk1/private/contact').set({ phone: '+201000000001' });
  await db.doc('accounts/bk1/staff/note').set({ statusNote: 'n' });
  await db.doc('negotiations/n1/steps/1').set({ by: 'bk1', price: 14000 });
  await db.doc('verification/bk1/files/taxCard_1').set({ page: 1 });
  await db.doc('somethingNew/x').set({ a: 1 }); // a top-level collection the rules do not name
  for (let i = 0; i < 305; i++) await db.doc(`photos/p${String(i).padStart(3, '0')}`).set({ owner: 'bk1', data: 'x'.repeat(50) }); // > 1 page
  const before = await all();

  assert.match(ok(run(['backup', '--out', file])), /✓ 312 documents/);
  const bytes = readFileSync(file);
  assert.equal(bytes.subarray(0, 5).toString(), 'FTBK1');
  assert.ok(!bytes.includes('secret-marker-company') && !bytes.includes('+201000000001'), 'nothing readable in the file');
  assert.match(run(['restore', file], 'a-wrong-passphrase-12345').out, /Wrong BACKUP_PASSPHRASE/);
  const nowhere = spawnSync(process.execPath, ['backup.mjs', 'restore', file, '--apply'], { encoding: 'utf8', env: { ...process.env, BACKUP_PASSPHRASE: PASS } });
  assert.equal(nowhere.status, 1, 'a restore names its target'); // and production also needs its key

  await clear();
  await db.doc('users/made-later').set({ company: 'after the backup' });
  assert.match(ok(run(['restore', file])), /Nothing written/);
  assert.deepEqual(Object.keys(await all()), ['users/made-later']);

  assert.match(ok(run(['restore', file, '--apply'])), /312 documents written. Nothing was deleted/);
  const now = await all();
  assert.equal(now['users/made-later'].company, 'after the backup');
  delete now['users/made-later'];
  assert.deepEqual(now, before);
  const u = now['users/bk1'];
  assert.ok(u.at instanceof Timestamp && u.at.isEqual(at));
  assert.ok(u.place instanceof GeoPoint && u.place.isEqual(new GeoPoint(30.04, 31.23)));
  assert.equal(u.other.path, 'users/bk2');
  assert.deepEqual([...u.raw], [0, 1, 254, 255]);
});

test('TC-BACKUP-002 backup refuses a passphrase shorter than 16 characters, and stops before a copy uses too many free reads', async () => {
  assert.match(run(['backup', '--out', file], 'short').out, /BACKUP_PASSPHRASE/);
  const r = spawnSync(process.execPath, ['backup.mjs', 'backup', '--out', file, '--emulator'],
    { encoding: 'utf8', env: { ...process.env, BACKUP_PASSPHRASE: PASS, BACKUP_MAX_DOCS: '10' } });
  assert.equal(r.status, 1);
  assert.match(r.stdout + r.stderr, /more than BACKUP_MAX_DOCS/);
});

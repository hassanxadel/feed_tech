// One time, when a business may be several kinds at once (factory owner, trader, supplier): every profile made
// before gets `kinds`, a list, from its single `kind` (or, older still, from `role`: buy = factory, sell = supplier,
// both = trader). `kind` and `role` stay as they are, so matching and older app versions keep working.
// Profiles that already have `kinds` are left as they are, so running it twice changes nothing.
//
// Order: run it, then deploy the new app and rules (the rules accept profiles with or without `kinds`).
// Live project: same service-account key as tool/admins.mjs (see the top of that file), then in PowerShell:
//   cd tool
//   node migrate-roles.mjs            lists what it would do, writes nothing
//   node migrate-roles.mjs --apply    writes it
// --emulator  the local emulators   --project <id>  default: the project in lib/firebase_options.dart
import { pathToFileURL } from 'node:url';

const KINDS = ['factory', 'trader', 'supplier'];

/** The kinds of a profile as stored, or null when it already has a valid list. */
export function kindsFor(u) {
  const have = Array.isArray(u.kinds) ? u.kinds.filter((k) => KINDS.includes(k)) : [];
  if (have.length && have.length === u.kinds.length) return null;
  if (KINDS.includes(u.kind)) return [u.kind];
  return [{ buy: 'factory', sell: 'supplier' }[u.role] ?? 'trader'];
}

/** Adds `kinds` where missing. Returns what it changed (or would change, without [apply]). */
export async function migrateRoles(db, { apply = false, log = console.log } = {}) {
  const users = await db.collection('users').get();
  const todo = [];
  for (const u of users.docs) {
    const kinds = kindsFor(u.data());
    if (kinds) todo.push([u, kinds]);
  }
  log(`${users.size} businesses, ${users.size - todo.length} already have kinds, ${todo.length} to set.`);
  for (let i = 0; i < todo.length; i += 400) {
    const b = db.batch();
    for (const [u, kinds] of todo.slice(i, i + 400)) {
      log(`  ${kinds.join(', ').padEnd(10)}  ${u.get('company') || u.get('name') || u.id}`);
      b.update(u.ref, { kinds, ...(u.get('kind') ? {} : { kind: kinds[0] }) });
    }
    if (apply) await b.commit();
  }
  return todo.map(([u, kinds]) => [u.id, kinds]);
}

if (import.meta.url === pathToFileURL(process.argv[1]).href) {
  const { connect, flag } = await import('./admin-connect.mjs');
  const { db, project } = connect();
  const APPLY = flag('apply');
  console.log(`\n${project}:`);
  await migrateRoles(db, { apply: APPLY });
  console.log(APPLY ? '\n✓ Done.\n' : '\nNothing written. Run again with --apply to write it.\n');
  process.exit(0);
}

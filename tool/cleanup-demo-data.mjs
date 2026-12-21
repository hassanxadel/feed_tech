// Removes the demo market from feedtech-prod: every document tagged isTestData, what the demo accounts did in the app,
// their price averages and the 10 demo logins. The catalogue, banners, staff and real users stay (docs/PRODUCTION.md).
//
//   node cleanup-demo-data.mjs                 only lists what would be deleted
//   node cleanup-demo-data.mjs --apply         deletes it. This cannot be undone
//   --emulator                                 the local emulators. Key: top of demo-admin.mjs
import { auth, counts, demoLogins, findDemo, flag, remove, where } from './demo-admin.mjs';

const dry = !flag('apply'); // a dry run unless asked: deleting cannot be undone
const { mine, kept } = await findDemo();
const logins = await demoLogins();
console.log(`\nProject: ${where}\n${dry ? 'Would delete' : 'Deleting'} ${mine.length} documents and ${logins.length} logins:`);
if (dry) mine.map((r) => r.path).sort().forEach((p) => console.log(`  ${p}`));
logins.forEach((u) => console.log(`  login ${u.uid}  ${u.email}  ${u.displayName}`));
console.log(counts(mine.map((r) => r.path)));
if (kept.length) console.log(`\nKept, because a real person is involved:\n${kept.map(([p, why]) => `  ${p}  (${why})`).join('\n')}`);
if (dry) { console.log('\nNothing was deleted. Run again with --apply to delete it.\n'); process.exit(0); }

// The logins first, so that no phone writes anything new meanwhile (one already open could for up to an hour).
const r = await auth.deleteUsers(logins.map((u) => u.uid));
r.errors.forEach((e) => console.error(`✗ login ${logins[e.index].uid}: ${e.error.message}`));
await remove(mine);
const left = (await findDemo()).mine.length;
if (left || r.failureCount) { console.error(`\n✗ ${left} documents and ${r.failureCount} logins are left. Run this again.\n`); process.exit(1); }
console.log('\n✓ Done. No demo data is left.\n');
process.exit(0);

// Fills feedtech-prod with the demo market of demo-data.mjs, to show the app to clients. Everything it writes is tagged
// isTestData: true, and cleanup-demo-data.mjs removes it before the launch (docs/PRODUCTION.md, "Before launch").
//
//   cd tool; npm install
//   node seed-demo-prod.mjs --pin <6 digits>   the first time
//   node seed-demo-prod.mjs                    every morning before a demo: ads live 24 hours, so this starts them again
//                                              and removes what the demo accounts did since. Same accounts, same PIN
//   --phone 01XXXXXXXXX                        the number on all contact cards (default: one that no mobile network uses)
//   --emulator                                 the local emulators. Key and other options: top of demo-admin.mjs
//
// The Admin SDK writes past dates, badges and the tag, which firestore.rules rightly refuse from the app.
import { auth, counts, db, demoLogins, fail, findDemo, opt, remove, where } from './demo-admin.mjs';
import { TAG, demoDocs, e164, loginName, uids, users } from './demo-data.mjs';
import { products } from './market.mjs';

const pin = opt('pin');
const phone = opt('phone') ?? '01325727681';
if (pin !== undefined && !/^\d{6}$/.test(pin)) fail('--pin needs 6 digits.');
if (!/^01\d{9}$/.test(phone)) fail('--phone needs an Egyptian number: 11 digits that start with 01.');

const docs = demoDocs(e164(phone));
const size = Object.entries(docs).reduce((n, [p, d]) => n + p.length + JSON.stringify(d).length, 0);
console.log(`\nProject: ${where}\n${Object.keys(docs).length} documents, about ${(size / 1e6).toFixed(0)} MB:\n${counts(Object.keys(docs))}\n`);

// Everything that could stop the run comes before the first write.
const catalogue = await db.getAll(...products.map((p) => db.doc(`materials/${p.id}`)));
if (catalogue.some((d) => !d.exists)) fail('The 20 products are missing. Run "node seed.mjs --prod" first (docs/PRODUCTION.md, step 3).');
for (const u of users) {
  const other = await auth.getUserByEmail(loginName(u.phone)).catch((e) => { if (e.code !== 'auth/user-not-found') throw e; });
  if (other && other.uid !== u.uid) fail(`${u.phone} already belongs to another account (${other.uid}). Nothing was changed.`);
}
const have = new Set((await demoLogins()).map((u) => u.uid));
if (have.size < uids.length && !pin) fail('Pass --pin <6 digits>: some demo accounts do not exist yet.');
// A price history the app has started from real ads is not ours to replace.
for (const d of await db.getAll(...products.map((p) => db.doc(`prices/${p.id}`)))) {
  if (!d.exists || d.get('isTestData') === true) continue;
  delete docs[d.ref.path];
  console.log(`! ${d.ref.path} holds real averages: left as it is, without the demo history.`);
}

for (const u of users) {
  const login = { displayName: `DEMO ${u.company}`, email: loginName(u.phone), disabled: false, ...(pin ? { password: pin } : {}) };
  // Without --pin nothing about an existing login changes, so phones stay signed in.
  if (!have.has(u.uid)) await auth.createUser({ uid: u.uid, ...login });
  else if (pin) await auth.updateUser(u.uid, login);
}
await remove((await findDemo()).mine.filter((ref) => !docs[ref.path]));
// A request holds at most 10 MiB, a photo is up to 300 KB.
for (const [paths, n] of [[Object.keys(docs).filter((p) => p.startsWith('photos/')), 20], [Object.keys(docs).filter((p) => !p.startsWith('photos/')), 400]]) {
  for (let i = 0; i < paths.length; i += n) {
    const batch = db.batch();
    for (const p of paths.slice(i, i + n)) batch.set(db.doc(p), { ...docs[p], ...TAG });
    await batch.commit();
  }
}

const role = { factory: 'factory or farm', supplier: 'supplier', trader: 'trader' };
console.log('✓ Done. Sign in with:\n');
for (const u of users) console.log(`  ${u.phone}  ${pin ?? '(same PIN)'}  ${role[u.kind].padEnd(15)}  ${u.company}`);
console.log(`\nContact number on every account: ${phone}. The ads run for 24 hours: run this again before the next demo.\n`);
process.exit(0);

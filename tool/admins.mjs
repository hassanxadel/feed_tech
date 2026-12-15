// Creates and manages the admin-dashboard staff accounts (owner, head manager) with the Firebase Admin SDK.
// The role is a custom claim (role = owner | manager) that firestore.rules and storage.rules check; the app
// itself can never set it. Full steps: docs/ADMIN.md.
//
// Live project: needs a service-account key. It is a SECRET: keep it outside this folder, never commit it.
//   Firebase console → Project settings → Service accounts → Generate new private key, then in PowerShell:
//   $env:GOOGLE_APPLICATION_CREDENTIALS = "C:\keys\feedtech-admin-key.json"
//   cd tool; npm install
//   node admins.mjs create --role owner   --email you@example.com     --name "الاسم"
//   node admins.mjs create --role manager --email manager@example.com --name "الاسم"
//   node admins.mjs reset   --email manager@example.com    a new temporary password; signed out everywhere
//   node admins.mjs disable --email manager@example.com    (enable to undo)
//   node admins.mjs list
//   node admins.mjs move-logins      app users (not staff) whose hidden login name has the old ending get the new one
//   node admins.mjs user-password --phone 01XXXXXXXXX   an app user who forgot the password, while codes are sent by
//                    hand (docs/MANUAL_OTP.md): a temporary password, signed out everywhere
//
// --project <id>  default: the project in lib/firebase_options.dart (production)
// --emulator      the local emulators (no key needed). Only there: --password <p> sets a known test password and
//                 --keep-password skips the first-login password change.
import { randomInt } from 'node:crypto';
import { existsSync, readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { applicationDefault, initializeApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { FieldValue, getFirestore } from 'firebase-admin/firestore';

const args = process.argv.slice(2);
const cmd = args[0];
const opt = (k) => { const i = args.indexOf(`--${k}`); return i > 0 ? args[i + 1] : undefined; };
const flag = (k) => args.includes(`--${k}`);
const fail = (msg) => { console.error(`\n✗ ${msg}\n`); process.exit(1); };
const root = join(dirname(fileURLToPath(import.meta.url)), '..');

const EMU = flag('emulator');
const project = opt('project')
  ?? readFileSync(join(root, 'lib/firebase_options.dart'), 'utf8')
    .match(/projectId: '([^']+)'/)?.[1];
if (!project) fail('No project id. Pass --project <id> (or run flutterfire configure first).');
if (EMU) {
  process.env.FIREBASE_AUTH_EMULATOR_HOST ??= '127.0.0.1:9099';
  process.env.FIRESTORE_EMULATOR_HOST ??= '127.0.0.1:8085';
} else if (!process.env.GOOGLE_APPLICATION_CREDENTIALS) {
  fail('Set GOOGLE_APPLICATION_CREDENTIALS to your service-account key first (see the top of tool/admins.mjs).');
}
initializeApp({ projectId: project, ...(EMU ? {} : { credential: applicationDefault() }) });
const auth = getAuth();
const db = getFirestore();

const LOGIN = '@phone.feedtech.invalid', OLD_LOGIN = '@phone.feedtech.app'; // app users: lib/…/firebase_profile_repository.dart
const roles = { owner: 'صاحب التطبيق (كل الصلاحيات)', manager: 'المدير العام (الأرقام والتوثيق)' };
const rc = join(root, '.firebaserc');
const site = existsSync(rc) ? JSON.parse(readFileSync(rc, 'utf8')).targets?.[project]?.hosting?.admin?.[0] : undefined;
const dashboard = EMU ? 'http://localhost:8095 (the emulator build)' : site ? `https://${site}.web.app` : '(deploy the admin site first, see docs/ADMIN.md)';

/** A 16-character temporary password with upper and lower case letters, digits and a symbol. */
function tempPassword() {
  const sets = ['ABCDEFGHJKLMNPQRSTUVWXYZ', 'abcdefghijkmnopqrstuvwxyz', '23456789', '!@#$%*?'];
  const all = sets.join('');
  const chars = sets.map((s) => s[randomInt(s.length)]);
  while (chars.length < 16) chars.push(all[randomInt(all.length)]);
  for (let i = chars.length - 1; i > 0; i--) { const j = randomInt(i + 1); [chars[i], chars[j]] = [chars[j], chars[i]]; }
  return chars.join('');
}

async function staff(email) {
  if (!email) fail('Pass --email <address>.');
  try { return await auth.getUserByEmail(email.trim().toLowerCase()); } catch (e) {
    if (e.code === 'auth/user-not-found') fail(`No account for ${email}.`);
    throw e;
  }
}

const log = (action, uid, name) => db.collection('activity').add({
  by: 'script', byName: 'سكربت الإدارة', role: 'script', kind: 'admin', action, target: uid, targetName: name,
  at: FieldValue.serverTimestamp(),
});

function show(title, email, password) {
  console.log(`\n✓ ${title}\n  E-mail:    ${email}`);
  if (password) console.log(`  Temporary password:  ${password}\n  (shown only now; give it privately. It must be changed at the first sign-in.)`);
  console.log(`  Dashboard: ${dashboard}\n  Project:   ${project}${EMU ? ' (emulator)' : ''}\n`);
}

switch (cmd) {
  case 'create': {
    const role = opt('role');
    const email = (opt('email') ?? '').trim().toLowerCase();
    const name = (opt('name') ?? '').trim();
    if (!roles[role]) fail('Pass --role owner or --role manager.');
    if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email) || email.endsWith(LOGIN)) fail('Pass a real --email address.');
    if (name.length < 2 || name.length > 60) fail('Pass --name (2 to 60 characters).');
    if (!EMU && (flag('password') || flag('keep-password'))) fail('--password and --keep-password are for the emulator only.');
    const password = opt('password') ?? tempPassword();
    let user;
    try {
      user = await auth.createUser({ email, password, displayName: name });
    } catch (e) {
      if (e.code !== 'auth/email-already-exists') throw e;
      if (!EMU) fail(`${email} already has an account. Use "reset" for a new password.`);
      user = await auth.getUserByEmail(email); // the emulator seed runs again: start over
      await auth.updateUser(user.uid, { password, displayName: name, disabled: false });
    }
    await auth.setCustomUserClaims(user.uid, { role });
    await db.doc(`admins/${user.uid}`).set({
      name, email, role, disabled: false, mustChangePassword: !flag('keep-password'),
      createdAt: FieldValue.serverTimestamp(), createdBy: 'script',
    });
    // The monthly subscription fee; the owner changes it later in the dashboard (الإعدادات).
    const settings = db.doc('settings/app');
    if (!(await settings.get()).exists) await settings.set({ fee: 1800, updatedAt: FieldValue.serverTimestamp() });
    await log('staff-create', user.uid, name);
    show(`${roles[role]}: ${name}`, email, opt('password') ? null : password);
    break;
  }
  case 'reset': {
    const user = await staff(opt('email'));
    const password = tempPassword();
    await auth.updateUser(user.uid, { password });
    await auth.revokeRefreshTokens(user.uid);
    await db.doc(`admins/${user.uid}`).update({ mustChangePassword: true });
    await log('staff-reset', user.uid, user.displayName ?? user.email);
    show('New temporary password', user.email, password);
    break;
  }
  case 'disable':
  case 'enable': {
    const user = await staff(opt('email'));
    const disabled = cmd === 'disable';
    await auth.updateUser(user.uid, { disabled });
    if (disabled) await auth.revokeRefreshTokens(user.uid);
    await db.doc(`admins/${user.uid}`).update({ disabled });
    await log(disabled ? 'staff-disable' : 'staff-enable', user.uid, user.displayName ?? user.email);
    console.log(`\n✓ ${user.email} ${disabled ? 'disabled (signed out everywhere)' : 'enabled again'}\n`);
    break;
  }
  case 'list': {
    const docs = (await db.collection('admins').get()).docs;
    if (docs.length === 0) console.log('\nNo staff accounts yet.\n');
    for (const d of docs) {
      const a = d.data();
      console.log(`${a.role.padEnd(8)} ${a.disabled ? 'DISABLED ' : 'active   '} ${a.email}  ${a.name}`);
    }
    break;
  }
  case 'move-logins': {
    // Same account, PIN and data. Everyone moved signs in again, with the same phone and PIN.
    let moved = 0, failed = 0, page;
    do {
      const r = await auth.listUsers(1000, page);
      for (const u of r.users.filter((x) => x.email?.endsWith(OLD_LOGIN))) {
        const phone = u.email.slice(0, -OLD_LOGIN.length);
        try {
          await auth.updateUser(u.uid, { email: phone + LOGIN });
          moved++;
          console.log(`✓ +${phone}`);
        } catch (e) {
          failed++;
          console.error(`✗ +${phone}: ${e.code === 'auth/email-already-exists' ? 'has signed up again with a new account; left as it is' : e.message}`);
        }
      }
      page = r.pageToken;
    } while (page);
    console.log(`\n${moved} moved, ${failed} not moved. Project: ${project}${EMU ? ' (emulator)' : ''}\n`);
    if (failed) process.exit(1);
    break;
  }
  case 'user-password': {
    const local = opt('phone') ?? '';
    if (!/^01[0125]\d{8}$/.test(local)) fail('--phone needs an Egyptian mobile: 11 digits that start with 01.');
    const email = `20${local.slice(1)}${LOGIN}`;
    let user;
    try { user = await auth.getUserByEmail(email); } catch (e) {
      if (e.code === 'auth/user-not-found') fail(`No app account for ${local}.`);
      throw e;
    }
    // Easy to type on a phone, and accepted by the app's rule (letters and digits, 8 or more).
    const abc = 'abcdefghijkmnpqrstuvwxyz', digits = '23456789';
    const password = [...Array(4)].map(() => abc[randomInt(abc.length)]).join('')
      + [...Array(4)].map(() => digits[randomInt(digits.length)]).join('');
    await auth.updateUser(user.uid, { password });
    await auth.revokeRefreshTokens(user.uid);
    await log('user-password', user.uid, local);
    console.log(`\n✓ ${local}: temporary password  ${password}\n  Send it on WhatsApp to ${local} only, from FeedTech's number,`
      + ' and only if the request came from that same number. They change it in the app: الإعدادات ← كلمة السر.\n');
    break;
  }
  default:
    fail('Usage: node admins.mjs create|reset|disable|enable|list|move-logins|user-password ... (see the top of tool/admins.mjs)');
}
process.exit(0);

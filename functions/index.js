// Cloud Functions (they need the Blaze plan):
//   cd functions && npm install && cd .. && firebase deploy --only functions --project <project-id>
//
// notify.js: every in-app notification, created from database changes and two hourly/daily reminders.
// pushNotification: sends each new notification to the user's phones, unless they switched that topic off.
// staffCreate / staffSetDisabled / staffResetPassword: the owner manages the head manager's account from the
// admin dashboard (lib/admin). The same can be done without Blaze with tool/admins.mjs.
const { onDocumentCreated } = require('firebase-functions/v2/firestore');
const { onCall, HttpsError } = require('firebase-functions/v2/https');
const { initializeApp } = require('firebase-admin/app');
const { getAuth } = require('firebase-admin/auth');
const { getFirestore, FieldValue } = require('firebase-admin/firestore');
const { getMessaging } = require('firebase-admin/messaging');
const { randomInt } = require('node:crypto');
const { pushMessage, pushTokens, deadToken } = require('./push-payload');

initializeApp();
const db = getFirestore();
const { functionsNotify, productName } = require('./lookup');

Object.assign(exports, require('./notify'));

// docs/NOTIFICATIONS.md. Only while config/app.notifications is `functions`; otherwise the Apps Script sends them.
exports.pushNotification = onDocumentCreated('notifications/{id}', async (event) => {
  const n = event.data?.data();
  if (!n || !(await functionsNotify())) return;
  // Tokens are private to the user (users/{uid}/private/push), never on the public profile.
  const ref = db.doc(`users/${n.to}/private/push`);
  const tokens = pushTokens(n, (await ref.get()).data());
  if (tokens.length === 0) return;
  // Once: a trigger can run twice, and the Apps Script may have been the sender a moment ago.
  const mine = await db.runTransaction(async (tx) => {
    const doc = await tx.get(event.data.ref);
    if (!doc.exists || doc.get('pushedAt')) return false;
    tx.update(doc.ref, { pushedAt: FieldValue.serverTimestamp() });
    return true;
  });
  if (!mine) return;
  const product = n.materialId ? await productName(n.materialId) : '';
  const res = await getMessaging().sendEach(tokens.map((t) => pushMessage(t, event.params.id, n, product)));
  const errors = res.responses.map((r) => r.error && `${r.error.code} ${r.error.message}`);
  // Forget the phones and browsers that removed the app or blocked notifications.
  const dead = tokens.filter((_, i) => deadToken(errors[i]));
  if (dead.length) await ref.update({ tokens: FieldValue.arrayRemove(...dead) });
  for (const e of errors) if (e && !deadToken(e)) console.error('push:', e);
});

// ── Staff accounts ──────────────────────────────────────────────────────────────────────────────

/** A 16-character temporary password with upper and lower case letters, digits and a symbol. */
function tempPassword() {
  const sets = ['ABCDEFGHJKLMNPQRSTUVWXYZ', 'abcdefghijkmnopqrstuvwxyz', '23456789', '!@#$%*?'];
  const all = sets.join('');
  const chars = sets.map((s) => s[randomInt(s.length)]);
  while (chars.length < 16) chars.push(all[randomInt(all.length)]);
  for (let i = chars.length - 1; i > 0; i--) { const j = randomInt(i + 1); [chars[i], chars[j]] = [chars[j], chars[i]]; }
  return chars.join('');
}

/** The caller must be an active owner (custom claim and an enabled staff profile). Returns that profile. */
async function owner(req) {
  if (req.auth?.token?.role !== 'owner') throw new HttpsError('permission-denied', 'Only the owner can manage staff.');
  const me = await db.doc(`admins/${req.auth.uid}`).get();
  if (!me.exists || me.get('disabled') === true) throw new HttpsError('permission-denied', 'Only the owner can manage staff.');
  return me;
}

/** A head-manager account the owner may change (never an owner, never themself). */
async function manager(uid) {
  if (typeof uid !== 'string' || !uid) throw new HttpsError('invalid-argument', 'uid');
  const doc = await db.doc(`admins/${uid}`).get();
  if (!doc.exists || doc.get('role') !== 'manager') throw new HttpsError('failed-precondition', 'Not a head-manager account.');
  return doc;
}

function log(me, action, target, targetName) {
  return db.collection('activity').add({
    by: me.id, byName: me.get('name'), role: 'owner', kind: 'admin', action, target, targetName, at: FieldValue.serverTimestamp(),
  });
}

exports.staffCreate = onCall(async (req) => {
  const me = await owner(req);
  const email = String(req.data?.email ?? '').trim().toLowerCase();
  const name = String(req.data?.name ?? '').trim();
  if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email) || email.endsWith('@phone.feedtech.invalid')) {
    throw new HttpsError('invalid-argument', 'email');
  }
  if (name.length < 2 || name.length > 60) throw new HttpsError('invalid-argument', 'name');
  const password = tempPassword();
  let user;
  try {
    user = await getAuth().createUser({ email, password, displayName: name });
  } catch (e) {
    if (e.code === 'auth/email-already-exists') throw new HttpsError('already-exists', 'email');
    throw e;
  }
  await getAuth().setCustomUserClaims(user.uid, { role: 'manager' });
  await db.doc(`admins/${user.uid}`).set({
    name, email, role: 'manager', disabled: false, mustChangePassword: true,
    createdAt: FieldValue.serverTimestamp(), createdBy: me.id,
  });
  await log(me, 'staff-create', user.uid, name);
  return { uid: user.uid, password };
});

exports.staffSetDisabled = onCall(async (req) => {
  const me = await owner(req);
  const target = await manager(req.data?.uid);
  const disabled = req.data?.disabled === true;
  await getAuth().updateUser(target.id, { disabled });
  if (disabled) await getAuth().revokeRefreshTokens(target.id); // signed out everywhere
  await target.ref.update({ disabled });
  await log(me, disabled ? 'staff-disable' : 'staff-enable', target.id, target.get('name'));
  return {};
});

exports.staffResetPassword = onCall(async (req) => {
  const me = await owner(req);
  const target = await manager(req.data?.uid);
  const password = tempPassword();
  await getAuth().updateUser(target.id, { password });
  await getAuth().revokeRefreshTokens(target.id);
  await target.ref.update({ mustChangePassword: true });
  await log(me, 'staff-reset', target.id, target.get('name'));
  return { password };
});

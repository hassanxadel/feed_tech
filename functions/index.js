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

initializeApp();
const db = getFirestore();

Object.assign(exports, require('./notify'));

// Notification type → the switch in Profile › التنبيهات (pushTopics in lib/features/notifications/domain).
function topicOf(type) {
  if (type === 'request') return 'requests';
  if (['offer', 'counter', 'accept', 'decline', 'cancel'].includes(type)) return 'offers';
  if (type === 'price-request' || type === 'price-reply') return 'prices';
  if (String(type).startsWith('order')) return 'orders';
  if (type === 'expiry') return 'ads';
  if (type === 'search') return 'searches';
  return 'account'; // verified, papers, subscription
}

exports.pushNotification = onDocumentCreated('notifications/{id}', async (event) => {
  const n = event.data?.data();
  if (!n) return;
  // Tokens are private to the user (users/{uid}/private/push), never on the public profile.
  const ref = db.doc(`users/${n.to}/private/push`);
  const push = (await ref.get()).data() ?? {};
  const tokens = push.tokens ?? [];
  if (tokens.length === 0 || (push.muted ?? []).includes(topicOf(n.type))) return;
  // The app icon badge on iPhone: how many notifications are still unread.
  const unread = (await db.collection('notifications').where('to', '==', n.to).where('read', '==', false).count().get())
    .data().count;
  const res = await getMessaging().sendEachForMulticast({
    tokens,
    notification: { title: n.title || 'فيد تك', body: n.text },
    // Opens the right screen when tapped (screenFor in lib/features/notifications/presentation).
    data: { kind: String(n.kind || ''), target: String(n.target || ''), id: event.params.id },
    android: { priority: 'high', notification: { sound: 'default', channelId: 'feedtech' } },
    apns: { payload: { aps: { sound: 'default', badge: unread } } },
    webpush: { fcmOptions: { link: '/' }, notification: { icon: '/icons/Icon-192.png', dir: 'rtl', lang: 'ar' } },
  });
  // Forget tokens of phones and browsers that uninstalled the app or blocked notifications.
  const dead = tokens.filter((_, i) => !res.responses[i].success &&
    ['messaging/registration-token-not-registered', 'messaging/invalid-registration-token', 'messaging/invalid-argument']
      .includes(res.responses[i].error?.code));
  if (dead.length) await ref.update({ tokens: FieldValue.arrayRemove(...dead) });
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
  if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email) || email.endsWith('@phone.feedtech.app')) {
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

// Staff decisions on a business's account: activate, renew (+ the plan's months), reject. The caller's
// Firebase ID token must belong to an enabled owner or head manager (the same test as isAdmin() in
// firestore.rules). Each one writes the account, a payment record, the activity log and the in-app
// notification in one transaction, then sends the WhatsApp message (a failed message does not undo it).

import { FieldValue, Timestamp } from 'firebase-admin/firestore';
import { loadPlan } from './plan.mjs';
import { ApiError, log, phoneOfLogin, plusMonths } from './util.mjs';

/** The uid of a valid Firebase ID token in an "Authorization: Bearer …" header. */
export async function signedIn(d, header) {
  const token = /^Bearer (.+)$/.exec(header ?? '')?.[1];
  if (!token) throw new ApiError(401, 'not-signed-in');
  try {
    return await d.auth.verifyIdToken(token, true);
  } catch {
    throw new ApiError(401, 'not-signed-in');
  }
}

async function staffOf(d, header) {
  const t = await signedIn(d, header);
  if (!['owner', 'manager'].includes(t.role)) throw new ApiError(403, 'not-staff');
  const a = await d.db.doc(`admins/${t.uid}`).get();
  if (!a.exists || a.data().disabled === true) throw new ApiError(403, 'not-staff');
  return { uid: t.uid, role: t.role, name: a.data().name ?? '' };
}

// Which statuses each decision starts from. An active account whose end date passed counts as expired.
const FROM = { activate: ['pending', 'rejected', 'expired'], renew: ['active', 'expired'], reject: ['pending', 'expired'] };
const LOGGED = { activate: 'activate', renew: 'extend', reject: 'refuse' };

/** POST /admin/{activate|renew|reject} {uid, reason?}. */
export async function decide(d, header, action, { uid, reason = '' }) {
  if (!FROM[action]) throw new ApiError(404, 'not-found');
  const staff = await staffOf(d, header);
  if (typeof uid !== 'string' || !/^[A-Za-z0-9_-]{1,128}$/.test(uid)) throw new ApiError(400, 'bad-uid');
  if (typeof reason !== 'string' || reason.length > 300) throw new ApiError(400, 'bad-reason');
  const plan = await loadPlan(d);
  const auth = await d.auth.getUser(uid).catch(() => null);
  const phone = phoneOfLogin(auth?.email);
  if (!phone) throw new ApiError(404, 'no-account');

  const now = d.now();
  const accRef = d.db.doc(`accounts/${uid}`), userRef = d.db.doc(`users/${uid}`);
  const r = await d.db.runTransaction(async (t) => {
    const [acc, user] = await t.getAll(accRef, userRef);
    if (!user.exists) return { error: new ApiError(409, 'no-profile') };
    const a = acc.exists ? acc.data() : { accountStatus: 'pending' };
    const ends = a.expiresAt?.toMillis?.() ?? null;
    const status = a.accountStatus === 'active' && ends != null && ends <= now ? 'expired' : a.accountStatus;
    if (!FROM[action].includes(status)) return { error: new ApiError(409, 'wrong-status', { status }) };

    const u = user.data(), name = u.company || u.name || '';
    const logRef = d.db.collection('activity').doc();
    const entry = {
      by: staff.uid, byName: staff.name, role: staff.role, kind: 'activation', action: LOGGED[action],
      target: uid, targetName: name, at: FieldValue.serverTimestamp(),
    };
    if (action === 'reject') {
      t.set(logRef, { ...entry, ...(reason.trim() ? { reason: reason.trim() } : {}) });
      t.set(accRef, { accountStatus: 'rejected', statusUpdatedAt: FieldValue.serverTimestamp(), adminLog: logRef.id }, { merge: true });
      return { person: u.name || name };
    }
    // Renewing a running subscription adds to its end; anything else starts today.
    const from = action === 'renew' && ends != null && ends > now ? new Date(ends) : new Date(now);
    const until = plusMonths(from, plan.months);
    const amount = plan.price * plan.months;
    t.set(logRef, { ...entry, until: Timestamp.fromDate(until), amount });
    t.set(accRef, {
      accountStatus: 'active',
      activatedAt: action === 'renew' && a.activatedAt ? a.activatedAt : FieldValue.serverTimestamp(),
      activatedBy: staff.uid,
      expiresAt: Timestamp.fromDate(until),
      statusUpdatedAt: FieldValue.serverTimestamp(),
      adminLog: logRef.id,
    }, { merge: true });
    // The payment record, in the shape the dashboard's المشتركون page already reads.
    t.set(d.db.collection('subscriptions').doc(), {
      uid, company: name, name: u.name ?? '', phone, gov: u.gov ?? '', months: plan.months,
      start: Timestamp.fromDate(from), end: Timestamp.fromDate(until), monthly: plan.price, amount, cancelled: false,
      createdBy: staff.uid, createdAt: FieldValue.serverTimestamp(), adminLog: logRef.id,
    });
    t.set(d.db.doc(`notifications/${uid}_${logRef.id}`), {
      to: uid, from: staff.uid, type: action === 'renew' ? 'renewed' : 'activated', kind: 'account', target: uid,
      until: Timestamp.fromDate(until), read: false, at: FieldValue.serverTimestamp(),
    });
    return { person: u.name || name, until };
  });
  if (r.error) throw r.error;

  let whatsapp = 'sent';
  try {
    if (action === 'reject') await d.messages.rejected(phone, r.person, plan);
    else await d.messages.active(phone, r.person, r.until.getTime(), plan);
  } catch {
    whatsapp = 'failed';
  }
  log('info', `admin.${action}`, { uid, by: staff.uid, whatsapp });
  return { ok: true, until: r.until?.toISOString() ?? null, whatsapp };
}

/**
 * POST /admin/papers-notice {uid, log}: the WhatsApp message for a verification decision the dashboard has just
 * saved itself (firestore.rules check it): verified, or refused / badge removed with the reason. [log] is the
 * decision's activity entry; only the latest decision is told, and each one once.
 */
export async function papersNotice(d, header, { uid, log: logId }) {
  const staff = await staffOf(d, header);
  if (typeof uid !== 'string' || !/^[A-Za-z0-9_-]{1,128}$/.test(uid)) throw new ApiError(400, 'bad-uid');
  if (typeof logId !== 'string' || !/^[A-Za-z0-9]{1,40}$/.test(logId)) throw new ApiError(400, 'bad-log');
  const [v, user, entry] = await d.db.getAll(d.db.doc(`verification/${uid}`), d.db.doc(`users/${uid}`), d.db.doc(`activity/${logId}`));
  const r = v.data() ?? {}, e = entry.data() ?? {};
  if (r.adminLog !== logId || e.target !== uid || e.kind !== 'verification' || !['approved', 'rejected'].includes(r.status)) {
    throw new ApiError(409, 'not-latest');
  }
  try {
    await d.db.doc(`papersNotices/${logId}`).create({ uid, by: staff.uid, at: FieldValue.serverTimestamp() });
  } catch {
    return { ok: true, whatsapp: 'already-sent' };
  }
  const phone = phoneOfLogin((await d.auth.getUser(uid).catch(() => null))?.email);
  if (!phone) throw new ApiError(404, 'no-account');
  const plan = await loadPlan(d), u = user.data() ?? {}, person = u.name || u.company || '';
  let whatsapp = 'sent';
  try {
    if (r.status === 'approved') await d.messages.papersVerified(phone, person, plan);
    else await d.messages.papersRejected(phone, person, r.rejectReason || '', plan);
  } catch {
    whatsapp = 'failed';
  }
  log('info', 'admin.papers-notice', { uid, by: staff.uid, status: r.status, whatsapp });
  return { ok: true, whatsapp };
}

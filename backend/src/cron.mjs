// GET /cron/daily, called once a day at 10:00 Cairo by .github/workflows/daily.yml (twice in UTC, since
// Egypt moves its clocks; the run before 10:00 Cairo does nothing). Safe to run any number of times:
//  - accounts whose subscription ended become expired, and their live ads leave the market
//    (the security rules already block them from the moment expiresAt passes; this tidies the data);
//  - 3 days before and on the day a subscription ends, a WhatsApp reminder and an in-app notification.
//    Each reminder is claimed in reminders/{uid}_{end day}_{3d|0d} before it is sent, so it goes out once.

import { FieldValue, Timestamp } from 'firebase-admin/firestore';
import { loadPlan } from './plan.mjs';
import { ApiError, cairoDay, cairoHour, daysBetween, log, phoneOfLogin, sameHash } from './util.mjs';

export function cronAllowed(d, header) {
  if (!d.cronSecret || !header || !sameHash(String(header), d.cronSecret)) throw new ApiError(401, 'not-allowed');
}

export async function daily(d, { force = false } = {}) {
  const now = d.now();
  if (!force && cairoHour(now) < 10) return { skipped: 'before 10:00 Cairo' };
  const plan = await loadPlan(d);
  const today = cairoDay(now);
  // shortcut: reads every active account; fine for thousands. Add an (accountStatus, expiresAt) index and
  // a range query when that grows.
  const active = await d.db.collection('accounts').where('accountStatus', '==', 'active').get();
  const out = { expired: 0, adsClosed: 0, reminders: 0, failed: 0 };

  for (const acc of active.docs) {
    const ends = acc.data().expiresAt?.toMillis?.();
    if (ends == null) continue; // no end date
    if (ends <= now) {
      await acc.ref.update({ accountStatus: 'expired', statusUpdatedAt: FieldValue.serverTimestamp() });
      // As suspending does (lib/admin/data.dart stopAccount): live ads end now.
      const ads = (await d.db.collection('ads').where('sellerId', '==', acc.id).get()).docs
        .filter((ad) => (ad.data().expiresAt?.toMillis?.() ?? 0) > now);
      for (const ad of ads) await ad.ref.update({ expiresAt: Timestamp.fromMillis(now) });
      out.expired++;
      out.adsClosed += ads.length;
      continue;
    }
    const left = daysBetween(today, cairoDay(ends));
    const kind = left === 3 ? '3d' : left === 0 ? '0d' : null;
    if (!kind) continue;
    const claim = d.db.doc(`reminders/${acc.id}_${cairoDay(ends)}_${kind}`);
    try {
      await claim.create({ at: FieldValue.serverTimestamp() });
    } catch (e) {
      if (e.code === 6 || /already exists/i.test(e.message)) continue; // sent on an earlier run
      throw e;
    }
    const [user, auth] = await Promise.all([d.db.doc(`users/${acc.id}`).get(), d.auth.getUser(acc.id).catch(() => null)]);
    const phone = phoneOfLogin(auth?.email);
    await d.db.doc(`notifications/${acc.id}_renew_${cairoDay(ends)}_${kind}`).set({
      to: acc.id, from: 'feedtech', type: kind === '3d' ? 'renew-soon' : 'renew-today', kind: 'account', target: acc.id,
      until: Timestamp.fromMillis(ends), read: false, at: FieldValue.serverTimestamp(),
    });
    try {
      if (!phone) throw new Error('no phone');
      await d.messages.reminder(phone, user.data()?.name || user.data()?.company || '', ends, plan);
      out.reminders++;
    } catch {
      await claim.update({ failed: true });
      out.failed++;
    }
  }
  log('info', 'cron.daily', out);
  return out;
}

// One-time codes sent on WhatsApp. Only a salted HMAC of the code is stored, in collections the security
// rules give no client access to (otpCodes, otpSends, otpIps, otpTokens). A verified code becomes a signed
// 10-minute token that is good for one account creation or one password reset.

import { createHash, randomBytes, randomInt } from 'node:crypto';
import { ApiError, hashCode, loginName, masked, log, readToken, sameHash, signToken, toE164, westernDigits } from './util.mjs';

export const LIMITS = {
  codeTtl: 5 * 60e3,
  tokenTtl: 10 * 60e3,
  attempts: 5,
  perPhoneHour: 3,
  perIpHour: 10,
  gap: 60e3, // between two sends to the same phone
};
const HOUR = 3600e3;
const PURPOSES = ['signup', 'reset'];

function phoneOf(raw) {
  const e164 = toE164(raw);
  if (!e164) throw new ApiError(400, 'bad-phone');
  return e164;
}
function purposeOf(p) {
  if (!PURPOSES.includes(p)) throw new ApiError(400, 'bad-purpose');
  return p;
}
const codeRef = (d, purpose, e164) => d.db.doc(`otpCodes/${purpose}_${e164.slice(1)}`);

async function hasAccount(d, e164) {
  try {
    await d.auth.getUserByEmail(loginName(e164));
    return true;
  } catch (e) {
    if (e.code === 'auth/user-not-found') return false;
    throw e;
  }
}

/** Times of earlier sends still inside the last hour. */
const recent = (snap, now) => (snap.exists ? snap.data().times ?? [] : []).filter((t) => t > now - HOUR);

/** POST /otp/send {phone, purpose}: a new code by WhatsApp, replacing any earlier one. */
export async function sendOtp(d, { phone, purpose }, ip = 'unknown') {
  const e164 = phoneOf(phone);
  purposeOf(purpose);
  const exists = await hasAccount(d, e164);
  if (purpose === 'signup' && exists) throw new ApiError(409, 'already-registered');
  if (purpose === 'reset' && !exists) throw new ApiError(404, 'no-account');

  const now = d.now();
  const ipKey = createHash('sha256').update(`ip:${ip}`).digest('hex').slice(0, 32);
  const refusal = await d.db.runTransaction(async (t) => {
    const pRef = d.db.doc(`otpSends/${e164.slice(1)}`), iRef = d.db.doc(`otpIps/${ipKey}`);
    const [p, i] = await t.getAll(pRef, iRef);
    const pt = recent(p, now), it = recent(i, now);
    const last = pt.at(-1);
    if (last && now - last < LIMITS.gap) return { code: 'wait', retryAfter: Math.ceil((LIMITS.gap - (now - last)) / 1000) };
    if (pt.length >= LIMITS.perPhoneHour) return { code: 'too-many-sends', retryAfter: Math.ceil((pt[0] + HOUR - now) / 1000) };
    if (it.length >= LIMITS.perIpHour) return { code: 'too-many-sends', retryAfter: Math.ceil((it[0] + HOUR - now) / 1000) };
    t.set(pRef, { times: [...pt, now] });
    t.set(iRef, { times: [...it, now] });
    return null;
  });
  if (refusal) throw new ApiError(429, refusal.code, { retryAfter: refusal.retryAfter });

  const code = String(randomInt(0, 1_000_000)).padStart(6, '0');
  const salt = randomBytes(16).toString('hex');
  const ref = codeRef(d, purpose, e164);
  await ref.set({ hash: hashCode(d.secret, salt, code), salt, attempts: 0, expiresAt: now + LIMITS.codeTtl, createdAt: now });
  try {
    await d.messages.otp(e164, code);
  } catch (e) {
    await ref.delete();
    throw e instanceof ApiError ? e : new ApiError(502, 'send-failed');
  }
  log('info', 'otp.sent', { to: masked(e164), purpose });
  return { expiresIn: LIMITS.codeTtl / 1000, resendIn: LIMITS.gap / 1000 };
}

/** POST /otp/verify {phone, code, purpose}: at most 5 tries per code; a right code is used up at once. */
export async function verifyOtp(d, { phone, code, purpose }) {
  const e164 = phoneOf(phone);
  purposeOf(purpose);
  const typed = westernDigits(code ?? '').trim();
  if (!/^\d{6}$/.test(typed)) throw new ApiError(400, 'bad-code');
  const now = d.now();
  const ref = codeRef(d, purpose, e164);
  // Refusals are returned, not thrown: a throw would undo the attempt counter written in the same transaction.
  const r = await d.db.runTransaction(async (t) => {
    const s = await t.get(ref);
    if (!s.exists) return { status: 410, code: 'expired' };
    const c = s.data();
    if (c.expiresAt <= now) {
      t.delete(ref);
      return { status: 410, code: 'expired' };
    }
    if (!sameHash(c.hash, hashCode(d.secret, c.salt, typed))) {
      const attempts = c.attempts + 1;
      if (attempts >= LIMITS.attempts) {
        t.delete(ref);
        return { status: 429, code: 'too-many-attempts' };
      }
      t.update(ref, { attempts });
      return { status: 400, code: 'wrong-code', attemptsLeft: LIMITS.attempts - attempts };
    }
    t.delete(ref);
    const jti = randomBytes(16).toString('hex');
    t.set(d.db.doc(`otpTokens/${jti}`), { phone: e164, purpose, expiresAt: now + LIMITS.tokenTtl });
    return { jti };
  });
  if (!r.jti) {
    log('info', 'otp.refused', { to: masked(e164), purpose, why: r.code });
    throw new ApiError(r.status, r.code, r.attemptsLeft ? { attemptsLeft: r.attemptsLeft } : {});
  }
  const exp = now + LIMITS.tokenTtl;
  return { otpToken: signToken(d.secret, { p: e164, u: purpose, j: r.jti, exp }), expiresIn: LIMITS.tokenTtl / 1000 };
}

/** The phone of a valid [purpose] token, which is then used up. */
export async function useToken(d, token, purpose) {
  const c = readToken(d.secret, token);
  if (!c) throw new ApiError(401, 'bad-token');
  if (c.exp <= d.now()) throw new ApiError(401, 'token-expired');
  if (c.u !== purpose) throw new ApiError(403, 'wrong-purpose');
  const ref = d.db.doc(`otpTokens/${c.j}`);
  const ok = await d.db.runTransaction(async (t) => {
    const s = await t.get(ref);
    if (!s.exists || s.data().phone !== c.p || s.data().purpose !== purpose) return false;
    t.delete(ref);
    return true;
  });
  if (!ok) throw new ApiError(401, 'token-used');
  return c.p;
}

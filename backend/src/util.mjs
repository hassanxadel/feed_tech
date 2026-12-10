// Small shared pieces: errors with a code the app understands, phone numbers, signed tokens, dates, logs.

import { createHmac, timingSafeEqual } from 'node:crypto';

/** A refusal the caller sees as {error: code, ...extra} with [status]. */
export class ApiError extends Error {
  constructor(status, code, extra = {}) {
    super(code);
    this.status = status;
    this.code = code;
    this.extra = extra;
  }
}

/** Arabic-Indic (٠-٩) and Persian (۰-۹) digits as 0-9, the way the app normalises what people type. */
export const westernDigits = (s) =>
  String(s).replace(/[٠-٩]/g, (c) => c.charCodeAt(0) - 0x660).replace(/[۰-۹]/g, (c) => c.charCodeAt(0) - 0x6f0);

/** An Egyptian mobile as +201XXXXXXXXX, or null (the same rule as toE164 in lib/core/utils/validators.dart). */
export function toE164(raw) {
  if (typeof raw !== 'string' || raw.length > 30) return null;
  let d = westernDigits(raw).replace(/[^0-9]/g, '');
  if (d.startsWith('0020') && d.length === 14) d = d.slice(2);
  if (d.startsWith('20') && d.length === 12) d = `0${d.slice(2)}`;
  return /^01[0125]\d{8}$/.test(d) ? `+2${d}` : null;
}

/** The hidden e-mail the app signs a phone in with (lib/features/profile/data/firebase_profile_repository.dart). */
export const loginName = (e164) => `${e164.slice(1)}@phone.feedtech.invalid`;
export const phoneOfLogin = (email) => (/^\d+@phone\.feedtech\.invalid$/.test(email ?? '') ? `+${email.split('@')[0]}` : null);

/** For logs: the number without its middle, so logs never hold a whole phone number. */
export const masked = (e164) => (e164 ? `${e164.slice(0, 6)}…${e164.slice(-3)}` : '');

/** At least 8 characters with a letter and a digit (the app checks the same before sending). */
export function passwordProblem(p) {
  if (typeof p !== 'string' || p.length < 8 || p.length > 128) return 'weak-password';
  return /[A-Za-z؀-ۿ]/.test(p) && /[0-9]/.test(p) ? null : 'weak-password';
}

const sign = (secret, body) => createHmac('sha256', secret).update(`token:${body}`).digest();

/** A short signed token: base64url(JSON claims).HMAC. Claims must hold exp (ms). */
export function signToken(secret, claims) {
  const body = Buffer.from(JSON.stringify(claims)).toString('base64url');
  return `${body}.${sign(secret, body).toString('base64url')}`;
}

/** The claims of a token we signed, or null if it is not one. Expiry is the caller's check. */
export function readToken(secret, token) {
  if (typeof token !== 'string' || token.length > 800) return null;
  const [body, sig, rest] = token.split('.');
  if (!body || !sig || rest !== undefined) return null;
  const want = sign(secret, body), got = Buffer.from(sig, 'base64url');
  if (got.length !== want.length || !timingSafeEqual(got, want)) return null;
  try {
    const c = JSON.parse(Buffer.from(body, 'base64url').toString());
    return c && typeof c.exp === 'number' ? c : null;
  } catch {
    return null;
  }
}

/** A code's hash: HMAC with the server secret, so a leaked database alone cannot be brute-forced. */
export const hashCode = (secret, salt, code) => createHmac('sha256', secret).update(`otp:${salt}:${code}`).digest('hex');
export const sameHash = (a, b) => a.length === b.length && timingSafeEqual(Buffer.from(a), Buffer.from(b));

/** The same day [n] months later; the 31st becomes the month's last day (31 Jan + 1 → 28/29 Feb). */
export function plusMonths(date, n) {
  const d = new Date(date);
  const day = d.getUTCDate();
  d.setUTCDate(1);
  d.setUTCMonth(d.getUTCMonth() + n);
  const last = new Date(Date.UTC(d.getUTCFullYear(), d.getUTCMonth() + 1, 0)).getUTCDate();
  d.setUTCDate(Math.min(day, last));
  return d;
}

const cairo = (opts) => new Intl.DateTimeFormat('en-CA', { timeZone: 'Africa/Cairo', ...opts });
/** "2026-12-10" in Cairo. */
export const cairoDay = (ms) => cairo({ year: 'numeric', month: '2-digit', day: '2-digit' }).format(new Date(ms));
export const cairoHour = (ms) => Number(cairo({ hour: 'numeric', hourCycle: 'h23' }).format(new Date(ms)));
/** Whole days from Cairo day [a] to Cairo day [b] ("2026-12-10" → "2026-12-13" = 3). */
export const daysBetween = (a, b) => Math.round((Date.parse(b) - Date.parse(a)) / 86400e3);
/** "الأحد 13 ديسمبر 2026", for the messages. */
export const arabicDate = (ms) =>
  new Intl.DateTimeFormat('ar-EG-u-nu-latn', { timeZone: 'Africa/Cairo', weekday: 'long', day: 'numeric', month: 'long', year: 'numeric' })
    .format(new Date(ms));
/** 1800 → "1,800". */
export const money = (n) => Number(n).toLocaleString('en-US');

/** One JSON line per event. Never pass codes, passwords or tokens. */
export function log(level, event, fields = {}) {
  const line = JSON.stringify({ level, event, ...fields, at: new Date().toISOString() });
  (level === 'error' ? console.error : console.log)(line);
}

// Arabic text for notifications, and the search folding of lib/core/utils/arabic.dart (keep the two in step).

/** Arabic-Indic (٠-٩) and Persian (۰-۹) digits → Western digits. */
const westernDigits = (s) => String(s ?? '').replace(/[٠-٩]/g, (c) => String(c.charCodeAt(0) - 0x660))
  .replace(/[۰-۹]/g, (c) => String(c.charCodeAt(0) - 0x6f0));

/** أ إ آ ٱ → ا, ة → ه, ى → ي, no diacritics or tatweel, Western digits, lower-case Latin, single spaces. */
function normalizeArabic(s) {
  return westernDigits(s).toLowerCase()
    .replace(/[ؐ-ًؚ-ٰٟۖ-ۭـ]/g, '')
    .replace(/[أإآٱ]/g, 'ا').replace(/ة/g, 'ه').replace(/ى/g, 'ي')
    .replace(/[^\p{L}\p{N}%]+/gu, ' ').trim();
}

/** The words of a search, folded; a leading "ال" is dropped so "الذرة" also finds "ذرة صفراء". */
const searchTokens = (q) => normalizeArabic(q).split(' ').filter(Boolean)
  .map((w) => (w.length > 3 && w.startsWith('ال') ? w.slice(2) : w));

/** Every word appears somewhere in the text, in any order. */
function matchesSearch(text, tokens) {
  const h = normalizeArabic(text);
  return (tokens ?? []).every((t) => h.includes(t));
}

const fmt = (n) => Number(n).toLocaleString('en-US');
const perTon = (n) => `${fmt(n)} جنيه للطن`;
const tons = (n) => `${fmt(n)} طن`;

const MONTHS = ['يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو', 'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'];
const WEEKDAYS = ['الأحد', 'الإثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت'];

/** The calendar day in Cairo of a Firestore Timestamp or Date: {y, m, d, w}. */
function cairoDay(t) {
  const date = typeof t?.toDate === 'function' ? t.toDate() : new Date(t);
  const parts = Object.fromEntries(new Intl.DateTimeFormat('en-US', {
    timeZone: 'Africa/Cairo', year: 'numeric', month: 'numeric', day: 'numeric', weekday: 'short',
  }).formatToParts(date).map((p) => [p.type, p.value]));
  const w = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'].indexOf(parts.weekday);
  return { y: +parts.year, m: +parts.month, d: +parts.day, w };
}

/** "اليوم", "غداً" or "الخميس 4 ديسمبر", as the app writes days. */
function dayLabel(t, now = new Date()) {
  const a = cairoDay(t), b = cairoDay(now);
  const days = Math.round((Date.UTC(a.y, a.m - 1, a.d) - Date.UTC(b.y, b.m - 1, b.d)) / 864e5);
  if (days === 0) return 'اليوم';
  if (days === 1) return 'غداً';
  return `${WEEKDAYS[a.w]} ${a.d} ${MONTHS[a.m - 1]}`;
}

module.exports = { westernDigits, normalizeArabic, searchTokens, matchesSearch, fmt, perTon, tons, dayLabel };

// Calendar-day helpers (no UI, no network).

import 'dart:math' as math;

String _two(int n) => n.toString().padLeft(2, '0');

/// Calendar day key used for daily prices, e.g. "2026-11-27".
String dayKey(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)}';

/// Whole calendar days from [now] until [date] (0 = today), never negative.
int daysUntil(DateTime date, DateTime now) => math.max(
    0, DateTime.utc(date.year, date.month, date.day).difference(DateTime.utc(now.year, now.month, now.day)).inDays);

/// Midnight at the start of [d]'s day.
DateTime startOfDay(DateTime d) => DateTime(d.year, d.month, d.day);

/// Midnight [days] days from today.
DateTime dayFromToday(int days, [DateTime? now]) {
  final n = now ?? DateTime.now();
  return DateTime(n.year, n.month, n.day + days);
}

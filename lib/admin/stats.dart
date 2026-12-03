// The dashboard's numbers and checks, kept free of Flutter and Firebase so they are unit-tested
// (test/admin_stats_test.dart).
//
// Subscriptions: a subscription paid on 15 March for 1 month covers the "billing month" March and is active
// until 15 April. A month's revenue is the sum of `monthly` (the fee when it was paid) of every subscription
// covering that month, which is subscribers × fee while the fee has not changed.

import 'dart:math' as math;

DateTime monthOf(DateTime d) => DateTime(d.year, d.month);

/// [d] plus [n] calendar months; 31 January + 1 month is 28/29 February, not 3 March.
DateTime plusMonths(DateTime d, int n) {
  final first = DateTime(d.year, d.month + n);
  final lastDay = DateTime(first.year, first.month + 1, 0).day;
  return DateTime(first.year, first.month, math.min(d.day, lastDay), d.hour, d.minute, d.second);
}

/// A paid subscription.
class Sub {
  const Sub({
    required this.uid,
    required this.start,
    required this.end,
    required this.months,
    required this.monthly,
    this.cancelled = false,
  });
  final String uid;
  final DateTime start, end;
  final int months, monthly; // monthly = the fee when it was paid
  final bool cancelled;

  int get amount => monthly * months;
  DateTime get firstMonth => monthOf(start);
  bool covers(DateTime month) =>
      !cancelled && !month.isBefore(firstMonth) && month.isBefore(plusMonths(firstMonth, months));
  bool activeAt(DateTime t) => !cancelled && !t.isBefore(start) && t.isBefore(end);
}

enum SubStatus { active, expired, upcoming, cancelled }

SubStatus subStatus(Sub s, DateTime now) => s.cancelled
    ? SubStatus.cancelled
    : now.isBefore(s.start)
        ? SubStatus.upcoming
        : now.isBefore(s.end)
            ? SubStatus.active
            : SubStatus.expired;

/// A period [start, end).
class Period {
  const Period(this.start, this.end);
  final DateTime start, end;

  factory Period.thisMonth(DateTime now) => Period(monthOf(now), plusMonths(monthOf(now), 1));
  factory Period.lastMonth(DateTime now) => Period(plusMonths(monthOf(now), -1), monthOf(now));

  /// This month and the two before it.
  factory Period.last3Months(DateTime now) => Period(plusMonths(monthOf(now), -2), plusMonths(monthOf(now), 1));

  /// From the first day to the last day, both included.
  factory Period.days(DateTime first, DateTime last) =>
      Period(DateTime(first.year, first.month, first.day), DateTime(last.year, last.month, last.day + 1));

  bool has(DateTime? t) => t != null && !t.isBefore(start) && t.isBefore(end);

  bool get wholeMonths => start == monthOf(start) && end == monthOf(end);

  /// The calendar months this period touches (monthly figures count whole months).
  List<DateTime> get months {
    final last = monthOf(end.subtract(const Duration(milliseconds: 1)));
    return [for (var m = monthOf(start); !m.isAfter(last); m = plusMonths(m, 1)) m];
  }

  /// The period of the same length just before: last month for "this month", the 3 months before for 3 months.
  Period get previous {
    if (wholeMonths) return Period(plusMonths(start, -months.length), start);
    return Period(start.subtract(end.difference(start)), start);
  }

  @override
  bool operator ==(Object other) => other is Period && other.start == start && other.end == end;
  @override
  int get hashCode => Object.hash(start, end);
}

/// The 12 months ending with [last] (for the charts).
List<DateTime> lastMonths(DateTime last, [int n = 12]) =>
    [for (var i = n - 1; i >= 0; i--) plusMonths(monthOf(last), -i)];

// ── Subscriptions ───────────────────────────────────────────────────────────

/// Businesses with a subscription running at [t] (the "active subscribers" card).
int activeSubscribers(Iterable<Sub> subs, DateTime t) => {
      for (final s in subs)
        if (s.activeAt(t)) s.uid
    }.length;

Set<String> subscribersIn(Iterable<Sub> subs, Iterable<DateTime> months) => {
      for (final s in subs)
        for (final m in months)
          if (s.covers(m)) s.uid
    };

int revenueIn(Iterable<Sub> subs, Iterable<DateTime> months) => [
      for (final m in months)
        for (final s in subs)
          if (s.covers(m)) s.monthly
    ].fold(0, (a, b) => a + b);

/// The month of each business's first (not cancelled) subscription.
Map<String, DateTime> firstMonths(Iterable<Sub> subs) {
  final out = <String, DateTime>{};
  for (final s in subs) {
    if (s.cancelled) continue;
    final seen = out[s.uid];
    if (seen == null || s.firstMonth.isBefore(seen)) out[s.uid] = s.firstMonth;
  }
  return out;
}

/// New subscribers: businesses whose first subscription falls in [months] (renewals are not new).
int newSubscribersIn(Iterable<Sub> subs, Iterable<DateTime> months) {
  final set = months.toSet();
  return firstMonths(subs).values.where(set.contains).length;
}

/// Each business's current subscription, or its latest one when none is running.
Map<String, Sub> latestByUser(Iterable<Sub> subs, DateTime now) {
  final out = <String, Sub>{};
  int rank(Sub s) => switch (subStatus(s, now)) {
        SubStatus.active => 3,
        SubStatus.upcoming => 2,
        SubStatus.expired => 1,
        SubStatus.cancelled => 0,
      };
  for (final s in subs) {
    final o = out[s.uid];
    if (o == null || rank(s) > rank(o) || (rank(s) == rank(o) && s.start.isAfter(o.start))) out[s.uid] = s;
  }
  return out;
}

/// Where a new subscription starts: now, or when the current one ends (a renewal continues it).
DateTime nextStart(Iterable<Sub> userSubs, DateTime now) {
  var start = now;
  for (final s in userSubs) {
    if (!s.cancelled && s.end.isAfter(start)) start = s.end;
  }
  return start;
}

// ── Counting ────────────────────────────────────────────────────────────────

int countIn(Iterable<DateTime?> times, Period p) => times.where(p.has).length;

List<int> perMonth(Iterable<DateTime?> times, List<DateTime> months) {
  final counts = {for (final m in months) m: 0};
  for (final t in times) {
    if (t == null) continue;
    final m = monthOf(t);
    if (counts.containsKey(m)) counts[m] = counts[m]! + 1;
  }
  return [for (final m in months) counts[m]!];
}

/// How many of each key, most first (empty keys are left out).
List<MapEntry<String, int>> tally(Iterable<String?> keys) {
  final c = <String, int>{};
  for (final k in keys) {
    if (k == null || k.isEmpty) continue;
    c[k] = (c[k] ?? 0) + 1;
  }
  return c.entries.toList()..sort((a, b) => b.value != a.value ? b.value.compareTo(a.value) : a.key.compareTo(b.key));
}

/// Percent change from [before] to [now]; null when there is nothing to compare with.
double? change(num now, num before) => before == 0 ? null : (now - before) * 100 / before;

// ── Export ──────────────────────────────────────────────────────────────────

/// CSV that Excel opens with Arabic intact (UTF-8 with a BOM). Text that starts like a formula is
/// prefixed with ' so a company name such as "=HYPERLINK(...)" can never run in the spreadsheet.
String toCsv(List<List<Object?>> rows) => '﻿${rows.map((r) => r.map(_cell).join(',')).join('\r\n')}';

String _cell(Object? v) {
  if (v == null) return '';
  if (v is num) return '$v';
  var s = '$v';
  if (s.isNotEmpty && '=+-@\t\r'.contains(s[0])) s = "'$s";
  return s.contains(RegExp('[",\r\n]')) ? '"${s.replaceAll('"', '""')}"' : s;
}

// ── Staff passwords ─────────────────────────────────────────────────────────

/// Why [password] is not strong enough for a staff account, or null when it is.
String? passwordProblem(String password, {required String email, String current = ''}) {
  final name = email.split('@').first.toLowerCase();
  if (password.length < 12) return 'كلمة المرور يجب أن تكون 12 حرفاً على الأقل';
  if (!password.contains(RegExp('[A-Za-z]'))) return 'أضف حرفاً إنجليزياً واحداً على الأقل';
  if (!password.contains(RegExp('[0-9]'))) return 'أضف رقماً واحداً على الأقل';
  if (!password.contains(RegExp('[^A-Za-z0-9]'))) return 'أضف رمزاً واحداً على الأقل، مثل ! أو @ أو #';
  if (name.length >= 4 && password.toLowerCase().contains(name)) return 'لا تستخدم بريدك الإلكتروني داخل كلمة المرور';
  if (password == current) return 'اختر كلمة مرور مختلفة عن الحالية';
  return null;
}

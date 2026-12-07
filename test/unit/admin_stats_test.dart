import 'package:flutter_test/flutter_test.dart';

import 'package:feedtech/admin/stats.dart';

Sub sub(String uid, DateTime start, {int months = 1, int monthly = 1800, bool cancelled = false}) =>
    Sub(uid: uid, start: start, end: plusMonths(start, months), months: months, monthly: monthly, cancelled: cancelled);

void main() {
  final now = DateTime(2026, 12, 2, 10);
  final dec = DateTime(2026, 12), nov = DateTime(2026, 11), oct = DateTime(2026, 10);

  group('dates', () {
    test('TC-UNIT-070 plusMonths keeps the day inside the target month', () {
      expect(plusMonths(DateTime(2026, 1, 31), 1), DateTime(2026, 2, 28));
      expect(plusMonths(DateTime(2028, 1, 31), 1), DateTime(2028, 2, 29));
      expect(plusMonths(DateTime(2026, 11, 15), 3), DateTime(2027, 2, 15));
    });
    test('TC-UNIT-071 periods and the period before them', () {
      final p = Period.thisMonth(now);
      expect(p.months, [dec]);
      expect(p.previous, Period(nov, dec));
      final q = Period.last3Months(now);
      expect(q.months, [oct, nov, dec]);
      expect(q.previous, Period(DateTime(2026, 7), oct));
      final days = Period.days(DateTime(2026, 11, 10), DateTime(2026, 11, 19)); // 10 days
      expect(days.has(DateTime(2026, 11, 19, 23)), isTrue);
      expect(days.has(DateTime(2026, 11, 20)), isFalse);
      expect(days.previous, Period(DateTime(2026, 10, 31), DateTime(2026, 11, 10)));
      expect(Period.lastMonth(now).months, [nov]);
    });
  });

  group('subscriptions and revenue', () {
    final subs = [
      sub('a', DateTime(2026, 10, 5)), // October only
      sub('a', DateTime(2026, 11, 5)), // renewal: November
      sub('b', DateTime(2026, 11, 20), months: 3), // November, December, January
      sub('c', DateTime(2026, 12, 1)), // December
      sub('d', DateTime(2026, 12, 1), cancelled: true), // a mistake, cancelled
      sub('e', DateTime(2026, 12, 1), monthly: 2000), // paid after a fee change
    ];

    test('TC-UNIT-072 revenue = subscribers x the fee they paid, per billing month', () {
      expect(revenueIn(subs, [oct]), 1800);
      expect(revenueIn(subs, [nov]), 3600); // a + b
      expect(revenueIn(subs, [dec]), 1800 + 1800 + 2000); // b + c + e (d is cancelled)
      expect(revenueIn(subs, [oct, nov, dec]), 1800 + 3600 + 5600);
      expect(subscribersIn(subs, [dec]), {'b', 'c', 'e'});
    });

    test('TC-UNIT-073 new subscribers are first subscriptions only, not renewals', () {
      expect(newSubscribersIn(subs, [oct]), 1); // a
      expect(newSubscribersIn(subs, [nov]), 1); // b (a renewed)
      expect(newSubscribersIn(subs, [dec]), 2); // c, e (d cancelled)
    });

    test('TC-UNIT-074 active now, and each business\'s current subscription', () {
      expect(activeSubscribers(subs, now), 4); // a (until 5 December), b, c, e
      expect(activeSubscribers(subs, DateTime(2026, 12, 6)), 3); // a has ended
      final latest = latestByUser(subs, now);
      expect(latest['a']!.start, DateTime(2026, 11, 5));
      expect(subStatus(latest['d']!, now), SubStatus.cancelled);
      expect(subStatus(sub('x', DateTime(2027, 1, 1)), now), SubStatus.upcoming);
    });

    test('TC-UNIT-075 a renewal starts when the running subscription ends', () {
      expect(nextStart([sub('a', DateTime(2026, 11, 20))], now), DateTime(2026, 12, 20));
      expect(nextStart([sub('a', DateTime(2026, 9, 1))], now), now);
    });
  });

  group('counting and export', () {
    test('TC-UNIT-076 counts per period and per month', () {
      final times = [DateTime(2026, 12, 1), DateTime(2026, 11, 30, 23), null, DateTime(2025, 1, 1)];
      expect(countIn(times, Period.thisMonth(now)), 1);
      expect(perMonth(times, [nov, dec]), [1, 1]);
      expect(lastMonths(now, 3), [oct, nov, dec]);
    });
    test('TC-UNIT-077 tally sorts by count, then name', () {
      expect(tally(['ب', 'أ', 'ب', null, '']).map((e) => '${e.key}${e.value}'), ['ب2', 'أ1']);
    });
    test('TC-UNIT-078 change in percent', () {
      expect(change(150, 100), 50);
      expect(change(5, 0), isNull);
    });
    test('TC-UNIT-079 CSV for Excel: BOM, quoting, and no formulas from user text', () {
      final csv = toCsv([
        ['الشركة', 'المبلغ'],
        ['النيل, للحبوب', 1800],
        ['=HYPERLINK("x")', -5],
      ]);
      expect(csv.startsWith('﻿'), isTrue);
      expect(csv, contains('"النيل, للحبوب",1800'));
      expect(csv, contains('"\'=HYPERLINK(""x"")",-5'));
    });
  });

  test('TC-UNIT-080 staff passwords: 12+ characters with a letter, a digit and a symbol', () {
    const email = 'manager@feedtech.app';
    expect(passwordProblem('Short1!', email: email), isNotNull);
    expect(passwordProblem('nodigitsatall!!', email: email), isNotNull);
    expect(passwordProblem('NoSymbols12345', email: email), isNotNull);
    expect(passwordProblem('my-Manager-2026', email: email), isNotNull); // contains the e-mail name
    expect(passwordProblem('Grain&Corn-2026', email: email, current: 'Grain&Corn-2026'), isNotNull);
    expect(passwordProblem('Grain&Corn-2026', email: email), isNull);
  });
}

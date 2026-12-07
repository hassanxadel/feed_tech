import 'package:flutter_test/flutter_test.dart';

import 'package:feedtech/core/utils/dates.dart';
import 'package:feedtech/features/deals/domain/deal_rules.dart';
import 'package:feedtech/features/market/domain/market_rules.dart';

import '../support/fakes.dart';

void main() {
  Want want({String? origin, String? packaging = 'bulk'}) => Want(
        materialId: 'yellow_corn',
        qty: 70,
        budget: 25000,
        origin: origin,
        packaging: packaging,
        deliveryDate: DateTime(2026, 11, 28),
        payment: 'transfer',
        area: 'السادات',
        gov: 'المنوفية',
      );

  String label(String p) => p;

  test('ads show for 24 hours after they are published or their price is updated', () {
    expect(testAd(age: const Duration(hours: 23)).isLiveAt(now), isTrue);
    expect(testAd(age: const Duration(hours: 25)).isLiveAt(now), isFalse);
    expect(testAd(active: false).isLiveAt(now), isFalse);
  });

  test('hidden prices are left out of the daily averages', () {
    final s = statsByProduct(
        [testAd(price: 24000), testAd(price: 25000), testAd(price: null), testAd(age: const Duration(days: 2))], now);
    expect([s['yellow_corn']!.avg, s['yellow_corn']!.count], [24500, 2]);
  });

  test('full matches rank cheaper first; "إظهار الكل" accepts every origin', () {
    final r = matchAds([
      testAd(id: 'cheap', price: 24500),
      testAd(id: 'budget'),
      testAd(id: 'brazil', origin: 'برازيلي', price: 24000),
      testAd(id: 'hidden', price: null),
      testAd(id: 'bagged', packaging: 'bagged'),
      testAd(id: 'tooLittle', qty: 40),
      testAd(id: 'tooLate', days: 7),
      testAd(id: 'tooDear', price: 28000),
      testAd(id: 'expired', price: 20000, age: const Duration(hours: 30)),
    ], want(), now, label);
    expect(r.map((m) => m.ad.id), ['brazil', 'cheap', 'budget', 'hidden']);
    expect(r[1].overBudget, -500);
    expect(r.last.overBudget, isNull);
  });

  test('a wanted origin or packaging that differs is a gap, not a match', () {
    final r = matchAds([testAd(id: 'brazil', origin: 'برازيلي'), testAd(id: 'bagged', packaging: 'bagged')],
        want(origin: 'أرجنتيني'), now, label);
    expect({for (final m in r) m.ad.id: m.gaps}, {
      'brazil': ['المنشأ: برازيلي'],
      'bagged': ['التعبئة: bagged'],
    });
  });

  test('no full match → closest ads with what is missing', () {
    final r = matchAds([testAd(id: 'tooLittle', qty: 40), testAd(id: 'other', materialId: 'bran')], want(), now, label);
    expect(r.single.ad.id, 'tooLittle');
    expect(r.single.gaps, ['المتاح 40 طن فقط']);
  });

  test('stats and calendar days', () {
    final s = statsOf([24000, 25000, 25500])!;
    expect([s.avg, s.min, s.max, s.count], [24830, 24000, 25500, 3]);
    expect(statsOf([]), isNull);
    expect(daysUntil(DateTime(2026, 11, 28, 1), now), 1);
    expect(daysUntil(DateTime(2026, 11, 20), now), 0);
    expect(dayKey(DateTime(2026, 3, 5)), '2026-03-05');
  });

  test('order steps', () {
    expect(orderMoves('new', isSeller: true), ['confirmed', 'cancelled']);
    expect(orderMoves('new', isSeller: false), ['cancelled']);
    expect(orderMoves('confirmed', isSeller: false), ['delivered', 'cancelled']);
    expect(orderMoves('delivered', isSeller: true), isEmpty);
  });
}

import 'package:flutter_test/flutter_test.dart';

import 'package:feedtech/core/utils/dates.dart';
import 'package:feedtech/features/market/domain/ad.dart';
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

  test('TC-UNIT-023 ads show for 24 hours after they are published or their price is updated', () {
    expect(testAd(age: const Duration(hours: 23)).isLiveAt(now), isTrue);
    expect(testAd(age: const Duration(hours: 25)).isLiveAt(now), isFalse);
    expect(testAd(active: false).isLiveAt(now), isFalse);
    expect(testAd(age: adLife).isLiveAt(now), isFalse); // gone at the 24th hour, not a moment later
  });

  test('TC-UNIT-024 hidden prices are left out of the daily averages', () {
    final s = statsByProduct(
        [testAd(price: 24000), testAd(price: 25000), testAd(price: null), testAd(age: const Duration(days: 2))], now);
    expect([s['yellow_corn']!.avg, s['yellow_corn']!.count], [24500, 2]);
  });

  test('TC-UNIT-025 full matches rank cheaper first; "إظهار الكل" accepts every origin', () {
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

  test('TC-UNIT-026 a wanted origin or packaging that differs is a gap, not a match', () {
    final r = matchAds([testAd(id: 'brazil', origin: 'برازيلي'), testAd(id: 'bagged', packaging: 'bagged')],
        want(origin: 'أرجنتيني'), now, label);
    expect({for (final m in r) m.ad.id: m.gaps}, {
      'brazil': ['المنشأ: برازيلي'],
      'bagged': ['التعبئة: bagged'],
    });
  });

  test('TC-UNIT-027 no full match → closest ads with what is missing', () {
    final r = matchAds([testAd(id: 'tooLittle', qty: 40), testAd(id: 'other', materialId: 'bran')], want(), now, label);
    expect(r.single.ad.id, 'tooLittle');
    expect(r.single.gaps, ['المتاح 40 طن فقط']);
  });

  test('TC-UNIT-028 near the budget: up to 10% above it still matches, more is a gap', () {
    final r = matchAds([testAd(id: 'ten', price: 27500), testAd(id: 'same')], want(), now, label);
    expect([for (final m in r) (m.ad.id, m.overBudget)], [('same', 0), ('ten', 2500)]);
    expect(matchAds([testAd(price: 27501)], want(), now, label).single.gaps, ['السعر أعلى كثيراً من ميزانيتك']);
  });

  test('TC-UNIT-029 at the same price the nearer seller comes first: city, then governorate, then the rest', () {
    final r = matchAds([
      testAd(id: 'far', area: 'العاشر من رمضان', gov: 'الشرقية'),
      testAd(id: 'sameGov', area: 'شبين الكوم'),
      testAd(id: 'sameCity'),
    ], want(), now, label);
    expect(r.map((m) => m.ad.id), ['sameCity', 'sameGov', 'far']);
  });

  test('TC-UNIT-030 quantity, smallest order and delivery day each say what is missing', () {
    List<String> gaps(Ad ad) => matchAds([ad], want(), now, label).single.gaps;
    expect(gaps(testAd(qty: 69)), ['المتاح 69 طن فقط']);
    expect(gaps(testAd(qty: 70)), isEmpty);
    expect(gaps(testAd(minOrder: 71)), ['أقل كمية للطلب 71 طن']);
    expect(gaps(testAd(minOrder: 70)), isEmpty);
    expect(gaps(testAd(days: 2)), ['لن يصل في موعد التسليم']); // wanted tomorrow
  });

  test('TC-UNIT-031 a seller who does not take the payment method still matches, lower down', () {
    final r = matchAds([testAd(id: 'cash', payments: const ['cash']), testAd(id: 'transfer')], want(), now, label);
    expect([for (final m in r) (m.ad.id, m.payOk)], [('transfer', true), ('cash', false)]);
  });

  test('TC-UNIT-032 without a full match at most the 5 closest ads are suggested', () {
    final ads = [for (var i = 0; i < 8; i++) testAd(id: '$i', qty: 40)];
    expect(matchAds(ads, want(), now, label), hasLength(5));
    expect(matchAds(const [], want(), now, label), isEmpty);
  });

  test('TC-UNIT-033 stats and calendar days', () {
    final s = statsOf([24000, 25000, 25500])!;
    expect([s.avg, s.min, s.max, s.count], [24830, 24000, 25500, 3]);
    expect(statsOf([]), isNull);
    expect(daysUntil(DateTime(2026, 11, 28, 1), now), 1);
    expect(daysUntil(DateTime(2026, 11, 20), now), 0);
    expect(dayKey(DateTime(2026, 3, 5)), '2026-03-05');
  });

}

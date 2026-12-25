import 'package:flutter_test/flutter_test.dart';

import 'package:feedtech/features/market/domain/market_rules.dart';
import 'package:feedtech/features/prices/domain/prices.dart';

import '../support/fakes.dart';

void main() {
  const saved = {'2026-11-20': 23000, '2026-11-24': 24200, '2026-11-26': 24500, '2026-11-27': 24900};

  test('TC-UNIT-034 average, lowest and highest of the day, per product, without hidden or expired prices', () {
    final s = statsByProduct([
      testAd(price: 24000),
      testAd(price: 25000),
      testAd(price: 26000),
      testAd(price: null),
      testAd(price: 1000, age: const Duration(hours: 25)),
      testAd(price: 1000, active: false),
      testAd(materialId: 'soy_46', price: 30000),
    ], now);
    final corn = s['yellow_corn']!, soy = s['soy_46']!;
    expect([corn.avg, corn.min, corn.max, corn.count], [25000, 24000, 26000, 3]);
    expect([soy.avg, soy.count], [30000, 1]);
  });

  test('TC-UNIT-112 a daily average is saved only when 3 different sellers price the product, each counted once', () {
    final s = publicAverages([
      for (final p in [24000, 25000, 26000]) testAd(sellerId: 'a', price: p), // one seller, three ads
      testAd(materialId: 'soy_46', sellerId: 'a', price: 30000),
      testAd(materialId: 'soy_46', sellerId: 'b', price: 31000),
      for (var i = 0; i < 10; i++) testAd(materialId: 'soy_44', sellerId: 'a', price: 40000), // counted once
      testAd(materialId: 'soy_44', sellerId: 'b', price: 28000),
      testAd(materialId: 'soy_44', sellerId: 'c', price: 28000),
      testAd(materialId: 'soy_44', sellerId: 'd', price: null), // a hidden price is not a seller of the average
    ], now);
    expect(s.keys, ['soy_44']);
    expect([s['soy_44']!.avg, s['soy_44']!.count], [32000, 3]); // per ad it would be 38,000: seller a's figure
  });

  test('TC-UNIT-035 a product whose ads all hide the price has no figures', () {
    expect(statsByProduct([testAd(price: null)], now), isEmpty);
  });

  test('TC-UNIT-036 the change is measured from the last day before today that has an average', () {
    expect(previousAverage(saved, now: now), 24500); // yesterday; today's own figure is not "before"
    expect(previousAverage({...saved}..remove('2026-11-26'), now: now), 24200); // nobody sold yesterday
    expect(previousAverage(const {'2026-11-27': 24900}, now: now), isNull);
    expect(previousAverage(null, now: now), isNull);
  });

  test('TC-UNIT-037 the chart shows the chosen days, oldest first, with today taken live', () {
    expect(priceSeries(saved, today: 25100, days: 7, now: now),
        [(DateTime(2026, 11, 24), 24200), (DateTime(2026, 11, 26), 24500), (DateTime(2026, 11, 27), 25100)]);
    expect(priceSeries(null, now: now), isEmpty);
  });
}

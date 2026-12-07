import 'package:flutter_test/flutter_test.dart';

import 'package:feedtech/features/market/domain/ad_search.dart';

import '../support/fakes.dart';

void main() {
  final ads = [
    testAd(id: 'cheap', price: 24000, age: const Duration(hours: 5)),
    testAd(id: 'dear', price: 26000, origin: 'برازيلي', area: 'العاشر من رمضان', gov: 'الشرقية', sellerId: 'v', age: const Duration(hours: 2)),
    testAd(id: 'hidden', price: null, age: const Duration(hours: 1)),
    testAd(id: 'bagged', price: 25000, packaging: 'bagged', qty: 30, minOrder: 30, days: 5),
    testAd(id: 'soy', materialId: 'soy_46', price: 30000, origin: 'محلي', age: const Duration(hours: 4)),
    testAd(id: 'old', price: 1000, age: const Duration(hours: 30)),
  ];
  String name(String id) => id == 'soy_46' ? 'كسب صويا 46%' : 'ذرة صفراء';
  List<String> run(AdFilters f, {String myArea = '', String myGov = ''}) => searchAds(ads, f,
          now: now, productName: name, isVerified: (s) => s == 'v', myArea: myArea, myGov: myGov)
      .map((a) => a.id)
      .toList();

  test('default: cheapest first, hidden prices last, expired never', () {
    expect(run(const AdFilters()), ['cheap', 'bagged', 'dear', 'soy', 'hidden']);
  });

  test('free text in any spelling, combined with filters', () {
    expect(run(const AdFilters(query: 'الذره برازيلي')), ['dear']);
    expect(run(const AdFilters(query: 'صويا ٤٦')), ['soy']);
    expect(run(const AdFilters(query: 'الشرقيه')), ['dear']);
    expect(run(const AdFilters(materialId: 'yellow_corn', packaging: 'bulk', visiblePriceOnly: true)), ['cheap', 'dear']);
  });

  test('ranges: a price range drops hidden prices; quantity checks stock and minimum order', () {
    expect(run(const AdFilters(minPrice: 24500, maxPrice: 26000)), ['bagged', 'dear']);
    expect(run(const AdFilters(minQty: 100)), ['cheap', 'dear', 'soy', 'hidden']);
    expect(run(const AdFilters(maxQty: 20)), ['cheap', 'dear', 'soy', 'hidden']);
  });

  test('place, verified sellers and delivery day', () {
    expect(run(const AdFilters(gov: 'الشرقية')), ['dear']);
    expect(run(const AdFilters(area: 'السادات', gov: 'الشرقية')), ['cheap', 'bagged', 'soy', 'hidden']);
    expect(run(const AdFilters(verifiedOnly: true)), ['dear']);
    expect(run(AdFilters(deliverBy: DateTime(2026, 11, 29))), ['cheap', 'dear', 'soy', 'hidden']);
  });

  test('sorts: nearest, then newest', () {
    expect(run(const AdFilters(sort: AdSort.near), myArea: 'العاشر من رمضان').first, 'dear');
    expect(run(const AdFilters(sort: AdSort.newest)), ['hidden', 'dear', 'bagged', 'soy', 'cheap']);
  });

  test('filter count, paging and clearing', () {
    const f = AdFilters(materialId: 'yellow_corn', query: 'ذرة', minPrice: 1, maxPrice: 2, verifiedOnly: true);
    expect(f.count, 3); // product and sort are not counted; a range counts once
    expect(f.pageable, isFalse);
    expect(const AdFilters(sort: AdSort.newest).pageable, isTrue);
    final c = f.cleared();
    expect([c.materialId, c.count], ['yellow_corn', 0]);
    expect(f.copyWith(minPrice: null, maxPrice: null).count, 2);
    expect(f.copyWith(materialId: null).materialId, isNull);
    expect(f.copyWith(query: 'x').materialId, 'yellow_corn');
  });

  test('saved as JSON and read back; a past delivery day is dropped', () {
    final f = AdFilters(query: 'ذرة', origin: 'أرجنتيني', maxPrice: 26000, deliverBy: DateTime(2000), sort: AdSort.near);
    final back = AdFilters.fromJson(f.toJson());
    expect(back.deliverBy, isNull);
    expect(back, f.copyWith(deliverBy: null));
    expect(f.toJson(withDay: false).containsKey('deliverBy'), isFalse);
    expect(AdFilters.fromJson(const {'sort': 'nonsense'}).sort, AdSort.price);
  });
}

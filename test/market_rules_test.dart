import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:feedtech/features/market/domain/market_rules.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 11, 27, 10);

  Map<String, dynamic> ad({
    int? price = 25000,
    int qty = 200,
    int minOrder = 10,
    int days = 1,
    String origin = 'أرجنتيني',
    String packaging = 'bulk',
    Duration age = const Duration(hours: 3),
    List<String> payments = const ['cash', 'transfer'],
    String area = 'السادات',
    String gov = 'المنوفية',
  }) =>
      {
        'materialId': 'yellow_corn',
        'active': true,
        'price': price,
        'hidePrice': price == null,
        'qty': qty,
        'minOrder': minOrder,
        'deliveryDays': days,
        'origin': origin,
        'packaging': packaging,
        'priceAt': Timestamp.fromDate(now.subtract(age)),
        'expiresAt': Timestamp.fromDate(now.subtract(age).add(adLife)),
        'payments': payments,
        'area': area,
        'gov': gov,
      };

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
    expect(isLive(ad(age: const Duration(hours: 23)), now), isTrue);
    expect(isLive(ad(age: const Duration(hours: 25)), now), isFalse);
    // Ads saved before expiry existed: 24 hours after their last price.
    expect(isLive({'priceAt': Timestamp.fromDate(now.subtract(const Duration(hours: 2)))}, now), isTrue);
    expect(isLive({...ad(), 'active': false}, now), isFalse);
  });

  test('hidden prices are left out of the daily averages', () {
    final s = statsByProduct([ad(price: 24000), ad(price: 25000), ad(price: null), ad(age: const Duration(days: 2))], now);
    expect([s['yellow_corn']!.avg, s['yellow_corn']!.count], [24500, 2]);
  });

  test('full matches rank cheaper first; "إظهار الكل" accepts every origin', () {
    final r = matchAds({
      'cheap': ad(price: 24500),
      'budget': ad(),
      'brazil': ad(origin: 'برازيلي', price: 24000),
      'hidden': ad(price: null),
      'bagged': ad(packaging: 'bagged'),
      'tooLittle': ad(qty: 40),
      'tooLate': ad(days: 7),
      'tooDear': ad(price: 28000),
      'expired': ad(price: 20000, age: const Duration(hours: 30)),
    }.entries, want(), now, label);
    expect(r.map((m) => m.id), ['brazil', 'cheap', 'budget', 'hidden']);
    expect(r[1].overBudget, -500);
    expect(r.last.overBudget, isNull);
  });

  test('a wanted origin or packaging that differs is a gap, not a match', () {
    final r = matchAds({'brazil': ad(origin: 'برازيلي'), 'bagged': ad(packaging: 'bagged')}.entries,
        want(origin: 'أرجنتيني'), now, label);
    expect({for (final m in r) m.id: m.gaps}, {
      'brazil': ['المنشأ: برازيلي'],
      'bagged': ['التعبئة: bagged'],
    });
  });

  test('no full match → closest ads with what is missing', () {
    final r = matchAds({'tooLittle': ad(qty: 40), 'other': {...ad(), 'materialId': 'bran'}}.entries, want(), now, label);
    expect(r.single.id, 'tooLittle');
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

  test('reads numbers from any keyboard', () {
    expect(parseAmount('24,900'), 24900);
    expect(parseAmount('٢٤٬٩٠٠'), 24900);
    expect(parseAmount('۲۴۹۰۰'), 24900);
    expect(parseAmount('24.5'), isNull);
    expect(parseAmount('طن'), isNull);
    expect(westernDigits('٠١٠٠٠٠٠٠٠٠١'), '01000000001');
  });
}

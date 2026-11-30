// Pure business rules (no UI, no network): ad expiry, matching, daily stats, order steps.
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';

/// A product ad shows in the market for 24 hours after it is published, renewed or its price updated.
const adLife = Duration(hours: 24);

/// Sellers are reminded this long before an ad expires.
const expiryWarning = Duration(hours: 4);

/// Firestore time → DateTime. A write still waiting for the server counts as "now".
DateTime timeOf(Object? t) => t is Timestamp ? t.toDate() : (t is DateTime ? t : DateTime.now());

/// When an ad stops showing. Ads saved before expiry existed expire 24 hours after their last price.
DateTime expiryOf(Map ad) => ad['expiresAt'] != null ? timeOf(ad['expiresAt']) : timeOf(ad['priceAt']).add(adLife);

/// When an ad was last published (renewal and price updates count).
DateTime publishedOf(Map ad) => timeOf(ad['publishedAt'] ?? ad['priceAt']);

bool isLive(Map ad, DateTime now) => ad['active'] != false && expiryOf(ad).isAfter(now);

/// Ads with a hidden price show "السعر عند الطلب" and are left out of the averages.
int? priceOf(Map ad) => ad['hidePrice'] == true ? null : (ad['price'] as num?)?.toInt();

String _two(int n) => n.toString().padLeft(2, '0');

/// Calendar day key used for daily prices, e.g. "2026-11-27".
String dayKey(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)}';

/// Whole calendar days from [now] until [date] (0 = today), never negative.
int daysUntil(DateTime date, DateTime now) => math.max(
    0, DateTime.utc(date.year, date.month, date.day).difference(DateTime.utc(now.year, now.month, now.day)).inDays);

/// Arabic-Indic (٠-٩) and Persian (۰-۹) digits → Western digits.
String westernDigits(String text) => String.fromCharCodes(text.runes.map((c) => c >= 0x660 && c <= 0x669
    ? c - 0x660 + 0x30
    : (c >= 0x6F0 && c <= 0x6F9 ? c - 0x6F0 + 0x30 : c)));

/// Reads a whole number typed on any keyboard: "24900", "24,900", "٢٤٬٩٠٠". Null if not a number.
int? parseAmount(String text) {
  final t = westernDigits(text).trim().replaceAll(RegExp('[,٬ ]'), '');
  return RegExp(r'^\d+$').hasMatch(t) ? int.tryParse(t) : null;
}

class Stats {
  const Stats(this.avg, this.min, this.max, this.count);
  final int avg, min, max, count;
}

/// Average (rounded to 10 EGP), lowest, highest and count of a set of prices; null when empty.
Stats? statsOf(Iterable<int> prices) {
  final l = prices.toList();
  if (l.isEmpty) return null;
  final avg = l.reduce((a, b) => a + b) / l.length;
  return Stats((avg / 10).round() * 10, l.reduce(math.min), l.reduce(math.max), l.length);
}

/// Today's figures per product from the live ads that show a price.
Map<String, Stats> statsByProduct(Iterable<Map> ads, DateTime now) {
  final prices = <String, List<int>>{};
  for (final a in ads) {
    final p = priceOf(a);
    if (p != null && isLive(a, now)) (prices[a['materialId'] as String] ??= []).add(p);
  }
  return {for (final e in prices.entries) e.key: statsOf(e.value)!};
}

/// What a buyer is looking for (the request form). A null [origin] means any origin ("إظهار الكل").
class Want {
  const Want({
    required this.materialId,
    required this.qty,
    required this.budget,
    required this.origin,
    required this.packaging,
    required this.deliveryDate,
    required this.payment,
    required this.area,
    required this.gov,
  });
  final String materialId, payment, area, gov;
  final String? origin, packaging; // null = any
  final int qty, budget;
  final DateTime deliveryDate;
}

class AdMatch {
  const AdMatch(this.id, this.ad, this.score, this.overBudget, this.gaps, {required this.payOk});
  final String id;
  final Map<String, dynamic> ad;
  final int score;
  final int? overBudget; // price minus budget (negative = cheaper); null when the price is hidden
  final List<String> gaps; // why it is not a full match (empty = full match)
  final bool payOk;
}

/// Smart matching over live ads. A full match has: the same product, the wanted origin (or any),
/// the wanted packaging and delivery, enough quantity, a minimum order the buyer reaches,
/// delivery by the requested day, and a price at most 10% above the budget.
/// Ranking (higher first, then cheaper): start at 100, −4 per % above budget, +1 per % below it (up to +10),
/// −5 for a hidden price, −10 if the seller does not take the buyer's payment method,
/// +5 in the same city or +3 in the same governorate.
/// When nothing matches fully, the 5 closest ads are returned with what is missing (gaps).
List<AdMatch> matchAds(
    Iterable<MapEntry<String, Map<String, dynamic>>> ads, Want w, DateTime now, String Function(String) packagingName) {
  final days = daysUntil(w.deliveryDate, now);
  final full = <AdMatch>[], near = <AdMatch>[];
  for (final e in ads) {
    final a = e.value;
    if (a['materialId'] != w.materialId || !isLive(a, now)) continue;
    final price = priceOf(a);
    final over = price == null ? null : price - w.budget;
    final overPct = over == null || w.budget <= 0 ? 0.0 : over * 100 / w.budget;
    final qty = (a['qty'] as num).toInt();
    final minOrder = ((a['minOrder'] ?? 0) as num).toInt();
    final gaps = <String>[
      if (w.origin != null && a['origin'] != null && a['origin'] != w.origin) 'المنشأ: ${a['origin']}',
      if (w.packaging != null && a['packaging'] != null && a['packaging'] != w.packaging) 'التعبئة: ${packagingName(a['packaging'] as String)}',
      if (qty < w.qty) 'المتاح $qty طن فقط',
      if (minOrder > w.qty) 'أقل كمية للطلب $minOrder طن',
      if (((a['deliveryDays'] ?? 0) as num) > days) 'لن يصل في موعد التسليم',
      if (overPct > 10) 'السعر أعلى كثيراً من ميزانيتك',
    ];
    final payOk = List<String>.from((a['payments'] ?? const []) as List).contains(w.payment);
    final sameCity = a['area'] == w.area;
    final sameGov = !sameCity && w.gov.isNotEmpty && a['gov'] == w.gov;
    final score = 100 -
        math.max(overPct, 0) * 4 +
        math.min(math.max(-overPct, 0), 10) -
        (price == null ? 5 : 0) -
        (payOk ? 0 : 10) +
        (sameCity ? 5 : (sameGov ? 3 : 0)) -
        gaps.length * 25;
    (gaps.isEmpty ? full : near).add(AdMatch(e.key, a, score.round(), over, gaps, payOk: payOk));
  }
  int byScore(AdMatch x, AdMatch y) => y.score != x.score
      ? y.score.compareTo(x.score)
      : (priceOf(x.ad) ?? 1 << 30).compareTo(priceOf(y.ad) ?? 1 << 30);
  full.sort(byScore);
  near.sort(byScore);
  return full.isNotEmpty ? full : near.take(5).toList();
}

const orderLabels = {'new': 'جديدة', 'confirmed': 'مؤكدة', 'delivered': 'تم التسليم', 'cancelled': 'ملغاة'};

/// Where an order can go next. The seller confirms a new order; either side marks delivery
/// or cancels before delivery. firestore.rules enforces the same table.
List<String> orderMoves(String status, {required bool isSeller}) => switch (status) {
      'new' => [if (isSeller) 'confirmed', 'cancelled'],
      'confirmed' => ['delivered', 'cancelled'],
      _ => const [],
    };

// Pure market rules (no UI, no network): ad life, daily price figures and matching ads to a request.
import 'dart:math' as math;

import 'package:feedtech/core/utils/dates.dart';
import 'package:feedtech/features/market/domain/ad.dart';

/// A product ad shows in the market for 24 hours after it is published, renewed or its price updated.
const adLife = Duration(hours: 24);

/// Sellers are reminded this long before an ad expires.
const expiryWarning = Duration(hours: 4);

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
Map<String, Stats> statsByProduct(Iterable<Ad> ads, DateTime now) {
  final prices = <String, List<int>>{};
  for (final a in ads) {
    if (a.price != null && a.isLiveAt(now)) (prices[a.materialId] ??= []).add(a.price!);
  }
  return {for (final e in prices.entries) e.key: statsOf(e.value)!};
}

/// Different sellers a saved daily average must cover: with one it would be that seller's price, and with two
/// either seller could work out the other's. Every account reads the saved averages (البورصة), market or not.
const minSellers = 3;

/// Today's averages to save for البورصة: only products priced by at least [minSellers] different sellers, each
/// seller counted once (the mean of its own ads), so one seller with many ads cannot carry the figure.
Map<String, Stats> publicAverages(Iterable<Ad> ads, DateTime now) {
  final bySeller = <String, Map<String, List<int>>>{};
  for (final a in ads) {
    if (a.price != null && a.isLiveAt(now)) ((bySeller[a.materialId] ??= {})[a.sellerId] ??= []).add(a.price!);
  }
  return {
    for (final e in bySeller.entries)
      if (e.value.length >= minSellers)
        e.key: statsOf([for (final p in e.value.values) p.reduce((x, y) => x + y) ~/ p.length])!,
  };
}

/// What a buyer is looking for (the request form). A null [origin] or [packaging] means any.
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
  final String? origin, packaging;
  final int qty, budget;
  final DateTime deliveryDate;
}

class AdMatch {
  const AdMatch(this.ad, this.score, this.overBudget, this.gaps, {required this.payOk});
  final Ad ad;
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
List<AdMatch> matchAds(Iterable<Ad> ads, Want w, DateTime now, String Function(String) packagingName) {
  final days = daysUntil(w.deliveryDate, now);
  final full = <AdMatch>[], near = <AdMatch>[];
  for (final a in ads) {
    if (a.materialId != w.materialId || !a.isLiveAt(now)) continue;
    final over = a.price == null ? null : a.price! - w.budget;
    final overPct = over == null || w.budget <= 0 ? 0.0 : over * 100 / w.budget;
    final gaps = <String>[
      if (w.origin != null && a.origin != null && a.origin != w.origin) 'المنشأ: ${a.origin}',
      if (w.packaging != null && a.packaging != null && a.packaging != w.packaging) 'التعبئة: ${packagingName(a.packaging!)}',
      if (a.qty < w.qty) 'المتاح ${a.qty} طن فقط',
      if (a.minOrder > w.qty) 'أقل كمية للطلب ${a.minOrder} طن',
      if (a.deliveryDays > days) 'لن يصل في موعد التسليم',
      if (overPct > 10) 'السعر أعلى كثيراً من ميزانيتك',
    ];
    final payOk = a.payments.contains(w.payment);
    final sameCity = a.area == w.area;
    final sameGov = !sameCity && w.gov.isNotEmpty && a.gov == w.gov;
    final score = 100 -
        math.max(overPct, 0) * 4 +
        math.min(math.max(-overPct, 0), 10) -
        (a.price == null ? 5 : 0) -
        (payOk ? 0 : 10) +
        (sameCity ? 5 : (sameGov ? 3 : 0)) -
        gaps.length * 25;
    (gaps.isEmpty ? full : near).add(AdMatch(a, score.round(), over, gaps, payOk: payOk));
  }
  int byScore(AdMatch x, AdMatch y) =>
      y.score != x.score ? y.score.compareTo(x.score) : (x.ad.price ?? 1 << 30).compareTo(y.ad.price ?? 1 << 30);
  full.sort(byScore);
  near.sort(byScore);
  return full.isNotEmpty ? full : near.take(5).toList();
}

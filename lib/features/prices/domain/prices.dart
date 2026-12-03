// Daily average prices: today's figure comes live from the ads; past days are kept per product as
// {"2026-11-30": 24200, ...}.

import 'package:feedtech/core/utils/dates.dart';
import 'package:feedtech/features/market/domain/market_rules.dart';

/// The last [days] days of averages, oldest first. [today] (live) replaces the saved figure for today.
List<(DateTime, int)> priceSeries(Map<String, int>? saved, {int? today, int days = 30, DateTime? now}) {
  final m = {...?saved};
  final n = now ?? DateTime.now();
  if (today != null) m[dayKey(n)] = today;
  final from = dayKey(n.subtract(Duration(days: days - 1)));
  final keys = m.keys.where((k) => k.compareTo(from) >= 0).toList()..sort();
  return [for (final k in keys) (DateTime.parse(k), m[k]!)];
}

/// The average on the last day before today that has one (for "change since yesterday").
int? previousAverage(Map<String, int>? saved, {DateTime? now}) {
  final today = dayKey(now ?? DateTime.now());
  final keys = (saved?.keys ?? const <String>[]).where((k) => k.compareTo(today) < 0).toList()..sort();
  return keys.isEmpty ? null : saved![keys.last];
}

abstract class PriceRepository {
  /// Saved daily averages per product id.
  Stream<Map<String, Map<String, int>>> watchDays();

  /// Saves today's averages so the 30-day charts have a point for every day the app is used.
  void saveToday(Map<String, Stats> today);
}

// Daily average prices: today's figure comes live from the ads; past days are kept in
// `prices/{materialId}` as {days: {"2026-11-30": 24200, ...}} (one small document per product).

import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:feedtech/features/market/domain/market_rules.dart';
import 'package:feedtech/core/data/firebase.dart';

Query<Json> get pricesQuery => db.collection('prices');

final _saved = <String>{};

/// Saves today's averages so the 30-day charts have a point for every day the app is used.
/// shortcut: any signed-in app writes these; move to a scheduled Cloud Function on the Blaze plan.
void saveTodayPrices(Map<String, Stats> today) {
  final day = dayKey(DateTime.now());
  for (final e in today.entries) {
    final sig = '${e.key}$day${e.value.avg}';
    if (!_saved.add(sig)) continue;
    db.doc('prices/${e.key}').set({
      'days': {day: e.value.avg}
    }, SetOptions(merge: true)).catchError((_) => _saved.remove(sig));
  }
}

/// The last [days] days of averages, oldest first. [today] (live) replaces the saved figure for today.
List<(DateTime, int)> priceSeries(Json? doc, {int? today, int days = 30}) {
  final m = Map<String, dynamic>.from((doc?['days'] ?? const {}) as Map);
  final now = DateTime.now();
  if (today != null) m[dayKey(now)] = today;
  final from = dayKey(now.subtract(Duration(days: days - 1)));
  final keys = m.keys.where((k) => k.compareTo(from) >= 0).toList()..sort();
  return [for (final k in keys) (DateTime.parse(k), (m[k] as num).toInt())];
}

/// The average on the last day before today that has one (for "change since yesterday").
int? previousAverage(Json? doc) {
  final m = (doc?['days'] ?? const {}) as Map;
  final today = dayKey(DateTime.now());
  final keys = m.keys.cast<String>().where((k) => k.compareTo(today) < 0).toList()..sort();
  return keys.isEmpty ? null : (m[keys.last] as num).toInt();
}

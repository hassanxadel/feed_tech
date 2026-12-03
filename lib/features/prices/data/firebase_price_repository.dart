// Saved daily averages: `prices/{materialId}` = {days: {"2026-11-30": 24200, ...}}.

import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:feedtech/core/data/firebase.dart';
import 'package:feedtech/core/utils/dates.dart';
import 'package:feedtech/features/market/domain/market_rules.dart';
import 'package:feedtech/features/prices/domain/prices.dart';

class FirebasePriceRepository implements PriceRepository {
  final _saved = <String>{};

  @override
  Stream<Map<String, Map<String, int>>> watchDays() => db.collection('prices').snapshots().map((s) => {
        for (final d in s.docs)
          d.id: {
            for (final e in ((d.data()['days'] ?? const {}) as Map).entries)
              if (e.value is num) e.key as String: (e.value as num).toInt(),
          },
      });

  /// shortcut: any signed-in app writes these (rules allow one new day at a time); move to a scheduled
  /// Cloud Function after the Blaze upgrade.
  @override
  void saveToday(Map<String, Stats> today) {
    final day = dayKey(DateTime.now());
    for (final e in today.entries) {
      final sig = '${e.key}$day${e.value.avg}';
      if (!_saved.add(sig)) continue;
      db.doc('prices/${e.key}').set({
        'days': {day: e.value.avg}
      }, SetOptions(merge: true)).catchError((Object _) => _saved.remove(sig));
    }
  }
}

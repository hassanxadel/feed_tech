// The last market search (on this phone) and saved searches (users/{uid}/searches, read again by whoever tells
// the buyer about a new ad that fits: their own phone, or the Cloud Functions on Blaze).

import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:feedtech/core/data/firebase.dart';
import 'package:feedtech/core/env/app_env.dart';
import 'package:feedtech/core/utils/arabic.dart';
import 'package:feedtech/features/market/domain/ad_search.dart';

class FirebaseSearchRepository implements SearchRepository {
  String get _key => 'search:$authUid';
  CollectionReference<Json> get _saved => db.collection('users/$authUid/searches');

  @override
  Future<AdFilters?> lastSearch() async {
    try {
      final s = (await SharedPreferences.getInstance()).getString(_key);
      return s == null ? null : AdFilters.fromJson(jsonDecode(s) as Json);
    } catch (e, st) {
      reportError(e, st, reason: 'last search');
      return null;
    }
  }

  @override
  Future<void> rememberLast(AdFilters f) async {
    try {
      await (await SharedPreferences.getInstance()).setString(_key, jsonEncode(f.toJson()));
    } catch (e, st) {
      reportError(e, st, reason: 'remember search');
    }
  }

  @override
  Stream<List<SavedSearch>> watchSaved() => liveList(_saved.orderBy('createdAt', descending: true), (d) {
        final m = d.data();
        return SavedSearch(
          id: d.id,
          filters: AdFilters.fromJson(Map<String, Object?>.from((m['filters'] ?? const {}) as Map)),
          createdAt: timeOf(m['createdAt']),
        );
      });

  @override
  Future<void> save(AdFilters f) => _saved.add({
        'owner': authUid,
        // What the Cloud Function matches a new ad against (functions/search.js).
        'product': f.materialId ?? '',
        'words': searchTokens(f.query),
        'origin': f.origin,
        'packaging': f.packaging,
        'gov': f.gov,
        'area': f.area,
        'minPrice': f.minPrice,
        'maxPrice': f.maxPrice,
        'minQty': f.minQty,
        'maxQty': f.maxQty,
        'verifiedOnly': f.verifiedOnly,
        'visiblePriceOnly': f.visiblePriceOnly,
        'filters': f.toJson(withDay: false),
        'createdAt': FieldValue.serverTimestamp(),
      });

  @override
  Future<void> delete(String id) => _saved.doc(id).delete();
}

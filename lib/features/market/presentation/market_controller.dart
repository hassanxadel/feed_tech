// The market screen's state: the filters, the live ads they need, and how many are shown.
//
// Loading: the default browse (newest first, no narrowing filters) reads ads page by page from Firestore
// (20 at a time, more as the buyer scrolls). Any text search, range or sort by price/distance needs the
// whole day's market, so it reads every live ad of the chosen product at once (ads live 24 hours).
// shortcut: that read is capped at 500 ads; move search to Typesense/Algolia if one product ever has more.

import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:feedtech/app/di.dart';
import 'package:feedtech/features/catalog/domain/product.dart';
import 'package:feedtech/features/market/domain/ad.dart';
import 'package:feedtech/features/market/domain/ad_search.dart';
import 'package:feedtech/features/profile/domain/me.dart';

class MarketController extends ChangeNotifier {
  MarketController({String? materialId}) : _materialId = materialId;

  static const page = 20, cap = 500;

  final String? _materialId;
  var filters = const AdFilters();
  var results = <Ad>[];
  var shown = page;
  var loading = true;
  Object? error;

  var _raw = <Ad>[];
  var _limit = page;
  StreamSubscription<List<Ad>>? _sub;
  Timer? _typing;
  var _disposed = false;

  /// Starts from the last search on this phone (or the product the screen was opened for).
  Future<void> start() async {
    final last = await deps.searches.lastSearch();
    if (_disposed) return;
    final f = last ?? const AdFilters();
    filters = _materialId == null ? f : f.copyWith(materialId: _materialId);
    _listen();
  }

  void _listen([Completer<void>? fresh]) {
    _sub?.cancel();
    error = null;
    loading = _raw.isEmpty; // a refresh keeps the ads on screen: the page's spinner is enough
    notifyListeners();
    _sub = deps.ads.watchLive(materialId: filters.materialId, limit: filters.pageable ? _limit : cap).listen((ads) {
      _raw = ads;
      loading = false;
      _apply();
      if (fresh?.isCompleted == false) fresh!.complete();
    }, onError: (Object e) {
      error = e;
      loading = false;
      notifyListeners();
      if (fresh?.isCompleted == false) fresh!.completeError(e);
    });
  }

  /// Pull-to-refresh: the first page again, from a new listener (read from the server); done when it answers.
  Future<void> refresh() {
    _limit = page;
    shown = page;
    final fresh = Completer<void>();
    _listen(fresh);
    return fresh.future;
  }

  void _apply() {
    results = searchAds(_raw, filters,
        now: DateTime.now(), productName: Catalog.nameOf, isVerified: Verified.has, myArea: Me.area, myGov: Me.gov);
    if (!_disposed) notifyListeners();
  }

  void retry() => _listen();

  /// More ads are waiting below: already loaded ones not shown yet, or another page in Firestore.
  bool get hasMore => shown < results.length || (filters.pageable && _raw.length >= _limit && _limit < cap);

  /// Called near the end of the list.
  void loadMore() {
    if (shown < results.length) {
      shown += page;
      notifyListeners();
    } else if (filters.pageable && _raw.length >= _limit && _limit < cap) {
      _limit += page;
      shown += page;
      _listen();
    }
  }

  void update(AdFilters f) {
    if (f == filters) return;
    final requery = f.materialId != filters.materialId || f.pageable != filters.pageable;
    filters = f;
    shown = page;
    deps.searches.rememberLast(f);
    if (requery) {
      _limit = page;
      _raw = [];
      _listen();
    } else {
      _apply();
    }
  }

  /// Typing in the search box: applied after a short pause, not on every letter.
  void type(String text) {
    _typing?.cancel();
    _typing = Timer(const Duration(milliseconds: 300), () => update(filters.copyWith(query: text)));
  }

  @override
  void dispose() {
    _disposed = true;
    _typing?.cancel();
    _sub?.cancel();
    super.dispose();
  }
}

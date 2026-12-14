// Market search: the filters a buyer can combine, how ads are matched and sorted, and saved searches.
// Pure Dart; the Cloud Function `notifySavedSearches` (functions/search.js) applies the same rules.

import 'package:feedtech/core/utils/arabic.dart';
import 'package:feedtech/core/utils/dates.dart';
import 'package:feedtech/features/market/domain/ad.dart';

enum AdSort { price, near, newest }

const _keep = Object();

class AdFilters {
  const AdFilters({
    this.query = '',
    this.materialId,
    this.origin,
    this.packaging,
    this.gov,
    this.area,
    this.minPrice,
    this.maxPrice,
    this.minQty,
    this.maxQty,
    this.deliverBy,
    this.verifiedOnly = false,
    this.visiblePriceOnly = false,
    this.sort = AdSort.price,
  });
  final String query; // product, company, origin or place, in any spelling
  final String? materialId, origin, packaging, gov, area;
  final int? minPrice, maxPrice, minQty, maxQty;
  final DateTime? deliverBy;
  final bool verifiedOnly, visiblePriceOnly;
  final AdSort sort;

  /// Filters that narrow the list (the product and the sort order are chosen separately).
  int get count => [
        query.trim().isEmpty ? null : query,
        origin,
        packaging,
        gov ?? area,
        minPrice ?? maxPrice,
        minQty ?? maxQty,
        deliverBy,
        verifiedOnly ? true : null,
        visiblePriceOnly ? true : null,
      ].where((x) => x != null).length;

  static bool rangeOk(int? min, int? max) => min == null || max == null || min <= max;
  bool get rangesOk => rangeOk(minPrice, maxPrice) && rangeOk(minQty, maxQty);

  /// True when only Firestore's own filters apply, so the market can load page by page.
  bool get pageable => count == 0 && sort == AdSort.newest;

  AdFilters copyWith({
    String? query,
    Object? materialId = _keep,
    Object? origin = _keep,
    Object? packaging = _keep,
    Object? gov = _keep,
    Object? area = _keep,
    Object? minPrice = _keep,
    Object? maxPrice = _keep,
    Object? minQty = _keep,
    Object? maxQty = _keep,
    Object? deliverBy = _keep,
    bool? verifiedOnly,
    bool? visiblePriceOnly,
    AdSort? sort,
  }) =>
      AdFilters(
        query: query ?? this.query,
        materialId: identical(materialId, _keep) ? this.materialId : materialId as String?,
        origin: identical(origin, _keep) ? this.origin : origin as String?,
        packaging: identical(packaging, _keep) ? this.packaging : packaging as String?,
        gov: identical(gov, _keep) ? this.gov : gov as String?,
        area: identical(area, _keep) ? this.area : area as String?,
        minPrice: identical(minPrice, _keep) ? this.minPrice : minPrice as int?,
        maxPrice: identical(maxPrice, _keep) ? this.maxPrice : maxPrice as int?,
        minQty: identical(minQty, _keep) ? this.minQty : minQty as int?,
        maxQty: identical(maxQty, _keep) ? this.maxQty : maxQty as int?,
        deliverBy: identical(deliverBy, _keep) ? this.deliverBy : deliverBy as DateTime?,
        verifiedOnly: verifiedOnly ?? this.verifiedOnly,
        visiblePriceOnly: visiblePriceOnly ?? this.visiblePriceOnly,
        sort: sort ?? this.sort,
      );

  /// Everything except the product and the sort order cleared.
  AdFilters cleared() => AdFilters(materialId: materialId, sort: sort);

  /// Saved on the phone (last search) and in a saved search. The delivery day is not kept: it goes stale.
  Map<String, Object?> toJson({bool withDay = true}) => {
        'query': query.trim(),
        'materialId': materialId,
        'origin': origin,
        'packaging': packaging,
        'gov': gov,
        'area': area,
        'minPrice': minPrice,
        'maxPrice': maxPrice,
        'minQty': minQty,
        'maxQty': maxQty,
        if (withDay) 'deliverBy': deliverBy?.millisecondsSinceEpoch,
        'verifiedOnly': verifiedOnly,
        'visiblePriceOnly': visiblePriceOnly,
        'sort': sort.name,
      };

  factory AdFilters.fromJson(Map<String, Object?> j) {
    final day = j['deliverBy'] is int ? DateTime.fromMillisecondsSinceEpoch(j['deliverBy'] as int) : null;
    return AdFilters(
      query: (j['query'] as String?) ?? '',
      materialId: j['materialId'] as String?,
      origin: j['origin'] as String?,
      packaging: j['packaging'] as String?,
      gov: j['gov'] as String?,
      area: j['area'] as String?,
      minPrice: (j['minPrice'] as num?)?.toInt(),
      maxPrice: (j['maxPrice'] as num?)?.toInt(),
      minQty: (j['minQty'] as num?)?.toInt(),
      maxQty: (j['maxQty'] as num?)?.toInt(),
      // A remembered day that has passed is dropped rather than hiding every ad.
      deliverBy: day != null && !day.isBefore(startOfDay(DateTime.now())) ? day : null,
      verifiedOnly: j['verifiedOnly'] == true,
      visiblePriceOnly: j['visiblePriceOnly'] == true,
      sort: AdSort.values.asNameMap()[j['sort']] ?? AdSort.price,
    );
  }

  @override
  bool operator ==(Object other) => other is AdFilters && other.toJson().toString() == toJson().toString();
  @override
  int get hashCode => toJson().toString().hashCode;
}

/// The words a buyer can search an ad by.
String adSearchText(Ad a, String productName) =>
    [productName, a.company, a.origin ?? '', a.area, a.gov, a.specs].join(' ');

/// Whether [a] passes every filter in [f].
bool adMatches(Ad a, AdFilters f,
    {required DateTime now, required String productName, required bool Function(String sellerId) isVerified}) {
  final p = a.price;
  return a.isLiveAt(now) &&
      (f.materialId == null || a.materialId == f.materialId) &&
      (f.origin == null || a.origin == f.origin) &&
      (f.packaging == null || a.packaging == f.packaging) &&
      (f.area != null ? a.area == f.area : (f.gov == null || a.gov == f.gov)) &&
      (!f.visiblePriceOnly || p != null) &&
      // A price range keeps priced ads in range; hidden prices only show when no range is set.
      (f.minPrice == null || (p != null && p >= f.minPrice!)) &&
      (f.maxPrice == null || (p != null && p <= f.maxPrice!)) &&
      (f.minQty == null || a.qty >= f.minQty!) &&
      (f.maxQty == null || a.minOrder <= f.maxQty!) &&
      (f.deliverBy == null || a.deliveryDays <= daysUntil(f.deliverBy!, now)) &&
      (!f.verifiedOnly || isVerified(a.sellerId)) &&
      matchesSearch(adSearchText(a, productName), searchTokens(f.query));
}

/// Filters and sorts the ads. Priced ads come by price; ads with a hidden price always after them.
/// "Nearest" is the buyer's own city, then their governorate, then the rest.
List<Ad> searchAds(
  Iterable<Ad> ads,
  AdFilters f, {
  required DateTime now,
  required String Function(String materialId) productName,
  required bool Function(String sellerId) isVerified,
  String myArea = '',
  String myGov = '',
}) {
  final out = [
    for (final a in ads)
      if (adMatches(a, f, now: now, productName: productName(a.materialId), isVerified: isVerified)) a
  ];
  int near(Ad a) => myArea.isNotEmpty && a.area == myArea ? 0 : (myGov.isNotEmpty && a.gov == myGov ? 1 : 2);
  int byPrice(Ad a, Ad b) => (a.price ?? 1 << 30).compareTo(b.price ?? 1 << 30);
  int byNew(Ad a, Ad b) => b.publishedAt.compareTo(a.publishedAt);
  // At the same price a verified seller comes first: one of the benefits the papers screen promises.
  int byBadge(Ad a, Ad b) => (isVerified(a.sellerId) ? 0 : 1).compareTo(isVerified(b.sellerId) ? 0 : 1);
  int samePrice(Ad a, Ad b) => byBadge(a, b) != 0 ? byBadge(a, b) : byNew(a, b);
  out.sort((a, b) => switch (f.sort) {
        AdSort.newest => byNew(a, b),
        AdSort.price => byPrice(a, b) != 0 ? byPrice(a, b) : samePrice(a, b),
        AdSort.near => near(a) != near(b) ? near(a).compareTo(near(b)) : (byPrice(a, b) != 0 ? byPrice(a, b) : samePrice(a, b)),
      });
  return out;
}

/// A search the buyer saved; a new ad that fits it sends them a notification.
class SavedSearch {
  const SavedSearch({required this.id, required this.filters, required this.createdAt});
  final String id;
  final AdFilters filters;
  final DateTime createdAt;
}

abstract class SearchRepository {
  Future<AdFilters?> lastSearch();
  Future<void> rememberLast(AdFilters filters);
  Stream<List<SavedSearch>> watchSaved();
  Future<void> save(AdFilters filters);
  Future<void> delete(String id);
}

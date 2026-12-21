// Ads, price history and price requests in Firestore.

import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:feedtech/core/data/firebase.dart';
import 'package:feedtech/core/data/photo_store.dart';
import 'package:feedtech/features/moderation/domain/moderation.dart';
import 'package:feedtech/features/market/domain/ad.dart';
import 'package:feedtech/features/market/domain/market_rules.dart';
import 'package:feedtech/features/notifications/data/notify.dart';
import 'package:feedtech/features/profile/domain/me.dart';

Ad adFromDoc(Doc d) {
  final a = d.data()!;
  final published = timeOf(a['publishedAt'] ?? a['priceAt']);
  return Ad(
    id: d.id,
    sellerId: strOf(a['sellerId']),
    company: strOf(a['company']),
    sellerLogo: a['sellerLogo'] as String?,
    area: strOf(a['area']),
    gov: strOf(a['gov']),
    materialId: strOf(a['materialId']),
    origin: a['origin'] as String?,
    specs: a['specs'] is String ? a['specs'] as String : '',
    packaging: a['packaging'] as String?,
    delivers: a['delivers'] == true,
    qty: intOf(a['qty']),
    minOrder: intOf(a['minOrder']),
    price: a['hidePrice'] == true ? null : (a['price'] as num?)?.toInt(),
    payments: strings(a['payments']),
    deliveryDays: intOf(a['deliveryDays']),
    photos: strings(a['photos']),
    notes: strOf(a['notes']),
    active: a['active'] != false,
    hidden: a['hidden'] == true,
    publishedAt: published,
    // Ads saved before expiry existed expire 24 hours after their last price.
    expiresAt: a['expiresAt'] != null ? timeOf(a['expiresAt']) : timeOf(a['priceAt']).add(adLife),
    createdAt: timeOrNull(a['createdAt']),
  );
}

PriceRequest _priceRequest(Doc d) {
  final r = d.data()!;
  return PriceRequest(
    id: d.id,
    adId: strOf(r['adId']),
    sellerId: strOf(r['sellerId']),
    buyerId: strOf(r['buyerId']),
    buyerCompany: strOf(r['buyerCompany']),
    sellerCompany: strOf(r['sellerCompany']),
    materialId: strOf(r['materialId']),
    answered: r['status'] == 'answered',
    price: (r['price'] as num?)?.toInt(),
    askedAt: timeOf(r['askedAt']),
  );
}

class FirebaseAdRepository implements AdRepository {
  final _ads = db.collection('ads');

  /// The cut-off is the start of the current hour, so the query stays the same (and shares one listener)
  /// for an hour; [Ad.isLiveAt] drops the last few expired ones.
  Query<Json> _live({String? materialId}) {
    final n = DateTime.now();
    Query<Json> q = _ads;
    if (materialId != null) q = q.where('materialId', isEqualTo: materialId);
    return q
        .where('expiresAt', isGreaterThan: Timestamp.fromDate(DateTime(n.year, n.month, n.day, n.hour)))
        .orderBy('expiresAt', descending: true); // expiresAt = published + 24 h, so this is newest first
  }

  // The market: live ads, without the ones FeedTech hid after a report or a business I blocked posted (guideline 1.2).
  List<Ad> _liveOnly(Iterable<Ad> ads) {
    final now = DateTime.now();
    return keepVisible([for (final a in ads) if (a.isLiveAt(now)) a], owner: (a) => a.sellerId, hidden: (a) => a.hidden);
  }

  @override
  Stream<List<Ad>> watchLive({String? materialId, int? limit}) {
    final q = _live(materialId: materialId);
    return visibleOnly(liveList(limit == null ? q : q.limit(limit), adFromDoc).map(_liveOnly),
        owner: (a) => a.sellerId, hidden: (a) => a.hidden);
  }

  @override
  Future<List<Ad>> liveNow({String? materialId}) async =>
      _liveOnly((await _live(materialId: materialId).get()).docs.map(adFromDoc));

  @override
  Stream<List<Ad>> watchBySeller(String sellerId) => liveList(_ads.where('sellerId', isEqualTo: sellerId), adFromDoc)
      .map((l) => l..sort((a, b) => b.publishedAt.compareTo(a.publishedAt)));

  @override
  Stream<Ad?> watch(String id) => liveOne(_ads.doc(id), adFromDoc);

  @override
  Stream<List<Ad>> watchSince(DateTime since) => visibleOnly(
      liveList(_ads.where('createdAt', isGreaterThan: Timestamp.fromDate(since)).orderBy('createdAt', descending: true).limit(100),
          adFromDoc),
      owner: (a) => a.sellerId,
      hidden: (a) => a.hidden);

  /// Time fields that (re)start an ad's 24 hours in the market.
  Json _freshTimes() => {
        'priceAt': FieldValue.serverTimestamp(),
        'publishedAt': FieldValue.serverTimestamp(),
        'expiresAt': Timestamp.fromDate(DateTime.now().add(adLife)),
      };

  void _history(WriteBatch b, String adId, String materialId, int? price, int qty) {
    if (price == null) return; // hidden prices are not part of the charts
    b.set(db.collection('priceHistory').doc(), {
      'adId': adId,
      'sellerId': authUid,
      'materialId': materialId,
      'price': price,
      'qty': qty,
      'at': FieldValue.serverTimestamp(),
    });
  }

  @override
  Future<String> publish(AdInput v, {String? editId}) async {
    final ref = editId == null ? _ads.doc() : _ads.doc(editId);
    final before = editId == null ? const <String>[] : strings((await ref.get()).data()?['photos']);
    final data = _adData(v, isNew: editId == null);
    final b = db.batch();
    editId == null ? b.set(ref, data) : b.update(ref, data);
    _history(b, ref.id, v.materialId, v.price, v.qty);
    b.update(db.doc('users/$authUid'), {
      'materials': FieldValue.arrayUnion([v.materialId])
    });
    await b.commit();
    deletePhotos(before.where((p) => !v.photos.contains(p)));
    return ref.id;
  }

  @override
  Future<void> publishMany(List<AdInput> inputs) async {
    final b = db.batch(); // two writes an ad plus one: maxImportRows keeps it under Firestore's 500
    for (final v in inputs) {
      final ref = _ads.doc();
      b.set(ref, _adData(v, isNew: true));
      _history(b, ref.id, v.materialId, v.price, v.qty);
    }
    b.update(db.doc('users/$authUid'), {'materials': FieldValue.arrayUnion({for (final v in inputs) v.materialId}.toList())});
    await b.commit();
  }

  Json _adData(AdInput v, {required bool isNew}) => {
      'sellerId': authUid,
      'company': Me.company,
      'sellerLogo': Me.logo,
      'area': v.area,
      'gov': v.gov,
      'materialId': v.materialId,
      'origin': v.origin,
      'specs': v.specs.trim(),
      'packaging': v.packaging,
      'qty': v.qty,
      'minOrder': v.minOrder,
      'hidePrice': v.price == null,
      'price': v.price,
      'payments': v.payments,
      'deliveryDays': v.packaging == 'delivered' ? v.deliveryDays : 0,
      'photos': v.photos,
      'notes': v.notes.trim(),
      'active': true,
      ..._freshTimes(),
      if (isNew) 'createdAt': FieldValue.serverTimestamp(),
    };

  @override
  Future<void> renew(Ad ad, {int? price, int? qty}) async {
    final p = price ?? ad.price;
    final q = qty ?? ad.qty;
    final b = db.batch()
      ..update(_ads.doc(ad.id), {
        if (price != null) ...{'price': price, 'hidePrice': false},
        'qty': q,
        'sellerLogo': Me.logo,
        ..._freshTimes(),
      });
    _history(b, ad.id, ad.materialId, p, q);
    await b.commit();
  }

  @override
  Future<void> delete(Ad ad) async {
    await _ads.doc(ad.id).delete(); // its price history stays for the charts
    deletePhotos(ad.photos);
  }

  // ── Hidden prices: a buyer asks, the seller answers privately ───────────────

  DocumentReference<Json> _request(String id) => db.doc('priceRequests/$id');

  @override
  Stream<PriceRequest?> watchMyQuote(String adId) => liveOne(_request('${adId}_$authUid'), _priceRequest);

  @override
  Stream<PriceRequest?> watchPriceRequest(String id) => liveOne(_request(id), _priceRequest);

  @override
  Stream<List<PriceRequest>> watchMyPriceRequests() =>
      liveList(db.collection('priceRequests').where('parties', arrayContains: authUid), _priceRequest);

  @override
  Future<void> askPrice(Ad ad) {
    final id = '${ad.id}_$authUid';
    final b = db.batch()
      ..set(_request(id), {
        'adId': ad.id,
        'sellerId': ad.sellerId,
        'buyerId': authUid,
        'parties': [authUid, ad.sellerId],
        'buyerCompany': Me.company,
        'sellerCompany': ad.company,
        'materialId': ad.materialId,
        'status': 'asked',
        'askedAt': FieldValue.serverTimestamp(),
      });
    addNotification(b, '${id}_asked',
        to: ad.sellerId,
        type: 'price-request',
        kind: 'priceRequest',
        target: id,
        figures: {'company': Me.company, 'materialId': ad.materialId});
    return b.commit();
  }

  @override
  Future<void> answerPrice(PriceRequest r, int price) {
    final b = db.batch()
      ..update(_request(r.id), {'price': price, 'status': 'answered', 'answeredAt': FieldValue.serverTimestamp()});
    addNotification(b, '${r.id}_answered',
        to: r.buyerId,
        type: 'price-reply',
        kind: 'ad',
        target: r.adId,
        figures: {'company': r.sellerCompany, 'materialId': r.materialId, 'price': price});
    return b.commit();
  }
}

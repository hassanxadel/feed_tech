// Buyer requests, seller ads (publish, edit, renew, delete), price requests on hidden-price ads,
// and the expiry reminder.

import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:feedtech/features/market/domain/market_rules.dart';
import 'package:feedtech/features/catalog/domain/product.dart';
import 'package:feedtech/features/profile/domain/me.dart';
import 'package:feedtech/core/data/firebase.dart';
import 'package:feedtech/features/notifications/data/notification_service.dart';
import 'package:feedtech/core/data/queries.dart';
import 'package:feedtech/core/utils/formatters.dart';

/// Publishes a buyer request and notifies every seller of that product. Returns (id, sellers notified).
Future<(String, int)> publishRequest(Json v) async {
  final c = Catalog.byId(v['materialId'] as String);
  final sellers = await db.collection('users').where('materials', arrayContains: c.id).get();
  final ref = db.collection('requests').doc();
  final b = db.batch()
    ..set(ref, {
      'buyerId': myUid,
      'company': Me.company,
      'area': v['area'],
      'gov': v['gov'],
      'materialId': c.id,
      'origin': v['origin'], // null = any origin
      'qty': v['qty'],
      'specs': ((v['specs'] ?? '') as String).trim(),
      'packaging': v['packaging'],
      'budget': v['budget'],
      'deliveryDate': Timestamp.fromMillisecondsSinceEpoch(v['date'] as int),
      'payment': v['payment'],
      'notes': ((v['notes'] ?? '') as String).trim(),
      'open': true,
      'createdAt': FieldValue.serverTimestamp(),
    });
  var notified = 0;
  for (final s in sellers.docs) {
    if (s.id == myUid || s.data()['role'] == 'buy') continue;
    addNotification(b,
        to: s.id,
        type: 'request',
        text: '${Me.company} يطلب ${tons(v['qty'] as int)} ${c.name}. أرسل عرضك',
        kind: 'request',
        target: ref.id);
    notified++;
  }
  await b.commit();
  return (ref.id, notified);
}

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
    'sellerId': myUid,
    'materialId': materialId,
    'price': price,
    'qty': qty,
    'at': FieldValue.serverTimestamp(),
  });
}

/// Publishes a new ad, or saves an edited one ([editId]); both start a fresh 24 hours. Returns the ad id.
Future<String> publishAd(Json v, {String? editId}) async {
  final ref = editId == null ? db.collection('ads').doc() : db.doc('ads/$editId');
  final hide = v['hidePrice'] == true;
  final price = hide ? null : v['price'] as int;
  final data = {
    'sellerId': myUid,
    'company': Me.company,
    'sellerLogo': Me.logo,
    'area': v['area'],
    'gov': v['gov'],
    'materialId': v['materialId'],
    'origin': v['origin'],
    'specs': ((v['specs'] ?? '') as String).trim(),
    'packaging': v['packaging'],
    'qty': v['qty'],
    'minOrder': v['minOrder'],
    'hidePrice': hide,
    'price': price,
    'payments': v['payments'],
    'deliveryDays': v['packaging'] == 'delivered' ? v['deliveryDays'] : 0,
    'photos': v['photos'],
    'notes': ((v['notes'] ?? '') as String).trim(),
    'active': true,
    ..._freshTimes(),
    if (editId == null) 'createdAt': FieldValue.serverTimestamp(),
  };
  final b = db.batch();
  editId == null ? b.set(ref, data) : b.update(ref, data);
  _history(b, ref.id, v['materialId'] as String, price, v['qty'] as int);
  b.update(db.doc('users/$myUid'), {
    'materials': FieldValue.arrayUnion([v['materialId']])
  });
  await b.commit();
  return ref.id;
}

/// Renews an ad for another 24 hours, optionally with a new price and quantity
/// (updating the price always renews). Every price is kept in priceHistory.
Future<void> refreshAd(Doc ad, {int? price, int? qty}) async {
  final a = ad.data()!;
  final p = price ?? priceOf(a);
  final q = qty ?? (a['qty'] as num).toInt();
  final b = db.batch()
    ..update(ad.reference, {
      if (price != null) ...{'price': price, 'hidePrice': false},
      'qty': q,
      'sellerLogo': Me.logo,
      ..._freshTimes(),
    });
  _history(b, ad.id, a['materialId'] as String, p, q);
  await b.commit();
}

Future<void> deleteAd(Doc ad) => ad.reference.delete(); // its price history stays for the charts

// ── Hidden prices: a buyer asks, the seller answers privately ─────────────────

String priceRequestId(String adId, String buyerId) => '${adId}_$buyerId';

Future<void> askPrice(String adId, Json ad) async {
  final ref = db.doc('priceRequests/${priceRequestId(adId, myUid)}');
  final c = Catalog.byId(ad['materialId'] as String);
  final b = db.batch()
    ..set(ref, {
      'adId': adId,
      'sellerId': ad['sellerId'],
      'buyerId': myUid,
      'parties': [myUid, ad['sellerId']],
      'buyerCompany': Me.company,
      'sellerCompany': ad['company'],
      'materialId': ad['materialId'],
      'status': 'asked',
      'askedAt': FieldValue.serverTimestamp(),
    });
  addNotification(b,
      to: ad['sellerId'] as String,
      type: 'price-request',
      text: '${Me.company} يطلب سعر ${c.name}. أرسل له سعرك',
      kind: 'priceRequest',
      target: ref.id);
  await b.commit();
}

/// The seller's private price for one buyer; only that buyer sees it.
Future<void> answerPrice(Doc req, int price) async {
  final r = req.data()!;
  final c = Catalog.byId(r['materialId'] as String);
  final b = db.batch()
    ..update(req.reference, {'price': price, 'status': 'answered', 'answeredAt': FieldValue.serverTimestamp()});
  addNotification(b,
      to: r['buyerId'] as String,
      type: 'price-reply',
      text: '${Me.company} أرسل لك سعر ${c.name}: ${perTon(price)}',
      kind: 'priceRequest',
      target: req.id);
  await b.commit();
}

/// Warns the seller once, a few hours before each live ad expires (in-app notification).
/// shortcut: runs when the seller opens the app; a scheduled Cloud Function (Blaze plan) would also
/// reach sellers who do not open it.
Future<void> remindExpiringAds() async {
  final ads = await myAdsQuery.get();
  final now = DateTime.now();
  final b = db.batch();
  var n = 0;
  for (final d in ads.docs) {
    final a = d.data();
    final end = expiryOf(a);
    if (!isLive(a, now) || end.difference(now) > expiryWarning) continue;
    if (a['remindedFor'] == end.millisecondsSinceEpoch) continue;
    b.update(d.reference, {'remindedFor': end.millisecondsSinceEpoch});
    addNotification(b,
        to: myUid,
        type: 'expiry',
        text: 'إعلان ${Catalog.byId(a['materialId'] as String).name} ينتهي خلال ${timeLeft(end).replaceFirst('باقي ', '')}. '
            'جدّده الآن ليبقى ظاهراً للمشترين',
        kind: 'myAds',
        target: d.id);
    n++;
  }
  if (n > 0) await b.commit();
}

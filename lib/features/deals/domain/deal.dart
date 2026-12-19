// Negotiations (deals) and the orders they turn into.

import 'package:feedtech/core/utils/validators.dart';
import 'package:feedtech/features/deals/domain/deal_rules.dart';

/// A negotiation between one buyer and one seller, started from a request or an ad.
class Deal {
  const Deal({
    required this.id,
    required this.buyerId,
    required this.sellerId,
    required this.buyerCompany,
    required this.sellerCompany,
    required this.materialId,
    required this.price,
    required this.qty,
    required this.deliveryDate,
    required this.status,
    required this.lastBy,
    required this.updatedAt,
    this.specs = '',
    this.payment = '',
    this.place = '',
    this.note = '',
    this.requestId,
    this.adId,
    this.orderId,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? updatedAt;
  final String id, buyerId, sellerId, buyerCompany, sellerCompany, materialId, specs, payment, place, note, lastBy;
  final String? requestId, adId, orderId;
  final int price, qty;
  final DateTime deliveryDate, updatedAt, createdAt;
  final DealStatus status;

  bool isBuyer(String uid) => buyerId == uid;
  String otherId(String uid) => uid == buyerId ? sellerId : buyerId;
  String otherCompany(String uid) => uid == buyerId ? sellerCompany : buyerCompany;

  /// Waiting for [uid] to answer the latest price.
  bool turnOf(String uid) => status == DealStatus.negotiating && lastBy != uid;
}

/// One step in a negotiation's history: the first offer, a counter, accept, decline or cancel.
class DealStep {
  const DealStep({required this.by, required this.kind, required this.price, required this.qty, required this.at, this.note = ''});
  final String by, kind, note;
  final int price, qty;
  final DateTime at;
}

/// The first offer that opens a negotiation (a seller quoting a request, or a buyer offering on an ad).
class DealInput {
  const DealInput({
    required this.buyerId,
    required this.sellerId,
    required this.buyerCompany,
    required this.sellerCompany,
    required this.materialId,
    required this.specs,
    required this.price,
    required this.qty,
    required this.deliveryDate,
    required this.payment,
    required this.place,
    this.note = '',
    this.requestId,
    this.adId,
  });
  final String buyerId, sellerId, buyerCompany, sellerCompany, materialId, specs, payment, place, note;
  final String? requestId, adId;
  final int price, qty;
  final DateTime deliveryDate;

  String? problem({DateTime? now}) =>
      (buyerId == sellerId ? 'لا يمكنك التفاوض مع نفسك' : null) ??
      Validate.price(price) ??
      Validate.tons(qty) ??
      Validate.deliveryDay(deliveryDate, now: now) ??
      Validate.chosen(payment, 'اختر طريقة السداد') ??
      Validate.text(note, max: Limits.notes);
}

class Order {
  const Order({
    required this.id,
    required this.negotiationId,
    required this.buyerId,
    required this.sellerId,
    required this.buyerCompany,
    required this.sellerCompany,
    required this.materialId,
    required this.qty,
    required this.price,
    required this.total,
    required this.payment,
    required this.deliveryDate,
    required this.place,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
    this.specs = '',
    this.confirmedAt,
  });
  final String id, negotiationId, buyerId, sellerId, buyerCompany, sellerCompany, materialId, specs, payment, place;
  final String status; // new | confirmed | delivered | cancelled
  final int qty, price, total;
  final DateTime deliveryDate, createdAt, updatedAt;
  final DateTime? confirmedAt; // orders confirmed before it was recorded have none

  bool isSeller(String uid) => sellerId == uid;
  String otherId(String uid) => uid == buyerId ? sellerId : buyerId;
  String otherCompany(String uid) => uid == buyerId ? sellerCompany : buyerCompany;
  bool get open => status == 'new' || status == 'confirmed';

  /// A short number both sides see on the order and can quote on the phone or WhatsApp ("K7Q2ZD").
  String get ref => (id.length > 6 ? id.substring(0, 6) : id).toUpperCase();
}

abstract class DealRepository {
  Stream<List<Deal>> watchMine();
  Stream<Deal?> watch(String id);
  Stream<List<DealStep>> watchSteps(String dealId);

  /// Opens a negotiation with its first offer. Returns its id.
  Future<String> start(DealInput input);

  /// Accept, decline, cancel or counter. Every step is added to the history; nothing is overwritten.
  Future<void> respond(Deal deal, DealAction action, {int? price, int? qty});

  /// The buyer turns an agreed negotiation into an order. Returns the order id.
  Future<String> placeOrder(Deal deal, {required String payment, required DateTime deliveryDate, required String place});

  Stream<List<Order>> watchOrders();
  Stream<Order?> watchOrder(String id);
  Future<void> moveOrder(Order order, String to);

  /// The other side's phone, once the seller has confirmed (null before that).
  Future<String?> contactOf(Order order, String uid);
}

// Seller ads and the private price requests on hidden-price ads.

import 'package:feedtech/core/utils/validators.dart';

/// An ad in the market. It shows for 24 hours after it is published, renewed or its price updated.
class Ad {
  const Ad({
    required this.id,
    required this.sellerId,
    required this.company,
    required this.materialId,
    required this.qty,
    required this.publishedAt,
    required this.expiresAt,
    this.sellerLogo,
    this.area = '',
    this.gov = '',
    this.origin,
    this.specs = '',
    this.packaging,
    this.delivers = false,
    this.minOrder = 0,
    this.price,
    this.payments = const [],
    this.deliveryDays = 0,
    this.photos = const [],
    this.notes = '',
    this.active = true,
    this.hidden = false,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? publishedAt;
  final String id, sellerId, company, materialId, area, gov, specs, notes;
  final String? sellerLogo, origin;
  final String? packaging; // bulk | bagged | delivered; null on ads older than the packaging choice
  final bool delivers, active; // delivers: older ads only
  final bool hidden; // FeedTech took it off the market after a report (App Store guideline 1.2)
  final int qty, minOrder, deliveryDays;
  final int? price; // null when the seller sends the price on request ("السعر عند الطلب")
  final List<String> payments, photos;
  final DateTime publishedAt, expiresAt; // publishedAt moves with every renewal, createdAt does not
  final DateTime createdAt;

  bool get hidePrice => price == null;
  bool isLiveAt(DateTime now) => active && expiresAt.isAfter(now);
}

/// What the seller typed in the ad form.
class AdInput {
  const AdInput({
    required this.materialId,
    required this.origin,
    required this.specs,
    required this.packaging,
    required this.qty,
    required this.minOrder,
    required this.price,
    required this.payments,
    required this.deliveryDays,
    required this.photos,
    required this.notes,
    required this.area,
    required this.gov,
  });
  final String materialId, specs, packaging, notes, area, gov;
  final String? origin;
  final int qty, minOrder, deliveryDays;
  final int? price; // null = hidden
  final List<String> payments, photos;

  /// The first thing that keeps this ad from being published, in words for the seller.
  String? problem() =>
      Validate.chosen(materialId, 'اختر المنتج') ??
      Validate.tons(qty) ??
      Validate.number(minOrder, empty: 'من فضلك أدخل أقل كمية للطلب', max: qty, unit: 'طن') ??
      (price == null ? null : Validate.price(price)) ??
      Validate.chosen(packaging, 'اختر التعبئة والتسليم') ??
      Validate.chosen(payments, 'اختر طريقة سداد واحدة على الأقل') ??
      (deliveryDays < 0 || deliveryDays > Limits.maxDeliveryDays ? 'مدة التوصيل غير مقبولة' : null) ??
      Validate.text(specs, max: Limits.specs) ??
      Validate.text(notes, max: Limits.notes) ??
      Validate.chosen(area, 'اختر مكان البضاعة') ??
      (photos.length > Limits.maxPhotos ? 'الحد ${Limits.maxPhotos} صور' : null);
}

/// A buyer asking for the price of a hidden-price ad; the seller answers that buyer alone.
class PriceRequest {
  const PriceRequest({
    required this.id,
    required this.adId,
    required this.sellerId,
    required this.buyerId,
    required this.buyerCompany,
    required this.sellerCompany,
    required this.materialId,
    required this.answered,
    required this.askedAt,
    this.price,
  });
  final String id, adId, sellerId, buyerId, buyerCompany, sellerCompany, materialId;
  final bool answered;
  final int? price;
  final DateTime askedAt;

  bool waitingFor(String uid) => sellerId == uid && !answered;
}

/// Where ads and price requests are read and saved.
abstract class AdRepository {
  /// Ads that have not expired, newest first (optionally one product, and at most [limit]).
  Stream<List<Ad>> watchLive({String? materialId, int? limit});
  Future<List<Ad>> liveNow({String? materialId});
  Stream<List<Ad>> watchBySeller(String sellerId);
  Stream<Ad?> watch(String id);

  /// Ads first published after [since], newest first.
  Stream<List<Ad>> watchSince(DateTime since);

  /// Publishes a new ad, or saves an edited one ([editId]); both start a fresh 24 hours. Returns the id.
  Future<String> publish(AdInput input, {String? editId});

  /// Publishes several new ads in one batch (from an Excel file): all of them or none.
  Future<void> publishMany(List<AdInput> inputs);

  /// Another 24 hours, optionally with a new price and quantity (a price update always renews).
  Future<void> renew(Ad ad, {int? price, int? qty});
  Future<void> delete(Ad ad);

  Stream<PriceRequest?> watchMyQuote(String adId);
  Stream<PriceRequest?> watchPriceRequest(String id);
  Stream<List<PriceRequest>> watchMyPriceRequests();
  Future<void> askPrice(Ad ad);
  Future<void> answerPrice(PriceRequest request, int price);
}

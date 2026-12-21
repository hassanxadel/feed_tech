// Buyer requests: what a factory or trader wants to buy, which sellers answer with offers.

import 'package:feedtech/core/utils/validators.dart';
import 'package:feedtech/features/market/domain/market_rules.dart';

class BuyRequest {
  const BuyRequest({
    required this.id,
    required this.buyerId,
    required this.company,
    required this.materialId,
    required this.qty,
    required this.budget,
    required this.deliveryDate,
    required this.payment,
    required this.createdAt,
    this.area = '',
    this.gov = '',
    this.origin,
    this.packaging,
    this.specs = '',
    this.notes = '',
    this.open = true,
    this.hidden = false,
  });
  final String id, buyerId, company, materialId, payment, area, gov, specs, notes;
  final String? origin, packaging; // null = any
  final int qty, budget;
  final DateTime deliveryDate, createdAt;
  final bool open;
  final bool hidden; // FeedTech took it down after a report (App Store guideline 1.2)

  Want get want => Want(
        materialId: materialId,
        qty: qty,
        budget: budget,
        origin: origin,
        packaging: packaging,
        deliveryDate: deliveryDate,
        payment: payment,
        area: area,
        gov: gov,
      );
}

/// What the buyer typed in the request form.
class RequestInput {
  const RequestInput({
    required this.materialId,
    required this.origin,
    required this.qty,
    required this.specs,
    required this.packaging,
    required this.budget,
    required this.deliveryDate,
    required this.payment,
    required this.notes,
    required this.area,
    required this.gov,
  });
  final String materialId, specs, payment, notes, area, gov;
  final String? origin, packaging;
  final int qty, budget;
  final DateTime deliveryDate;

  String? problem({DateTime? now}) =>
      Validate.chosen(materialId, 'اختر المنتج') ??
      Validate.tons(qty) ??
      Validate.price(budget) ??
      Validate.deliveryDay(deliveryDate, now: now) ??
      Validate.chosen(payment, 'اختر طريقة السداد') ??
      Validate.text(specs, max: Limits.specs) ??
      Validate.text(notes, max: Limits.notes) ??
      Validate.chosen(area, 'اختر مكان التسليم');
}

abstract class RequestRepository {
  Stream<List<BuyRequest>> watchOpen();
  Stream<List<BuyRequest>> watchMine();
  Stream<BuyRequest?> watch(String id);

  /// Requests published after [since], newest first.
  Stream<List<BuyRequest>> watchSince(DateTime since);

  /// Publishes the request. The sellers of that product are told (features/notifications/domain/reminders.dart).
  Future<String> publish(RequestInput input);
  Future<void> close(BuyRequest request);

  /// How many sellers offer this product (for "أرسلنا طلبك إلى 5 بائعين").
  Future<int> sellersOf(String materialId);
}

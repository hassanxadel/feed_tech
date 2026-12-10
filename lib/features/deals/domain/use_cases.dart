// Deal and order actions with their rules checked before anything is saved.

import 'package:feedtech/core/utils/validators.dart';
import 'package:feedtech/features/deals/domain/deal.dart';
import 'package:feedtech/features/deals/domain/deal_rules.dart';

class StartDeal {
  const StartDeal(this.deals);
  final DealRepository deals;
  Future<String> call(DealInput input) {
    check(input.problem());
    return deals.start(input);
  }
}

class RespondToDeal {
  const RespondToDeal(this.deals, this.uid);
  final DealRepository deals;
  final String uid;
  Future<void> call(Deal deal, DealAction action, {int? price, int? qty}) {
    if (nextStatus(deal.status, action, actorMadeLastOffer: deal.lastBy == uid) == null) {
      throw const ValidationError('لا يمكن تنفيذ هذا الآن. حالة التفاوض تغيّرت');
    }
    if (action == DealAction.counter) {
      check(Validate.price(price ?? deal.price));
      check(Validate.tons(qty ?? deal.qty));
    }
    return deals.respond(deal, action, price: price, qty: qty);
  }
}

class PlaceOrder {
  const PlaceOrder(this.deals, this.uid);
  final DealRepository deals;
  final String uid;
  Future<String> call(Deal deal, {required String payment, required DateTime deliveryDate, required String place}) {
    if (deal.status != DealStatus.agreed || deal.orderId != null || !deal.isBuyer(uid)) {
      throw const ValidationError('هذه الصفقة لا يمكن تحويلها إلى طلبية');
    }
    check(Validate.chosen(payment, 'اختر طريقة السداد') ??
        Validate.deliveryDay(deliveryDate) ??
        Validate.text(place, required: 'اكتب مكان التسليم', max: Limits.place));
    return deals.placeOrder(deal, payment: payment, deliveryDate: deliveryDate, place: place);
  }
}

class MoveOrder {
  const MoveOrder(this.deals, this.uid);
  final DealRepository deals;
  final String uid;
  Future<void> call(Order order, String to) {
    if (!orderMoves(order.status, isSeller: order.isSeller(uid)).contains(to)) {
      throw const ValidationError('لا يمكن تغيير الطلبية إلى هذه الحالة الآن');
    }
    return deals.moveOrder(order, to);
  }
}

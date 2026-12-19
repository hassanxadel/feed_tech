// Market actions with their rules checked before anything is saved.

import 'package:feedtech/core/utils/validators.dart';
import 'package:feedtech/features/market/domain/ad.dart';

class PublishAd {
  const PublishAd(this.ads);
  final AdRepository ads;
  Future<String> call(AdInput input, {String? editId}) {
    check(input.problem());
    return ads.publish(input, editId: editId);
  }
}

/// The ads of an Excel file: each must pass the same checks as the ad form.
class PublishAds {
  const PublishAds(this.ads);
  final AdRepository ads;
  Future<void> call(List<AdInput> inputs) {
    if (inputs.isEmpty) throw const ValidationError('لا توجد إعلانات صالحة للنشر');
    for (final i in inputs) {
      check(i.problem());
    }
    return ads.publishMany(inputs);
  }
}

class RenewAd {
  const RenewAd(this.ads);
  final AdRepository ads;
  Future<void> call(Ad ad, {int? price, int? qty}) {
    if (price != null) check(Validate.price(price));
    if (qty != null) check(Validate.tons(qty));
    return ads.renew(ad, price: price, qty: qty);
  }
}

class AnswerPrice {
  const AnswerPrice(this.ads);
  final AdRepository ads;
  Future<void> call(PriceRequest request, int price) {
    check(Validate.price(price));
    if (request.answered) throw const ValidationError('أرسلت السعر لهذا المشتري من قبل');
    return ads.answerPrice(request, price);
  }
}

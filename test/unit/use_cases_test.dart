import 'package:flutter_test/flutter_test.dart';

import 'package:feedtech/core/utils/validators.dart';
import 'package:feedtech/features/deals/domain/deal.dart';
import 'package:feedtech/features/deals/domain/deal_rules.dart';
import 'package:feedtech/features/deals/domain/use_cases.dart';
import 'package:feedtech/features/market/domain/ad.dart';
import 'package:feedtech/features/market/domain/use_cases.dart';
import 'package:feedtech/features/requests/domain/buy_request.dart';
import 'package:feedtech/features/requests/domain/use_cases.dart';

import '../support/fakes.dart';

Matcher rejects(String message) => throwsA(isA<ValidationError>().having((e) => e.message, 'message', message));

void main() {
  late FakeAds ads;
  late FakeRequests requests;
  late FakeDeals deals;
  setUp(() => (:ads, :requests, :deals, auth: _, profiles: _, otp: _, payments: _, reports: _) = useFakes());

  final soon = DateTime.now().add(const Duration(days: 3));

  AdInput adInput({int qty = 100, int minOrder = 10, int? price = 25000, List<String> payments = const ['cash'], List<String> photos = const []}) =>
      AdInput(
        materialId: 'yellow_corn',
        origin: 'أرجنتيني',
        specs: '',
        packaging: 'bulk',
        qty: qty,
        minOrder: minOrder,
        price: price,
        payments: payments,
        deliveryDays: 1,
        photos: photos,
        notes: '',
        area: 'السادات',
        gov: 'المنوفية',
      );

  group('PublishAd', () {
    test('TC-UNIT-051 saves a valid ad, also with a hidden price', () async {
      expect(await PublishAd(ads)(adInput()), 'ad1');
      expect(await PublishAd(ads)(adInput(price: null), editId: 'x'), 'x');
      expect(ads.published, hasLength(2));
    });
    test('TC-UNIT-052 blocks bad input before anything is saved', () {
      expect(() => PublishAd(ads)(adInput(qty: 0)), rejects('من فضلك أدخل الكمية بالطن'));
      expect(() => PublishAd(ads)(adInput(minOrder: 200)), throwsA(isA<ValidationError>()));
      expect(() => PublishAd(ads)(adInput(price: 5)), throwsA(isA<ValidationError>()));
      expect(() => PublishAd(ads)(adInput(payments: const [])), rejects('اختر طريقة سداد واحدة على الأقل'));
      expect(() => PublishAd(ads)(adInput(photos: List.filled(Limits.maxPhotos + 1, 'p'))), throwsA(isA<ValidationError>()));
      expect(ads.published, isEmpty);
    });
  });

  test('TC-UNIT-053 RenewAd checks a new price or quantity only when given', () async {
    final ad = testAd();
    await RenewAd(ads)(ad);
    await RenewAd(ads)(ad, price: 24000, qty: 50);
    expect(() => RenewAd(ads)(ad, price: 0), throwsA(isA<ValidationError>()));
    expect(ads.renewed.map((r) => (r.$2, r.$3)), [(null, null), (24000, 50)]);
  });

  test('TC-UNIT-054 AnswerPrice answers a price request once', () async {
    PriceRequest pr({bool answered = false}) => PriceRequest(
        id: 'p', adId: 'a', sellerId: 'seller', buyerId: 'buyer', buyerCompany: 'b', sellerCompany: 's',
        materialId: 'yellow_corn', answered: answered, askedAt: now);
    await AnswerPrice(ads)(pr(), 25000);
    expect(() => AnswerPrice(ads)(pr(answered: true), 25000), rejects('أرسلت السعر لهذا المشتري من قبل'));
    expect(() => AnswerPrice(ads)(pr(), 10), throwsA(isA<ValidationError>()));
    expect(ads.answered.single.$2, 25000);
  });

  group('PublishRequest', () {
    RequestInput input({DateTime? day, int budget = 25000}) => RequestInput(
        materialId: 'yellow_corn', origin: null, qty: 70, specs: '', packaging: 'bulk', budget: budget,
        deliveryDate: day ?? soon, payment: 'transfer', notes: '', area: 'السادات', gov: 'المنوفية');

    test('TC-UNIT-055 returns the id and how many sellers were told', () async {
      expect(await PublishRequest(requests)(input()), ('req1', 3));
    });
    test('TC-UNIT-056 still succeeds when counting sellers fails', () async {
      requests.sellersFail = true;
      expect(await PublishRequest(requests)(input()), ('req1', 0));
    });
    test('TC-UNIT-057 a delivery day in the past is refused', () {
      expect(() => PublishRequest(requests)(input(day: DateTime(2020))), throwsA(isA<ValidationError>()));
      expect(requests.published, isEmpty);
    });
  });

  group('deals', () {
    DealInput dealInput({String buyer = 'buyer', int price = 25000}) => DealInput(
        buyerId: buyer, sellerId: 'seller', buyerCompany: 'b', sellerCompany: 's', materialId: 'yellow_corn',
        specs: '', price: price, qty: 50, deliveryDate: soon, payment: 'cash', place: 'السادات');

    test('TC-UNIT-058 StartDeal refuses a deal with yourself', () async {
      expect(await StartDeal(deals)(dealInput()), 'deal1');
      expect(() => StartDeal(deals)(dealInput(buyer: 'seller')), rejects('لا يمكنك التفاوض مع نفسك'));
    });

    test('TC-UNIT-059 only the side that received the last price may answer it', () async {
      final d = testDeal(lastBy: 'seller');
      await RespondToDeal(deals, 'buyer')(d, DealAction.accept);
      expect(() => RespondToDeal(deals, 'seller')(d, DealAction.accept), throwsA(isA<ValidationError>()));
      await RespondToDeal(deals, 'seller')(d, DealAction.cancel); // either side may walk away
      expect(() => RespondToDeal(deals, 'buyer')(testDeal(status: DealStatus.agreed), DealAction.decline),
          throwsA(isA<ValidationError>()));
      expect(() => RespondToDeal(deals, 'buyer')(d, DealAction.counter, price: 1), throwsA(isA<ValidationError>()));
      expect(deals.responses.map((r) => r.$2), [DealAction.accept, DealAction.cancel]);
    });

    test('TC-UNIT-060 PlaceOrder: the buyer of an agreed deal, once', () async {
      final agreed = testDeal(status: DealStatus.agreed);
      expect(await PlaceOrder(deals, 'buyer')(agreed, payment: 'cash', deliveryDate: soon, place: 'السادات'), 'order1');
      expect(() => PlaceOrder(deals, 'seller')(agreed, payment: 'cash', deliveryDate: soon, place: 'x'),
          throwsA(isA<ValidationError>()));
      expect(() => PlaceOrder(deals, 'buyer')(testDeal(status: DealStatus.agreed, orderId: 'o'),
          payment: 'cash', deliveryDate: soon, place: 'x'), throwsA(isA<ValidationError>()));
      expect(() => PlaceOrder(deals, 'buyer')(agreed, payment: 'cash', deliveryDate: soon, place: '  '),
          rejects('اكتب مكان التسليم'));
    });

    test('TC-UNIT-061 MoveOrder follows the order steps', () async {
      Order order(String status) => Order(
          id: 'o', negotiationId: 'd', buyerId: 'buyer', sellerId: 'seller', buyerCompany: 'b', sellerCompany: 's',
          materialId: 'yellow_corn', qty: 50, price: 25000, total: 1250000, payment: 'cash', deliveryDate: soon,
          place: 'x', status: status, createdAt: now, updatedAt: now);
      await MoveOrder(deals, 'seller')(order('new'), 'confirmed');
      expect(() => MoveOrder(deals, 'buyer')(order('new'), 'confirmed'), throwsA(isA<ValidationError>()));
      expect(() => MoveOrder(deals, 'seller')(order('delivered'), 'cancelled'), throwsA(isA<ValidationError>()));
      expect(deals.moves.single.$2, 'confirmed');
    });
  });

  test('TC-UNIT-105 ads from Excel are published all together, only when every one passes the ad form checks', () async {
    expect(() => PublishAds(ads)([]), rejects('لا توجد إعلانات صالحة للنشر'));
    expect(() => PublishAds(ads)([adInput(), adInput(qty: 0)]), throwsA(isA<ValidationError>()));
    expect(ads.published, isEmpty);
    await PublishAds(ads)([adInput(), adInput(price: null)]);
    expect([for (final a in ads.published) a.price], [25000, null]);
  });
}

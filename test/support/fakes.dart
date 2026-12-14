// In-memory stand-ins for the repositories, so use cases and screens run without Firebase.
// Members a test does not use throw (noSuchMethod), which makes an unexpected call fail loudly.

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'package:feedtech/app/di.dart';
import 'package:feedtech/core/theme/app_theme.dart';
import 'package:feedtech/features/catalog/domain/product.dart';
import 'package:feedtech/features/deals/domain/deal.dart';
import 'package:feedtech/features/deals/domain/deal_rules.dart';
import 'package:feedtech/features/market/domain/ad.dart';
import 'package:feedtech/features/market/domain/ad_search.dart';
import 'package:feedtech/features/market/domain/market_rules.dart';
import 'package:feedtech/features/home/domain/promo_banner.dart';
import 'package:feedtech/features/notifications/domain/app_notification.dart';
import 'package:feedtech/features/prices/domain/prices.dart';
import 'package:feedtech/features/profile/domain/account.dart';
import 'package:feedtech/features/profile/domain/business.dart';
import 'package:feedtech/features/requests/domain/buy_request.dart';

class FakeAds implements AdRepository {
  final published = <AdInput>[];
  final renewed = <(Ad, int?, int?)>[];
  final answered = <(PriceRequest, int)>[];
  var live = <Ad>[];
  bool offline = false;
  Duration delay = Duration.zero; // a slow connection

  @override
  Future<String> publish(AdInput input, {String? editId}) async {
    published.add(input);
    return editId ?? 'ad${published.length}';
  }

  @override
  Future<void> renew(Ad ad, {int? price, int? qty}) async => renewed.add((ad, price, qty));

  @override
  Future<void> answerPrice(PriceRequest request, int price) async => answered.add((request, price));

  @override
  Future<List<Ad>> liveNow({String? materialId}) async {
    if (delay > Duration.zero) await Future<void>.delayed(delay);
    if (offline) throw StateError('offline');
    return [for (final a in live) if (materialId == null || a.materialId == materialId) a];
  }

  @override
  Stream<List<Ad>> watchLive({String? materialId, int? limit}) =>
      offline ? Stream.error(StateError('offline')) : Stream.fromFuture(liveNow(materialId: materialId));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeRequests implements RequestRepository {
  final published = <RequestInput>[];
  int sellers = 3;
  bool sellersFail = false;

  @override
  Future<String> publish(RequestInput input) async {
    published.add(input);
    return 'req${published.length}';
  }

  @override
  Future<int> sellersOf(String materialId) async => sellersFail ? throw StateError('offline') : sellers;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeDeals implements DealRepository {
  final started = <DealInput>[];
  final responses = <(Deal, DealAction)>[];
  final orders = <Deal>[];
  final moves = <(Order, String)>[];

  @override
  Future<String> start(DealInput input) async {
    started.add(input);
    return 'deal${started.length}';
  }

  @override
  Future<void> respond(Deal deal, DealAction action, {int? price, int? qty}) async => responses.add((deal, action));

  @override
  Future<String> placeOrder(Deal deal, {required String payment, required DateTime deliveryDate, required String place}) async {
    orders.add(deal);
    return 'order${orders.length}';
  }

  @override
  Future<void> moveOrder(Order order, String to) async => moves.add((order, to));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeAuth implements AuthRepository {
  final signIns = <(String, String)>[], accounts = <(String, String)>[], resets = <(String, String)>[];
  final codes = <(String, String)>[], verified = <(String, String, String)>[], passwords = <String>[];
  AuthFailure? failWith;

  /// Fails only [verifyCode] (a wrong or expired code), leaving the other steps working.
  AuthFailure? codeFails;

  @override
  Future<void> sendCode(String e164, String purpose) async {
    if (failWith != null) throw failWith!;
    codes.add((e164, purpose));
  }

  @override
  Future<String> verifyCode(String e164, String code, String purpose) async {
    if (codeFails != null) throw codeFails!;
    verified.add((e164, code, purpose));
    return 'token-$purpose';
  }

  @override
  Future<void> createAccount(String otpToken, String password) async {
    if (failWith != null) throw failWith!;
    accounts.add((otpToken, password));
  }

  @override
  Future<void> createAccountDirect(String e164, String password) async => accounts.add((e164, password));

  @override
  Future<void> resetPassword(String otpToken, String password) async => resets.add((otpToken, password));

  @override
  Future<void> changePassword(String password) async => passwords.add(password);

  @override
  Future<void> signIn(String e164, String password) async {
    if (failWith != null) throw failWith!;
    signIns.add((e164, password));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeSearches implements SearchRepository {
  AdFilters? last;
  @override
  Future<AdFilters?> lastSearch() async => last;
  @override
  Future<void> rememberLast(AdFilters filters) async => last = filters;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakePush implements PushService {
  @override
  Future<bool> allowed() async => true;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeProfiles implements ProfileRepository {
  final created = <BusinessInput>[];
  final submitted = <(String, String, List<PaperPage>)>[];
  Review? review;
  PaperReview? papers;

  @override
  Future<void> create(BusinessInput input) async => created.add(input);
  @override
  Future<void> submitPapers(String taxNumber, String registerNumber, List<PaperPage> pages) async =>
      submitted.add((taxNumber, registerNumber, pages));
  @override
  Stream<Review?> watchReview() => Stream.value(review);
  @override
  Stream<PaperReview?> watchPapers() => Stream.value(papers);
  Account? account = const Account(AccountStatus.active);
  @override
  Stream<Account?> watchAccount(String uid) => Stream.value(account);
  Plan plan0 = const Plan(
      name: 'اشتراك فيد تك الشهري',
      price: 1800,
      features: ['نشر إعلانات بلا حدود', 'التفاوض والطلبيات'],
      instapayUrl: 'https://ipn.eg/S/hassanxadel48/instapay/7omJnS',
      instapayHandle: 'hassanxadel48@instapay');
  @override
  Future<Plan> plan() async => plan0;
  int claims = 0, welcomes = 0;
  @override
  Future<void> claimPaid() async => claims++;
  @override
  Future<void> askWelcome() async => welcomes++;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class Unused implements CatalogRepository, NotificationRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Installs fakes as the app's dependencies and returns them for the test to inspect.
({FakeAds ads, FakeRequests requests, FakeDeals deals, FakeAuth auth, FakeProfiles profiles}) useFakes() {
  final f = (ads: FakeAds(), requests: FakeRequests(), deals: FakeDeals(), auth: FakeAuth(), profiles: FakeProfiles());
  final unused = Unused();
  deps = Deps(
    auth: f.auth,
    profiles: f.profiles,
    catalog: unused,
    ads: f.ads,
    searches: FakeSearches(),
    requests: f.requests,
    deals: f.deals,
    notifications: unused,
    push: FakePush(),
    prices: FakePrices(),
    banners: _NoBanners(),
  );
  Catalog.all = const [
    Commodity('yellow_corn', 'ذرة صفراء', icon: 'corn', origins: ['أرجنتيني', 'برازيلي']),
    Commodity('soy_46', 'كسب صويا 46%', icon: 'soy', origins: ['محلي']),
  ];
  return f;
}

class FakePrices implements PriceRepository {
  var days = <String, Map<String, int>>{};
  @override
  Stream<Map<String, Map<String, int>>> watchDays() => Stream.value(days);
  @override
  void saveToday(Map<String, Stats> today) {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _NoBanners implements BannerRepository {
  @override
  Stream<List<PromoBanner>> watch() => const Stream.empty();
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A screen inside the app's Arabic, right-to-left frame, with its theme.
Widget inApp(Widget screen) => MaterialApp(
      theme: buildTheme(),
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: screen,
    );

final now = DateTime(2026, 11, 27, 10);

Ad testAd({
  String id = 'a',
  String sellerId = 'seller',
  String company = 'المتحدة للحبوب',
  String materialId = 'yellow_corn',
  int? price = 25000,
  int qty = 200,
  int minOrder = 10,
  int days = 1,
  String? origin = 'أرجنتيني',
  String? packaging = 'bulk',
  Duration age = const Duration(hours: 3),
  List<String> payments = const ['cash', 'transfer'],
  String area = 'السادات',
  String gov = 'المنوفية',
  bool active = true,
  DateTime? at, // the moment [age] counts back from; screens look at the real clock: DateTime.now()
}) {
  final published = (at ?? now).subtract(age);
  return Ad(
    id: id,
    sellerId: sellerId,
    company: company,
    materialId: materialId,
    qty: qty,
    minOrder: minOrder,
    price: price,
    deliveryDays: days,
    origin: origin,
    packaging: packaging,
    payments: payments,
    area: area,
    gov: gov,
    active: active,
    publishedAt: published,
    expiresAt: published.add(const Duration(hours: 24)),
  );
}

Deal testDeal({
  String lastBy = 'seller',
  DealStatus status = DealStatus.negotiating,
  String? orderId,
}) =>
    Deal(
      id: 'd',
      buyerId: 'buyer',
      sellerId: 'seller',
      buyerCompany: 'مصنع النور',
      sellerCompany: 'المتحدة',
      materialId: 'yellow_corn',
      price: 25000,
      qty: 50,
      deliveryDate: DateTime.now().add(const Duration(days: 3)),
      status: status,
      lastBy: lastBy,
      updatedAt: now,
      orderId: orderId,
    );

/// Lets a stream-driven widget settle without waiting on endless animations.
Future<void> settle(dynamic tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

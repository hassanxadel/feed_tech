// In-memory stand-ins for the repositories, so use cases and screens run without Firebase.
// Members a test does not use throw (noSuchMethod), which makes an unexpected call fail loudly.

import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

import 'package:feedtech/app/di.dart';
import 'package:feedtech/features/auth/presentation/auth_screens.dart' show forgetSwitches;
import 'package:feedtech/core/data/save_file.dart';
import 'package:feedtech/core/env/app_env.dart';
import 'package:feedtech/features/moderation/domain/moderation.dart';
import 'package:feedtech/features/auth/data/manual_otp_service.dart' show maxTries;
import 'package:feedtech/features/auth/domain/otp.dart';
import 'package:feedtech/core/theme/app_theme.dart';
import 'package:feedtech/core/widgets/keyboard.dart';
import 'package:feedtech/features/catalog/domain/product.dart';
import 'package:feedtech/features/deals/domain/deal.dart';
import 'package:feedtech/features/deals/domain/deal_rules.dart';
import 'package:feedtech/features/deals/domain/payment.dart';
import 'package:feedtech/features/market/domain/ad.dart';
import 'package:feedtech/features/market/domain/ad_search.dart';
import 'package:feedtech/features/market/domain/market_rules.dart';
import 'package:feedtech/features/home/domain/promo_banner.dart';
import 'package:feedtech/features/notifications/domain/app_notification.dart';
import 'package:feedtech/features/notifications/domain/reminders.dart';
import 'package:feedtech/features/prices/domain/prices.dart';
import 'package:feedtech/features/profile/domain/account.dart';
import 'package:feedtech/features/profile/domain/business.dart';
import 'package:feedtech/features/profile/presentation/activation.dart';
import 'package:feedtech/features/reports/domain/report.dart';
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
  Future<void> publishMany(List<AdInput> inputs) async {
    if (offline) throw StateError('offline');
    published.addAll(inputs);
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
  Stream<List<PriceRequest>> watchMyPriceRequests() => Stream.value(const []);

  /// The page size of each watchLive(), in order: a pull-to-refresh starts again at the first page.
  final watched = <int?>[];
  @override
  Stream<List<Ad>> watchLive({String? materialId, int? limit}) {
    watched.add(limit);
    return offline ? Stream.error(StateError('offline')) : Stream.fromFuture(liveNow(materialId: materialId));
  }

  @override
  Stream<Ad?> watch(String id) => Stream.value(live.where((a) => a.id == id).firstOrNull);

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
  Stream<List<BuyRequest>> watchMine() => Stream.value(const []);
  @override
  Stream<List<BuyRequest>> watchOpen() => Stream.value(const []);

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

  /// The deals on screen; none unless a test adds them. [listens]: how often they were read (a pull reads again).
  var mine = <Deal>[];
  var listens = 0;
  @override
  Stream<List<Deal>> watchMine() => again(() => mine, () => listens++);

  @override
  Stream<List<Order>> watchOrders() => Stream.value(const []);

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

  // Sign in with Google or Apple: [phone] is empty for such an account without a password, [proved] its proved
  // phone. [switchedOn] plays config/auth: none by default, so the other screens' tests see no extra buttons.
  @override
  String phone = '', displayName = '';
  String? proved;
  @override
  List<String> methods = ['password'];
  Set<String> switchedOn = {};
  int signOuts = 0;
  final signedInWith = <String>[], links = <String>[];
  final added = <(String, String)>[], moved = <(String, String, String)>[], unlinked = <String>[];

  @override
  Future<Set<String>> providers() async => switchedOn;

  @override
  Future<void> signInWith(String provider) async {
    if (failWith != null) throw failWith!;
    signedInWith.add(provider);
  }

  @override
  Stream<String?> watchProvedPhone(String uid) => Stream.value(proved);

  @override
  Future<void> addPassword(String e164, String password) async {
    added.add((e164, password));
    methods = [...methods, 'password'];
  }

  @override
  Future<void> link(String provider) async {
    links.add(provider);
    methods = [...methods, provider];
  }

  @override
  Future<void> unlink(String method) async {
    unlinked.add(method);
    methods = [...methods]..remove(method);
  }

  @override
  Future<void> moveTo(String provider, String e164, String password) async {
    if (failWith != null) throw failWith!;
    moved.add((provider, e164, password));
  }

  @override
  Future<void> signOut() async => signOuts++;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Codes sent by hand (ManualOtpService) without Firebase: [statuses] plays the request's live status, as staff
/// make the code and send it; [code] is the one they sent.
class FakeManualOtp implements OtpService {
  final requests = <String>[], tries = <String>[], accounts = <(String, String, String)>[];
  final statuses = StreamController<String>.broadcast();
  String code = '482913';
  AuthFailure? requestFails;

  @override
  Duration get validity => const Duration(minutes: 30);
  @override
  Duration get resendAfter => const Duration(minutes: 2);
  @override
  bool get manual => true;

  @override
  Future<String> request(String e164, String purpose) async {
    if (requestFails != null) throw requestFails!;
    requests.add(e164);
    return 'req${requests.length}';
  }

  @override
  Stream<String> status(String request) => statuses.stream;

  @override
  Future<String> verify(String request, String e164, String code, String purpose) async {
    tries.add(code);
    if (tries.length > maxTries) throw const AuthFailure('too-many-attempts');
    if (code != this.code) throw AuthFailure('wrong-code', {'attemptsLeft': maxTries - tries.length});
    return request;
  }

  @override
  Future<void> createAccount(String e164, String proof, String password) async => accounts.add((e164, proof, password));

  @override
  Future<void> resetPassword(String e164, String proof, String password) => throw const AuthFailure('manual-reset');
}

/// Stands in for the phone: records what the app tried to open and says which links something can open.
class FakeLauncher extends UrlLauncherPlatform {
  FakeLauncher({this.opens = _all});
  static bool _all(String _) => true;
  final bool Function(String url) opens;
  final tried = <String>[];

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> canLaunch(String url) async => opens(url);

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    tried.add(url);
    return opens(url);
  }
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

/// This device's push notifications since useFakes().
late FakePush push;

class FakePush implements PushService {
  /// What this device says, and what it says after the user answers the phone's question.
  var now = PushStatus.on, answer = PushStatus.on;
  bool broken = false; // allowed, but Firebase gave no token
  @override
  Future<PushStatus> status() async => now;
  @override
  Future<PushStatus> enable() async => broken ? throw StateError('no token') : now = answer;
  @override
  Future<void> forget() async {}
  @override
  Future<void> start({required void Function(String kind, String target, String id) onOpen}) async {}
  @override
  void stop() {}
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
  /// Later answers from the server, such as staff activating the account while the app is open.
  final accountChanges = StreamController<Account?>.broadcast();
  @override
  Stream<Account?> watchAccount(String uid) async* {
    yield account;
    yield* accountChanges.stream;
  }

  Business? business; // the signed-in business, for ProfileGate
  @override
  Stream<Business?> watch(String uid) => Stream.value(business);
  @override
  Future<Set<String>> verifiedIds() async => {};
  @override
  bool get deleting => false;
  Plan plan0 = const Plan(supportPhone: '+201000000777');
  @override
  Future<Plan> plan() async => plan0;
  int requests = 0, welcomes = 0;
  final deleted = <String>[]; // the password each deletion was confirmed with
  @override
  Future<void> deleteAccount(String password) async => deleted.add(password);
  @override
  Future<void> requestActivation() async => requests++;
  @override
  Future<void> askWelcome() async => welcomes++;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Payment records kept in memory, by order id; [saved] lists every save.
class FakePayments implements PaymentRepository {
  final records = <String, PaymentRecord>{};
  final saved = <(Order, PaymentRecord)>[];
  late final _changes = StreamController<void>.broadcast();

  @override
  Stream<PaymentRecord?> watch(String orderId) async* {
    yield records[orderId];
    await for (final _ in _changes.stream) {
      yield records[orderId];
    }
  }

  @override
  Future<void> save(Order order, PaymentRecord record) async {
    saved.add((order, record));
    records[order.id] = record;
    _changes.add(null);
  }

  @override
  Future<List<PaymentRecord>> mine({DateTime? from, DateTime? to}) async => records.values.toList();
}

/// A report repository that answers with [data] (or fails when [fail]).
class FakeReports implements ReportRepository {
  ReportData? data;
  var orders = <ReportOrder>[];
  bool fail = false;
  final asked = <ReportPeriod>[];

  @override
  Future<ReportData> load(ReportPeriod p, {bool full = true, void Function(double)? progress}) async {
    asked.add(p);
    if (fail) throw StateError('offline');
    progress?.call(1);
    return data ?? ReportData(business: 'مصنع الأمل', period: p, at: DateTime(2026, 12, 1, 9));
  }

  @override
  Future<List<ReportOrder>> allOrders() async => fail ? throw StateError('offline') : orders;
}

/// A one-answer stream that can be listened to again, as Firestore's can (pull-to-refresh listens again): each
/// listen reads [read] anew, after [counted].
Stream<T> again<T>(T Function() read, void Function() counted) => Stream.multi((c) {
      counted();
      c
        ..add(read())
        ..close();
    }, isBroadcast: true);

/// The business's notifications; none unless a test adds them. [listens]: how often they were read.
class FakeNotifications implements NotificationRepository {
  var mine = <AppNotification>[];
  var listens = 0;
  @override
  Stream<List<AppNotification>> watchMine() => again(() => mine, () => listens++);
  @override
  Stream<Set<String>> watchMuted() => Stream.value(const {'prices'});
  final muted = <(String, bool)>[];
  @override
  Future<void> setMuted(String topic, bool off) async => muted.add((topic, off));
  final reminders = <Reminder>[];
  @override
  Future<void> remind(Reminder r) async => reminders.add(r);
  final profile = <Reminder?>[]; // each setProfileReminder, null for "removed"
  @override
  Future<void> setProfileReminder(Reminder? r) async => profile.add(r);
  @override
  Stream<bool> watchAppNotifies() => Stream.value(false);
  @override
  Future<void> markRead(String id) async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class Unused implements CatalogRepository, NotificationRepository {
  @override
  Future<void> load() async {} // Catalog.all is set by useFakes
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Reports sent and businesses blocked since useFakes().
class FakeModeration implements ModerationRepository {
  final sent = <(ReportTarget, String, String, ReportReason, String)>[];
  final _blocked = StreamController<Map<String, String>>.broadcast();
  final blocked = <String, String>{};

  @override
  Future<bool> report(
      {required ReportTarget type, required String target, required String owner, required ReportReason reason, String note = ''}) async {
    if (sent.any((r) => r.$1 == type && r.$2 == target)) return false;
    sent.add((type, target, owner, reason, note));
    return true;
  }

  @override
  Stream<Map<String, String>> watchBlocked(String me) => _blocked.stream;

  @override
  Future<void> block(String uid, String company) async {
    blocked[uid] = company;
    Blocked.ids.value = {...blocked};
    _blocked.add({...blocked});
  }

  @override
  Future<void> unblock(String uid) async {
    blocked.remove(uid);
    Blocked.ids.value = {...blocked};
    _blocked.add({...blocked});
  }
}

FakeModeration moderation = FakeModeration();

/// The notifications on screen since useFakes().
FakeNotifications notifications = FakeNotifications();

/// Files the app shared or downloaded since useFakes(): name and bytes.
final savedFiles = <(String, Uint8List)>[];

/// Installs fakes as the app's dependencies and returns them for the test to inspect. Codes are sent by hand
/// (AppEnv.otpProvider manual, the default) unless a test switches to the backend's.
({
  FakeAds ads,
  FakeRequests requests,
  FakeDeals deals,
  FakeAuth auth,
  FakeProfiles profiles,
  FakeManualOtp otp,
  FakePayments payments,
  FakeReports reports,
}) useFakes() {
  final f = (
    ads: FakeAds(),
    requests: FakeRequests(),
    deals: FakeDeals(),
    auth: FakeAuth(),
    profiles: FakeProfiles(),
    otp: FakeManualOtp(),
    payments: FakePayments(),
    reports: FakeReports(),
  );
  final unused = Unused();
  banners = const [];
  AppEnv.otpProvider = OtpProvider.manual;
  forgetSwitches(); // config/auth is read again, from this test's FakeAuth
  savedFiles.clear();
  saveFile = (name, bytes, _) async => savedFiles.add((name, bytes));
  deps = Deps(
    manualOtp: f.otp,
    auth: f.auth,
    profiles: f.profiles,
    catalog: unused,
    ads: f.ads,
    searches: FakeSearches(),
    requests: f.requests,
    deals: f.deals,
    notifications: notifications = FakeNotifications(),
    push: push = FakePush(),
    prices: FakePrices(),
    banners: _TestBanners(),
    payments: f.payments,
    reports: f.reports,
    moderation: moderation = FakeModeration(),
  );
  Blocked.clear();
  Membership.access.value = Access.home; // an activated account, unless a test says otherwise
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

/// The home banners; none unless a test adds them.
var banners = const <PromoBanner>[];

class _TestBanners implements BannerRepository {
  @override
  Stream<List<PromoBanner>> watch() => Stream.value(banners);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A screen inside the app's Arabic, right-to-left frame, with its theme and its keyboard bar.
Widget inApp(Widget screen) => MaterialApp(
      theme: buildTheme(),
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (_, child) => KeyboardFrame(child: child!),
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
  bool hidden = false,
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
    hidden: hidden,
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

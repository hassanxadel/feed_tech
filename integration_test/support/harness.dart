// What every integration test shares: the real app on the local Firebase emulators, test users and data
// made per test (and deleted after it), a stand-in for the phone's photo picker, and helpers that find
// widgets by their keys and wait for conditions (never for a fixed time).

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:integration_test/common.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:test_api/src/backend/invoker.dart'; // ignore: implementation_imports, the only way to a test's outcome

import 'package:feedtech/app/di.dart';
import 'package:feedtech/core/data/drafts.dart';
import 'package:feedtech/core/utils/validators.dart';
import 'package:feedtech/core/widgets/step_flow.dart';
import 'package:feedtech/core/widgets/feedback.dart';
import 'package:feedtech/features/auth/data/manual_otp_service.dart';
import 'package:feedtech/features/notifications/domain/app_notification.dart' show PushStatus;
import 'package:feedtech/features/profile/data/firebase_profile_repository.dart';
import 'package:feedtech/features/profile/domain/business.dart';
import 'package:feedtech/firebase_options.dart';
import 'package:feedtech/main.dart';

import 'emulators.dart';

/// Every test account the tests create uses this password (emulator only; the accounts are deleted after each test).
const testPassword = 'feed1234';

/// On the emulators the WhatsApp code is always this one (see EmulatorBackend).
const emuCode = '123456';

late Emu emu;
final _rand = math.Random();
final _created = <String>{};
var _failed = false;

/// Call first in main(): results and failures of every kind of test reach run_tests from the phone.
void setUpDevice() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final results = binding.results;
  _watchFailures();
  // Flutter's test keyboard, as on a computer. The phone's own does not know what a test typed, and now and then
  // writes a field's old text back over it.
  setUp(binding.testTextInput.register);
  tearDown(() async {
    await _leaveScreenUp();
    // Flutter reports only the bodies of widget tests to Android; this adds plain tests and failed clean-ups.
    final test = Invoker.current!.liveTest;
    final name = test.test.name.replaceFirst(RegExp('^.*?(?=TC-)'), ''); // without its groups
    if (test.errors.isNotEmpty && results[name] is! Failure) results[name] = Failure(name, test.errors.join('\n'));
    results[name] ??= 'success';
  });
}

/// Call first in the group of workflow tests: the real app on the Firebase emulators.
void setUpHarness() {
  setUpAll(_startFirebase);
  setUp(() async {
    _created.clear();
    await FirebaseAuth.instance.signOut();
    await (await SharedPreferences.getInstance()).clear(); // drafts and "last search" from earlier tests
    ImagePickerPlatform.instance = FakePhotoPicker();
  });
  tearDown(() async {
    await _leaveScreenUp();
    await FirebaseAuth.instance.signOut();
    await emu.deleteUsers(_created);
  });
}

/// A failed test leaves its screen up for a moment, so run_tests can take a screenshot (adb screencap).
Future<void> _leaveScreenUp() async {
  if (_failed) await Future<void>.delayed(const Duration(seconds: 5));
  _failed = false;
}

/// Marks a failed test in the phone's log (FEEDTECH_TEST_FAILED), which run_tests watches for.
void _watchFailures() {
  final report = reportTestException;
  reportTestException = (details, description) {
    _failed = true;
    debugPrint('FEEDTECH_TEST_FAILED: $description');
    debugPrint('FEEDTECH_SCREEN: ${_screenText().join(' | ')}');
    report(details, description);
  };
}

/// The words on screen when a test fails, so the log says what the user would have seen.
List<String> _screenText() {
  final out = <String>[];
  for (final e in find.byType(RichText).evaluate()) {
    final t = (e.widget as RichText).text.toPlainText().trim();
    if (t.isNotEmpty && out.length < 60) out.add(t.replaceAll(RegExp(r'\s+'), ' '));
  }
  return out;
}

var _firebase = false;

Future<void> _startFirebase() async {
  if (_firebase) return;
  _firebase = true;
  final options = DefaultFirebaseOptions.currentPlatform;
  await Firebase.initializeApp(options: options);
  // 127.0.0.1 on the phone is this computer's emulators through `adb reverse`, on real phones and emulators.
  await FirebaseAuth.instance.useAuthEmulator(emulatorHost, authPort, automaticHostMapping: false);
  FirebaseFirestore.instance.useFirestoreEmulator(emulatorHost, firestorePort, automaticHostMapping: false);
  await FirebaseStorage.instance.useStorageEmulator(emulatorHost, storagePort, automaticHostMapping: false);
  if (!kIsWeb) await FirebaseCrashlytics.instance.setCrashlyticsCollectionEnabled(false); // no test crashes in reports
  emu = Emu(options.projectId, options.storageBucket ?? '${options.projectId}.appspot.com');
  if (!await emu.reachable()) {
    throw StateError('The Firebase emulators are not reachable on $emulatorHost. Start them and run '
        '`adb reverse tcp:$firestorePort tcp:$firestorePort` (and for $authPort, $storagePort), or use test_automation/run_tests.');
  }
  if (await emu.get('materials/yellow_corn') == null) {
    throw StateError('The emulators have no catalogue. Use test_automation/run_tests, or run `node tool/seed.mjs --emulator`.');
  }
  final d = Deps.firebase();
  deps = Deps(
    auth: EmulatorBackend(),
    manualOtp: ManualOtpService(),
    profiles: _NoWelcome(),
    catalog: d.catalog,
    ads: d.ads,
    searches: d.searches,
    requests: d.requests,
    deals: d.deals,
    notifications: d.notifications,
    push: d.push,
    prices: d.prices,
    banners: d.banners,
    payments: d.payments,
    reports: d.reports,
    moderation: d.moderation,
  );
}

/// One test = one `testWidgets`, named with its test-case id from docs/TEST_CASES.md.
void flow(String id, String title, Future<void> Function(WidgetTester tester) body) =>
    testWidgets('$id $title', body, timeout: const Timeout(Duration(minutes: 5)));

// ── Test users and data ──────────────────────────────────────────────────────

class TestUser {
  TestUser(this.uid, this.phone, this.company, this.area, this.gov, [this.password = testPassword]);
  final String uid, phone, company, area, gov, password;
  String get e164 => toE164(phone)!;
}

/// A short tag that makes names unique to this run (so searches find only this test's data).
final runTag = 'qa${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}';

/// A word no other test uses, for company names a test searches for.
String uniqueTag() => 'qa${_rand.nextInt(1 << 30).toRadixString(36)}';

/// A random Egyptian mobile number nobody else uses: 010/011/012/015 + 8 digits.
String randomMobile() => '01${['0', '1', '2', '5'][_rand.nextInt(4)]}${_rand.nextInt(100000000).toString().padLeft(8, '0')}';

/// Remembers a user made during the test (also through the app's own sign-up) so it is deleted afterwards.
void track(String uid) => _created.add(uid);

/// What backend/ does for the app (it has its own tests, backend/test/): on the emulators the WhatsApp code is
/// always [emuCode], and the account gets the phoneVerified claim and a pending account record, as the backend gives.
class EmulatorBackend extends FirebaseAuthRepository {
  final sent = <(String, String)>[];
  @override
  Future<void> sendCode(String e164, String purpose) async => sent.add((e164, purpose));
  @override
  Future<String> verifyCode(String e164, String code, String purpose) async =>
      code == emuCode ? '$purpose:$e164' : throw const AuthFailure('wrong-code', {'attemptsLeft': 4});
  @override
  Future<void> createAccount(String otpToken, String password) async {
    final e164 = otpToken.split(':').last;
    final uid = await emu.signUp(loginName(e164), password);
    track(uid);
    await emu.setClaims(uid, {'phoneVerified': true});
    await emu.set('accounts/$uid', {'accountStatus': 'pending', 'createdAt': DateTime.now(), 'statusUpdatedAt': DateTime.now()});
    await super.signIn(e164, password); // not the harness's signIn()
  }

  @override
  Future<void> resetPassword(String otpToken, String password) async =>
      emu.setPassword((await emu.uidOf(loginName(otpToken.split(':').last)))!, password);
}

/// Staff on the dashboard (lib/admin/pages/otp_requests.dart, "افتح واتساب بالكود"): the code for the newest
/// request of [e164], here always [emuCode], then "اتبعت". Written as staff write it; the rules tests cover staff.
Future<void> staffSendsCode(String e164) async {
  final asked = await emu.where('otpRequests', 'phone', e164);
  final (path, _) = asked.firstWhere((r) => r.$2['status'] == 'pending');
  final id = path.split('/').last, until = DateTime.now().add(const Duration(minutes: 30));
  await emu.set('otpSecrets/$id',
      {'code': emuCode, 'phone': e164, 'expiresAt': until, 'attempts': 0, 'used': false, 'by': 'qa', 'at': DateTime.now()});
  await emu.patch(path, {'status': 'sent', 'expiresAt': until, 'codeAt': DateTime.now(), 'sentAt': DateTime.now()});
}

/// The WhatsApp message with the price is the backend's; nothing to send on the emulators.
class _NoWelcome extends FirebaseProfileRepository {
  @override
  Future<void> askWelcome() async {}
}

/// A signed-up, active business with its profile, made directly in the emulators (the sign-up screens have their
/// own test). [password]: '135790' makes an account from before passwords, with a 6-digit PIN.
Future<TestUser> createUser({
  required String kind, // factory | trader | supplier
  required String company,
  String area = 'السادات',
  String gov = 'المنوفية',
  List<String> materials = const [],
  String password = testPassword,
}) async {
  final phone = randomMobile();
  final e164 = toE164(phone)!;
  final uid = await emu.signUp(loginName(e164), password);
  track(uid);
  await emu.setClaims(uid, {'phoneVerified': true});
  final now = DateTime.now();
  await emu.set('accounts/$uid', {
    'accountStatus': 'active',
    'activatedAt': now,
    'activatedBy': 'test',
    'expiresAt': now.add(const Duration(days: 30)),
    'statusUpdatedAt': now,
    'createdAt': now,
  });
  final role = {'factory': 'buy', 'supplier': 'sell'}[kind] ?? 'both';
  await emu.set('users/$uid', {
    'company': company,
    'name': 'مختبر $company',
    'area': area,
    'gov': gov,
    'kind': kind,
    'kinds': [kind],
    'role': role,
    'years': 0,
    'about': '',
    'materials': materials,
    'logo': null,
    'gallery': <String>[],
    'createdAt': DateTime.now(),
  });
  await emu.set('users/$uid/private/contact', {'phone': e164});
  return TestUser(uid, phone, company, area, gov, password);
}

/// A seller ad as the app saves it. [price] null = hidden price. [age] moves its 24 hours into the past.
Future<String> createAd(
  TestUser seller, {
  String materialId = 'yellow_corn',
  String? origin = 'برازيلي',
  int? price = 20000,
  int qty = 200,
  int minOrder = 10,
  Duration age = Duration.zero,
}) async {
  final published = DateTime.now().subtract(age);
  final id = 'ad_${runTag}_${_rand.nextInt(1 << 30)}';
  await emu.set('ads/$id', {
    'sellerId': seller.uid,
    'company': seller.company,
    'sellerLogo': null,
    'area': seller.area,
    'gov': seller.gov,
    'materialId': materialId,
    'origin': origin,
    'specs': '',
    'packaging': 'bulk',
    'qty': qty,
    'minOrder': minOrder,
    'hidePrice': price == null,
    'price': price,
    'payments': ['cash', 'transfer'],
    'deliveryDays': 0,
    'photos': <String>[],
    'notes': '',
    'active': true,
    'publishedAt': published,
    'expiresAt': published.add(const Duration(hours: 24)),
    'createdAt': published,
  });
  return id;
}

// ── The app ──────────────────────────────────────────────────────────────────

/// Starts the app from scratch (nothing left from the previous test) and waits for its first screen.
Future<void> launch(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pumpWidget(const FeedTechApp());
  await waitFor(tester, () => byKey('login-submit').evaluate().isNotEmpty || byKey('tab-0').evaluate().isNotEmpty,
      why: 'the first screen');
}

/// Signs [user] in without the sign-in screen (that screen has its own test) and waits for the tabs.
Future<void> signIn(WidgetTester tester, TestUser user) async {
  appNavigator.currentState?.popUntil((r) => r.isFirst);
  await deps.auth.signOut();
  await pumpUntil(tester, byKey('login-submit'));
  await deps.auth.signIn(user.e164, user.password);
  await pumpUntil(tester, byKey('tab-0'));
}

/// True when the next publish will ask "هل نرسل لك التنبيهات؟" (phones where notifications are not allowed yet).
/// Checked before the tap, with the same rule the app uses, so the test knows whether to answer it.
Future<bool> pushWillAsk() async => await Drafts.load('push-asked') == null && await deps.push.status() == PushStatus.off;

/// Answers the notifications question with "ليس الآن" when [asked].
Future<void> answerPush(WidgetTester tester, bool asked) async {
  if (asked) await tap(tester, 'action-false');
}

// ── Finding and waiting ──────────────────────────────────────────────────────

Finder byKey(String key) => find.byKey(ValueKey(key));

/// Widgets whose key starts with [prefix] (for keys that carry an id the test does not know).
Finder byKeyPrefix(String prefix) =>
    find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith(prefix));

/// Pumps frames until [ready] is true. Fails with [why] after [timeout].
Future<void> waitFor(WidgetTester tester, bool Function() ready,
    {required String why, Duration timeout = const Duration(seconds: 30)}) async {
  final end = DateTime.now().add(timeout);
  while (!ready()) {
    if (DateTime.now().isAfter(end)) throw TestFailure('Timed out after ${timeout.inSeconds}s waiting for $why');
    await tester.pump(const Duration(milliseconds: 200));
  }
  await tester.pump();
}

/// Pumps frames until [finder] finds something.
Future<void> pumpUntil(WidgetTester tester, Finder finder, {Duration timeout = const Duration(seconds: 30)}) =>
    waitFor(tester, () => finder.evaluate().isNotEmpty, why: finder.describeMatch(Plurality.one), timeout: timeout);

/// Pumps frames until [finder] finds nothing.
Future<void> pumpUntilGone(WidgetTester tester, Finder finder, {Duration timeout = const Duration(seconds: 30)}) =>
    waitFor(tester, () => finder.evaluate().isEmpty, why: '$finder to go away', timeout: timeout);

/// Waits until [check] (usually a read from the emulators) returns a non-null value; returns it.
Future<T> eventually<T extends Object>(WidgetTester tester, Future<T?> Function() check,
    {Duration timeout = const Duration(seconds: 30), required String why}) async {
  final end = DateTime.now().add(timeout);
  while (true) {
    final v = await check();
    if (v != null) return v;
    if (DateTime.now().isAfter(end)) throw TestFailure('Timed out after ${timeout.inSeconds}s: $why');
    await tester.pump(const Duration(milliseconds: 300));
  }
}

/// True when a tap at the middle of [f] reaches it (no sheet, message or banner on top, not mid-animation).
bool _hittable(WidgetTester tester, Finder f) {
  final box = f.evaluate().first.renderObject;
  if (box is! RenderBox || !box.attached || !box.hasSize) return false;
  final at = box.localToGlobal(box.size.center(Offset.zero));
  return tester.hitTestOnBinding(at).path.any((e) => e.target == box);
}

/// Waits for [finder]; if it has not appeared after a moment, scrolls the page down step by step, because long
/// pages build their lower rows only when they come near the screen.
Future<void> reveal(WidgetTester tester, Finder finder, {Duration timeout = const Duration(seconds: 30)}) async {
  final end = DateTime.now().add(timeout), scrollFrom = DateTime.now().add(const Duration(seconds: 1));
  final lists = find.byWidgetPredicate((w) => w is Scrollable && axisDirectionToAxis(w.axisDirection) == Axis.vertical);
  while (finder.evaluate().isEmpty) {
    if (DateTime.now().isAfter(end)) {
      throw TestFailure('Timed out after ${timeout.inSeconds}s waiting for ${finder.describeMatch(Plurality.one)}');
    }
    if (DateTime.now().isAfter(scrollFrom) && lists.evaluate().isNotEmpty) {
      // Down a screenful at a time; from the bottom, back to the top (the row may be above).
      final p = tester.state<ScrollableState>(lists.first).position;
      p.jumpTo(p.pixels >= p.maxScrollExtent ? p.minScrollExtent : math.min(p.pixels + 300, p.maxScrollExtent));
    }
    await tester.pump(const Duration(milliseconds: 200));
  }
  await tester.pump();
}

/// Waits for the widget with [key], scrolls it into view, waits until nothing covers it, and taps it.
Future<void> tap(WidgetTester tester, String key, {Duration timeout = const Duration(seconds: 30)}) async {
  await reveal(tester, byKey(key), timeout: timeout); // `.first` of nothing throws, so wait on the plain finder
  final f = byKey(key).first;
  await tester.ensureVisible(f);
  await _tapWhenFree(tester, f, why: '"$key" to be tappable');
}

/// Taps [f] once nothing covers it. The check and the tap run in the same turn: on a device the engine draws
/// frames between awaits, so a list that moves after the check would otherwise take the tap elsewhere.
Future<void> _tapWhenFree(WidgetTester tester, Finder f, {required String why}) async {
  final end = DateTime.now().add(const Duration(seconds: 30));
  while (!(f.evaluate().isNotEmpty && _hittable(tester, f))) {
    if (DateTime.now().isAfter(end)) throw TestFailure('Timed out after 30s waiting for $why');
    await tester.pump(const Duration(milliseconds: 200));
  }
  await tester.tap(f);
  await tester.pump();
}

/// Taps the field with [key] (the key may sit on a wrapper around it), types [text] and checks it is there.
Future<void> type(WidgetTester tester, String key, String text) async {
  await reveal(tester, byKey(key));
  final field = find.descendant(of: byKey(key).first, matching: find.byType(EditableText), matchRoot: true).first;
  await tester.ensureVisible(field);
  await _tapWhenFree(tester, field, why: '"$key" to be tappable'); // focus it, as a finger would
  await tester.enterText(field, text);
  await waitFor(tester, () => tester.widget<EditableText>(field).controller.text == text,
      why: '"$key" to show "$text"');
}

/// Sets the (first) number stepper on screen by tapping the number and typing it, as a user can.
Future<void> setNumber(WidgetTester tester, int value) async {
  await tap(tester, 'stepper-value');
  await type(tester, 'stepper-input', '$value');
  await tap(tester, 'stepper-done');
  await pumpUntilGone(tester, byKey('stepper-input'));
}

/// Taps the step form's main button and waits until it moved to the next step or closed (published).
/// A step that refuses (validation) fails the test with the message the user would see.
Future<void> next(WidgetTester tester) async {
  final form = find.byType(StepFlow);
  await pumpUntil(tester, form);
  final before = tester.widget<StepFlow>(form).step;
  await tap(tester, 'step-next');
  await waitFor(tester, () {
    if (form.evaluate().isEmpty) return true;
    final f = tester.widget<StepFlow>(form);
    if (f.error != null) throw TestFailure('Step ${f.step} refused: ${f.error}');
    return f.step != before;
  }, why: 'the form to leave step $before');
}

/// Closes whatever is open on top of the tabs.
Future<void> backToTabs(WidgetTester tester) async {
  appNavigator.currentState?.popUntil((r) => r.isFirst);
  await tester.pump(const Duration(milliseconds: 400));
}

/// With --dart-define=SHOTS=true, marks the screen in the log (FEEDTECH_SHOT name) and holds it for a moment, so a
/// watcher on the computer can take a picture (adb screencap). Off in normal runs.
Future<void> shot(WidgetTester tester, String name) async {
  if (!const bool.fromEnvironment('SHOTS')) return;
  await tester.pump(const Duration(milliseconds: 600)); // animations end
  debugPrint('FEEDTECH_SHOT $name');
  final end = DateTime.now().add(const Duration(seconds: 3));
  while (DateTime.now().isBefore(end)) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

/// Vertical position of a widget, to check the order of cards in a list.
double topOf(WidgetTester tester, String key) => tester.getTopLeft(byKey(key).first).dy;

/// Waits until [upper] is shown above [lower] in the list. Lists build their rows near the screen only, so it
/// scrolls to the lower one first (the one above it is then built too).
Future<void> waitAbove(WidgetTester tester, String upper, String lower, {required String why}) async {
  final end = DateTime.now().add(const Duration(seconds: 30));
  while (true) {
    await reveal(tester, byKey(lower));
    await reveal(tester, byKey(upper));
    if (byKey(lower).evaluate().isNotEmpty && topOf(tester, upper) < topOf(tester, lower)) return;
    if (DateTime.now().isAfter(end)) throw TestFailure('Timed out after 30s waiting for $why');
    await tester.pump(const Duration(milliseconds: 200));
  }
}

// ── The phone's photo picker ─────────────────────────────────────────────────

/// Stands in for the camera and gallery screens (system screens a Flutter test cannot tap): a pick returns the
/// next photo in [queue] (papers need a real-looking page, test/support/paper_photos.dart), else a small green PNG.
class FakePhotoPicker extends ImagePickerPlatform {
  static Uint8List? _png;
  static final queue = <Uint8List>[];

  static Future<Uint8List> png() async {
    if (_png != null) return _png!;
    final rec = ui.PictureRecorder();
    Canvas(rec).drawRect(const Rect.fromLTWH(0, 0, 120, 120), Paint()..color = const Color(0xFF1B7A43));
    final image = await rec.endRecording().toImage(120, 120);
    return _png = (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
  }

  @override
  Future<XFile?> getImageFromSource({required ImageSource source, ImagePickerOptions options = const ImagePickerOptions()}) async =>
      queue.isNotEmpty
          ? XFile.fromData(queue.removeAt(0), mimeType: 'image/jpeg', name: 'paper.jpg')
          : XFile.fromData(await png(), mimeType: 'image/png', name: 'test-photo.png');
}

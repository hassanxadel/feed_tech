// Access without a subscription: every account has home, البورصة and حسابي; the market and the requests open once
// staff activate it. The popup, the حسابي card and the banner name no price and no way to pay, on every platform:
// activation is asked for on WhatsApp, with customer service.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

import 'package:feedtech/app/activity.dart';
import 'package:feedtech/app/auth_gate.dart';
import 'package:feedtech/app/di.dart';
import 'package:feedtech/app/main_shell.dart';
import 'package:feedtech/core/env/app_env.dart';
import 'package:feedtech/core/widgets/ios.dart';
import 'package:feedtech/features/deals/presentation/deals_screens.dart';
import 'package:feedtech/features/home/presentation/banners.dart';
import 'package:feedtech/features/market/presentation/market_screens.dart';
import 'package:feedtech/features/notifications/domain/notification_text.dart';
import 'package:feedtech/features/prices/presentation/prices_screens.dart';
import 'package:feedtech/features/profile/domain/account.dart';
import 'package:feedtech/features/profile/domain/business.dart';
import 'package:feedtech/features/profile/domain/me.dart';
import 'package:feedtech/features/profile/presentation/activation.dart';
import 'package:feedtech/features/profile/presentation/profile_screens.dart';

import '../support/fakes.dart';
import '../support/screens.dart';

const _me = Business(id: 'me', company: 'مصنع الأمل', name: 'أحمد علي', area: 'السادات', gov: 'المنوفية', role: 'both');

/// Payment words that must never show in the activation screens, the popup or the banner.
final _money = RegExp('1800|1,800|١٨٠٠|ج\\.م|جنيه|/ ?شهر|اشتراك|اشترك|ادفع|دفع|إنستاباي|انستاباي|InstaPay|instapay|ipn\\.eg|تجديد|جدّد|باقة');

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    Me.uid = 'me';
    Me.phone = '+201012345678';
    Me.profile = _me;
  });
  tearDown(() {
    Me.clear();
    AppEnv.ios = false;
    shellTab.value = 0;
  });

  String words(WidgetTester t) => [
        for (final w in t.widgetList<Text>(find.byType(Text))) w.data ?? w.textSpan?.toPlainText() ?? '',
      ].join(' ');

  Uri chat(WidgetTester t) => t.widget<Link>(find.ancestor(of: byKey('support-whatsapp'), matching: find.byType(Link))).uri!;

  /// The signed-in tabs, as ProfileGate shows them.
  Widget shell() => ActivityScope(activity: Activity('me'), child: const MainShell(profile: _me));

  /// The activation panel's promises, whatever the platform.
  Future<void> expectPanel(WidgetTester t, {required String title, required String button, required bool again}) async {
    expect(find.text(title), findsOneWidget);
    expect(find.text(button), findsOneWidget);
    for (final (_, feature) in memberFeatures) {
      expect(find.text(feature), findsOneWidget);
    }
    expect(words(t), isNot(matches(_money)));
    expect(find.byKey(const Key('plan-instapay')), findsNothing);
    for (final key in ['support-whatsapp', 'activation-refresh', 'activation-logout', 'activation-delete']) {
      expect(byKey(key), findsOneWidget, reason: key);
    }
    expect(find.text('تحديث'), findsOneWidget);
    expect(find.text('تسجيل الخروج'), findsOneWidget);
    expect(find.text('حذف الحساب'), findsOneWidget);
    final uri = chat(t);
    expect(uri.toString(), isNot(matches(_money)));
    final text = uri.queryParameters['text']!;
    expect(text, again ? startsWith('أهلاً فيد تك، عايز أعيد تفعيل حسابي') : startsWith('أهلاً فيد تك، عايز أفعّل حسابي وأعرف التفاصيل.'));
    expect(text, contains('الاسم: أحمد علي'));
    expect(text, contains('النشاط: مصنع الأمل'));
    expect(text, contains('النوع: '));
    expect(text, contains('رقمي: 01012345678'));
  }

  group('TC-WIDGET-094 a pending account', () {
    testWidgets('has home and البورصة, reads no ads, and gets the popup on السوق and طلباتي', (t) async {
      final f = useFakes();
      Membership.access.value = Access.pending;
      (deps.prices as FakePrices).days = {'yellow_corn': {'2026-12-01': 24000}};
      await show(t, shell());
      t.view.physicalSize = const Size(480, 2600); // the whole home tab at once
      await settle(t);
      expect(find.text('أسعار اليوم'), findsOneWidget);
      await tapKey(t, 'home-sell'); // a home shortcut to a locked screen
      expect(byKey('activation-popup'), findsOneWidget);
      await tapKey(t, 'activation-later');
      expect(byKey('home-locked-ads'), findsOneWidget);
      expect(f.ads.watched, isEmpty, reason: 'home and the price index read only the saved averages');
      for (final tab in ['tab-1', 'tab-2']) {
        expect(byKey('$tab-lock'), findsOneWidget);
        await tapKey(t, tab);
        expect(byKey('activation-popup'), findsOneWidget, reason: tab);
        expect(find.text('السوق متاح للحسابات المفعّلة'), findsOneWidget);
        await tapKey(t, 'activation-later');
        expect(byKey('activation-popup'), findsNothing);
        expect(shellTab.value, 0);
      }
      // A locked screen opened any other way (a notification, a link, a home shortcut): the popup, never the screen.
      final context = t.element(find.byType(MainShell));
      open(context, const MarketScreen());
      await settle(t);
      expect(byKey('activation-popup'), findsOneWidget);
      await tapKey(t, 'activation-later');
      open(context, const OrderScreen(id: 'o1'));
      await settle(t);
      expect(byKey('activation-popup'), findsOneWidget);
      await tapKey(t, 'activation-later');
      // البورصة and حسابي stay free: open() lets them through.
      expect(const PriceAnalysisScreen(), isNot(isA<MembersOnly>()));
      expect(const ProfileScreen(uid: 'me').membersOnly, isFalse);
      expect(const ProfileScreen(uid: 'other').membersOnly, isTrue, reason: "another business's profile is the market's");
      expect(f.ads.watched, isEmpty);
    });

    testWidgets('حسابي shows the activation card', (t) async {
      useFakes().profiles.business = _me;
      Membership.access.value = Access.pending;
      await show(t, shell());
      await tapKey(t, 'tab-3');
      await t.scrollUntilVisible(byKey('activation-card'), 300,
          scrollable: find.descendant(of: find.byType(ProfileScreen), matching: find.byType(Scrollable)).first);
      expect(byKey('activation-card'), findsOneWidget);
      expect(find.text('حسابك لسه مش مفعّل'), findsOneWidget);
    });
  });

  testWidgets('TC-WIDGET-095 an active account opens the market normally, with no lock or popup', (t) async {
    useFakes()
      ..ads.live = [testAd()]
      ..profiles.business = _me;
    await show(t, shell());
    expect(byKey('tab-1-lock'), findsNothing);
    expect(byKey('tab-2-lock'), findsNothing);
    await tapKey(t, 'tab-1');
    expect(byKey('activation-popup'), findsNothing);
    expect(shellTab.value, 1);
    expect(find.byType(MarketScreen), findsOneWidget);
    await tapKey(t, 'tab-3');
    expect(byKey('activation-card'), findsNothing);
  });

  testWidgets('TC-WIDGET-096 Android and web: no price or payment words; WhatsApp with the support number and the '
      'filled-in message, تحديث, sign-out and deletion', (t) async {
    final f = useFakes();
    UrlLauncherPlatform.instance = FakeLauncher();
    Membership.access.value = Access.pending;
    await show(t, const Scaffold(body: SingleChildScrollView(child: ActivationCard())));
    await expectPanel(t, title: 'حسابك لسه مش مفعّل', button: 'اطلب التفعيل على واتساب', again: false);
    expect(find.text('السوق والطلبات متاحين للحسابات المفعّلة. كلّمنا على واتساب وفريق فيد تك هيفعّل حسابك.'), findsOneWidget);
    final uri = chat(t);
    expect(uri.scheme, 'https');
    expect(uri.host, 'wa.me');
    expect(uri.path, '/201000000777', reason: 'the same number as the support button (config/subscription)');

    await tapKey(t, 'support-whatsapp');
    expect(f.profiles.requests, 1, reason: '"طلب تفعيل" for staff: activationRequestedAt on the account');
  });

  testWidgets('TC-WIDGET-097 iPhone: the same panel and popup, the WhatsApp app link, no payment words', (t) async {
    useFakes();
    AppEnv.ios = true;
    Membership.access.value = Access.pending;
    await show(t, Builder(builder: (c) => Scaffold(body: Center(child: TextButton(onPressed: () => showActivation(c), child: const Text('x'))))));
    await t.tap(find.text('x'));
    await settle(t);
    expect(byKey('activation-popup'), findsOneWidget);
    await expectPanel(t, title: 'السوق متاح للحسابات المفعّلة', button: 'اطلب التفعيل على واتساب', again: false);
    expect(byKey('activation-later'), findsOneWidget);
    final uri = chat(t);
    expect(uri.scheme, 'whatsapp');
    expect(uri.queryParameters['phone'], '201000000777');
  });

  testWidgets('TC-WIDGET-098 an expired account is asked to have it activated again', (t) async {
    useFakes();
    Membership.access.value = Access.expired;
    await show(t, const Scaffold(body: SingleChildScrollView(child: ActivationCard())));
    await expectPanel(t, title: 'حسابك محتاج إعادة تفعيل', button: 'اطلب إعادة التفعيل على واتساب', again: true);
  });

  testWidgets('TC-WIDGET-099 تحديث reads the server: still pending says so; activated closes the popup and opens the market',
      (t) async {
    final f = useFakes();
    Membership.access.value = Access.pending;
    f.profiles.account = const Account(AccountStatus.pending);
    await show(t, shell());
    await tapKey(t, 'tab-1');
    await tapKey(t, 'activation-refresh');
    expect(find.text('حسابك لسه مش مفعّل. سيصلك إشعار فور تفعيله.'), findsOneWidget);
    expect(byKey('activation-popup'), findsOneWidget);
    await messageLeaves(t);

    f.profiles.account = Account(AccountStatus.active, expiresAt: DateTime.now().add(const Duration(days: 30)));
    await tapKey(t, 'activation-refresh');
    expect(byKey('activation-popup'), findsNothing);
    expect(find.text('تم تفعيل حسابك'), findsOneWidget);
    expect(byKey('tab-1-lock'), findsNothing);
    await tapKey(t, 'tab-1');
    expect(find.byType(MarketScreen), findsOneWidget);
    await messageLeaves(t);
  });

  testWidgets('TC-WIDGET-100 staff activate the account while the app is open: the market opens live, no restart',
      (t) async {
    final f = useFakes();
    f.profiles
      ..business = _me
      ..account = const Account(AccountStatus.pending);
    await show(t, const ProfileGate(uid: 'me', phone: '+201012345678'));
    expect(Membership.access.value, Access.pending);
    expect(byKey('tab-1-lock'), findsOneWidget);
    expect(f.ads.watched, isEmpty);
    await tapKey(t, 'tab-1');
    expect(byKey('activation-popup'), findsOneWidget);

    f.profiles.accountChanges.add(Account(AccountStatus.active, expiresAt: DateTime.now().add(const Duration(days: 30))));
    await settle(t);
    expect(Membership.active, isTrue);
    expect(byKey('activation-popup'), findsNothing, reason: 'the open popup closes by itself');
    expect(byKey('tab-1-lock'), findsNothing);
    expect(find.byKey(const ValueKey('banner-activate')), findsNothing, reason: 'the activation banner leaves');
    await tapKey(t, 'tab-1');
    expect(byKey('activation-popup'), findsNothing);
    expect(find.byType(MarketScreen), findsOneWidget);

    // And the end of the subscription closes it again, at once.
    f.profiles.accountChanges.add(const Account(AccountStatus.expired));
    await settle(t);
    expect(Membership.access.value, Access.expired);
    expect(shellTab.value, 0);
    expect(byKey('tab-1-lock'), findsOneWidget);
  });

  testWidgets('TC-WIDGET-101 no support number in config: no WhatsApp button, the support page instead', (t) async {
    final f = useFakes();
    f.profiles.plan0 = const Plan();
    Membership.access.value = Access.pending;
    await show(t, const Scaffold(body: SingleChildScrollView(child: ActivationCard())));
    expect(byKey('support-whatsapp'), findsNothing);
    expect(byKey('support-missing'), findsOneWidget);
    expect(find.text('تواصل معانا من صفحة الدعم'), findsOneWidget);
  });

  testWidgets('TC-WIDGET-102 the activation banner: first for an account that is not active, no price or payment '
      'words, opens the popup (no link), gone once active', (t) async {
    useFakes();
    UrlLauncherPlatform.instance = FakeLauncher();
    Membership.access.value = Access.pending;
    await show(t, const Scaffold(body: SingleChildScrollView(child: BannerCarousel())));
    final banner = find.byKey(const ValueKey('banner-activate'));
    expect(banner, findsOneWidget);
    final b = activationBanner(2);
    expect('${b.alt} ${b.title ?? ''} ${b.sub ?? ''} ${b.button ?? ''} ${b.link}', isNot(matches(_money)));
    expect(b.link, 'app:activate');
    expect(b.button, isNull, reason: 'no subscribe button');
    expect(activationBanner(3).image, 'banners/activate@3x.webp');
    expect(find.byType(Link), findsNothing);
    await t.tap(banner);
    await settle(t);
    expect(byKey('activation-popup'), findsOneWidget);
    expect((UrlLauncherPlatform.instance as FakeLauncher).tried, isEmpty);
    await tapKey(t, 'activation-later');

    Membership.access.value = Access.home;
    await settle(t);
    expect(banner, findsNothing);
  });

  testWidgets('TC-WIDGET-103 the reminders before the end name no payment: reactivation on WhatsApp', (t) async {
    for (final type in ['renew-soon', 'renew-today', 'renewed']) {
      final (title, body) = notificationText(type, until: DateTime(2027, 1, 10));
      expect('$title $body', isNot(matches(_money)), reason: type);
    }
    expect(notificationText('renew-soon', until: DateTime(2027, 1, 10)).$1, 'حسابك هيحتاج إعادة تفعيل بعد 3 أيام');
    expect(notificationText('renew-soon', until: DateTime(2027, 1, 10)).$2, contains('كلّمنا على واتساب'));
  });

  testWidgets('TC-WIDGET-047 refused and not-active accounts keep their exact words', (t) async {
    useFakes();
    const texts = {
      Access.inactive: ('الحساب غير مفعّل', 'حسابك غير مفعّل حالياً. يرجى التواصل مع فريق خدمة العملاء.'),
      Access.rejected: ('تعذّر تفعيل الحساب', 'لم نتمكن من تفعيل حسابك. يرجى التواصل مع فريق خدمة العملاء.'),
    };
    for (final e in texts.entries) {
      await show(t, AccountGateScreen(key: ValueKey(e.key), access: e.key, onRefresh: _none));
      expect(find.text(e.value.$1), findsOneWidget);
      expect(find.text(e.value.$2), findsOneWidget);
      expect(words(t), isNot(matches(_money)));
    }
  });

  testWidgets('TC-WIDGET-054 the support button opens a WhatsApp chat with the number from config', (t) async {
    useFakes();
    await show(t, const AccountGateScreen(access: Access.rejected, onRefresh: _none));
    expect(byKey('support-whatsapp'), findsOneWidget);
    expect(chat(t).toString(), startsWith('https://wa.me/201000000777?text='));
  });
}

void _none() {}

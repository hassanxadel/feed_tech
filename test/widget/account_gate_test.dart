// The screens shown until staff activate an account, when its subscription ended, or when it is not active.
// The price, InstaPay and "دفعت" show on the web app only: the phone apps say the details came on WhatsApp.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:feedtech/core/env/app_env.dart';
import 'package:feedtech/features/notifications/domain/notification_text.dart';
import 'package:feedtech/features/profile/domain/account.dart';
import 'package:feedtech/features/profile/presentation/profile_screens.dart';

import '../support/fakes.dart';
import '../support/screens.dart';

void main() {
  tearDown(() => AppEnv.web = false);

  String words(WidgetTester t) => [for (final w in t.widgetList<Text>(find.byType(Text))) w.data ?? ''].join(' ');

  testWidgets('TC-WIDGET-046 on the phone apps: why activation is needed, details on WhatsApp, nothing about paying',
      (t) async {
    final f = useFakes();
    for (final (access, title) in [(Access.pending, 'فعّل حسابك'), (Access.expired, 'انتهت مدة تفعيل حسابك')]) {
      var refreshed = 0;
      await show(t, AccountGateScreen(key: ValueKey(access), access: access, onRefresh: () => refreshed++));
      expect(find.text(title), findsOneWidget);
      expect(words(t), contains('واتساب'));
      expect(words(t), isNot(matches(RegExp('اشتراك|اشترك|ادفع|دفعت|باقة|سعر|ج\\.م|إنستاباي'))));
      expect(byKey('plan-instapay'), findsNothing);
      await t.tap(find.text('تحديث'));
      await t.pumpAndSettle();
      expect(refreshed, 1);
      expect(find.text('تسجيل الخروج'), findsOneWidget);
    }
    expect(f.profiles.welcomes, 1, reason: 'a pending account asks for its WhatsApp details once per visit');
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
    }
  });

  testWidgets('TC-WIDGET-052 on the web app: the plan, its price and features, InstaPay, and "دفعت"', (t) async {
    final f = useFakes();
    AppEnv.web = true;
    await show(t, const AccountGateScreen(access: Access.pending, onRefresh: _none));
    expect(find.text('فعّل حسابك'), findsOneWidget);
    expect(find.text('اشتراك فيد تك الشهري'), findsOneWidget);
    expect(find.text('1,800 ج.م / شهر'), findsOneWidget);
    expect(find.text('نشر إعلانات بلا حدود'), findsOneWidget);
    expect(byKey('plan-instapay'), findsOneWidget);
    expect(find.textContaining('hassanxadel48@instapay'), findsOneWidget);

    await tapKey(t, 'plan-paid');
    expect(f.profiles.claims, 1);
    expect(byKey('plan-claimed'), findsOneWidget);
    expect(byKey('plan-paid'), findsNothing);
    await messageLeaves(t);
  });

  testWidgets('TC-WIDGET-053 an ended subscription on the web asks to renew; a claimed payment shows as received',
      (t) async {
    useFakes();
    AppEnv.web = true;
    await show(
        t,
        AccountGateScreen(
            access: Access.expired,
            account: Account(AccountStatus.expired, claimedAt: DateTime(2026, 12, 10)),
            onRefresh: _none));
    expect(find.text('جدّد اشتراكك'), findsOneWidget);
    expect(byKey('plan-claimed'), findsOneWidget);
    expect(byKey('plan-paid'), findsNothing);
  });

  testWidgets('TC-WIDGET-054 the support number opens a WhatsApp chat', (t) async {
    final f = useFakes();
    f.profiles.plan0 = const Plan(price: 1800, instapayUrl: 'https://ipn.eg/S/x', supportPhone: '01000000000');
    await show(t, const AccountGateScreen(access: Access.rejected, onRefresh: _none));
    expect(byKey('support-whatsapp'), findsOneWidget);
  });

  testWidgets('TC-WIDGET-076 on iPhone: no price, no way to pay, no call to pay or renew; the team gets in touch',
      (t) async {
    final f = useFakes();
    f.profiles.plan0 = const Plan(price: 1800, instapayUrl: 'https://ipn.eg/S/x', supportPhone: '01000000000');
    AppEnv.ios = true;
    addTearDown(() => AppEnv.ios = false);
    const money = 'اشتراك|اشترك|ادفع|دفعت|باقة|سعر|ج\\.م|إنستاباي|جدّد|جدد|تجديد|لتفعيل حسابك على واتساب';
    for (final (access, title) in [(Access.pending, 'حسابك قيد التفعيل'), (Access.expired, 'انتهت مدة تفعيل حسابك')]) {
      await show(t, AccountGateScreen(key: ValueKey(access), access: access, onRefresh: _none));
      expect(find.text(title), findsOneWidget);
      expect(words(t), contains('فريق فيد تك هيتواصل معاك'));
      expect(words(t), isNot(matches(RegExp(money))));
      expect(byKey('plan-instapay'), findsNothing);
      expect(byKey('plan-price'), findsNothing);
      expect(byKey('support-whatsapp'), findsOneWidget, reason: 'contact details stay (guideline 1.5)');
    }
    for (final type in ['renew-soon', 'renew-today']) {
      final (title, body) = notificationText(type, until: DateTime(2027, 1, 10));
      expect('$title $body', isNot(matches(RegExp('جدّد|جدد|تفاصيل التجديد'))));
      expect(body, contains('فريق فيد تك هيتواصل معاك'));
    }
    // A US-only build could show the web app's payment screens (IOS_EXTERNAL_PAYMENT_UI); off by default.
    AppEnv.iosExternalPaymentUi = true;
    addTearDown(() => AppEnv.iosExternalPaymentUi = false);
    await show(t, const AccountGateScreen(key: Key('us'), access: Access.pending, onRefresh: _none));
    expect(byKey('plan-instapay'), findsOneWidget);
  });
}

void _none() {}

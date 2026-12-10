// The screens shown until staff activate an account, when its subscription ended, or when it is not active.
// The price, InstaPay and "دفعت" show on the web app only: the phone apps say the details came on WhatsApp.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:feedtech/core/env/app_env.dart';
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
}

void _none() {}

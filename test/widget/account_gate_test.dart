// The waiting screens shown until staff activate an account, or when it is no longer active.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:feedtech/features/profile/domain/account.dart';
import 'package:feedtech/features/profile/presentation/profile_screens.dart';

import '../support/fakes.dart';
import '../support/screens.dart';

void main() {
  const texts = {
    Access.pending: ('جاري تفعيل الحساب', 'تم استلام بيانات حسابك وجاري مراجعتها. سيتم إشعارك فور تفعيل الحساب.'),
    Access.inactive: ('الحساب غير مفعّل', 'حسابك غير مفعّل حالياً. يرجى التواصل مع فريق خدمة العملاء.'),
    Access.rejected: ('تعذّر تفعيل الحساب', 'لم نتمكن من تفعيل حسابك. يرجى التواصل مع فريق خدمة العملاء.'),
  };

  testWidgets('TC-WIDGET-046 each waiting screen has its exact words, refresh and sign out, nothing about paying', (t) async {
    useFakes();
    for (final e in texts.entries) {
      var refreshed = 0;
      await show(t, AccountGateScreen(key: ValueKey(e.key), access: e.key, onRefresh: () => refreshed++));
      expect(find.text(e.value.$1), findsOneWidget);
      expect(find.text(e.value.$2), findsOneWidget);
      expect(find.textContaining('خدمة العملاء:'), findsNothing); // no support details set
      await t.tap(find.text('تحديث'));
      await t.pumpAndSettle();
      expect(refreshed, 1);
      expect(find.text('تسجيل الخروج'), findsOneWidget);
      final words = [for (final w in t.widgetList<Text>(find.byType(Text))) w.data ?? ''].join(' ');
      expect(words, isNot(matches(RegExp('اشتراك|اشترك|دفع|باقة|سعر'))));
    }
  });

  testWidgets('TC-WIDGET-047 support details from config/app show as plain text when set', (t) async {
    useFakes().profiles.support = ['01000000000', 'help@example.com'];
    await show(t, const AccountGateScreen(access: Access.inactive, onRefresh: _none));
    expect(find.text('خدمة العملاء: 01000000000'), findsOneWidget);
    expect(find.text('خدمة العملاء: help@example.com'), findsOneWidget);
    expect(find.ancestor(of: find.textContaining('01000000000'), matching: find.byType(InkWell)), findsNothing);
  });
}

void _none() {}

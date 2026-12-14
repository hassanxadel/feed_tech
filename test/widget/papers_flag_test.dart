// Papers for the "موثّق" badge (FeatureFlags.papers, on by default): off, sign-up and the profile work without them.

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:feedtech/core/env/feature_flags.dart';
import 'package:feedtech/features/auth/presentation/auth_screens.dart';
import 'package:feedtech/features/profile/domain/business.dart';
import 'package:feedtech/features/profile/presentation/verification_screens.dart';

import '../support/fakes.dart';

void main() {
  tearDown(() => FeatureFlags.papers = true);

  // A sign-up left at the photo step, the last one everybody has.
  setUp(() => SharedPreferences.setMockInitialValues({
        'draft:signup': jsonEncode(
            {'name': 'محمود', 'kind': 'trader', 'company': 'الشرق للحبوب', 'area': 'السادات', 'gov': 'المنوفية', '_step': 5})
      }));

  testWidgets('TC-WIDGET-010 off: sign-up ends at the photo and creates the account', (tester) async {
    FeatureFlags.papers = false;
    final f = useFakes();
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('dev.fluttercommunity.plus/connectivity'), (_) async => ['wifi']);
    await tester.pumpWidget(inApp(const SignUpScreen()));
    await settle(tester);
    expect(find.text('خطوة 5 من 5'), findsOneWidget);
    await tester.tap(find.text('ابدأ دون صورة'));
    await settle(tester);
    expect(f.profiles.created.single.company, 'الشرق للحبوب');
    expect(f.profiles.submitted, isEmpty);
    await tester.pump(const Duration(seconds: 10)); // the welcome message leaves
  });

  testWidgets('TC-WIDGET-011 on: the papers step follows', (tester) async {
    FeatureFlags.papers = true;
    final f = useFakes();
    await tester.pumpWidget(inApp(const SignUpScreen()));
    await settle(tester);
    await tester.tap(find.text('تخطَّ هذه الخطوة'));
    await settle(tester);
    expect(find.text('خطوة 6 من 6'), findsOneWidget);
    expect(find.byType(PapersForm), findsOneWidget);
    expect(find.text('تخطي الآن'), findsWidgets);
    expect(f.profiles.created, isEmpty);
  });

  for (final (id, on) in [('TC-WIDGET-012', false), ('TC-WIDGET-013', true)]) {
    testWidgets('$id ${on ? 'on' : 'off'}: the profile ${on ? 'offers the upload' : 'says it comes later'}', (tester) async {
      FeatureFlags.papers = on;
      useFakes();
      await tester.pumpWidget(inApp(const Scaffold(body: VerificationCard(user: Business.empty))));
      await settle(tester);
      expect(find.text('قريباً'), on ? findsNothing : findsOneWidget);
      expect(find.byKey(const Key('profile-verify')), on ? findsOneWidget : findsNothing);
    });
  }
}

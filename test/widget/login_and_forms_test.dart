// The main forms show a short Arabic error under the field and save nothing until the input is right.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:feedtech/features/auth/presentation/auth_screens.dart';
import 'package:feedtech/features/market/presentation/my_ads_screens.dart';
import 'package:feedtech/features/profile/domain/business.dart';
import 'package:feedtech/features/profile/domain/me.dart';
import 'package:feedtech/features/requests/presentation/requests_screens.dart';

import '../support/fakes.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('login', () {
    testWidgets('TC-WIDGET-001 empty fields: errors under each field, no sign-in', (tester) async {
      final f = useFakes();
      await tester.pumpWidget(inApp(const LoginScreen()));
      await tester.tap(find.text('دخول'));
      await settle(tester);
      expect(find.text('من فضلك اكتب رقم الموبايل'), findsOneWidget);
      expect(find.text('اكتب كلمة السر'), findsOneWidget);
      expect(f.auth.signIns, isEmpty);
      // Correcting a field clears its error at once.
      await tester.enterText(find.byType(TextField).at(0), '0101');
      await settle(tester);
      expect(find.text('من فضلك اكتب رقم الموبايل'), findsNothing);
      expect(find.text('اكتب كلمة السر'), findsOneWidget);
    });

    testWidgets('TC-WIDGET-002 Arabic digits and spaces are accepted; an old 6-digit PIN still signs in', (tester) async {
      final f = useFakes();
      await tester.pumpWidget(inApp(const LoginScreen()));
      await tester.enterText(find.byType(TextField).at(0), '٠١٠ ١٢٣٤ ٥٦٧٨');
      await tester.enterText(find.byType(TextField).at(1), '١٢٣٤٥٦');
      await tester.tap(find.text('دخول'));
      await settle(tester);
      expect(f.auth.signIns, [('+201012345678', '123456')]);
      expect(Me.weakPassword, isTrue, reason: 'a PIN is offered a stronger password once');
    });

    testWidgets('TC-WIDGET-003 a wrong password says so in plain words', (tester) async {
      final f = useFakes()..auth.failWith = const AuthFailure('invalid-credential');
      await tester.pumpWidget(inApp(const LoginScreen()));
      await tester.enterText(find.byType(TextField).at(0), '01012345678');
      await tester.enterText(find.byType(TextField).at(1), 'wrong1234');
      await tester.tap(find.text('دخول'));
      await settle(tester);
      expect(find.textContaining('رقم الهاتف أو كلمة السر غير صحيحة'), findsOneWidget);
      expect(f.auth.signIns, isEmpty);
    });

    testWidgets('TC-WIDGET-048 the password hides behind dots until the eye is tapped', (tester) async {
      useFakes();
      await tester.pumpWidget(inApp(const LoginScreen()));
      await tester.enterText(find.byType(TextField).at(1), 'feed1234');
      EditableText field() => tester.widget<EditableText>(
          find.descendant(of: find.byKey(const Key('login-password')), matching: find.byType(EditableText)));
      expect(field().obscureText, isTrue);
      await tester.tap(find.byTooltip('إظهار كلمة السر'));
      await settle(tester);
      expect(field().obscureText, isFalse);
      expect(find.text('نسيت كلمة السر؟'), findsOneWidget);
    });
  });

  for (final (id, name, form) in [('TC-WIDGET-004', 'buy request', const RequestFlow()), ('TC-WIDGET-005', 'product ad', const AdFlow())]) {
    testWidgets('$id $name: the first step asks for a product before moving on', (tester) async {
      final f = useFakes();
      await tester.pumpWidget(inApp(form));
      await settle(tester);
      await tester.tap(find.text('التالي'));
      await settle(tester);
      expect(find.text('اختر المنتج أولاً'), findsOneWidget);
      expect(f.requests.published, isEmpty);
      expect(f.ads.published, isEmpty);
    });
  }
}

// A new account: phone and PIN first, then one question per step.

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:feedtech/core/data/drafts.dart';
import 'package:feedtech/core/widgets/step_flow.dart';
import 'package:feedtech/features/auth/presentation/auth_screens.dart';
import 'package:feedtech/features/profile/domain/business.dart';

import '../support/fakes.dart';
import '../support/screens.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('TC-WIDGET-006 phone and PIN are checked before an account is made', (t) async {
    final f = useFakes();
    await show(t, const CreateAccountScreen());
    await typeIn(t, 'create-phone', '0101');
    await typeIn(t, 'create-pin', '123');
    await tapKey(t, 'create-submit');
    expect(find.text('اختر 6 أرقام تتذكرها'), findsOneWidget);
    expect(f.auth.accounts, isEmpty);

    await typeIn(t, 'create-phone', '01012345678');
    await typeIn(t, 'create-pin', '135790');
    await typeIn(t, 'create-pin2', '135791');
    await tapKey(t, 'create-submit');
    expect(find.text('الرقمان غير متطابقين. اكتبه مرة أخرى.'), findsOneWidget);
    expect(f.auth.accounts, isEmpty);

    await typeIn(t, 'create-pin2', '١٣٥٧٩٠'); // the same PIN on an Arabic keyboard
    await tapKey(t, 'create-submit');
    expect(f.auth.accounts, [('+201012345678', '135790')]);
  });

  testWidgets('TC-WIDGET-007 a number that already has an account says so', (t) async {
    final f = useFakes()..auth.failWith = const AuthFailure('email-already-in-use');
    await show(t, const CreateAccountScreen());
    await typeIn(t, 'create-phone', '01012345678');
    await typeIn(t, 'create-pin', '135790');
    await typeIn(t, 'create-pin2', '135790');
    await tapKey(t, 'create-submit');
    expect(find.textContaining('هذا الرقم لديه حساب بالفعل'), findsOneWidget);
    expect(f.auth.accounts, isEmpty);
  });

  testWidgets('TC-WIDGET-008 every required question is asked before the profile is created', (t) async {
    final f = useFakes();
    await show(t, const SignUpScreen());
    await next(t);
    expect(find.text('اكتب اسمك'), findsOneWidget);
    await typeIn(t, 'signup-name', 'محمود');
    await next(t);
    await next(t);
    expect(find.text('اختر من أنت'), findsOneWidget);
    await tapKey(t, 'opt-factory');
    await next(t);
    await next(t);
    expect(find.text('اكتب اسم المصنع'), findsOneWidget);
    await typeIn(t, 'signup-company', ' مصنع النور ');
    await next(t);
    await next(t);
    expect(t.widget<StepFlow>(find.byType(StepFlow)).error, 'اختر المحافظة والمدينة');
    await tapKey(t, 'place-tile');
    await typeIn(t, 'place-search', 'السادات');
    await tapKey(t, 'city-المنوفية-السادات');
    await next(t);
    expect(f.profiles.created, isEmpty);
    await next(t); // the photo is optional

    final b = f.profiles.created.single;
    expect([b.name, b.company, b.kind, b.role], ['محمود', 'مصنع النور', 'factory', 'buy']);
    expect([b.area, b.gov, b.logo], ['السادات', 'المنوفية', null]);
    expect(await Drafts.load('signup'), isNull);
    await messageLeaves(t);
  });

  testWidgets('TC-WIDGET-009 going back keeps the answers', (t) async {
    useFakes();
    await show(t, const SignUpScreen());
    await typeIn(t, 'signup-name', 'محمود');
    await next(t);
    await tapKey(t, 'step-back');
    expect(find.text('محمود'), findsOneWidget);
    expect((await Drafts.load('signup'))!['name'], 'محمود');
  });
}

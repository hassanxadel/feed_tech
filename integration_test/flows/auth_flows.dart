// Accounts: sign up (phone, the WhatsApp code staff send by hand, password, then the business questions), sign in,
// reset, and sign out.

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:feedtech/core/data/drafts.dart';
import 'package:feedtech/core/env/app_env.dart';
import 'package:feedtech/core/utils/validators.dart';

import '../support/harness.dart';

void authFlows() {
  flow('TC-INT-001',
      'a new business: phone, a code sent by hand on WhatsApp, password, several kinds, waits for activation, signs in again',
      (t) async {
    await launch(t);
    final phone = randomMobile(), e164 = toE164(phone)!, company = 'مصنع ${uniqueTag()}';

    await tap(t, 'login-create');
    await type(t, 'code-phone', phone);
    await next(t); // "اطلب كود التفعيل": asked while signed in anonymously
    await pumpUntil(t, find.text('وصل طلبك إلى فريق فيد تك، وسيصلك الكود قريباً.'));
    final asker = FirebaseAuth.instance.currentUser!;
    expect(asker.isAnonymous, isTrue);
    track(asker.uid);
    await staffSendsCode(e164);
    await pumpUntil(t, find.text('أرسلنا لك الكود على واتساب. اكتبه هنا.')); // live, without leaving the screen
    await type(t, 'code-digits', '000000');
    await pumpUntil(t, find.text('الكود غير صحيح. باقية لك 4 محاولات.'));
    await type(t, 'code-digits', emuCode); // the 6th digit confirms
    await pumpUntil(t, byKey('code-password'));
    await type(t, 'code-password', testPassword);
    await type(t, 'code-password2', testPassword);
    await next(t);

    // The account exists; the business questions follow, one per step.
    await pumpUntil(t, byKey('signup-name'));
    final uid = FirebaseAuth.instance.currentUser!.uid;
    expect(uid, asker.uid, reason: 'the password is added to the same account');
    expect((await emu.get('phoneVerifications/$uid'))?['phone'], e164);
    await type(t, 'signup-name', 'مختبر آلي');
    await next(t);
    await tap(t, 'opt-factory');
    await tap(t, 'opt-trader');
    await next(t);
    await type(t, 'signup-company', company);
    await next(t);
    await tap(t, 'place-tile');
    await type(t, 'place-search', 'السادات');
    await tap(t, 'city-المنوفية-السادات');
    await next(t);
    await tap(t, 'signup-photo');
    await tap(t, 'action-ImageSource.gallery');
    await pumpUntil(t, byKey('signup-photo-remove')); // the photo is on the step
    await next(t);
    await next(t); // no papers: "ابدأ دون توثيق"

    // Until staff activate it, only the activation screen opens.
    await pumpUntil(t, find.text('فعّل حسابك'));
    expect(byKey('tab-0'), findsNothing);
    final profile = (await emu.get('users/$uid'))!;
    expect(profile['company'], company);
    expect(profile['name'], 'مختبر آلي');
    expect(profile['kinds'], ['factory', 'trader']); // a list: records compare lists by identity
    expect((profile['kind'], profile['role']), ('factory', 'both'));
    expect((profile['area'], profile['gov']), ('السادات', 'المنوفية'));
    expect(profile['logo'], isA<String>(), reason: 'the profile photo is saved');
    expect((await emu.get('photos/${(profile['logo'] as String).split('.').first}'))?['owner'], uid);
    expect((await emu.get('users/$uid/private/contact'))?['phone'], toE164(phone));
    expect((await emu.get('accounts/$uid'))?['accountStatus'], 'pending');
    expect((await emu.get('phoneIndex/$e164'))?['uid'], uid, reason: 'the number now has an account');
    expect((await emu.get('otpSecrets/${(await emu.where('otpRequests', 'uid', uid)).single.$1.split('/').last}'))?['used'],
        isTrue);

    // Signing out while waiting (this once crashed the app), then in again: still waiting.
    await t.ensureVisible(find.text('تسجيل الخروج'));
    await t.tap(find.text('تسجيل الخروج'));
    await pumpUntil(t, byKey('login-phone'));
    await type(t, 'login-phone', phone);
    await type(t, 'login-password', testPassword);
    await tap(t, 'login-submit');
    await pumpUntil(t, find.text('فعّل حسابك'));

    // Staff activate it (backend/ /admin/activate): the market opens by itself.
    final now = DateTime.now();
    await emu.patch('accounts/$uid', {
      'accountStatus': 'active',
      'activatedAt': now,
      'activatedBy': 'test',
      'expiresAt': now.add(const Duration(days: 30)),
    });
    await pumpUntil(t, byKey('tab-0'));

    // Signed out, the same phone and password open the same account from the sign-in screen.
    await FirebaseAuth.instance.signOut();
    await type(t, 'login-phone', phone);
    await type(t, 'login-password', testPassword);
    await tap(t, 'login-submit');
    await pumpUntil(t, byKey('tab-0'));
    expect(FirebaseAuth.instance.currentUser?.uid, uid);
  });

  flow('TC-INT-011', 'an account from before passwords signs in with its PIN and is offered a stronger password once',
      (t) async {
    final u = await createUser(kind: 'trader', company: 'تاجر ${uniqueTag()}', password: '135790');
    await launch(t);
    await type(t, 'login-phone', u.phone);
    await type(t, 'login-password', '135790');
    await tap(t, 'login-submit');
    await pumpUntil(t, byKey('password-new'));
    await type(t, 'password-new', testPassword);
    await type(t, 'password-new2', testPassword);
    await tap(t, 'password-save');
    await pumpUntil(t, byKey('tab-0'));

    await FirebaseAuth.instance.signOut();
    await type(t, 'login-phone', u.phone);
    await type(t, 'login-password', testPassword);
    await tap(t, 'login-submit');
    await pumpUntil(t, byKey('tab-0'));
    expect(byKey('password-new'), findsNothing, reason: 'asked once');
  });

  flow('TC-INT-012', 'a forgotten password through the backend: the WhatsApp code, a new password, and straight in',
      (t) async {
    final was = AppEnv.otpProvider; // with codes sent by hand, customer service resets it (tool/admins.mjs)
    AppEnv.otpProvider = OtpProvider.cloudApi;
    addTearDown(() => AppEnv.otpProvider = was);
    final u = await createUser(kind: 'supplier', company: 'مورد ${uniqueTag()}');
    await launch(t);
    await tap(t, 'login-forgot');
    await type(t, 'code-phone', u.phone);
    await next(t);
    await type(t, 'code-digits', emuCode);
    await pumpUntil(t, byKey('code-password'));
    await type(t, 'code-password', 'new12345');
    await type(t, 'code-password2', 'new12345');
    await next(t);
    await pumpUntil(t, byKey('tab-0'));
    expect(FirebaseAuth.instance.currentUser?.uid, u.uid);
  });

  flow('TC-INT-010', 'sign out asks first, returns to the sign-in screen and forgets unfinished forms', (t) async {
    final u = await createUser(kind: 'trader', company: 'تاجر ${uniqueTag()}');
    await launch(t);
    await signIn(t, u);
    await Drafts.save('request', {'materialId': 'yellow_corn', '_step': 2}); // an unfinished request

    await tap(t, 'tab-3');
    await tap(t, 'account-logout');
    await tap(t, 'confirm-no'); // changed their mind: still signed in
    await pumpUntilGone(t, byKey('confirm-no'));
    expect(FirebaseAuth.instance.currentUser?.uid, u.uid);

    await tap(t, 'account-logout');
    await tap(t, 'confirm-yes');
    await pumpUntil(t, byKey('login-submit'));
    expect(FirebaseAuth.instance.currentUser, isNull);
    expect(await Drafts.load('request'), isNull, reason: 'the next person on this phone must not see it');
  });
}

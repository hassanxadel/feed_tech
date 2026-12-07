// Accounts: sign up (phone + PIN, then the business questions), sign in, and sign out.

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:feedtech/core/data/drafts.dart';
import 'package:feedtech/core/utils/validators.dart';

import '../support/harness.dart';

void authFlows() {
  flow('TC-INT-001', 'a new business signs up with phone and PIN, then signs in again', (t) async {
    await launch(t);
    final phone = randomMobile(), company = 'مصنع ${uniqueTag()}';

    await tap(t, 'login-create');
    await type(t, 'create-phone', phone);
    await type(t, 'create-pin', testPin);
    await type(t, 'create-pin2', testPin);
    await tap(t, 'create-submit');

    // The account exists; the business questions follow, one per step.
    await pumpUntil(t, byKey('signup-name'));
    final uid = FirebaseAuth.instance.currentUser!.uid;
    track(uid);
    await type(t, 'signup-name', 'مختبر آلي');
    await next(t);
    await tap(t, 'opt-factory');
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
    await pumpUntil(t, byKey('tab-0'));

    final profile = (await emu.get('users/$uid'))!;
    expect(profile['company'], company);
    expect(profile['name'], 'مختبر آلي');
    expect(profile['kind'], 'factory');
    expect(profile['role'], 'buy');
    expect((profile['area'], profile['gov']), ('السادات', 'المنوفية'));
    expect(profile['logo'], isA<String>(), reason: 'the profile photo is saved');
    expect((await emu.get('photos/${(profile['logo'] as String).split('.').first}'))?['owner'], uid);
    expect((await emu.get('users/$uid/private/contact'))?['phone'], toE164(phone));

    // Signed out, the same phone and PIN open the same account from the sign-in screen.
    await FirebaseAuth.instance.signOut();
    await type(t, 'login-phone', phone);
    await type(t, 'login-pin', testPin);
    await tap(t, 'login-submit');
    await pumpUntil(t, byKey('tab-0'));
    expect(FirebaseAuth.instance.currentUser?.uid, uid);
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

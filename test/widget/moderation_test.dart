// App Store guideline 1.2 (docs/APP_STORE.md): report an ad, a request or a business, block a business, words
// FeedTech does not publish, and what is shown instead of hidden or blocked content. Also 5.1.1(v): deleting the
// account from inside the app.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:feedtech/core/utils/validators.dart';
import 'package:feedtech/features/market/domain/ad.dart';
import 'package:feedtech/features/market/presentation/market_screens.dart';
import 'package:feedtech/features/moderation/domain/moderation.dart';
import 'package:feedtech/features/profile/domain/me.dart';
import 'package:feedtech/features/profile/presentation/profile_screens.dart';

import '../support/fakes.dart';
import '../support/screens.dart';

void main() {
  setUp(() => Me.uid = 'me');
  tearDown(() => Me.uid = '');

  Future<void> choose(WidgetTester t, String action) async {
    await tapKey(t, 'content-menu');
    await t.tap(byKey('action-$action'));
    await settle(t);
  }

  testWidgets('TC-WIDGET-077 report an ad: a reason is required, it goes to FeedTech once, the seller is not told',
      (t) async {
    final f = useFakes();
    f.ads.live = [testAd(id: 'ad1', sellerId: 'seller', at: DateTime.now())];
    await show(t, const AdScreen(id: 'ad1'));
    await choose(t, 'report');
    expect(find.textContaining('خلال 24 ساعة'), findsWidgets);
    await tapKey(t, 'report-send');
    expect(find.text('اختر سبب البلاغ'), findsOneWidget);
    await tapKey(t, 'report-fraud');
    await typeIn(t, 'report-note', 'السعر وهمي');
    await tapKey(t, 'report-send');
    expect(moderation.sent.single, (ReportTarget.ad, 'ad1', 'seller', ReportReason.fraud, 'السعر وهمي'));
    expect(find.textContaining('وصل بلاغك إلى فريق فيد تك'), findsOneWidget);
    await messageLeaves(t);
    // The business itself can be reported too; the same thing twice is sent once.
    await choose(t, 'report-user');
    await tapKey(t, 'report-spam');
    await tapKey(t, 'report-send');
    expect(moderation.sent.last.$1, ReportTarget.user);
    expect(moderation.sent.last.$2, 'seller');
    await messageLeaves(t);
    await choose(t, 'report');
    await tapKey(t, 'report-other');
    await tapKey(t, 'report-send');
    expect(moderation.sent, hasLength(2));
    expect(find.textContaining('بلّغت عن هذا من قبل'), findsOneWidget);
    await messageLeaves(t);
  });

  testWidgets('TC-WIDGET-078 block a business: asked first, its ad disappears at once, and unblocking brings it back',
      (t) async {
    final f = useFakes();
    f.ads.live = [testAd(id: 'ad1', sellerId: 'seller', company: 'شركة النور', at: DateTime.now())];
    await show(t, const AdScreen(id: 'ad1'));
    await choose(t, 'block');
    expect(find.textContaining('حظر شركة النور؟'), findsOneWidget);
    await t.tap(find.text('احظر'));
    await settle(t);
    expect(moderation.blocked, {'seller': 'شركة النور'});
    expect(find.text('حظرت شركة النور'), findsOneWidget);
    expect(byKey('content-menu'), findsNothing);
    await messageLeaves(t);
    await tapKey(t, 'unblock');
    expect(moderation.blocked, isEmpty);
    expect(byKey('content-menu'), findsOneWidget);
    await messageLeaves(t);
  });

  test('TC-WIDGET-082 lists leave out hidden content and blocked businesses, and change when someone is blocked',
      () async {
    useFakes();
    final source = StreamController<List<Ad>>();
    final seen = <List<String>>[];
    final sub = visibleOnly(source.stream, owner: (a) => a.sellerId, hidden: (a) => a.hidden)
        .listen((l) => seen.add([for (final a in l) a.id]));
    source.add([testAd(id: 'ok', sellerId: 's1'), testAd(id: 'hid', sellerId: 's1', hidden: true), testAd(id: 'b', sellerId: 's2')]);
    await pumpEventQueue();
    expect(seen.last, ['ok', 'b']);
    await moderation.block('s2', 'x');
    await pumpEventQueue();
    expect(seen.last, ['ok']);
    await moderation.unblock('s2');
    await pumpEventQueue();
    expect(seen.last, ['ok', 'b']);
    await sub.cancel();
    final count = seen.length;
    await moderation.block('s1', 'y');
    await pumpEventQueue();
    expect(seen, hasLength(count), reason: 'a closed list stops listening to blocks');
  });

  testWidgets('TC-WIDGET-079 hidden content: others see "not available", the owner sees why; no menu on your own ad',
      (t) async {
    final f = useFakes();
    f.ads.live = [
      testAd(id: 'theirs', sellerId: 'seller', hidden: true, at: DateTime.now()),
      testAd(id: 'mine', sellerId: 'me', hidden: true, at: DateTime.now()),
    ];
    await show(t, const AdScreen(id: 'theirs'));
    expect(find.text('هذا المحتوى غير متاح'), findsOneWidget);
    expect(byKey('content-menu'), findsNothing);
    await show(t, const AdScreen(key: Key('m'), id: 'mine'));
    expect(find.text('أخفى فريق فيد تك هذا الإعلان'), findsOneWidget);
    expect(byKey('content-menu'), findsNothing);
  });

  test('TC-WIDGET-080 words FeedTech does not publish are refused in every free-text field, whatever their spelling',
      () {
    const refused = 'احذف الألفاظ غير اللائقة: فيد تك لا ينشرها';
    for (final bad in ['يا شرموطة', 'إبن الكلب', 'ابن  الكَلب', 'You SHIT', 'f*ck-off fuck', 'عرص‏']) {
      expect(Validate.text(bad), refused, reason: bad);
    }
    for (final ok in ['ذرة صفراء أرجنتيني', 'كسب صويا 46%', 'نخالة قمح للمواشي', 'Dickens shipping', 'كسبنا العميل']) {
      expect(Validate.text(ok), isNull, reason: ok);
    }
  });

  testWidgets('TC-WIDGET-081 account deletion: asked twice, a password account confirms with its password; '
      'an iPhone account with Apple goes to Apple instead', (t) async {
    final f = useFakes();
    await show(
        t, Scaffold(body: Builder(builder: (c) => TextButton(onPressed: () => deleteAccountFlow(c), child: const Text('حذف')))));
    await t.tap(find.text('حذف'));
    await settle(t);
    await t.tap(find.text('لا، رجوع'));
    await settle(t);
    expect(f.profiles.deleted, isEmpty);
    await t.tap(find.text('حذف'));
    await settle(t);
    await t.tap(find.text('متابعة الحذف'));
    await settle(t);
    await t.tap(find.text('احذف حسابي نهائياً'));
    await settle(t);
    expect(f.profiles.deleted, isEmpty, reason: 'no password typed');
    await messageLeaves(t);
    await typeIn(t, 'delete-password', 'سر١٢٣٤٥٦');
    await t.tap(find.text('احذف حسابي نهائياً'));
    await settle(t);
    expect(f.profiles.deleted, ['سر123456']);
    await messageLeaves(t);
    // Apple only: no password to type; the app hands over to Apple, which also withdraws FeedTech's access.
    f.auth.methods = ['apple.com'];
    await t.tap(find.text('حذف'));
    await settle(t);
    await t.tap(find.text('متابعة الحذف'));
    await settle(t);
    expect(byKey('delete-password'), findsNothing);
    expect(f.profiles.deleted, ['سر123456', '']);
    await messageLeaves(t);
  });
}

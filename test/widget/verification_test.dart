// Verification papers in the app: what the draft asks for, the status on the profile, framing a photo, the badge.

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import 'package:feedtech/core/widgets/contact_card.dart';
import 'package:feedtech/core/widgets/info_widgets.dart';
import 'package:feedtech/core/widgets/ios.dart';
import 'package:feedtech/features/profile/data/paper_image.dart';
import 'package:feedtech/features/profile/domain/business.dart';
import 'package:feedtech/features/profile/domain/me.dart';
import 'package:feedtech/features/profile/presentation/verification_screens.dart';

import '../support/fakes.dart';

PaperPage page(String type, [int n = 1]) => PaperPage(type, n, Uint8List(300 * 1024), width: 1600, height: 1200);

void main() {
  tearDown(() {
    Me.clear();
    Verified.ids = {};
  });

  testWidgets('TC-WIDGET-055 the draft asks for each front page and both numbers, and sends western digits', (tester) async {
    final f = useFakes();
    final d = PapersDraft();
    addTearDown(d.dispose);
    expect(d.started, isFalse);
    expect(d.missing(), 'أضف صورة البطاقة الضريبية');
    d.put('taxCard', 1, page('taxCard'));
    expect(d.started, isTrue);
    expect(d.missing(), 'اكتب رقم التسجيل الضريبي، تجده على البطاقة الضريبية');
    d.numbers['taxCard']!.text = '١٢٣-٤٥٦-٧٨٩';
    expect(d.missing(), 'أضف صورة السجل التجاري');
    d.put('commercialRegister', 1, page('commercialRegister'));
    d.numbers['commercialRegister']!.text = 'abc';
    expect(d.missing(), 'رقم السجل التجاري أرقام فقط، والمكتوب فيه حروف');
    d.numbers['commercialRegister']!.text = ' 40213 ';
    expect(d.missing(), isNull);
    d.put('taxCard', 2, page('taxCard', 2)); // a back is optional, and sent when added
    await d.submit();
    final (tax, register, pages) = f.profiles.submitted.single;
    expect((tax, register), ('123-456-789', '40213'));
    expect(pages.map((p) => p.id), ['taxCard_1', 'taxCard_2', 'commercialRegister_1']);
  });

  testWidgets('TC-WIDGET-056 the profile shows each status: not sent, under review, refused with the reason, verified',
      (tester) async {
    final f = useFakes();
    for (final (status, verified, shows, button) in [
      ('none', false, 'لم يتم الرفع', 'ارفع المستندات'),
      ('pending', false, 'قيد المراجعة', 'أعد رفع المستندات'),
      ('rejected', false, 'مرفوض', 'أعد رفع المستندات'),
      ('approved', true, 'تم التوثيق ✓', null),
    ]) {
      f.profiles.papers = PaperReview(status: status, reason: status == 'rejected' ? 'صورة غير واضحة' : '');
      await tester.pumpWidget(inApp(Scaffold(
          body: VerificationCard(key: ValueKey(status), user: Business(id: 'u1', verified: verified)))));
      await settle(tester);
      expect(find.text(shows), findsOneWidget, reason: status);
      expect(find.text('السبب: صورة غير واضحة'), status == 'rejected' ? findsOneWidget : findsNothing, reason: status);
      expect(find.byKey(const Key('profile-verify')), button == null ? findsNothing : findsOneWidget, reason: status);
      if (button != null) expect(find.text(button), findsOneWidget, reason: status);
    }
  });

  testWidgets('TC-WIDGET-057 framing: corners crop, the turn buttons turn, and the frame comes back', (tester) async {
    final photo = img.encodeJpg(img.Image(width: 400, height: 300));
    PaperFrame? got;
    await tester.pumpWidget(inApp(const SizedBox(key: Key('page'))));
    Navigator.of(tester.element(find.byKey(const Key('page'))))
        .push<PaperFrame>(MaterialPageRoute(builder: (_) => PaperFrameScreen(bytes: photo, title: 'البطاقة الضريبية')))
        .then((f) => got = f);
    await tester.pump(); // the page slides in (its spinner never settles, so no pumpAndSettle)
    await tester.pump(const Duration(milliseconds: 500));
    // The photo decodes on the engine in two steps (codec, frame), each in real time.
    for (var i = 0; i < 50 && find.byType(CircularProgressIndicator, skipOffstage: false).evaluate().isNotEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }
    await tester.drag(find.byKey(const Key('paper-corner-0')), const Offset(40, 30));
    await tester.tap(find.byKey(const Key('paper-turn-right')));
    await tester.pump();
    await tester.drag(find.byKey(const Key('paper-corner-2')), const Offset(-40, -30));
    await tester.tap(find.byKey(const Key('paper-frame-done')));
    await tester.pumpAndSettle();
    expect(got, isNotNull);
    expect(got!.turns, 1);
    expect(got!.left, 0); // turning starts the crop again
    expect(got!.right, lessThan(1));
    expect(got!.bottom, lessThan(1));
  });

  testWidgets('TC-WIDGET-058 the badge: your own follows your profile at once, others on the contact card', (tester) async {
    Me.uid = 'me';
    Me.profile = const Business(id: 'me', verified: true);
    expect(Verified.has('me'), isTrue); // approved while the app is open: no restart needed
    expect(Verified.has('other'), isFalse);
    Verified.ids = {'other'};
    await tester.pumpWidget(inApp(const Scaffold(
        body: ContactCard(name: 'مصنع النور', uid: 'other', phone: '+201012345678', message: 'السلام عليكم'))));
    expect(find.text('رقم مصنع النور'), findsOneWidget);
    expect(find.byType(VerifiedBadge), findsOneWidget);
  });

  testWidgets('TC-WIDGET-059 what is missing shows above the send button and goes once the form changes', (tester) async {
    final f = useFakes();
    await tester.pumpWidget(inApp(const PapersScreen()));
    await settle(tester);
    await tester.tap(find.byKey(const Key('papers-send')));
    await settle(tester);
    final message = find.descendant(of: find.byType(BottomActions), matching: find.text('أضف صورة البطاقة الضريبية'));
    expect(message, findsOneWidget); // beside the button, so in sight however far the form is scrolled
    await tester.enterText(find.byKey(const ValueKey('paper-number-taxCard')), '1');
    await settle(tester);
    expect(find.text('أضف صورة البطاقة الضريبية'), findsNothing);
    expect(f.profiles.submitted, isEmpty);
  });

  testWidgets('TC-WIDGET-063 a wrong number says what is wrong with it, under its own box', (tester) async {
    useFakes();
    final d = PapersDraft();
    addTearDown(d.dispose);
    String? tax(String s) => (d..numbers['taxCard']!.text = s).numberProblem('taxCard');
    expect(tax(''), 'اكتب رقم التسجيل الضريبي، تجده على البطاقة الضريبية');
    expect(tax('12a-456'), 'رقم التسجيل الضريبي أرقام فقط، والمكتوب فيه حروف');
    expect(tax('123.456.789'), 'رقم التسجيل الضريبي أرقام فقط. افصل بينها بمسافة أو شرطة - إن أردت');
    expect(tax('1234567'), 'رقم التسجيل الضريبي 9 أرقام مثل 123-456-789، والمكتوب 7 فقط');
    expect(tax('29001011234567'), 'رقم التسجيل الضريبي 9 أرقام، وهذا يشبه الرقم القومي (14 رقماً)');
    expect(tax('1-234-567-890'), 'رقم التسجيل الضريبي 9 أرقام مثل 123-456-789، والمكتوب 10. هل كتبت رقم الملف بدلاً منه؟');
    expect(tax('١٢٣ ٤٥٦ ٧٨٩'), isNull);
    d.numbers['commercialRegister']!.text = '123-456-789';
    expect(d.numberProblem('commercialRegister'),
        'رقم السجل التجاري هو نفسه رقم التسجيل الضريبي. انقله من شهادة السجل التجاري');
    d.numbers['commercialRegister']!.text = '124578965214785'; // any length: offices number them differently
    expect(d.numberProblem('commercialRegister'), isNull);

    await tester.pumpWidget(inApp(const PapersScreen()));
    await settle(tester);
    final box = find.byKey(const ValueKey('paper-number-taxCard'));
    Finder under(String text) => find.descendant(of: box, matching: find.text(text));
    expect(under('9 أرقام، مثل 123-456-789'), findsOneWidget); // the expected shape, before anything is wrong
    expect(under('اكتب رقم التسجيل الضريبي، تجده على البطاقة الضريبية'), findsNothing); // no red before a try
    await tester.tap(find.byKey(const Key('papers-send')));
    await settle(tester);
    expect(under('اكتب رقم التسجيل الضريبي، تجده على البطاقة الضريبية'), findsOneWidget);
    await tester.enterText(box, '1234567');
    await settle(tester);
    expect(under('رقم التسجيل الضريبي 9 أرقام مثل 123-456-789، والمكتوب 7 فقط'), findsOneWidget); // follows the typing
  });
}

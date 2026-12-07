import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

import 'package:feedtech/core/widgets/contact_card.dart';

import '../support/fakes.dart';

/// Stands in for the phone: records what the app tried to open and says which links something can open.
class FakeLauncher extends UrlLauncherPlatform {
  FakeLauncher({this.opens = _all});
  static bool _all(String _) => true;
  final bool Function(String url) opens;
  final tried = <String>[];

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> canLaunch(String url) async => opens(url);

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    tried.add(url);
    return opens(url);
  }
}

Widget card({String? phone = '+201012345678'}) => inApp(Scaffold(
      body: ContactCard(name: 'مصنع النور', phone: phone, message: 'السلام عليكم', unavailable: 'لم يعد الرقم متاحاً'),
    ));

void main() {
  testWidgets('TC-WIDGET-039 shows the number the Egyptian way, with call and WhatsApp side by side', (tester) async {
    UrlLauncherPlatform.instance = FakeLauncher();
    await tester.pumpWidget(card());
    expect(find.text('رقم مصنع النور'), findsOneWidget);
    expect(find.text('01012345678'), findsOneWidget);
    expect(find.text('اتصال'), findsOneWidget);
    expect(find.text('واتساب'), findsOneWidget);
    final call = tester.getSize(find.ancestor(of: find.text('اتصال'), matching: find.bySubtype<OutlinedButton>()));
    final whatsapp = tester.getSize(find.ancestor(of: find.text('واتساب'), matching: find.bySubtype<OutlinedButton>()));
    expect(call, whatsapp); // two equal buttons
    expect(call.height, greaterThanOrEqualTo(48));
  });

  testWidgets('TC-WIDGET-040 call dials the full number', (tester) async {
    final phone = FakeLauncher();
    UrlLauncherPlatform.instance = phone;
    await tester.pumpWidget(card());
    await tester.tap(find.text('اتصال'));
    await tester.pump();
    expect(phone.tried, ['tel:+201012345678']);
  });

  testWidgets('TC-WIDGET-041 WhatsApp opens the app straight to the chat when it is installed', (tester) async {
    final phone = FakeLauncher();
    UrlLauncherPlatform.instance = phone;
    await tester.pumpWidget(card());
    await tester.tap(find.text('واتساب'));
    await tester.pump();
    expect(phone.tried, hasLength(1));
    expect(phone.tried.single, startsWith('whatsapp://send?phone=201012345678&text='));
  });

  testWidgets('TC-WIDGET-042 without the WhatsApp app it opens wa.me in the browser', (tester) async {
    final phone = FakeLauncher(opens: (url) => url.startsWith('https:'));
    UrlLauncherPlatform.instance = phone;
    await tester.pumpWidget(card());
    await tester.tap(find.text('واتساب'));
    await tester.pump();
    expect(phone.tried, hasLength(2));
    expect(phone.tried.last, startsWith('https://wa.me/201012345678?text='));
  });

  testWidgets('TC-WIDGET-043 when WhatsApp cannot open at all, it says so in Arabic', (tester) async {
    UrlLauncherPlatform.instance = FakeLauncher(opens: (_) => false);
    await tester.pumpWidget(card());
    await tester.tap(find.text('واتساب'));
    await tester.pump();
    expect(find.text('تطبيق واتساب غير مثبت على هاتفك'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('TC-WIDGET-044 a device that cannot call shows the number to dial from a phone', (tester) async {
    UrlLauncherPlatform.instance = FakeLauncher(opens: (_) => false);
    await tester.pumpWidget(card());
    await tester.tap(find.text('اتصال'));
    await tester.pump();
    expect(find.text('لا يمكن الاتصال من هذا الجهاز. اتصل بالرقم 01012345678 من هاتفك.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('TC-WIDGET-045 without a usable number both buttons are off and the card says why', (tester) async {
    for (final bad in [null, '', '0123']) {
      final phone = FakeLauncher();
      UrlLauncherPlatform.instance = phone;
      await tester.pumpWidget(card(phone: bad));
      expect(find.text('لم يعد الرقم متاحاً'), findsOneWidget, reason: '$bad');
      for (final label in ['اتصال', 'واتساب']) {
        final b = tester.widget<OutlinedButton>(find.ancestor(of: find.text(label), matching: find.bySubtype<OutlinedButton>()));
        expect(b.onPressed, isNull, reason: '$label, $bad');
      }
      await tester.tap(find.text('واتساب'), warnIfMissed: false);
      expect(phone.tried, isEmpty);
    }
  });
}

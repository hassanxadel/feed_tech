// Pictures of the home page and what belongs to it, with the app's real fonts, for looking at a design change:
//   flutter test test/shots --dart-define=SHOTS=build/shots
// Without SHOTS it does nothing: pixels differ between computers, so the checks are in test/widget/home_test.dart.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:feedtech/core/env/app_env.dart';
import 'package:feedtech/core/theme/app_theme.dart';

import '../support/fakes.dart';
import '../support/home.dart';
import '../support/screens.dart';

const _dir = String.fromEnvironment('SHOTS');

/// Phones and a tablet: logical size and the room of the notch.
const _screens = {
  'iphone_se': (Size(375, 667), 20.0),
  'iphone_15': (Size(393, 852), 59.0),
  'android': (Size(360, 800), 24.0),
  'ipad': (Size(1024, 1366), 24.0),
};

/// The icon fonts of the packages, and Cairo as the app itself loads it.
Future<void> _fonts() async {
  final manifest = jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
  for (final f in manifest.cast<Map<String, dynamic>>()) {
    final loader = FontLoader(f['family'] as String);
    for (final a in (f['fonts'] as List).cast<Map<String, dynamic>>()) {
      loader.addFont(rootBundle.load(a['asset'] as String));
    }
    await loader.load();
  }
  buildTheme(); // asks for every weight of Cairo; here, because a download begun inside the test's clock never ends
  await GoogleFonts.pendingFonts();
}

/// Loads a banner's photo into the app's image cache: like the fonts, a download begun inside the test never ends.
Future<void> _photo(String image) {
  final done = Completer<void>();
  NetworkImage(Uri.parse('${AppEnv.webUrl}/').resolve(image).toString())
      .resolve(ImageConfiguration.empty)
      .addListener(ImageStreamListener((_, __) {
    if (!done.isCompleted) done.complete();
  }, onError: (Object e, _) => debugPrint('no photo $image: $e')));
  return done.future.timeout(const Duration(seconds: 20), onTimeout: () {});
}

void main() {
  testWidgets('pictures', (t) async {
    HttpOverrides.global = null; // the real internet: Cairo and the banners
    WidgetsApp.debugAllowBannerOverride = false;
    SharedPreferences.setMockInitialValues({});
    // Where Google Fonts keeps its downloads.
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'),
        (_) async => (Directory('build/shots/fonts')..createSync(recursive: true)).absolute.path);
    await t.runAsync(_fonts);
    homeFixture();
    await t.runAsync(() => Future.wait([for (final b in banners) _photo(b.image)]));

    Future<void> load() async {
      for (var i = 0; i < 6; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 400)));
        await settle(t);
      }
    }

    Future<void> shot(String name) async {
      await t.runAsync(() async {
        final box = t.renderObject<RenderRepaintBoundary>(find.byKey(const Key('shot')));
        final png = await (await box.toImage(pixelRatio: 2)).toByteData(format: ui.ImageByteFormat.png);
        File('$_dir/$name.png')
          ..createSync(recursive: true)
          ..writeAsBytesSync(png!.buffer.asUint8List());
      });
    }

    for (final MapEntry(key: name, value: (size, notch)) in _screens.entries) {
      homeFixture();
      await phone(t, size, notch: notch);
      await t.pumpWidget(RepaintBoundary(key: const Key('shot'), child: inApp(homeTab())));
      await load();
      await shot('${name}_1_top');
      final page = find.descendant(of: find.byKey(const Key('home')), matching: find.byType(Scrollable)).first;
      for (final (i, by) in [320.0, 420.0, 420.0, 600.0].indexed) {
        await t.drag(page, Offset(0, -by), warnIfMissed: false);
        await settle(t);
        await shot('${name}_${i + 2}_scrolled');
      }
      Future<void> back() async {
        await t.pageBack();
        await settle(t);
      }

      await tapKey(t, 'home-about');
      await shot('${name}_6_about');
      await back();
      await tapKey(t, 'home-notifications');
      await shot('${name}_7_notifications');
      await back();
      await tapKey(t, 'tab-3');
      await shot('${name}_8_account');
      await t.pumpWidget(const SizedBox());
    }

    // The phone's largest text.
    homeFixture();
    t.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await phone(t, const Size(375, 2600), notch: 20);
    await t.pumpWidget(RepaintBoundary(key: const Key('shot'), child: inApp(homeTab())));
    await load();
    await shot('large_text');
    t.view.physicalSize = const Size(320, 1200);
    await settle(t);
    await shot('large_text_320');
    await t.pumpWidget(const SizedBox());
  }, skip: _dir.isEmpty, timeout: const Timeout(Duration(minutes: 5)));
}

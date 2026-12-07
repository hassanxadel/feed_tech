// Helpers for widget tests: a phone-sized screen, and finding and tapping by the keys the app gives its widgets.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

Finder byKey(String key) => find.byKey(ValueKey(key));

/// Shows [screen] on a phone with internet and lets it load.
Future<void> show(WidgetTester tester, Widget screen) async {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = const Size(480, 1000)
    ..padding = FakeViewPadding.zero // on a phone (see integration_test/app_test.dart) these are the real bars and
    ..viewInsets = FakeViewPadding.zero; // keyboard, in pixels of the real screen
  addTearDown(tester.view.reset);
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('dev.fluttercommunity.plus/connectivity'), (_) async => ['wifi']);
  // The phone answers haptics at once; unanswered, a button that vibrates would stay busy.
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (_) async => null);
  await tester.pumpWidget(inApp(screen));
  await settle(tester);
}

/// Scrolls to the widget with [key] and taps it.
Future<void> tapKey(WidgetTester tester, String key) async {
  await tester.ensureVisible(byKey(key));
  await tester.pump();
  await tester.tap(byKey(key));
  await settle(tester);
}

/// Types into the field with [key] (the key may sit on a wrapper around it).
Future<void> typeIn(WidgetTester tester, String key, String text) async {
  await tester.enterText(find.descendant(of: byKey(key), matching: find.byType(EditableText), matchRoot: true), text);
  await settle(tester);
}

/// The step form's main button.
Future<void> next(WidgetTester tester) => tapKey(tester, 'step-next');

/// Sets the number on screen by tapping it and typing, as a user can.
Future<void> setNumber(WidgetTester tester, String digits) async {
  await tapKey(tester, 'stepper-value');
  await typeIn(tester, 'stepper-input', digits);
  await tapKey(tester, 'stepper-done');
}

/// Lets the message at the bottom leave, so no timer outlives the test.
Future<void> messageLeaves(WidgetTester tester) => tester.pump(const Duration(seconds: 10));

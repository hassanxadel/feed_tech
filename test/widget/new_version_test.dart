// A web app left open learns about a newer deploy: "نسخة جديدة متاحة", and a tap reloads it.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:feedtech/core/widgets/new_version.dart';

import '../support/screens.dart';

void main() {
  testWidgets('TC-WIDGET-092 a newer deploy shows "نسخة جديدة متاحة" and a tap reloads; the same or an older one does not',
      (t) async {
    var reloads = 0;
    String? served = '20261224T0100-abc1234';
    final was = (buildId, servedBuild, reloadPage);
    buildId = '20261224T0100-abc1234';
    servedBuild = () async => served;
    reloadPage = () => reloads++;
    addTearDown(() {
      buildId = was.$1;
      servedBuild = was.$2;
      reloadPage = was.$3;
    });

    Future<void> open(String key) async {
      await show(t, NewVersionBar(key: Key(key), child: const Scaffold(body: Text('السوق'))));
      await t.pump();
    }

    await open('same');
    expect(find.textContaining('نسخة جديدة متاحة'), findsNothing, reason: 'the same build');

    served = '20261223T2300-0ffee11';
    await open('older');
    expect(find.textContaining('نسخة جديدة متاحة'), findsNothing, reason: 'an older file is no reason to reload');

    served = null;
    await open('unknown');
    expect(find.textContaining('نسخة جديدة متاحة'), findsNothing, reason: 'offline, or a deploy without the file');

    served = '20261224T0230-beef123';
    await open('newer');
    expect(find.textContaining('نسخة جديدة متاحة'), findsOneWidget);
    expect(find.text('السوق'), findsOneWidget);
    await t.tap(byKey('new-version-reload'));
    expect(reloads, 1);

    // A build without BUILD_ID (the phone apps) never asks.
    buildId = '';
    await open('phone');
    expect(find.textContaining('نسخة جديدة متاحة'), findsNothing);
    await t.pumpWidget(const SizedBox()); // stops the 15-minute timer
  });
}

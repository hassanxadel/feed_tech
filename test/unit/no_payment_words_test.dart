// No price, plan or way to pay for FeedTech itself anywhere in the app (Google Play payments policy, App Store
// 3.1.1): activation is asked for on WhatsApp, and its details are sent there. Payments between traders for goods
// (an order's "سجّل دفعة", paid and remaining, the Excel export) are theirs and stay.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The payment tracking between traders, the only place these words belong.
const _tradersPayments = {
  'lib/core/utils/spreadsheet.dart',
  'lib/features/deals/domain/payment.dart',
  'lib/features/deals/presentation/order_pdf.dart',
  'lib/features/deals/presentation/payment_widgets.dart',
  'lib/features/reports/domain/report.dart',
  'lib/features/reports/presentation/report_screens.dart',
};

final _banned = RegExp('1800|1,800|١٨٠٠|ج\\.م|إنستاباي|انستاباي|instapay|ipn\\.eg|اشتراك|اشترك|ادفع|دفعت', caseSensitive: false);

/// The activation screens and the banner: not even the general words.
const _activation = {
  'lib/features/profile/presentation/activation.dart',
  'lib/features/home/presentation/about_screen.dart',
  'lib/features/home/presentation/banners.dart',
  'lib/features/profile/domain/account.dart',
};
final _bannedThere = RegExp('تجديد|جدّد|الدفع|دفع|جنيه|شهر|باقة|سعر الاشتراك');

/// The text inside quotes, comments left out.
Iterable<String> _strings(String source) sync* {
  final code = source.split('\n').where((l) => !l.trimLeft().startsWith('//')).join('\n');
  for (final m in RegExp(r"'(?:[^'\\\n]|\\.)*'|" r'"(?:[^"\\\n]|\\.)*"').allMatches(code)) {
    yield m[0]!;
  }
}

void main() {
  test('TC-UNIT-111 the app names no price, plan or way to pay for FeedTech', () {
    final hits = <String>[];
    final files = Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'));
    for (final f in files) {
      final path = f.path.replaceAll(r'\', '/');
      if (path.startsWith('lib/admin/') || _tradersPayments.contains(path)) continue;
      for (final s in _strings(f.readAsStringSync())) {
        if (_banned.hasMatch(s) || (_activation.contains(path) && _bannedThere.hasMatch(s))) hits.add('$path: $s');
      }
    }
    for (final page in ['web/terms.html', 'web/privacy.html']) {
      for (final line in File(page).readAsLinesSync()) {
        if (_banned.hasMatch(line)) hits.add('$page: ${line.trim()}');
      }
    }
    expect(hits, isEmpty);
    expect(files.length, greaterThan(50), reason: 'run from the project folder');
  });

  test('TC-UNIT-111 the scan itself finds a price, InstaPay and "اشترك"', () {
    for (final s in ["'1,800 ج.م / شهر'", "'https://ipn.eg/S/x'", "'اشترك الآن'", "'دفعت'"]) {
      expect(_strings(s).any(_banned.hasMatch), isTrue, reason: s);
    }
    expect(_strings("// اشترك\nconst a = 'x';").any(_banned.hasMatch), isFalse, reason: 'comments are not shown');
  });
}

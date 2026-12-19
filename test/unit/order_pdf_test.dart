import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:xml/xml.dart';

import 'package:feedtech/features/deals/domain/payment.dart';
import 'package:feedtech/features/deals/presentation/order_pdf.dart';

import '../support/fakes.dart';
import 'report_test.dart' show order;

// Any font with Arabic letters; the app downloads Noto Kufi Arabic instead.
final _arabic = File('C:/Windows/Fonts/arial.ttf');

void main() {
  setUp(useFakes);

  test('TC-UNIT-106 the order PDF: the app logo as vectors, and an A4 document from either side', () async {
    final svg = XmlDocument.parse(logoSvg());
    expect(svg.findAllElements('rect').single.getAttribute('fill'), '#1B7A43');
    expect(svg.findAllElements('ellipse').length, 7); // six grains and the top one
    final o = order('o1', buying: true, other: 'a', company: 'شركة النور', qty: 10, price: 25000, status: 'confirmed', at: DateTime(2026, 11, 3));
    expect(orderPdfName(o), 'FeedTech_طلبية_O1.pdf');
    final font = pw.Font.ttf(ByteData.sublistView(_arabic.readAsBytesSync()));
    final pay = PaymentRecord(orderId: 'o1', entries: [PaymentEntry(amount: 100000, at: DateTime(2026, 11, 5), method: 'cheque')]);
    for (final (mine, record) in [('me', pay), ('a', null)]) {
      final bytes = await orderPdf(o, record, myUid: mine, regular: font, bold: font, now: DateTime(2026, 12, 1));
      expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
      expect(bytes.length, greaterThan(5000));
    }
  }, skip: _arabic.existsSync() ? false : 'needs an Arabic font');
}

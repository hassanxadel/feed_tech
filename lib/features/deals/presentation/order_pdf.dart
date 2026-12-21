// "PDF للطلب": an Arabic order confirmation with the FeedTech logo, to share or print. Built on the device.

import 'dart:typed_data';

import 'package:flutter/material.dart' show BuildContext, IconData, MediaQuery, Offset, Rect;
import 'package:material_symbols_icons/symbols.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import 'package:feedtech/core/constants/app_constants.dart';
import 'package:feedtech/core/constants/egypt_places.dart';
import 'package:feedtech/core/env/app_env.dart';
import 'package:feedtech/core/utils/formatters.dart';
import 'package:feedtech/core/utils/spreadsheet.dart' show dmyText;
import 'package:feedtech/core/widgets/feedback.dart';
import 'package:feedtech/core/widgets/ios.dart';
import 'package:feedtech/features/catalog/domain/product.dart';
import 'package:feedtech/features/deals/domain/deal.dart';
import 'package:feedtech/features/deals/domain/deal_rules.dart';
import 'package:feedtech/features/deals/domain/payment.dart';

const _green = PdfColor.fromInt(0xFF1B7A43), _greenBg = PdfColor.fromInt(0xFFE8F3EC), _muted = PdfColor.fromInt(0xFF5F6B66);

/// The app icon (lib/core/widgets/app_logo.dart) drawn as vectors: a green square, a white stem and seven grains.
String logoSvg() {
  const h = 66.0, c = 50.0;
  final grains = [
    for (final dy in [0.22, 0.0, -0.22])
      for (final side in [-1, 1])
        '<ellipse cx="0" cy="0" rx="${h * 0.08}" ry="${h * 0.135}" fill="#fff" '
            'transform="translate(${c + side * h * 0.13} ${c + dy * h - h * 0.05}) rotate(${side * 34.95})"/>',
  ];
  return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100">'
      '<rect width="100" height="100" rx="22" fill="#1B7A43"/>'
      '<line x1="$c" y1="${c + h * 0.5}" x2="$c" y2="${c - h * 0.32}" stroke="#fff" stroke-width="${h * 0.07}"/>'
      '${grains.join()}'
      '<ellipse cx="$c" cy="${c - h * 0.5 + h * 0.135}" rx="${h * 0.08}" ry="${h * 0.135}" fill="#fff"/>'
      '</svg>';
}

/// The file name of [o]'s confirmation.
String orderPdfName(Order o) => 'FeedTech_طلبية_${o.ref}.pdf';

/// The confirmation of [o] from [myUid]'s side; [pay] is that side's own payment record.
Future<Uint8List> orderPdf(Order o, PaymentRecord? pay,
    {required String myUid, required pw.Font regular, required pw.Font bold, DateTime? now}) {
  final at = now ?? DateTime.now();
  final buyer = o.buyerId == myUid;
  final r = pay ?? PaymentRecord(orderId: o.id);
  final product = [Catalog.nameOf(o.materialId), specsText(o.specs)].where((s) => s.isNotEmpty).join(' · ');
  pw.Widget row(String label, String value) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 4),
        child: pw.Row(children: [
          pw.SizedBox(width: 120, child: pw.Text(label, style: const pw.TextStyle(color: _muted))),
          pw.Expanded(child: pw.Text(value, style: pw.TextStyle(font: bold))),
        ]),
      );
  // A box that does not fit moves to the next page whole, instead of leaving its title behind.
  pw.Widget box(String title, List<pw.Widget> rows) => pw.Inseparable(
          child: pw.Container(
        margin: const pw.EdgeInsets.only(bottom: 12),
        padding: const pw.EdgeInsets.all(12),
        decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey300), borderRadius: pw.BorderRadius.circular(8)),
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Text(title, style: pw.TextStyle(font: bold, fontSize: 13, color: _green)),
          pw.SizedBox(height: 6),
          ...rows,
        ]),
      ));
  final doc = pw.Document(title: 'تأكيد الطلبية ${o.ref}', author: 'FeedTech', creator: 'FeedTech');
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    textDirection: pw.TextDirection.rtl,
    theme: pw.ThemeData.withFont(base: regular, bold: bold),
    margin: const pw.EdgeInsets.all(36),
    footer: (c) => pw.Text('صادر من تطبيق فيد تك · ${dmyText(at)} · ${AppEnv.webUrl}',
        style: const pw.TextStyle(fontSize: 9, color: _muted)),
    build: (c) => [
      pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.center, children: [
        pw.SvgImage(svg: logoSvg(), width: 44, height: 44),
        pw.SizedBox(width: 10),
        pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Text('فيد تك', style: pw.TextStyle(font: bold, fontSize: 18, color: _green)),
          pw.Text('سوق الأعلاف والخامات', style: const pw.TextStyle(fontSize: 10, color: _muted)),
        ]),
        pw.Spacer(),
        pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
          pw.Text('تأكيد طلبية', style: pw.TextStyle(font: bold, fontSize: 18)),
          pw.Text('رقم ${o.ref}', textDirection: pw.TextDirection.rtl, style: const pw.TextStyle(color: _muted)),
        ]),
      ]),
      pw.SizedBox(height: 14),
      pw.Container(
        padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: pw.BoxDecoration(color: _greenBg, borderRadius: pw.BorderRadius.circular(8)),
        child: pw.Text('حالة الطلبية: ${orderLabels[o.status] ?? o.status}', style: pw.TextStyle(font: bold, color: _green)),
      ),
      pw.SizedBox(height: 12),
      box('الطرفان', [row('البائع', o.sellerCompany), row('المشتري', o.buyerCompany)]),
      box('الطلبية', [
        row('المنتج', product),
        row('الكمية', tons(o.qty)),
        row('السعر', perTon(o.price)),
        row('الإجمالي', '${fmt(o.total)} جنيه'),
        row('طريقة السداد المتفق عليها', payments[o.payment] ?? o.payment),
        row('يوم التسليم', dmyText(o.deliveryDate)),
        row('مكان التسليم', placeLabel(o.place)),
      ]),
      box('التواريخ', [
        row('تاريخ الطلب', dmyText(o.createdAt)),
        if (o.confirmedAt != null || o.status == 'confirmed' || o.status == 'delivered')
          row('تاريخ التأكيد', dmyText(o.confirmedAt ?? o.updatedAt)),
        if (o.status == 'delivered') row('تاريخ التسليم', dmyText(o.updatedAt)),
      ]),
      box(buyer ? 'سجل الدفع (من سجل المشتري)' : 'سجل الدفع (من سجل البائع)', [
        row('الحالة', payStatusNames[r.status(o)]!),
        row(buyer ? 'المدفوع' : 'المحصّل', '${fmt(r.paid)} جنيه'),
        row('المتبقي', '${fmt(r.remaining(o))} جنيه'),
        for (final e in r.entries) row(dmyText(e.at), '${fmt(e.amount)} جنيه · ${payWays[e.method] ?? e.method}'),
      ]),
    ],
  ));
  return doc.save();
}

/// Builds the confirmation and offers to share or print it.
Future<void> shareOrderPdf(BuildContext context, Order o, PaymentRecord? pay, String myUid) async {
  final how = await actionSheet<String>(context, title: 'PDF للطلبية ${o.ref}', actions: [
    ('share', 'مشاركة الملف', Symbols.ios_share_rounded as IconData?),
    ('print', 'طباعة', Symbols.print_rounded),
  ]);
  if (how == null || !context.mounted) return;
  final size = MediaQuery.sizeOf(context);
  final middle = Rect.fromCenter(center: size.center(Offset.zero), width: 1, height: 1);
  try {
    final bytes = await orderPdf(o, pay,
        // Not Cairo: it has no isolated "ي" form, so "المشتري" and "إنستاباي" lost their last letter. Noto Kufi has every
        // Arabic form and Latin too (the order number, the web address), so no fallback font reverses them.
        myUid: myUid, regular: await PdfGoogleFonts.notoKufiArabicRegular(), bold: await PdfGoogleFonts.notoKufiArabicBold());
    how == 'share'
        // On an iPad the share sheet needs a point to come from: the middle of the screen.
        ? await Printing.sharePdf(bytes: bytes, filename: orderPdfName(o), bounds: middle)
        : await Printing.layoutPdf(onLayout: (_) async => bytes, name: orderPdfName(o));
  } catch (e, st) {
    reportError(e, st, reason: 'order pdf');
    if (context.mounted) showProblem(context, 'تعذّر تجهيز ملف PDF. تأكد من الإنترنت ثم حاول مرة أخرى.');
  }
}

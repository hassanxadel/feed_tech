import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:feedtech/core/utils/spreadsheet.dart';

String part(Uint8List xlsx, String path) => utf8.decode(ZipDecoder().decodeBytes(xlsx).findFile(path)!.content);

void main() {
  test('TC-UNIT-092 an xlsx sheet reads right to left, with a frozen bold header, a filter, real numbers and dates', () {
    final x = writeXlsx([
      XSheet('المشتريات', const [
        XCol('الشركة'),
        XCol('الإجمالي', kind: Kind.money),
        XCol('اليوم', kind: Kind.date),
        XCol('الكمية', kind: Kind.tons),
      ], [
        ['شركة النور', 250000, DateTime(2026, 11, 3), 10],
        ['مصنع "الفجر" & أولاده', 125000, DateTime(2026, 11, 20), 5],
        [
          const XCell('الإجمالي', look: Look.bold),
          const XCell(375000, look: Look.boldMoney, formula: 'SUM(B2:B3)'),
          null,
          const XCell(15, look: Look.boldTons, formula: 'SUM(D2:D3)'),
        ],
      ], filter: 'A1:D3'),
    ]);
    final sheet = part(x, 'xl/worksheets/sheet1.xml');
    expect(sheet, contains('rightToLeft="1"'));
    expect(sheet, contains('<pane ySplit="1" topLeftCell="A2" activePane="bottomLeft" state="frozen"/>'));
    expect(sheet, contains('numberStoredAsText="1"')); // no warning on phones kept as text
    expect(sheet, contains('<c r="A1" s="${Look.header.index}"'));
    expect(sheet, contains('<autoFilter ref="A1:D3"/>'));
    expect(sheet, contains('<c r="B2" s="${Look.money.index}"><v>250000</v></c>'));
    expect(sheet, contains('<c r="C2" s="${Look.date.index}"><v>46329.0</v></c>'));
    expect(sheet, contains('<f>SUM(B2:B3)</f><v>375000</v>'));
    expect(part(x, 'xl/workbook.xml'), contains('_xlnm._FilterDatabase'));
    expect(part(x, 'xl/styles.xml'), allOf(contains('ج.م'), contains('طن'), contains('dd/mm/yyyy')));
    final rows = readXlsx(x);
    expect(rows[0], ['الشركة', 'الإجمالي', 'اليوم', 'الكمية']);
    expect(rows[1], ['شركة النور', 250000, 46329.0, 10]);
    expect(rows[2][0], 'مصنع "الفجر" & أولاده');
    expect(rows[3], ['الإجمالي', 375000, null, 15]);
    expect(excelDate(DateTime(2026, 11, 3, 18)), 46329.75);
  });

  test('TC-UNIT-093 CSV keeps Arabic, dates as day/month/year, links as their address, and never runs a formula', () {
    final csv = XSheet('المبيعات', const [XCol('الشركة'), XCol('اليوم', kind: Kind.date), XCol('المبلغ')], [
      ['=HYPERLINK("http://x")', DateTime(2026, 11, 3), 1500],
      ['شركة, النور', DateTime(2026, 11, 3, 14, 5), -20],
      [linkCell('https://feedtech.app/?order=o1', 'افتح الطلبية'), null, null],
    ]).toCsvText();
    expect(csv.startsWith('﻿'), isTrue);
    final lines = csv.substring(1).split('\r\n');
    expect(lines, [
      'الشركة,اليوم,المبلغ',
      '"\'=HYPERLINK(""http://x"")",03/11/2026,1500',
      '"شركة, النور",03/11/2026 14:05,-20',
      'https://feedtech.app/?order=o1,,',
    ]);
  });

  test('TC-UNIT-094 a file that is not a workbook is refused; sheet and column names follow Excel', () {
    expect(() => readXlsx(Uint8List.fromList(utf8.encode('not a workbook'))), throwsFormatException);
    expect([colName(0), colName(25), colName(26), colName(27), colName(52)], ['A', 'Z', 'AA', 'AB', 'BA']);
    expect(sheetName('إعلاناتي/طلباتي'), 'إعلاناتي طلباتي');
    expect(sheetName('ا' * 40).length, 31);
    // Two sheets with the same name get a number, as Excel refuses duplicates.
    final x = writeXlsx([XSheet('ملخص', const [XCol('a')], const []), XSheet('ملخص', const [XCol('b')], const [])]);
    expect(part(x, 'xl/workbook.xml'), allOf(contains('name="ملخص"'), contains('name="ملخص 2"')));
    expect(readXlsx(x, sheet: 'ملخص 2').first, ['b']);
  });
}

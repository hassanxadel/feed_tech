// Excel files built on the phone, with no server: a small .xlsx writer (and a reader for the ads import) on top of
// the MIT `archive` and `xml` packages. The `excel` package cannot freeze the header row or add an auto-filter,
// which every exported sheet has. Also CSV, which Excel opens with Arabic intact.

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

/// What a column holds: decides the cell type and number format of plain values in it.
enum Kind { text, count, money, tons, date, dateTime }

class XCol {
  const XCol(this.header, {this.kind = Kind.text, this.width = 14});
  final String header;
  final Kind kind;
  final double width;
}

/// Cell looks. Plain values take their column's look; [XCell] picks one.
enum Look { text, header, count, money, tons, date, dateTime, bold, boldMoney, boldTons, boldCount, link }

/// A value with its own look, or a formula with the value it gives (shown until the sheet recalculates).
class XCell {
  const XCell(this.value, {this.look, this.formula});
  final Object? value;
  final Look? look;
  final String? formula;
}

/// A link that opens in the browser: =HYPERLINK(url, label).
XCell linkCell(String url, String label) =>
    XCell(label, look: Look.link, formula: 'HYPERLINK("${url.replaceAll('"', '""')}","${label.replaceAll('"', '""')}")');

/// One sheet. Row 1 is the header ([columns]), frozen and bold. [filter] is the range of the auto-filter; by default
/// the header and every row under it.
class XSheet {
  XSheet(this.name, this.columns, this.rows, {this.filter, this.header = true});
  final String name;
  final List<XCol> columns;
  final List<List<Object?>> rows;
  final String? filter;
  final bool header;

  /// The sheet as CSV (dates as dd/mm/yyyy, formulas as their value, links as the address).
  String toCsvText() => toCsv([
        if (header) [for (final c in columns) c.header],
        for (final r in rows) [for (final v in r) _plain(v)],
      ]);
}

/// "A", "B", … "Z", "AA" for column [i] (0-based).
String colName(int i) => i < 26 ? String.fromCharCode(65 + i) : colName(i ~/ 26 - 1) + colName(i % 26);

/// Days since 30 Dec 1899, as Excel stores dates (the clock time read as is, no time zone).
double excelDate(DateTime d) =>
    DateTime.utc(d.year, d.month, d.day, d.hour, d.minute, d.second).difference(DateTime.utc(1899, 12, 30)).inSeconds /
    86400;

String _two(int n) => n.toString().padLeft(2, '0');
String dmyText(DateTime d) => '${_two(d.day)}/${_two(d.month)}/${d.year}';

Object? _plain(Object? v) => switch (v) {
      XCell(formula: final f?, value: final x) when f.startsWith('HYPERLINK') => RegExp(r'HYPERLINK\("([^"]*)"').firstMatch(f)?.group(1) ?? x,
      XCell(value: final x) => _plain(x),
      DateTime d => d.hour == 0 && d.minute == 0 ? dmyText(d) : '${dmyText(d)} ${_two(d.hour)}:${_two(d.minute)}',
      _ => v,
    };

// ── Writing ─────────────────────────────────────────────────────────────────

const _main = 'http://schemas.openxmlformats.org/spreadsheetml/2006/main';
const _rel = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
const _pkg = 'http://schemas.openxmlformats.org/package/2006/relationships';

// Characters XML 1.0 cannot carry at all are dropped; the rest escaped.
final _bad = RegExp('[\u0000-\u0008\u000B\u000C\u000E-\u001F￾￿]');
String _esc(String s) => s
    .replaceAll(_bad, '')
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

/// Excel refuses sheet names over 31 characters or with []:*?/\.
String sheetName(String s) {
  final t = s.replaceAll(RegExp(r'[\[\]:*?/\\]'), ' ').trim();
  return t.length > 31 ? t.substring(0, 31) : t;
}

Look _lookFor(Object v, Kind k) => switch (v) {
      DateTime d => k == Kind.dateTime || d.hour != 0 || d.minute != 0 ? Look.dateTime : Look.date,
      num _ => switch (k) { Kind.money => Look.money, Kind.tons => Look.tons, _ => Look.count },
      _ => Look.text,
    };

String _cell(String ref, Object? v, Kind kind) {
  if (v == null) return '';
  final x = v is XCell ? v : XCell(v);
  final value = x.value;
  final look = x.look ?? (value == null ? Look.text : _lookFor(value, kind));
  final s = look.index;
  final f = x.formula == null ? '' : '<f>${_esc(x.formula!)}</f>';
  return switch (value) {
    num n when n.isFinite => '<c r="$ref" s="$s">$f<v>$n</v></c>',
    DateTime d => '<c r="$ref" s="$s">$f<v>${excelDate(d)}</v></c>',
    bool b => '<c r="$ref" s="$s" t="b">$f<v>${b ? 1 : 0}</v></c>',
    null when f.isNotEmpty => '<c r="$ref" s="$s">$f</c>',
    _ when f.isNotEmpty => '<c r="$ref" s="$s" t="str">$f<v>${_esc('$value')}</v></c>',
    _ => '<c r="$ref" s="$s" t="inlineStr"><is><t xml:space="preserve">${_esc('$value')}</t></is></c>',
  };
}

String _sheetXml(XSheet sh) {
  final b = StringBuffer('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<worksheet xmlns="$_main" xmlns:r="$_rel"><sheetViews><sheetView rightToLeft="1" workbookViewId="0">');
  if (sh.header) {
    b.write('<pane ySplit="1" topLeftCell="A2" activePane="bottomLeft" state="frozen"/>'
        '<selection pane="bottomLeft" activeCell="A2" sqref="A2"/>');
  }
  b.write('</sheetView></sheetViews><sheetFormatPr defaultRowHeight="18"/><cols>');
  for (final (i, c) in sh.columns.indexed) {
    b.write('<col min="${i + 1}" max="${i + 1}" width="${c.width}" customWidth="1"/>');
  }
  b.write('</cols><sheetData>');
  final rows = [
    if (sh.header) [for (final c in sh.columns) XCell(c.header, look: Look.header)],
    ...sh.rows,
  ];
  for (final (r, row) in rows.indexed) {
    b.write('<row r="${r + 1}">');
    for (final (c, v) in row.indexed) {
      b.write(_cell('${colName(c)}${r + 1}', v, c < sh.columns.length ? sh.columns[c].kind : Kind.text));
    }
    b.write('</row>');
  }
  b.write('</sheetData>');
  final filter = _filterOf(sh);
  if (filter != null) b.write('<autoFilter ref="$filter"/>');
  // Phones and order numbers are text on purpose; without this Excel marks each one as "number stored as text".
  b.write('<ignoredErrors><ignoredError sqref="A1:XFD1048576" numberStoredAsText="1"/></ignoredErrors></worksheet>');
  return b.toString();
}

String? _filterOf(XSheet sh) =>
    sh.filter ?? (sh.header && sh.columns.isNotEmpty ? 'A1:${colName(sh.columns.length - 1)}${sh.rows.length + 1}' : null);

// Number formats: thousands separators, Egyptian pounds and tons in words, day/month/year dates.
const _styles = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
    '<styleSheet xmlns="$_main"><numFmts count="4">'
    '<numFmt numFmtId="164" formatCode="#,##0&quot; ج.م&quot;"/>'
    '<numFmt numFmtId="165" formatCode="#,##0&quot; طن&quot;"/>'
    '<numFmt numFmtId="166" formatCode="dd/mm/yyyy"/>'
    '<numFmt numFmtId="167" formatCode="dd/mm/yyyy hh:mm"/></numFmts>'
    '<fonts count="3"><font><sz val="11"/><name val="Arial"/><family val="2"/></font>'
    '<font><b/><sz val="11"/><name val="Arial"/><family val="2"/></font>'
    '<font><u/><sz val="11"/><color rgb="FF0563C1"/><name val="Arial"/><family val="2"/></font></fonts>'
    '<fills count="3"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill>'
    '<fill><patternFill patternType="solid"><fgColor rgb="FFE8F5EC"/><bgColor indexed="64"/></patternFill></fill></fills>'
    '<borders count="2"><border><left/><right/><top/><bottom/><diagonal/></border>'
    '<border><left/><right/><top/><bottom style="thin"><color rgb="FF1B7A43"/></bottom><diagonal/></border></borders>'
    '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
    '<cellXfs count="12">'
    // In the order of [Look].
    '<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0" applyAlignment="1"><alignment readingOrder="2"/></xf>'
    '<xf numFmtId="0" fontId="1" fillId="2" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1">'
    '<alignment readingOrder="2" wrapText="1" vertical="center"/></xf>'
    '<xf numFmtId="3" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>'
    '<xf numFmtId="164" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>'
    '<xf numFmtId="165" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>'
    '<xf numFmtId="166" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>'
    '<xf numFmtId="167" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>'
    '<xf numFmtId="0" fontId="1" fillId="0" borderId="0" xfId="0" applyFont="1" applyAlignment="1"><alignment readingOrder="2"/></xf>'
    '<xf numFmtId="164" fontId="1" fillId="0" borderId="0" xfId="0" applyNumberFormat="1" applyFont="1"/>'
    '<xf numFmtId="165" fontId="1" fillId="0" borderId="0" xfId="0" applyNumberFormat="1" applyFont="1"/>'
    '<xf numFmtId="3" fontId="1" fillId="0" borderId="0" xfId="0" applyNumberFormat="1" applyFont="1"/>'
    '<xf numFmtId="0" fontId="2" fillId="0" borderId="0" xfId="0" applyFont="1"/>'
    '</cellXfs><cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles></styleSheet>';

/// The workbook as .xlsx bytes. Every sheet reads right to left; formulas are recalculated when it opens.
Uint8List writeXlsx(List<XSheet> sheets) {
  final names = <String>[];
  for (final s in sheets) {
    var n = sheetName(s.name), i = 2;
    while (names.contains(n)) {
      n = sheetName('${s.name} ${i++}');
    }
    names.add(n);
  }
  final a = Archive();
  void add(String path, String text) => a.addFile(ArchiveFile.bytes(path, utf8.encode(text)));
  add('[Content_Types].xml',
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
      '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
      '<Default Extension="xml" ContentType="application/xml"/>'
      '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
      '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
      '${[for (var i = 1; i <= sheets.length; i++) '<Override PartName="/xl/worksheets/sheet$i.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'].join()}'
      '</Types>');
  add('_rels/.rels',
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="$_pkg">'
      '<Relationship Id="rId1" Type="$_rel/officeDocument" Target="xl/workbook.xml"/></Relationships>');
  final defined = [
    for (final (i, s) in sheets.indexed)
      if (_filterOf(s) case final f?)
        '<definedName name="_xlnm._FilterDatabase" localSheetId="$i" hidden="1">'
            '${_esc("'${names[i].replaceAll("'", "''")}'")}!${_absolute(f)}</definedName>',
  ];
  add('xl/workbook.xml',
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><workbook xmlns="$_main" xmlns:r="$_rel"><sheets>'
      '${[for (var i = 0; i < sheets.length; i++) '<sheet name="${_esc(names[i])}" sheetId="${i + 1}" r:id="rId${i + 1}"/>'].join()}'
      '</sheets>${defined.isEmpty ? '' : '<definedNames>${defined.join()}</definedNames>'}'
      '<calcPr calcId="191029" fullCalcOnLoad="1"/></workbook>');
  add('xl/_rels/workbook.xml.rels',
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="$_pkg">'
      '${[for (var i = 1; i <= sheets.length; i++) '<Relationship Id="rId$i" Type="$_rel/worksheet" Target="worksheets/sheet$i.xml"/>'].join()}'
      '<Relationship Id="rId${sheets.length + 1}" Type="$_rel/styles" Target="styles.xml"/></Relationships>');
  add('xl/styles.xml', _styles);
  for (final (i, s) in sheets.indexed) {
    add('xl/worksheets/sheet${i + 1}.xml', _sheetXml(s));
  }
  return ZipEncoder().encodeBytes(a);
}

String _absolute(String range) =>
    range.split(':').map((r) => r.replaceAllMapped(RegExp(r'([A-Z]+)(\d+)'), (m) => '\$${m[1]}\$${m[2]}')).join(':');

// ── Reading (the ads import) ────────────────────────────────────────────────

/// The rows of the first sheet (or the one called [sheet]): text as String, numbers as num, empty cells as null.
/// Throws [FormatException] when the bytes are not an Excel file.
List<List<Object?>> readXlsx(Uint8List bytes, {String? sheet}) {
  final Archive zip;
  try {
    zip = ZipDecoder().decodeBytes(bytes);
  } catch (_) {
    throw const FormatException('not an xlsx file');
  }
  String? text(String path) {
    final f = zip.findFile(path);
    return f == null ? null : utf8.decode(f.content, allowMalformed: true);
  }

  final book = text('xl/workbook.xml');
  final rels = text('xl/_rels/workbook.xml.rels');
  if (book == null || rels == null) throw const FormatException('not an xlsx file');
  final sheets = XmlDocument.parse(book).findAllElements('sheet').toList();
  if (sheets.isEmpty) return const [];
  final chosen = sheets.firstWhere((s) => s.getAttribute('name') == sheet, orElse: () => sheets.first);
  final rid = chosen.attributes.firstWhere((a) => a.name.local == 'id' && a.name.prefix == 'r').value;
  var target = XmlDocument.parse(rels)
          .findAllElements('Relationship')
          .firstWhere((r) => r.getAttribute('Id') == rid)
          .getAttribute('Target') ??
      '';
  target = target.startsWith('/') ? target.substring(1) : 'xl/$target';
  final shared = [
    for (final si in XmlDocument.parse(text('xl/sharedStrings.xml') ?? '<sst/>').findAllElements('si'))
      si.findAllElements('t').map((t) => t.innerText).join(),
  ];
  final data = text(target);
  if (data == null) throw const FormatException('sheet missing');
  final out = <List<Object?>>[];
  for (final row in XmlDocument.parse(data).findAllElements('row')) {
    final r = int.tryParse(row.getAttribute('r') ?? '') ?? out.length + 1;
    while (out.length < r) {
      out.add([]);
    }
    final cells = out[r - 1];
    for (final c in row.findElements('c')) {
      final col = _colIndex(c.getAttribute('r')) ?? cells.length;
      final v = c.getElement('v')?.innerText;
      final Object? value = switch (c.getAttribute('t')) {
        's' => v == null ? null : shared[int.parse(v)],
        'inlineStr' => c.findAllElements('t').map((t) => t.innerText).join(),
        'str' || 'e' => v,
        'b' => v == '1',
        _ => v == null ? null : num.tryParse(v),
      };
      while (cells.length <= col) {
        cells.add(null);
      }
      cells[col] = value is String && value.isEmpty ? null : value;
    }
  }
  return out;
}

int? _colIndex(String? ref) {
  final m = RegExp(r'^([A-Z]+)').firstMatch(ref ?? '');
  if (m == null) return null;
  var n = 0;
  for (final ch in m[1]!.codeUnits) {
    n = n * 26 + ch - 64;
  }
  return n - 1;
}

// ── CSV ─────────────────────────────────────────────────────────────────────

/// CSV that Excel opens with Arabic intact (UTF-8 with a BOM). Text that starts like a formula is
/// prefixed with ' so a company name such as "=HYPERLINK(...)" can never run in the spreadsheet.
String toCsv(List<List<Object?>> rows) => '﻿${rows.map((r) => r.map(_csvCell).join(',')).join('\r\n')}';

String _csvCell(Object? v) {
  if (v == null) return '';
  if (v is num) return '$v';
  var s = '$v';
  if (s.isNotEmpty && '=+-@\t\r'.contains(s[0])) s = "'$s";
  return s.contains(RegExp('[",\r\n]')) ? '"${s.replaceAll('"', '""')}"' : s;
}

// "استيراد إعلانات من إكسل": the template a seller fills in, and the check of every row before anything is
// published. Each row must pass the same checks as the ad form (AdInput.problem) and firestore.rules.

import 'package:feedtech/core/constants/app_constants.dart';
import 'package:feedtech/core/utils/arabic.dart';
import 'package:feedtech/core/utils/formatters.dart';
import 'package:feedtech/core/utils/spreadsheet.dart';
import 'package:feedtech/features/catalog/domain/product.dart';
import 'package:feedtech/features/market/domain/ad.dart';

/// The most ads one file may publish: they go in one batch (two writes each, under Firestore's 500).
const maxImportRows = 100;

const importColumns = [
  'المنتج *',
  'النوع / المنشأ',
  'التعبئة والتسليم *',
  'الكمية بالطن *',
  'أقل كمية للطلب بالطن *',
  'السعر للطن (فارغ = السعر عند الطلب)',
  'طرق السداد *',
  'أيام التوصيل (للمعبأ واصل)',
  'المواصفات',
  'ملاحظات',
];

/// The template: the ads sheet to fill in, and the accepted values with an example.
List<XSheet> importTemplate() => [
      XSheet('الإعلانات', [
        const XCol('المنتج *', width: 22),
        const XCol('النوع / المنشأ', width: 14),
        const XCol('التعبئة والتسليم *', width: 16),
        const XCol('الكمية بالطن *', kind: Kind.count, width: 14),
        const XCol('أقل كمية للطلب بالطن *', kind: Kind.count, width: 16),
        const XCol('السعر للطن (فارغ = السعر عند الطلب)', kind: Kind.count, width: 20),
        const XCol('طرق السداد *', width: 22),
        const XCol('أيام التوصيل (للمعبأ واصل)', kind: Kind.count, width: 14),
        const XCol('المواصفات', width: 24),
        const XCol('ملاحظات', width: 24),
      ], const []),
      XSheet('القيم المقبولة', const [
        XCol('المنتجات', width: 24),
        XCol('أنواعها', width: 30),
        XCol('التعبئة والتسليم', width: 18),
        XCol('طرق السداد', width: 16),
      ], [
        for (var i = 0; i < [Catalog.all.length, packagings.length, payments.length].reduce((a, b) => a > b ? a : b); i++)
          [
            i < Catalog.all.length ? Catalog.all[i].name : null,
            i < Catalog.all.length ? Catalog.all[i].origins.join('، ') : null,
            i < packagings.length ? packagings.values.elementAt(i).label : null,
            i < payments.length ? payments.values.elementAt(i) : null,
          ],
        [],
        [const XCell('اكتب كل إعلان في صف من ورقة "الإعلانات"، بالأسماء كما في هذه القائمة.', look: Look.bold)],
        [const XCell('أكثر من طريقة سداد: بينها فاصلة، مثل: كاش، تحويل بنكي. السعر الفارغ يظهر "السعر عند الطلب".', look: Look.bold)],
        [const XCell('الكميات والأسعار أرقام صحيحة بدون كسور. الحد $maxImportRows إعلان في الملف.', look: Look.bold)],
      ], filter: 'A1:D${[Catalog.all.length, packagings.length, payments.length].reduce((a, b) => a > b ? a : b) + 1}'),
    ];

/// One row of the file: what it would publish, or why it cannot.
class ImportRow {
  const ImportRow(this.row, this.input, this.problems);
  final int row; // as Excel numbers it
  final AdInput? input;
  final List<String> problems;
  bool get ok => problems.isEmpty && input != null;
}

String _text(Object? v) => v == null ? '' : (v is num && v == v.roundToDouble() ? '${v.toInt()}' : '$v').trim();

/// A whole number from a number cell or text typed with separators or Arabic digits; null when empty.
int? _number(Object? v) => v is num ? (v == v.roundToDouble() ? v.toInt() : -1) : (_text(v).isEmpty ? null : parseAmount(_text(v)) ?? -1);

String? _find(Map<String, String> byLabel, String typed) {
  final t = normalizeArabic(typed);
  for (final e in byLabel.entries) {
    if (normalizeArabic(e.value) == t) return e.key;
  }
  return null;
}

/// Checks the rows under the header (the first row of [rows] is the header). Empty rows are skipped. [area] and
/// [gov] are the seller's, from its profile.
List<ImportRow> parseAdRows(List<List<Object?>> rows, {required String area, required String gov}) {
  final out = <ImportRow>[];
  for (var i = 1; i < rows.length; i++) {
    final r = [...rows[i], for (var k = rows[i].length; k < importColumns.length; k++) null];
    if (r.every((v) => _text(v).isEmpty)) continue;
    final problems = <String>[];
    final name = _text(r[0]);
    final product = name.isEmpty ? null : Catalog.all.where((c) => normalizeArabic(c.name) == normalizeArabic(name)).firstOrNull;
    if (name.isEmpty) {
      problems.add('اكتب اسم المنتج');
    } else if (product == null) {
      problems.add('المنتج "$name" غير موجود في قائمة فيد تك');
    }
    final originTyped = _text(r[1]);
    String? origin;
    if (originTyped.isNotEmpty && product != null) {
      origin = product.origins.where((o) => normalizeArabic(o) == normalizeArabic(originTyped)).firstOrNull;
      if (origin == null) {
        problems.add(product.origins.isEmpty
            ? 'هذا المنتج بلا أنواع: اترك خانة النوع فارغة'
            : 'النوع "$originTyped" غير متاح لهذا المنتج (المتاح: ${product.origins.join('، ')})');
      }
    }
    final packTyped = _text(r[2]);
    final packaging = _find({for (final e in packagings.entries) e.key: e.value.label}, packTyped);
    if (packaging == null) {
      problems.add(packTyped.isEmpty
          ? 'اختر التعبئة والتسليم'
          : 'التعبئة "$packTyped" غير معروفة (اكتب: ${packagings.values.map((p) => p.label).join(' أو ')})');
    }
    final qty = _number(r[3]), minOrder = _number(r[4]), price = _number(r[5]), days = _number(r[7]);
    if (qty == null || qty < 0) problems.add(qty == null ? 'اكتب الكمية بالطن' : 'الكمية يجب أن تكون رقماً صحيحاً');
    if (minOrder == null || minOrder < 0) {
      problems.add(minOrder == null ? 'اكتب أقل كمية للطلب' : 'أقل كمية للطلب يجب أن تكون رقماً صحيحاً');
    }
    if (price != null && price < 0) problems.add('السعر يجب أن يكون رقماً صحيحاً');
    if (days != null && days < 0) problems.add('أيام التوصيل يجب أن تكون رقماً صحيحاً');
    final ways = [for (final w in _text(r[6]).split(RegExp(r'[،,/؛;]| و ')) ) if (w.trim().isNotEmpty) w.trim()];
    final picked = <String>[];
    for (final w in ways) {
      final k = _find(payments, w);
      k == null ? problems.add('طريقة السداد "$w" غير معروفة (اكتب: ${payments.values.join(' أو ')})') : picked.add(k);
    }
    if (ways.isEmpty) problems.add('اكتب طريقة سداد واحدة على الأقل');
    AdInput? input;
    if (problems.isEmpty) {
      input = AdInput(
        materialId: product!.id,
        origin: origin,
        specs: _text(r[8]),
        packaging: packaging!,
        qty: qty!,
        minOrder: minOrder!,
        price: price,
        payments: {...picked}.toList(),
        deliveryDays: packaging == 'delivered' ? (days ?? 0) : 0,
        photos: const [],
        notes: _text(r[9]),
        area: area,
        gov: gov,
      );
      final p = input.problem();
      if (p != null) problems.add(p);
    }
    out.add(ImportRow(i + 1, input, problems));
  }
  return out;
}

/// What stops the whole file, before its rows are looked at; null when its rows can be checked.
String? importFileProblem(List<List<Object?>> rows) {
  if (rows.isEmpty || rows.first.every((v) => _text(v).isEmpty)) return 'الملف فارغ. استخدم قالب فيد تك وأضف إعلاناتك تحته';
  final header = [for (final v in rows.first) normalizeArabic(_text(v))];
  if (!header.contains(normalizeArabic(importColumns.first))) {
    return 'هذا ليس قالب فيد تك: الصف الأول يجب أن يبدأ بـ "${importColumns.first}". حمّل القالب واملأه';
  }
  final filled = rows.skip(1).where((r) => r.any((v) => _text(v).isNotEmpty)).length;
  if (filled == 0) return 'لا توجد إعلانات في الملف. اكتب كل إعلان في صف تحت العناوين';
  if (filled > maxImportRows) return 'الملف فيه ${fmt(filled)} صفاً، والحد ${fmt(maxImportRows)} إعلان في المرة الواحدة';
  return null;
}

/// Price shown on a row of the check list.
String importPrice(AdInput a) => a.price == null ? 'السعر عند الطلب' : perTon(a.price!);

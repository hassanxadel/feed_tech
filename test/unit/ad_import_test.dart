import 'package:flutter_test/flutter_test.dart';

import 'package:feedtech/core/utils/spreadsheet.dart';
import 'package:feedtech/features/market/domain/ad_import.dart';

import '../support/fakes.dart';

void main() {
  setUp(useFakes); // the catalogue: ذرة صفراء (أرجنتيني، برازيلي) and كسب صويا 46% (محلي)

  test('TC-UNIT-101 a file is refused whole when empty, not the template, without ads, or over 100 rows', () {
    expect(importFileProblem([]), startsWith('الملف فارغ'));
    expect(importFileProblem([['اسم', 'سعر'], ['ذرة', 1]]), startsWith('هذا ليس قالب فيد تك'));
    expect(importFileProblem([importColumns, [], [null, '']]), startsWith('لا توجد إعلانات في الملف'));
    final many = [importColumns, for (var i = 0; i < 101; i++) ['ذرة صفراء']];
    expect(importFileProblem(many), 'الملف فيه 101 صفاً، والحد 100 إعلان في المرة الواحدة');
    expect(importFileProblem(many.sublist(0, 101)), isNull);
  });

  test('TC-UNIT-102 every row is checked like the ad form, and each wrong row says all that is wrong with it', () {
    final rows = parseAdRows([
      importColumns,
      ['ذرة صفراء', 'أرجنتيني', 'صب أرضه', 200, 10, 25000, 'كاش، تحويل بنكي', null, 'رطوبة 14%', ''],
      [],
      ['قمح', '', 'صب أرضه', 100, 10, 9000, 'كاش'],
      ['ذرة صفراء', 'روسي', 'شحن', 'مئة', 10, 25000, 'شيك'],
      ['كسب صويا 46%', 'محلي', 'معبأ واصل', '٥٠', 60, '', 'آجل', 3],
      ['ذرة صفراء', '', 'معبأ أرضه', 30, 5, '24,500', 'تحويل بنكي'],
    ], area: 'السادات', gov: 'المنوفية');
    expect([for (final r in rows) r.row], [2, 4, 5, 6, 7]); // as Excel numbers them; the empty row is skipped
    final ok = rows[0].input!;
    expect([ok.materialId, ok.origin, ok.packaging, ok.qty, ok.minOrder, ok.price, ok.payments, ok.specs, ok.area, ok.gov],
        ['yellow_corn', 'أرجنتيني', 'bulk', 200, 10, 25000, ['cash', 'transfer'], 'رطوبة 14%', 'السادات', 'المنوفية']);
    expect(rows[1].problems, ['المنتج "قمح" غير موجود في قائمة فيد تك']);
    expect(rows[2].problems, [
      'النوع "روسي" غير متاح لهذا المنتج (المتاح: أرجنتيني، برازيلي)',
      'التعبئة "شحن" غير معروفة (اكتب: صب أرضه أو معبأ أرضه أو معبأ واصل)',
      'الكمية يجب أن تكون رقماً صحيحاً',
      'طريقة السداد "شيك" غير معروفة (اكتب: كاش أو تحويل بنكي أو آجل)',
    ]);
    expect(rows[3].ok, isFalse); // 60 tons minimum of a 50-ton ad (typed in Arabic digits)
    expect(rows[3].problems.single, isNotEmpty);
    expect([rows[4].ok, rows[4].input!.price, rows[4].input!.origin, rows[4].input!.deliveryDays], [true, 24500, null, 0]);
  });

  test('TC-UNIT-103 the template has the columns the check reads, and a sheet of accepted values', () {
    final x = writeXlsx(importTemplate());
    expect(readXlsx(x, sheet: 'الإعلانات').first, importColumns);
    final values = readXlsx(x, sheet: 'القيم المقبولة');
    expect(values[1].take(4), ['ذرة صفراء', 'أرجنتيني، برازيلي', 'صب أرضه', 'كاش']);
    expect(importFileProblem(readXlsx(x, sheet: 'الإعلانات')), startsWith('لا توجد إعلانات'));
  });
}

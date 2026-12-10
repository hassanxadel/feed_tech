import 'package:flutter_test/flutter_test.dart';

import 'package:feedtech/core/utils/validators.dart';

void main() {
  test('TC-UNIT-001 Egyptian mobile numbers in every common form', () {
    for (final raw in ['01012345678', '+20 10 1234 5678', '201012345678', '00201012345678', '٠١٠١٢٣٤٥٦٧٨']) {
      expect(toE164(raw), '+201012345678', reason: raw);
    }
    for (final raw in ['0101234567', '01312345678', '0221234567', 'abc', '']) {
      expect(toE164(raw), isNull, reason: raw);
    }
    expect(Validate.mobile(''), isNotNull);
    expect(Validate.mobile('01512345678'), isNull);
  });

  test('TC-UNIT-002 a new password: 8+ characters with letters and digits, on any keyboard', () {
    expect(Validate.password('feed1234'), isNull);
    expect(Validate.password('فيدتك١٢٣٤'), isNull); // Arabic letters and digits
    expect(Validate.password('feed123'), isNotNull); // 7 characters
    expect(Validate.password('12345678'), isNotNull); // no letters
    expect(Validate.password('feedtech'), isNotNull); // no digits
    expect(Validate.password(''), 'اكتب كلمة السر');
    // Signing in accepts anything typed: older accounts still have a 6-digit PIN.
    expect(Validate.signInPassword('135790'), isNull);
    expect(Validate.strongPassword('135790'), isFalse);
  });

  test('TC-UNIT-003 amounts: positive, sensible, typed with separators', () {
    expect(Validate.amount('24,900', empty: 'x', max: Limits.maxPrice), isNull);
    expect(Validate.amount('٢٤٬٩٠٠', empty: 'x', max: Limits.maxPrice), isNull); // Arabic keyboard
    expect(Validate.amount('', empty: 'اكتب السعر'), 'اكتب السعر');
    expect(Validate.amount('-5', empty: 'x'), isNotNull);
    expect(Validate.amount('0', empty: 'x'), isNotNull);
    expect(Validate.amount('abc', empty: 'x'), isNotNull);
    expect(Validate.price(50), isNotNull); // below Limits.minPrice
    expect(Validate.price(25000), isNull);
    expect(Validate.price(Limits.maxPrice + 1), isNotNull);
    expect(Validate.tons(null), isNotNull);
    expect(Validate.tons(0), isNotNull);
    expect(Validate.tons(-1), isNotNull);
    expect(Validate.tons(1), isNull);
    expect(Validate.tons(Limits.maxTons + 1), isNotNull);
    expect(Validate.number(30, empty: 'x', max: 20), isNotNull);
  });

  test('TC-UNIT-004 dates: not in the past, end not before start', () {
    final now = DateTime(2026, 11, 27, 15);
    expect(Validate.deliveryDay(DateTime(2026, 11, 27), now: now), isNull); // today is fine
    expect(Validate.deliveryDay(DateTime(2026, 11, 26), now: now), isNotNull);
    expect(Validate.deliveryDay(DateTime(2028, 1, 1), now: now), isNotNull);
    expect(Validate.deliveryDay(null, now: now), isNotNull);
    expect(Validate.range(DateTime(2026, 12, 2), DateTime(2026, 12, 1)), isNotNull);
    expect(Validate.range(DateTime(2026, 12, 1), DateTime(2026, 12, 1)), isNull);
  });

  test('TC-UNIT-005 text is trimmed and limited', () {
    expect(Validate.text('   ', required: 'مطلوب'), 'مطلوب');
    expect(Validate.text('  مصنع  ', required: 'x', min: 2), isNull);
    expect(Validate.text('أ', required: 'x', min: 2), isNotNull);
    expect(Validate.text('a' * (Limits.notes + 1)), isNotNull);
    expect(Validate.text(null), isNull); // optional
  });

  test('TC-UNIT-006 files: allowed types and size', () {
    expect(Validate.file(bytes: 1000, type: 'application/pdf'), isNull);
    expect(Validate.file(bytes: 1000, type: 'image/jpeg'), isNull);
    expect(Validate.file(bytes: 1000, type: 'application/zip'), isNotNull);
    expect(Validate.file(bytes: Limits.maxPaperBytes + 1, type: 'application/pdf'), isNotNull);
  });

  test('TC-UNIT-007 check() turns a problem into a ValidationError', () {
    expect(() => check(null), returnsNormally);
    expect(() => check('خطأ'), throwsA(isA<ValidationError>().having((e) => e.message, 'message', 'خطأ')));
  });
}

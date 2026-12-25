import 'package:flutter_test/flutter_test.dart';

import 'package:feedtech/core/utils/arabic.dart';

void main() {
  test('TC-UNIT-115 an amount from a decimal keyboard: a fraction is rounded, never read as more digits', () {
    expect(roundedAmount('24.5'), 25);
    expect(roundedAmount('24,5'), 25);
    expect(roundedAmount('٢٤٫٤'), 24);
    expect(roundedAmount('24,900'), 24900);
    expect(roundedAmount('24,900.75'), 24901);
    expect(roundedAmount('24.900'), isNull, reason: 'a dot before three digits: thousands or a fraction, so neither');
    expect(roundedAmount('.5'), isNull);
    expect(roundedAmount(''), isNull);
  });

  test('TC-UNIT-017 reads numbers from any keyboard, with thousands separators', () {
    expect(parseAmount('24,900'), 24900);
    expect(parseAmount('٢٤٬٩٠٠'), 24900);
    expect(parseAmount('۲۴۹۰۰'), 24900);
    expect(parseAmount(' 24 900 '), 24900);
    expect(parseAmount('24.5'), isNull);
    expect(parseAmount('-5'), isNull);
    expect(parseAmount('طن'), isNull);
    expect(westernDigits('٠١٠٠٠٠٠٠٠٠١'), '01000000001');
  });

  test('TC-UNIT-018 folds the letters people mix up', () {
    expect(normalizeArabic('الإسماعيلية'), normalizeArabic('الاسماعيليه'));
    expect(normalizeArabic('أرجنتيني'), 'ارجنتيني');
    expect(normalizeArabic('آمنة'), 'امنه');
    expect(normalizeArabic('مصطفى'), 'مصطفي');
    expect(normalizeArabic('ذُرَةٌ'), 'ذره'); // diacritics
    expect(normalizeArabic('ذرـــة'), 'ذره'); // tatweel
    expect(normalizeArabic('كسب صويا ٤٦٪'), 'كسب صويا 46');
    expect(normalizeArabic('  Soy   MEAL '), 'soy meal');
  });

  test('TC-UNIT-019 every word must appear, in any order and any spelling', () {
    const ad = 'ذرة صفراء المتحدة للحبوب أرجنتيني السادات المنوفية';
    expect(matchesSearch(ad, searchTokens('الذره')), isTrue); // leading "ال" dropped
    expect(matchesSearch(ad, searchTokens('ارجنتيني السادات')), isTrue);
    expect(matchesSearch(ad, searchTokens('منوفيه ذرة')), isTrue);
    expect(matchesSearch(ad, searchTokens('برازيلي')), isFalse);
    expect(matchesSearch(ad, searchTokens('   ')), isTrue);
  });
}

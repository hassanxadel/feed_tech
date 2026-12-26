// Arabic text helpers: digits typed on any keyboard, amounts with separators, and search folding.

/// Arabic-Indic (٠-٩) and Persian (۰-۹) digits → Western digits.
String westernDigits(String text) => String.fromCharCodes(text.runes.map((c) => c >= 0x660 && c <= 0x669
    ? c - 0x660 + 0x30
    : (c >= 0x6F0 && c <= 0x6F9 ? c - 0x6F0 + 0x30 : c)));

/// Reads a whole number typed on any keyboard: "24900", "24,900", "٢٤٬٩٠٠". Null if not a number.
int? parseAmount(String text) {
  final t = westernDigits(text).trim().replaceAll(RegExp('[,٬ ]'), '');
  return RegExp(r'^\d+$').hasMatch(t) ? int.tryParse(t) : null;
}

/// An amount typed on a keyboard with a decimal key. Amounts here are whole, so "24.5" is 25. One or two digits after
/// the last separator are the fraction; three are thousands ("24,900").
int? roundedAmount(String text) {
  final f = RegExp(r'^(.*\d)[.,٫](\d{1,2})$').firstMatch(westernDigits(text).trim());
  final whole = parseAmount(f?[1] ?? text);
  return whole == null || f == null ? whole : whole + (f[2]!.compareTo('5') >= 0 ? 1 : 0);
}

final _marks = RegExp('[ؐ-ًؚ-ٰٟۖ-ۭـ]'); // diacritics and tatweel
final _alef = RegExp('[أإآٱ]');
final _gaps = RegExp(r'[^\p{L}\p{N}%]+', unicode: true);

/// Folds the spellings people mix up, so "اسماعيليه" finds "الإسماعيلية" and "٤٤" finds "44":
/// أ إ آ ٱ → ا, ة → ه, ى → ي, no diacritics or tatweel, Western digits, lower-case Latin, single spaces.
String normalizeArabic(String text) => westernDigits(text)
    .toLowerCase()
    .replaceAll(_marks, '')
    .replaceAll(_alef, 'ا')
    .replaceAll('ة', 'ه')
    .replaceAll('ى', 'ي')
    .replaceAll(_gaps, ' ')
    .trim();

/// The words of a search, folded. A leading "ال" is dropped so "الذرة" also finds "ذرة صفراء".
List<String> searchTokens(String query) => [
      for (final w in normalizeArabic(query).split(' '))
        if (w.isNotEmpty) w.length > 3 && w.startsWith('ال') ? w.substring(2) : w,
    ];

/// True when every word of the search appears somewhere in [text] (in any order, as part of a word).
bool matchesSearch(String text, List<String> tokens) {
  if (tokens.isEmpty) return true;
  final h = normalizeArabic(text);
  return tokens.every(h.contains);
}

final _spaces = RegExp(r'\s+');

/// Words that are not a name by themselves: titles, and the first half of compound names.
const _notAlone = {
  'الحاج', 'حاج', 'الشيخ', 'شيخ', 'الأستاذ', 'أستاذ', 'المهندس', 'مهندس', 'الدكتور', 'دكتور', //
  'م', 'م.', 'م/', 'د', 'د.', 'د/', 'أ', 'أ.', 'أ/', 'عبد', 'أبو', 'ابو', 'أم', 'ام',
};

/// What to call someone: "محمود", but "الحاج محمود" and "عبد الرحمن" stay whole.
String firstName(String full) {
  final w = full.trim().split(_spaces);
  var n = 1;
  while (n < w.length && _notAlone.contains(w[n - 1])) {
    n++;
  }
  return w.take(n).join(' ');
}

/// The first letters of the first two words ("النور للأعلاف" → "ن ل"), apart so Arabic does not join them.
String initials(String name) => [
      for (final w in name.trim().split(_spaces).take(2))
        if (w.isNotEmpty) String.fromCharCode((w.length > 3 && w.startsWith('ال') ? w.substring(2) : w).runes.first),
    ].join(' ').toUpperCase();

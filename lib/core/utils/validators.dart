// Form checks shared by every screen. Each returns a short Arabic message for under the field, or null
// when the value is fine. firestore.rules repeats the same limits on the server.

import 'package:feedtech/core/utils/arabic.dart';
import 'package:feedtech/core/utils/dates.dart';
import 'package:feedtech/core/utils/formatters.dart';
import 'package:feedtech/core/utils/word_filter.dart';

/// Limits used by the forms and by firestore.rules (keep both in step).
abstract final class Limits {
  static const company = 80, name = 60, about = 600, specs = 300, notes = 500, place = 120, reason = 300;
  static const maxTons = 100000; // one ad, request or deal
  static const minPrice = 100, maxPrice = 1000000; // EGP per ton
  static const maxDeliveryDays = 60;
  static const maxPaperBytes = 5 * 1024 * 1024;
  static const paperTypes = {'image/jpeg', 'image/png', 'application/pdf'};
  static const maxPhotoBytes = 600 * 1024; // after compression
  static const maxPhotos = 4;
}

/// "01012345678" / "+20 10 1234 5678" / Arabic digits → "+201012345678", or null if not an Egyptian mobile.
String? toE164(String raw) {
  var d = westernDigits(raw).replaceAll(RegExp(r'[^0-9]'), '');
  if (d.startsWith('0020') && d.length == 14) d = d.substring(2);
  if (d.startsWith('20') && d.length == 12) d = '0${d.substring(2)}';
  return RegExp(r'^01[0125]\d{8}$').hasMatch(d) ? '+2$d' : null;
}

abstract final class Validate {
  /// Free text: trimmed, not only spaces when [required], at most [max] characters.
  static String? text(String? value, {String? required, int max = Limits.notes, int min = 0}) {
    final t = (value ?? '').trim();
    if (t.isEmpty) return required;
    if (t.length < min) return 'اكتب $min أحرف على الأقل';
    if (t.length > max) return 'النص طويل: الحد ${fmt(max)} حرفاً';
    if (objectionable(t)) return 'احذف الألفاظ غير اللائقة: فيد تك لا ينشرها';
    return null;
  }

  /// A whole positive number typed on any keyboard ("24,900", "٢٤٩٠٠").
  static String? amount(String? raw, {required String empty, int min = 1, int max = Limits.maxTons, String unit = ''}) {
    if ((raw ?? '').trim().isEmpty) return empty;
    final n = parseAmount(raw!);
    if (n == null) return 'اكتب أرقاماً فقط، بدون كسور';
    return number(n, empty: empty, min: min, max: max, unit: unit);
  }

  /// A number already read from a stepper or a field.
  static String? number(int? n, {required String empty, int min = 1, int max = Limits.maxTons, String unit = ''}) {
    if (n == null || n <= 0) return empty;
    final u = unit.isEmpty ? '' : ' $unit';
    if (n < min) return 'أقل قيمة مقبولة ${fmt(min)}$u';
    if (n > max) return 'أكبر قيمة مقبولة ${fmt(max)}$u';
    return null;
  }

  static String? tons(int? n) => number(n, empty: 'من فضلك أدخل الكمية بالطن', unit: 'طن');

  static String? price(int? n) => number(n,
      empty: 'من فضلك أدخل السعر بالجنيه للطن', min: Limits.minPrice, max: Limits.maxPrice, unit: 'جنيه');

  static String? mobile(String? raw) => (raw ?? '').trim().isEmpty
      ? 'من فضلك اكتب رقم الموبايل'
      : (toE164(raw!) == null ? 'رقم موبايل مصري من 11 رقماً يبدأ بـ 010 أو 011 أو 012 أو 015' : null);

  /// A new password: at least 8 characters with letters and numbers (backend/src/util.mjs checks the same).
  static String? password(String? raw) {
    final p = westernDigits(raw ?? '');
    if (p.isEmpty) return 'اكتب كلمة السر';
    return strongPassword(p) ? null : 'كلمة السر 8 أحرف على الأقل، فيها حروف وأرقام';
  }

  static bool strongPassword(String p) =>
      p.length >= 8 && p.length <= 128 && RegExp(r'[A-Za-z\u0600-\u06FF]').hasMatch(p) && RegExp(r'[0-9]').hasMatch(westernDigits(p));

  /// Signing in: anything typed, since accounts made before passwords still have their 6-digit PIN.
  static String? signInPassword(String? raw) => (raw ?? '').isEmpty ? 'اكتب كلمة السر' : null;

  /// A delivery day: chosen, not in the past, and not absurdly far away.
  static String? deliveryDay(DateTime? day, {DateTime? now, int maxDays = 365}) {
    if (day == null) return 'اختر يوم التسليم';
    final today = startOfDay(now ?? DateTime.now());
    if (startOfDay(day).isBefore(today)) return 'يوم التسليم مضى. اختر اليوم أو يوماً بعده';
    if (startOfDay(day).difference(today).inDays > maxDays) return 'اختر يوماً خلال سنة من اليوم';
    return null;
  }

  static String? range(DateTime start, DateTime end) =>
      startOfDay(end).isBefore(startOfDay(start)) ? 'تاريخ النهاية قبل تاريخ البداية' : null;

  /// A chosen pick from a list (a product, a place, a payment method).
  static String? chosen(Object? value, String message) =>
      value == null || (value is String && value.isEmpty) || (value is Iterable && value.isEmpty) ? message : null;

  /// An uploaded paper: a photo or a PDF, at most [maxBytes].
  static String? file({required int bytes, required String type, Set<String> allowed = Limits.paperTypes, int maxBytes = Limits.maxPaperBytes}) {
    if (!allowed.contains(type)) return 'اختر صورة أو ملف PDF فقط';
    if (bytes > maxBytes) return 'الملف كبير: الحد ${maxBytes ~/ (1024 * 1024)} ميجا';
    if (bytes == 0) return 'الملف فارغ، اختر ملفاً آخر';
    return null;
  }
}

/// Thrown by a use case when the input breaks a rule; [message] is shown to the user as is.
class ValidationError implements Exception {
  const ValidationError(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Throws [ValidationError] when [problem] is not null.
void check(String? problem) {
  if (problem != null) throw ValidationError(problem);
}

// Arabic formatting (Western digits, as traders write prices) and day helpers.

import 'package:intl/intl.dart';

import 'package:feedtech/core/utils/dates.dart';

final _n = NumberFormat.decimalPattern('en');
String fmt(num v) => _n.format(v);
String perTon(num v) => '${fmt(v)} جنيه للطن';
String tons(num v) => '${fmt(v)} طن';

/// Forms of a counted noun: one, two, 3–10, 11–99, and 100/101/102… ("إعلان واحد", "إعلانان", "إعلانات", "إعلاناً", "إعلان").
typedef Noun = (String, String, String, String, String);
const adsN = ('إعلان واحد', 'إعلانان', 'إعلانات', 'إعلاناً', 'إعلان');
const offersN = ('عرض واحد', 'عرضان', 'عروض', 'عرضاً', 'عرض');
const sellersN = ('بائع واحد', 'بائعان', 'بائعين', 'بائعاً', 'بائع');
const requestsN = ('طلب واحد', 'طلبان', 'طلبات', 'طلباً', 'طلب');
const talksN = ('مفاوضة واحدة', 'مفاوضتان', 'مفاوضات', 'مفاوضة', 'مفاوضة');
const ordersN = ('طلبية واحدة', 'طلبيتان', 'طلبيات', 'طلبية', 'طلبية');

/// Arabic number agreement: "7 إعلانات", "57 عرضاً", "إعلانان".
String count(int n, Noun w) {
  if (n == 1) return w.$1;
  if (n == 2) return w.$2;
  final r = n % 100;
  if (r >= 3 && r <= 10) return '$n ${w.$3}';
  if (r >= 11) return '$n ${w.$4}';
  return '$n ${w.$5}';
}

/// "1.2%" with one decimal, sign shown by the caller.
String pct(num v) => '${v.abs().toStringAsFixed(1)}%';

const _months = ['يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو', 'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'];
const _weekdays = ['الإثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'];

String dateText(DateTime d) => '${d.day} ${_months[d.month - 1]}';

/// "نوفمبر 2026".
String monthText(DateTime d) => '${_months[d.month - 1]} ${d.year}';

/// "اليوم", "غداً", or "الخميس 4 ديسمبر".
String dayLabel(DateTime d) {
  final days = daysUntil(d, DateTime.now());
  if (dayKey(d) == dayKey(DateTime.now())) return 'اليوم';
  if (days == 1) return 'غداً';
  return '${_weekdays[d.weekday - 1]} ${dateText(d)}';
}

String _hours(int h) => h == 1 ? 'ساعة' : (h == 2 ? 'ساعتين' : (h <= 10 ? '$h ساعات' : '$h ساعة'));
String _minutes(int m) => m == 1 ? 'دقيقة' : (m == 2 ? 'دقيقتين' : (m <= 10 ? '$m دقائق' : '$m دقيقة'));

/// "الآن", "منذ 5 دقائق", "منذ ساعتين", "أمس", "منذ 3 أيام".
String ago(DateTime t) {
  final m = DateTime.now().difference(t).inMinutes;
  if (m < 1) return 'الآن';
  if (m < 60) return 'منذ ${_minutes(m)}';
  final h = m ~/ 60;
  if (h < 24) return 'منذ ${_hours(h)}';
  final d = h ~/ 24;
  if (d == 1) return 'أمس';
  if (d == 2) return 'منذ يومين';
  return d <= 10 ? 'منذ $d أيام' : 'يوم ${dateText(t)}';
}

/// Time left before an ad expires: "باقي 5 ساعات", "باقي 40 دقيقة".
String timeLeft(DateTime until, [DateTime? now]) {
  final m = until.difference(now ?? DateTime.now()).inMinutes;
  if (m < 60) return 'باقي ${_minutes(m < 1 ? 1 : m)}';
  return 'باقي ${_hours(m ~/ 60)}';
}

/// "+1,000 جنيه عن ميزانيتك" / "أقل من ميزانيتك بـ 500 جنيه" / "نفس ميزانيتك".
String budgetDiff(int over) => over > 0
    ? '+${fmt(over)} جنيه عن ميزانيتك'
    : (over < 0 ? 'أقل من ميزانيتك بـ ${fmt(-over)} جنيه' : 'نفس ميزانيتك تماماً');

int dayMillis(int daysFromToday) {
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day + daysFromToday).millisecondsSinceEpoch;
}

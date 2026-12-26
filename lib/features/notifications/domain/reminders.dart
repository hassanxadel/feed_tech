// The notifications a business gets about things nobody sent to it: a new request for what it sells, a new ad
// that fits a saved search, and its own ad about to leave the market. On the free plan its own phone writes them
// (lib/app/self_reminders.dart); on Blaze the Cloud Functions do. Keep the wording in step with functions/notify.js.

import 'package:feedtech/core/utils/formatters.dart';
import 'package:feedtech/features/catalog/domain/product.dart';
import 'package:feedtech/features/market/domain/ad.dart';
import 'package:feedtech/features/market/domain/ad_search.dart';
import 'package:feedtech/features/market/domain/market_rules.dart';
import 'package:feedtech/features/profile/domain/completeness.dart';
import 'package:feedtech/features/reports/domain/report.dart';
import 'package:feedtech/features/requests/domain/buy_request.dart';

class Reminder {
  const Reminder(this.type, this.kind, this.target, this.title, this.text, {String? key}) : key = key ?? target;
  final String type, kind, target, title, text;

  /// Makes it unique per business: the same one is never written twice, on any of its phones.
  final String key;
}

/// Firestore rules accept up to 120 characters of title and 500 of text.
String _cut(String s, int max) => s.length <= max ? s : '${s.substring(0, max - 1)}…';

/// New open requests for the products this business sells.
List<Reminder> requestReminders(Iterable<BuyRequest> requests, {required String uid, required Iterable<String> sells}) => [
      for (final r in requests)
        if (r.open && r.buyerId != uid && sells.contains(r.materialId))
          Reminder(
            'request',
            'request',
            r.id,
            _cut('طلب شراء جديد: ${Catalog.nameOf(r.materialId)}', 120),
            _cut(
                '${r.company.isEmpty ? 'مشترٍ' : r.company} يطلب ${tons(r.qty)} ${Catalog.nameOf(r.materialId)}'
                '${r.origin == null ? '' : ' ${r.origin}'} في ${r.area}، التسليم ${dayLabel(r.deliveryDate)}. اضغط لترسل عرضك.',
                500),
          ),
    ];

/// New ads that fit a search saved before them.
List<Reminder> searchReminders(Iterable<Ad> ads, Iterable<SavedSearch> saved,
        {required String uid, required DateTime now, required bool Function(String sellerId) isVerified}) =>
    [
      for (final a in ads)
        if (a.sellerId != uid &&
            saved.any((s) =>
                a.createdAt.isAfter(s.createdAt) &&
                adMatches(a, s.filters, now: now, productName: Catalog.nameOf(a.materialId), isVerified: isVerified)))
          Reminder(
            'search',
            'ad',
            a.id,
            'إعلان جديد يناسب بحثك',
            _cut(
                '${a.company.isEmpty ? 'بائع' : a.company}: ${Catalog.nameOf(a.materialId)} ${tons(a.qty)} '
                '${a.price == null ? 'السعر عند الطلب' : 'بسعر ${perTon(a.price!)}'} في ${a.area}.',
                500),
          ),
    ];

/// "تقرير شهر … جاهز للتحميل" about the month before [now]: one a month (its key is the month).
Reminder monthlyReport(DateTime now) {
  final last = ReportPeriod.lastMonth(now);
  return Reminder('report', 'report', last.key, 'تقرير شهر ${monthText(last.start)} جاهز للتحميل',
      'ملف إكسل بمشترياتك ومبيعاتك والمدفوع في ${monthText(last.start)}. اضغط لتحميله.');
}

/// "جرّب التنبيه": at most one a minute (its key is the minute, and the same reminder is never written twice).
Reminder testNotification(DateTime now) => Reminder('test', 'test', 'test', 'تنبيه تجريبي',
    'التنبيهات تعمل على هذا الجهاز.', key: '${now.millisecondsSinceEpoch ~/ 60000}');

/// "كمّل بياناتك": what the profile still misses, first the one it opens. Null when nothing is missing. A business has
/// one, updated in place ([NotificationRepository.setProfileReminder]).
Reminder? profileReminder(List<ProfileItem> missing) => missing.isEmpty
    ? null
    : Reminder('profile', 'profile', missing.first.name, 'كمّل بياناتك',
        'لسه ناقص: ${missing.map((m) => m.label).join('، ')}. اضغط لتكمّلها.');

/// This business's live ads in their last hours: once per 24 hours of life (renewing moves the end).
List<Reminder> expiryReminders(Iterable<Ad> mine, DateTime now) => [
      for (final a in mine)
        if (a.isLiveAt(now) && a.expiresAt.difference(now) <= expiryWarning)
          Reminder(
            'expiry',
            'myAds',
            a.id,
            'إعلانك ينتهي قريباً',
            'إعلان ${Catalog.nameOf(a.materialId)}: ${timeLeft(a.expiresAt, now)} ثم يختفي من السوق. '
                'جدّده بضغطة ليظل ظاهراً للمشترين.',
            key: '${a.id}_${a.expiresAt.millisecondsSinceEpoch}',
          ),
    ];

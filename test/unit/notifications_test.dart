import 'package:flutter_test/flutter_test.dart';

import 'package:feedtech/features/market/domain/ad_search.dart';
import 'package:feedtech/features/notifications/domain/app_notification.dart';
import 'package:feedtech/features/notifications/domain/notification_text.dart';
import 'package:feedtech/features/notifications/domain/reminders.dart';
import 'package:feedtech/features/reports/domain/report.dart';
import 'package:feedtech/features/requests/domain/buy_request.dart';

import '../support/fakes.dart';

void main() {
  setUp(useFakes);

  test('TC-UNIT-062 every type another phone sends has words, with its figures', () {
    for (final t in [
      'offer', 'counter', 'accept', 'decline', 'cancel', 'price-request', 'price-reply', //
      'order-new', 'order-confirmed', 'order-delivered', 'order-cancelled',
    ]) {
      final (title, text) = notificationText(t, company: 'الدلتا', product: 'ذرة صفراء', price: 24000, qty: 50);
      expect(title, isNotEmpty, reason: t);
      expect(text, allOf(contains('الدلتا'), contains('ذرة صفراء')), reason: t);
    }
    expect(notificationText('order-new', price: 24000, qty: 50).$2, contains('1,200,000'));
    expect(notificationText('offer', toBuyer: true).$1, isNot(notificationText('offer').$1));
    expect(notificationText('revoked', reason: 'سجل منتهٍ').$2, contains('سجل منتهٍ'));
    expect(notificationText('verified').$1, isNotEmpty);
    // Account notices from the backend carry the end date, and never a price or a payment word.
    final until = DateTime(2027, 1, 10);
    for (final t in ['activated', 'renewed', 'renew-soon', 'renew-today']) {
      final (title, text) = notificationText(t, until: until);
      expect(title, isNotEmpty, reason: t);
      expect('$title $text', isNot(matches(RegExp('اشتراك|ادفع|دفع|سعر|جنيه|إنستاباي'))), reason: t);
    }
    expect(notificationText('renewed', until: until).$2, contains('2027'));
  });

  test('TC-UNIT-063 each type belongs to a switch the user can turn off', () {
    for (final t in ['request', 'cancel', 'price-reply', 'order-new', 'expiry', 'search', 'verified', 'revoked']) {
      expect(pushTopics, contains(topicOf(t)), reason: t);
    }
    expect([topicOf('accept'), topicOf('order-cancelled'), topicOf('papers')], ['offers', 'orders', 'account']);
  });

  test('TC-UNIT-064 requests: only open ones, from others, for what I sell', () {
    BuyRequest r(String id, {String buyer = 'b', String material = 'yellow_corn', bool open = true, String company = 'النور'}) =>
        BuyRequest(id: id, buyerId: buyer, company: company, materialId: material, qty: 50, budget: 24000,
            deliveryDate: now, payment: 'cash', createdAt: now, open: open);
    final got = requestReminders(
        [r('yes'), r('mine', buyer: 'me'), r('other', material: 'soy_46'), r('closed', open: false), r('long', company: 'ا' * 900)],
        uid: 'me', sells: ['yellow_corn']);
    expect(got.map((x) => x.target), ['yes', 'long']);
    expect(got.last.text.length, lessThanOrEqualTo(500)); // the limit in firestore.rules
  });

  test('TC-UNIT-065 saved searches: ads published after the search was saved, not my own', () {
    final saved = [SavedSearch(id: 's', filters: const AdFilters(materialId: 'yellow_corn', maxPrice: 25000), createdAt: now.subtract(const Duration(hours: 3)))];
    final got = searchReminders([
      testAd(id: 'fits', price: 24000, age: const Duration(hours: 1)),
      testAd(id: 'before', price: 24000, age: const Duration(hours: 5)),
      testAd(id: 'dear', price: 26000, age: const Duration(hours: 1)),
      testAd(id: 'mine', price: 24000, sellerId: 'me', age: const Duration(hours: 1)),
    ], saved, uid: 'me', now: now, isVerified: (_) => false);
    expect(got.map((x) => x.target), ['fits']);
  });

  test('TC-UNIT-066 expiry: the last 4 hours only, and again after a renewal', () {
    List<Reminder> at(Duration age) => expiryReminders([testAd(id: 'a', age: age)], now);
    expect(at(const Duration(hours: 10)), isEmpty);
    expect(at(const Duration(hours: 25)), isEmpty); // already gone
    final first = at(const Duration(hours: 21)).single, renewed = at(const Duration(hours: 20, minutes: 30)).single;
    expect(first.key, isNot(renewed.key)); // another end, another reminder
    expect(first.key, at(const Duration(hours: 21)).single.key); // the same end, the same one
    expect(RegExp(r'^[A-Za-z0-9_-]{1,80}$').hasMatch(first.key), isTrue); // what firestore.rules accept
  });

  test('TC-UNIT-104 the monthly report reminder is about the month before, one a month, and opens that month', () {
    final r = monthlyReport(DateTime(2027, 1, 1, 8));
    expect([r.type, r.kind, r.key, r.target], ['report', 'report', '2026-12', '2026-12']);
    expect(r.title, 'تقرير شهر ديسمبر 2026 جاهز للتحميل');
    expect(r.text, contains('ديسمبر 2026'));
    expect(monthlyReport(DateTime(2026, 12, 19)).key, '2026-11');
    expect(monthlyReport(DateTime(2026, 12, 31, 23)).key, monthlyReport(DateTime(2026, 12, 1)).key);
    expect(ReportPeriod.ofMonth(r.target), ReportPeriod.month(2026, 12));
  });
}

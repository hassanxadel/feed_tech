import 'package:flutter_test/flutter_test.dart';

import 'package:feedtech/features/deals/domain/payment.dart';
import 'package:feedtech/features/reports/domain/report.dart';

import 'report_test.dart' show order;

void main() {
  final o = order('o1', buying: true, other: 'a', company: 'شركة النور', qty: 10, price: 25000, status: 'confirmed', at: DateTime(2026, 11, 3));
  final cancelled = order('o2', buying: true, other: 'a', company: 'شركة النور', qty: 10, price: 25000, status: 'cancelled', at: DateTime(2026, 11, 3));
  PaymentEntry pay(int amount, int day) => PaymentEntry(amount: amount, at: DateTime(2026, 11, day), method: 'instapay');

  test('TC-UNIT-099 a payment record: unpaid, partly paid and paid against the total; a cancelled order owes nothing', () {
    const none = PaymentRecord(orderId: 'o1');
    expect([none.paid, none.status(o), none.remaining(o), none.lastPaidAt], [0, 'unpaid', 250000, null]);
    final part = PaymentRecord(orderId: 'o1', entries: [pay(100000, 5), pay(50000, 9)]);
    expect([part.paid, part.status(o), part.remaining(o), part.lastPaidAt], [150000, 'partial', 100000, DateTime(2026, 11, 9)]);
    final full = part.copyWith(entries: [...part.entries, pay(100000, 12)]);
    expect([full.status(o), full.remaining(o), full.note], ['paid', 0, '']);
    expect(part.remaining(cancelled), 0);
    expect(part.copyWith(note: 'شيك رقم 12').entries.length, 2);
    // In the export, an order without a record is all still to pay, unless it was cancelled.
    expect([ReportOrder(order: o, asBuyer: true).remaining, ReportOrder(order: cancelled, asBuyer: true).remaining], [250000, 0]);
    expect(ReportOrder(order: o, asBuyer: true).payStatus, 'لم يُدفع');
  });

  test('TC-UNIT-100 "سجّل دفعة" refuses an empty amount, more than is left, a paid order, a day after today, and the 51st', () {
    final now = DateTime(2026, 11, 20, 10);
    String? check({int amount = 1000, int left = 5000, DateTime? at, int count = 0}) =>
        paymentProblem(amount: amount, left: left, at: at ?? DateTime(2026, 11, 20), count: count, now: now);
    expect(check(), isNull);
    expect(check(amount: 5000), isNull);
    expect(check(amount: 0), 'اكتب المبلغ المدفوع');
    expect(check(amount: 6000), 'المبلغ أكبر من المتبقي (5,000 جنيه)');
    expect(check(left: 0), 'هذه الطلبية مدفوعة بالكامل');
    expect(check(at: DateTime(2026, 11, 21)), 'تاريخ الدفع لا يمكن أن يكون بعد اليوم');
    expect(check(at: DateTime(2026, 11, 20, 23, 59)), isNull);
    expect(check(count: maxPayments), 'وصلت للحد: 50 دفعة للطلبية الواحدة');
  });
}

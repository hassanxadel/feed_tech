// Each side's own record of what was paid on an order (orderPayments/{orderId}_{uid}). Private: the other side can
// neither read nor change it (firestore.rules), so each keeps its own books.

import 'dart:math' as math;

import 'package:feedtech/core/utils/formatters.dart';
import 'package:feedtech/features/deals/domain/deal.dart';

const payWays = {'cash': 'كاش', 'instapay': 'إنستاباي', 'transfer': 'تحويل بنكي', 'cheque': 'شيك', 'other': 'أخرى'};
const payStatusNames = {'unpaid': 'لم يُدفع', 'partial': 'مدفوع جزئياً', 'paid': 'مدفوع بالكامل'};

/// The most payments one order keeps (firestore.rules has the same number).
const maxPayments = 50;

/// The longest private note (firestore.rules has the same number).
const maxPayNote = 500;

class PaymentEntry {
  const PaymentEntry({required this.amount, required this.at, required this.method});
  final int amount;
  final DateTime at;
  final String method; // a key of [payWays]
}

class PaymentRecord {
  const PaymentRecord({required this.orderId, this.entries = const [], this.note = ''});
  final String orderId, note;
  final List<PaymentEntry> entries; // oldest first

  int get paid => entries.fold(0, (s, e) => s + e.amount);

  /// What is left of [total]. A cancelled order owes nothing.
  int remaining(Order o) => o.status == 'cancelled' ? 0 : math.max(0, o.total - paid);

  /// unpaid / partial / paid, from what was recorded against the order's total.
  String status(Order o) => paid <= 0 ? 'unpaid' : (paid >= o.total ? 'paid' : 'partial');

  DateTime? get lastPaidAt => entries.isEmpty ? null : entries.map((e) => e.at).reduce((a, b) => a.isAfter(b) ? a : b);

  PaymentRecord copyWith({List<PaymentEntry>? entries, String? note}) =>
      PaymentRecord(orderId: orderId, entries: entries ?? this.entries, note: note ?? this.note);
}

/// Why this payment cannot be recorded, in words for the user; null when it can.
String? paymentProblem({required int amount, required int left, required DateTime at, required int count, DateTime? now}) {
  final today = now ?? DateTime.now();
  if (count >= maxPayments) return 'وصلت للحد: $maxPayments دفعة للطلبية الواحدة';
  if (amount <= 0) return 'اكتب المبلغ المدفوع';
  if (left <= 0) return 'هذه الطلبية مدفوعة بالكامل';
  if (amount > left) return 'المبلغ أكبر من المتبقي (${fmt(left)} جنيه)';
  if (!at.isBefore(DateTime(today.year, today.month, today.day + 1))) return 'تاريخ الدفع لا يمكن أن يكون بعد اليوم';
  return null;
}

abstract class PaymentRepository {
  /// This user's record of [orderId] (null before the first payment or note).
  Stream<PaymentRecord?> watch(String orderId);

  /// Saves the whole record. [order] gives its date and parties.
  Future<void> save(Order order, PaymentRecord record);

  /// This user's records of orders placed in [from, to), or all of them.
  Future<List<PaymentRecord>> mine({DateTime? from, DateTime? to});
}

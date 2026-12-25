// The order screen's private payment record: what this side paid or received, "سجّل دفعة", and a note. The other
// side never sees it (orderPayments in firestore.rules).

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:feedtech/app/di.dart';
import 'package:feedtech/core/theme/app_theme.dart';
import 'package:feedtech/core/utils/formatters.dart';
import 'package:feedtech/core/widgets/feedback.dart';
import 'package:feedtech/core/widgets/info_widgets.dart';
import 'package:feedtech/core/widgets/ios.dart';
import 'package:feedtech/core/widgets/motion.dart';
import 'package:feedtech/core/widgets/pickers.dart';
import 'package:feedtech/features/deals/domain/deal.dart';
import 'package:feedtech/features/deals/domain/payment.dart';
import 'package:feedtech/features/profile/domain/me.dart';

const _statusColors = {'unpaid': (C.red, C.redBg), 'partial': (C.goldInk, C.goldBg), 'paid': (C.green, C.greenBg)};

class PaymentPanel extends StatelessWidget {
  const PaymentPanel({super.key, required this.order});
  final Order order;

  @override
  Widget build(BuildContext context) => StreamBuilder<PaymentRecord?>(
        stream: deps.payments.watch(order.id),
        builder: (context, snap) {
          if (snap.hasError) {
            return const Padding(
              padding: EdgeInsets.only(bottom: 16),
              child: Panel(child: Text('تعذّر تحميل سجل الدفع. تأكد من الإنترنت ثم افتح الطلبية مرة أخرى.')),
            );
          }
          if (!snap.hasData && snap.connectionState == ConnectionState.waiting) return const SizedBox();
          final o = order;
          final r = snap.data ?? PaymentRecord(orderId: o.id);
          final status = r.status(o);
          final (color, bg) = _statusColors[status]!;
          final buyer = o.buyerId == Me.uid;
          final cancelled = o.status == 'cancelled';
          if (cancelled && r.entries.isEmpty) return const SizedBox();
          return Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Panel(
              key: const Key('payment-panel'),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Expanded(child: Text(buyer ? 'ما دفعته' : 'ما حصّلته', style: tt(context).titleMedium)),
                  Pill(payStatusNames[status]!, color: color, bg: bg),
                ]),
                const SizedBox(height: 8),
                InfoRow(Symbols.payments_rounded, buyer ? 'دفعت' : 'حصّلت', '${fmt(r.paid)} جنيه'),
                InfoRow(Symbols.hourglass_bottom_rounded, 'المتبقي', '${fmt(r.remaining(o))} جنيه'),
                for (final (i, e) in r.entries.indexed)
                  Row(key: ValueKey('payment-$i'), children: [
                    const SizedBox(width: 36),
                    Expanded(
                      child: Text('${fmt(e.amount)} جنيه · ${payWays[e.method] ?? e.method} · ${dateText(e.at)} ${e.at.year}',
                          style: tt(context).bodyMedium),
                    ),
                    IconButton(
                      key: ValueKey('payment-delete-$i'),
                      tooltip: 'احذف هذه الدفعة',
                      icon: const Icon(Symbols.delete_rounded, color: C.muted),
                      onPressed: () async {
                        final yes = await confirm(context, 'هل تحذف دفعة ${fmt(e.amount)} جنيه من سجلك؟', destructive: true, yes: 'احذف');
                        if (!yes || !context.mounted) return;
                        await attempt(context, () => deps.payments.save(o, r.copyWith(entries: [...r.entries]..removeAt(i))));
                      },
                    ),
                  ]),
                if (r.note.isNotEmpty) InfoRow(Symbols.sticky_note_2_rounded, 'ملاحظتك', r.note),
                const SizedBox(height: 8),
                Row(children: [
                  if (!cancelled && r.remaining(o) > 0)
                    Expanded(
                      child: ActionButton(
                        key: const Key('payment-add'),
                        kind: ButtonKind.outlined,
                        onPressed: () => paymentSheet(context, o, r),
                        icon: Symbols.add_card_rounded,
                        label: 'سجّل دفعة',
                      ),
                    ),
                  if (!cancelled && r.remaining(o) > 0) const SizedBox(width: 10),
                  Expanded(
                    child: ActionButton(
                      key: const Key('payment-note'),
                      kind: ButtonKind.text,
                      onPressed: () => _noteSheet(context, o, r),
                      icon: Symbols.edit_note_rounded,
                      label: r.note.isEmpty ? 'أضف ملاحظة' : 'عدّل الملاحظة',
                    ),
                  ),
                ]),
                const SizedBox(height: 4),
                Text('هذا السجل لك وحدك، لا يراه ${o.otherCompany(Me.uid)}.', style: tt(context).bodySmall),
              ]),
            ),
          );
        },
      );
}

/// "سجّل دفعة": amount (the remaining amount to start with), day and method.
Future<void> paymentSheet(BuildContext context, Order o, PaymentRecord r) async {
  final left = r.remaining(o);
  final now = DateTime.now();
  var amount = left, day = DateTime(now.year, now.month, now.day), method = 'cash';
  await showSheet<void>(
    context,
    title: 'سجّل دفعة',
    builder: (c) => StatefulBuilder(
      builder: (c, setSheet) => ListView(padding: const EdgeInsets.symmetric(horizontal: 16), shrinkWrap: true, children: [
        Text('المتبقي ${fmt(left)} جنيه من ${fmt(o.total)} جنيه', style: tt(c).bodySmall),
        const SizedBox(height: 12),
        NumberStepper(
          key: const Key('payment-amount'),
          value: amount,
          step: 1000,
          min: 1,
          max: left,
          unit: 'جنيه',
          quick: {left, if (left >= 2) left ~/ 2}.toList(),
          onChanged: (x) => setSheet(() => amount = x),
        ),
        const SizedBox(height: 16),
        Section(header: 'طريقة الدفع', children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: ChipPick<String>(
              items: [for (final e in payWays.entries) Opt(e.key, e.value)],
              selected: method,
              onSelect: (m) => setSheet(() => method = m),
            ),
          ),
        ]),
        Section(children: [
          IosTile(
            key: const Key('payment-day'),
            icon: Symbols.event_rounded,
            title: 'يوم الدفع',
            value: '${dateText(day)} ${day.year}',
            onTap: () async {
              final d = await pickDay(c, initial: day, first: DateTime(o.createdAt.year - 1), last: DateTime(now.year, now.month, now.day));
              if (d != null) setSheet(() => day = d);
            },
          ),
        ]),
      ]),
    ),
    action: (c) => StatefulBuilder(
      builder: (c, setSheet) => ActionButton(
        key: const Key('payment-save'),
        label: 'احفظ الدفعة',
        icon: Symbols.check_rounded,
        onPressed: () async {
          final p = paymentProblem(amount: amount, left: left, at: day, count: r.entries.length);
          if (p != null) {
            showProblem(c, p);
            return;
          }
          final entries = [...r.entries, PaymentEntry(amount: amount, at: day, method: method)]
            ..sort((a, b) => a.at.compareTo(b.at));
          if (await attempt(c, () => deps.payments.save(o, r.copyWith(entries: entries))) && c.mounted) {
            Navigator.pop(c);
            showDone(context, 'سجلنا دفعة ${fmt(amount)} جنيه');
          }
        },
      ),
    ),
  );
}

Future<void> _noteSheet(BuildContext context, Order o, PaymentRecord r) async {
  final ctrl = TextEditingController(text: r.note);
  await showSheet<void>(
    context,
    title: 'ملاحظة خاصة',
    builder: (c) => SingleChildScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: TextField(
        key: const Key('payment-note-field'),
        controller: ctrl,
        maxLines: 4,
        textInputAction: TextInputAction.newline,
        maxLength: maxPayNote,
        autofocus: true,
        decoration: const InputDecoration(labelText: 'مثل: رقم الشيك أو موعد الدفعة القادمة'),
      ),
    ),
    action: (c) => ActionButton(
      key: const Key('payment-note-save'),
      label: 'احفظ',
      onPressed: () async {
        if (await attempt(c, () => deps.payments.save(o, r.copyWith(note: ctrl.text.trim()))) && c.mounted) Navigator.pop(c);
      },
    ),
  ); // ctrl is not disposed here: the closing sheet still shows it
}

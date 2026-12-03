import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:feedtech/features/deals/domain/deal_rules.dart';
import 'package:feedtech/features/market/domain/market_rules.dart';
import 'package:feedtech/features/catalog/domain/product.dart';
import 'package:feedtech/features/home/presentation/home_screens.dart';
import 'package:feedtech/features/profile/presentation/profile_screens.dart';
import 'package:feedtech/core/widgets/feedback.dart';
import 'package:feedtech/core/widgets/info_widgets.dart';
import 'package:feedtech/core/widgets/ios.dart';
import 'package:feedtech/core/widgets/pickers.dart';
import 'package:feedtech/features/deals/data/deal_service.dart';
import 'package:feedtech/core/data/firebase.dart';
import 'package:feedtech/core/data/queries.dart';
import 'package:feedtech/features/profile/data/verification_service.dart';
import 'package:feedtech/core/constants/app_constants.dart';
import 'package:feedtech/core/theme/app_theme.dart';
import 'package:feedtech/core/constants/egypt_places.dart';
import 'package:feedtech/core/utils/formatters.dart';

/// Where a negotiation stands, in one line: your turn, waiting, agreed, declined or cancelled.
class StatusLine extends StatelessWidget {
  const StatusLine(this.n, {super.key});
  final Json n;
  @override
  Widget build(BuildContext context) => switch (n['status']) {
        'negotiating' => myTurn(n)
            ? const Pill('دورك للرد على هذا السعر', icon: Symbols.reply_rounded, color: C.goldInk, bg: C.goldBg)
            : Pill('بانتظار رد ${otherCompany(n)}', icon: Symbols.hourglass_top_rounded, color: C.muted, bg: C.group),
        'agreed' => Pill(n['orderId'] == null ? 'تم الاتفاق، بقيت الطلبية' : 'تم الاتفاق، وأُنشئت الطلبية',
            icon: Symbols.handshake_rounded),
        'declined' => const Pill('تم رفض العرض', icon: Symbols.block_rounded, color: C.red, bg: C.redBg),
        _ => const Pill('تم إلغاء التفاوض', icon: Symbols.cancel_rounded, color: C.muted, bg: C.group),
      };
}

Future<void> acceptFlow(BuildContext context, Doc n) async {
  final d = n.data()!;
  final ok = await confirm(context,
      'هل توافق على ${perTon(d['price'] as num)} لـ ${tons(d['qty'] as num)}؟\nالإجمالي ${fmt((d['price'] as num) * (d['qty'] as num))} جنيه',
      yes: 'نعم، موافق');
  if (!ok || !context.mounted) return;
  if (await attempt(context, () => negotiate(n, DealAction.accept)) && context.mounted) {
    showDone(context, d['buyerId'] == myUid ? 'تم الاتفاق. أكمل الطلبية الآن' : 'تم الاتفاق. بانتظار أن يكمل المصنع الطلبية');
  }
}

Future<void> counterFlow(BuildContext context, Doc n) async {
  final d = n.data()!;
  var price = (d['price'] as num).toInt(), qty = (d['qty'] as num).toInt();
  final send = await showSheet<bool>(
    context,
    title: 'اعرض سعراً آخر',
    builder: (c) => StatefulBuilder(
      builder: (c, setSheet) => ListView(padding: const EdgeInsets.symmetric(horizontal: 16), shrinkWrap: true, children: [
        Text('آخر سعر: ${perTon(d['price'] as num)}', style: tt(c).bodyMedium?.copyWith(color: C.muted)),
        const SizedBox(height: 12),
        NumberStepper(
          value: price,
          step: 50,
          min: 100,
          unit: 'جنيه للطن',
          quick: const [-500, -100, 100, 500],
          quickRelative: true,
          onChanged: (x) => setSheet(() => price = x),
        ),
        const SizedBox(height: 20),
        Text('الكمية', style: tt(c).titleMedium),
        const SizedBox(height: 8),
        NumberStepper(value: qty, step: 5, min: 1, unit: 'طن', onChanged: (x) => setSheet(() => qty = x)),
      ]),
    ),
    action: (c) => FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('أرسل السعر')),
  );
  if (send != true || !context.mounted) return;
  if (await attempt(context, () => negotiate(n, DealAction.counter, price: price, qty: qty)) && context.mounted) {
    showDone(context, 'أرسلنا سعرك. سيصلك تنبيه عندما يرد');
  }
}

const _stepWords = {'offer': 'عرض', 'counter': 'سعر جديد', 'accept': 'وافق', 'decline': 'رفض', 'cancel': 'ألغى'};

/// One negotiation: summary, current price, the full history, and what this user can do now.
class NegotiationScreen extends StatelessWidget {
  const NegotiationScreen({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context) => LiveDoc(db.doc('negotiations/$id'), builder: (context, doc) {
        final n = doc.data()!;
        final c = Catalog.byId(n['materialId'] as String);
        final iAmBuyer = n['buyerId'] == myUid;
        final status = DealStatus.values.byName(n['status'] as String);
        final lastMine = n['lastBy'] == myUid;
        bool can(DealAction a) => nextStatus(status, a, actorMadeLastOffer: lastMine) != null;
        final actions = <Widget>[
          if (can(DealAction.accept))
            FilledButton.icon(
                onPressed: () => acceptFlow(context, doc), icon: const Icon(Symbols.check_rounded), label: const Text('اقبل السعر')),
          if (can(DealAction.counter))
            OutlinedButton(onPressed: () => counterFlow(context, doc), child: const Text('اعرض سعراً آخر')),
          if (can(DealAction.decline))
            TextButton(
              style: TextButton.styleFrom(foregroundColor: C.red),
              onPressed: () async {
                if (await confirm(context, 'هل ترفض هذا العرض؟', destructive: true, yes: 'نعم، ارفض') && context.mounted) {
                  if (await attempt(context, () => negotiate(doc, DealAction.decline)) && context.mounted) {
                    showDone(context, 'تم رفض العرض');
                  }
                }
              },
              child: const Text('ارفض'),
            )
          else if (can(DealAction.cancel))
            TextButton(
              style: TextButton.styleFrom(foregroundColor: C.red),
              onPressed: () async {
                if (await confirm(context, 'هل تسحب عرضك وتلغي التفاوض؟', destructive: true, yes: 'نعم، اسحبه') &&
                    context.mounted) {
                  if (await attempt(context, () => negotiate(doc, DealAction.cancel)) && context.mounted) {
                    showDone(context, 'تم إلغاء التفاوض');
                  }
                }
              },
              child: const Text('اسحب عرضي'),
            ),
          if (status == DealStatus.agreed)
            n['orderId'] != null
                ? FilledButton(
                    onPressed: () => open(context, OrderScreen(id: n['orderId'] as String)), child: const Text('افتح الطلبية'))
                : iAmBuyer
                    ? FilledButton.icon(
                        onPressed: () => open(context, OrderFormScreen(nego: doc)),
                        icon: const Icon(Symbols.receipt_long_rounded),
                        label: const Text('أكمل الطلبية'),
                      )
                    : Text('بانتظار أن يكمل المصنع الطلبية', style: tt(context).titleSmall, textAlign: TextAlign.center),
        ];
        return IosPage(
          title: 'تفاوض على ${c.name}',
          large: false,
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          bottomBar: actions.isEmpty ? null : BottomActions(children: actions),
          children: [
            Section(inset: 66, children: [
              IosTile(
                icon: iAmBuyer ? Symbols.storefront_rounded : Symbols.factory_rounded,
                title: otherCompany(n),
                subtitle: iAmBuyer ? 'البائع · صفحة الشركة' : 'المصنع · صفحة الشركة',
                trailing: Verified.has(otherId(n)) ? const VerifiedBadge() : null,
                chevron: true,
                onTap: () => open(context, ProfileScreen(uid: otherId(n))),
              ),
            ]),
            Panel(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                InfoRow(commodityIcon(c.icon), 'المنتج', [c.name, specsText(n['specs'])].where((s) => s.isNotEmpty).join(' · ')),
                InfoRow(Symbols.event_rounded, 'التسليم', dayLabel(timeOf(n['deliveryDate']))),
                InfoRow(Symbols.location_on_rounded, 'المكان', placeLabel(n['place'] as String?)),
              ]),
            ),
            const SizedBox(height: 12),
            Panel(
              color: C.greenBg,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('آخر سعر', style: tt(context).bodyMedium),
                PriceText(n['price'] as num, big: true),
                Text('${tons(n['qty'] as num)} · الإجمالي ${fmt((n['price'] as num) * (n['qty'] as num))} جنيه',
                    style: tt(context).titleSmall),
                const SizedBox(height: 8),
                StatusLine(n),
              ]),
            ),
            const SizedBox(height: 20),
            const SectionTitle('سجل التفاوض'),
            Live(doc.reference.collection('steps').orderBy('at'), builder: (context, steps) => Column(children: [
                  for (final s in steps)
                    Align(
                      alignment: s.data()['by'] == myUid ? AlignmentDirectional.centerStart : AlignmentDirectional.centerEnd,
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(12),
                        constraints: const BoxConstraints(maxWidth: 320),
                        decoration: BoxDecoration(
                          color: s.data()['by'] == myUid ? C.greenBg : C.group,
                          borderRadius: BorderRadius.circular(R.card),
                        ),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${s.data()['by'] == myUid ? 'أنت' : otherCompany(n)}: ${_stepWords[s.data()['kind']] ?? ''}',
                              style: tt(context).titleSmall),
                          Text('${perTon(s.data()['price'] as num)} · ${tons(s.data()['qty'] as num)}', style: tt(context).bodyMedium),
                          if ((s.data()['note'] ?? '').toString().isNotEmpty)
                            Text(s.data()['note'] as String, style: tt(context).bodyMedium),
                          Text(ago(timeOf(s.data()['at'])), style: tt(context).bodySmall),
                        ]),
                      ),
                    ),
                ])),
          ],
        );
      });
}

class NegotiationsScreen extends StatelessWidget {
  const NegotiationsScreen({super.key});
  @override
  Widget build(BuildContext context) => IosPage(title: 'المفاوضات', refreshable: true, children: [
        Live(myNegotiations, builder: (context, negos) {
          if (negos.isEmpty) {
            return const MessageView(
              icon: Symbols.handshake_rounded,
              title: 'لا توجد مفاوضات بعد',
              text: 'عندما ترسل سعراً على إعلان أو عرضاً على طلب سيظهر هنا',
            );
          }
          // Waiting for me first, then the rest by latest activity.
          final list = newest(negos, 'updatedAt')..sort((a, b) => (myTurn(b.data()) ? 1 : 0) - (myTurn(a.data()) ? 1 : 0));
          return Section(inset: 66, children: [
            for (final n in list)
              IosTile(
                icon: commodityIcon(Catalog.byId(n.data()['materialId'] as String).icon),
                title: '${otherCompany(n.data())} · ${Catalog.byId(n.data()['materialId'] as String).name}',
                subtitle: '${perTon(n.data()['price'] as num)} · ${tons(n.data()['qty'] as num)} · ${switch (n.data()['status']) {
                  'negotiating' => myTurn(n.data()) ? 'دورك للرد' : 'بانتظار رده',
                  'agreed' => 'تم الاتفاق',
                  'declined' => 'مرفوض',
                  _ => 'ملغى',
                }}',
                badge: myTurn(n.data()) ? 1 : 0,
                onTap: () => open(context, NegotiationScreen(id: n.id)),
              ),
          ]);
        }),
      ]);
}

/// After both sides agree, the buyer completes the order: quantity and price are fixed by
/// the agreement; payment, delivery day and place can be changed here.
class OrderFormScreen extends StatefulWidget {
  const OrderFormScreen({super.key, required this.nego});
  final Doc nego;
  @override
  State<OrderFormScreen> createState() => _OrderFormScreenState();
}

class _OrderFormScreenState extends State<OrderFormScreen> {
  late final Json n = widget.nego.data()!;
  late String _payment = n['payment'] as String;
  late int _date = timeOf(n['deliveryDate']).millisecondsSinceEpoch;
  late String _place = n['place'] as String;
  bool _busy = false;

  Future<void> _send() async {
    setState(() => _busy = true);
    String? id;
    final ok = await attempt(context, () async => id = await createOrder(widget.nego, payment: _payment, dateMs: _date, place: _place));
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) return;
    showDone(context, 'تم إرسال الطلبية. عندما يؤكدها ${n['sellerCompany']} يظهر لك رقم هاتفه');
    Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => OrderScreen(id: id!)));
  }

  @override
  Widget build(BuildContext context) {
    final c = Catalog.byId(n['materialId'] as String);
    final qty = (n['qty'] as num).toInt(), price = (n['price'] as num).toInt();
    return IosPage(
      title: 'أكمل الطلبية',
      large: false,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      bottomBar: BottomActions(children: [
        FilledButton(
          onPressed: _busy ? null : _send,
          child: _busy ? const LoadingDots() : const Text('أرسل الطلبية'),
        ),
      ]),
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(4, 0, 4, 12),
          child: Text('راجع الطلبية وأرسلها إلى ${n['sellerCompany']}', style: tt(context).titleMedium),
        ),
        Section(header: 'ما اتفقتم عليه', inset: 66, children: [
          IosTile(icon: commodityIcon(c.icon), title: c.name, subtitle: specsText(n['specs']).isEmpty ? null : specsText(n['specs'])),
          IosTile(icon: Symbols.inventory_2_rounded, title: 'الكمية', value: tons(qty)),
          IosTile(icon: Symbols.sell_rounded, title: 'السعر', value: perTon(price)),
          IosTile(icon: Symbols.payments_rounded, title: 'الإجمالي', value: '${fmt(qty * price)} جنيه'),
        ]),
        Section(header: 'يمكنك تغيير هذه التفاصيل', inset: 66, children: [
          IosTile(
            icon: paymentIcons[_payment] ?? Symbols.payments_rounded,
            title: 'الدفع',
            value: payments[_payment] ?? _payment,
            onTap: () async {
              final p = await pickOption<String>(context, 'كيف ستدفع؟',
                  [for (final e in payments.entries) Opt(e.key, e.value, icon: paymentIcons[e.key])], _payment);
              if (p != null) setState(() => _payment = p);
            },
          ),
          IosTile(
            icon: Symbols.event_rounded,
            title: 'يوم التسليم',
            value: dayLabel(DateTime.fromMillisecondsSinceEpoch(_date)),
            onTap: () async {
              final d = await showSheet<int>(
                context,
                title: 'يوم التسليم',
                builder: (c) => ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), shrinkWrap: true, children: [
                  DatePick(selected: _date, onSelect: (x) => Navigator.pop(c, x)),
                ]),
              );
              if (d != null) setState(() => _date = d);
            },
          ),
          IosTile(
            icon: Symbols.location_on_rounded,
            title: 'مكان التسليم',
            value: placeLabel(_place),
            onTap: () async {
              final p = await pickPlace(context, gov: govOf(_place));
              if (p != null) setState(() => _place = p.$2);
            },
          ),
        ]),
      ],
    );
  }
}

/// A small busy indicator for inside a button.
class LoadingDots extends StatelessWidget {
  const LoadingDots({super.key});
  @override
  Widget build(BuildContext context) =>
      const SizedBox(height: 24, child: Center(child: CupertinoActivityIndicator(color: Colors.white)));
}

/// One order: where it is (جديدة → مؤكدة → تم التسليم), its details, the other side's phone once confirmed.
class OrderScreen extends StatelessWidget {
  const OrderScreen({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context) => LiveDoc(db.doc('orders/$id'), builder: (context, doc) {
        final o = doc.data()!;
        final c = Catalog.byId(o['materialId'] as String);
        final isSeller = o['sellerId'] == myUid;
        final status = o['status'] as String;
        final moves = orderMoves(status, isSeller: isSeller);
        return IosPage(
          title: 'الطلبية',
          large: false,
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          bottomBar: moves.isEmpty
              ? null
              : BottomActions(children: [
                  for (final m in moves)
                    if (m == 'cancelled')
                      TextButton(
                        style: TextButton.styleFrom(foregroundColor: C.red),
                        onPressed: () async {
                          if (await confirm(context, 'هل تلغي هذه الطلبية؟ سنبلغ ${otherCompany(o)}.',
                                  destructive: true, yes: 'نعم، ألغِها') &&
                              context.mounted) {
                            if (await attempt(context, () => moveOrder(doc, m)) && context.mounted) {
                              showDone(context, 'تم إلغاء الطلبية');
                            }
                          }
                        },
                        child: const Text('ألغِ الطلبية'),
                      )
                    else
                      FilledButton.icon(
                        onPressed: () async {
                          if (await attempt(context, () => moveOrder(doc, m)) && context.mounted) {
                            showDone(context, m == 'confirmed' ? 'تم تأكيد الطلبية. رقم المصنع يظهر لك الآن' : 'سجلنا تسليم البضاعة');
                          }
                        },
                        icon: Icon(m == 'confirmed' ? Symbols.check_rounded : Symbols.inventory_rounded),
                        label: Text(m == 'confirmed' ? 'أكّد الطلبية' : 'تم تسليم البضاعة'),
                      ),
                ]),
          children: [
            Panel(child: _Tracker(status)),
            const SizedBox(height: 16),
            if (status == 'new')
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(isSeller ? 'المصنع بانتظار تأكيدك.' : 'بانتظار أن يؤكد ${o['sellerCompany']} الطلبية.',
                    style: tt(context).titleMedium),
              ),
            if (status == 'confirmed' || status == 'delivered') _Contact(order: doc),
            Panel(
              child: Column(children: [
                InfoRow(isSeller ? Symbols.factory_rounded : Symbols.storefront_rounded, isSeller ? 'المصنع' : 'البائع',
                    otherCompany(o), verified: Verified.has(otherId(o))),
                InfoRow(commodityIcon(c.icon), 'المنتج', [c.name, specsText(o['specs'])].where((s) => s.isNotEmpty).join(' · ')),
                InfoRow(Symbols.inventory_2_rounded, 'الكمية', tons(o['qty'] as num)),
                InfoRow(Symbols.sell_rounded, 'السعر', perTon(o['price'] as num)),
                InfoRow(Symbols.payments_rounded, 'الإجمالي', '${fmt(o['total'] as num)} جنيه'),
                InfoRow(paymentIcons[o['payment']] ?? Symbols.payments_rounded, 'الدفع', payments[o['payment']] ?? ''),
                InfoRow(Symbols.event_rounded, 'يوم التسليم', dayLabel(timeOf(o['deliveryDate']))),
                InfoRow(Symbols.location_on_rounded, 'مكان التسليم', placeLabel(o['place'] as String?)),
              ]),
            ),
            const SizedBox(height: 16),
            Section(children: [
              IosTile(
                icon: Symbols.history_rounded,
                title: 'سجل التفاوض',
                onTap: () => open(context, NegotiationScreen(id: o['negotiationId'] as String)),
              ),
            ]),
          ],
        );
      });
}

class _Tracker extends StatelessWidget {
  const _Tracker(this.status);
  final String status;
  @override
  Widget build(BuildContext context) {
    if (status == 'cancelled') {
      return const Pill('تم إلغاء هذه الطلبية', icon: Symbols.cancel_rounded, color: C.red, bg: C.redBg);
    }
    const steps = ['new', 'confirmed', 'delivered'];
    final at = steps.indexOf(status);
    return Row(children: [
      for (final (i, s) in steps.indexed)
        Expanded(
          child: Column(children: [
            Icon(i <= at ? Symbols.check_circle_rounded : Symbols.radio_button_unchecked_rounded,
                size: 36, fill: i <= at ? 1 : 0, color: i <= at ? C.green : C.edge),
            Text(orderLabels[s]!, style: tt(context).labelMedium?.copyWith(color: i <= at ? C.green : C.muted)),
          ]),
        ),
    ]);
  }
}

/// The other side's phone and a big call button (only readable after confirmation, by the rules).
class _Contact extends StatelessWidget {
  const _Contact({required this.order});
  final Doc order;
  @override
  Widget build(BuildContext context) {
    final o = order.data()!;
    return FutureBuilder<DocumentSnapshot<Json>>(
      future: order.reference.collection('contacts').doc(otherId(o)).get(),
      builder: (context, s) {
        final phone = s.data?.data()?['phone'] as String?;
        if (phone == null) return const SizedBox();
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Panel(
            color: C.greenBg,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('رقم ${otherCompany(o)}', style: tt(context).bodyMedium),
              // Shown the way Egyptians write it (010…); the call still uses the full +20 number.
              Text(phone.startsWith('+20') ? '0${phone.substring(3)}' : phone,
                  style: tt(context).headlineSmall, textDirection: TextDirection.ltr, textAlign: TextAlign.end),
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: () => launchUrl(Uri(scheme: 'tel', path: phone)),
                icon: const Icon(Symbols.call_rounded, fill: 1),
                label: const Text('اتصل'),
              ),
            ]),
          ),
        );
      },
    );
  }
}

class OrdersScreen extends StatelessWidget {
  const OrdersScreen({super.key});
  @override
  Widget build(BuildContext context) => IosPage(title: 'الطلبيات', refreshable: true, children: [
        Live(myOrders, builder: (context, orders) {
          if (orders.isEmpty) {
            return const MessageView(
              icon: Symbols.local_shipping_rounded,
              title: 'لا توجد طلبيات بعد',
              text: 'عندما تتفق على سعر وتكمل الطلبية ستظهر هنا',
            );
          }
          return Section(inset: 66, children: [
            for (final o in newest(orders, 'updatedAt'))
              IosTile(
                icon: commodityIcon(Catalog.byId(o.data()['materialId'] as String).icon),
                title: '${otherCompany(o.data())} · ${tons(o.data()['qty'] as num)} ${Catalog.byId(o.data()['materialId'] as String).name}',
                subtitle: 'الطلبية ${orderLabels[o.data()['status']]} · ${fmt(o.data()['total'] as num)} جنيه',
                badge: o.data()['status'] == 'new' && o.data()['sellerId'] == myUid ? 1 : 0,
                onTap: () => open(context, OrderScreen(id: o.id)),
              ),
          ]);
        }),
      ]);
}

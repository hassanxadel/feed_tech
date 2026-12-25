import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:feedtech/app/di.dart';
import 'package:feedtech/core/constants/app_constants.dart';
import 'package:feedtech/core/constants/egypt_places.dart';
import 'package:feedtech/core/theme/app_theme.dart';
import 'package:feedtech/core/utils/formatters.dart';
import 'package:feedtech/core/utils/phone.dart';
import 'package:feedtech/core/utils/validators.dart';
import 'package:feedtech/core/widgets/contact_card.dart';
import 'package:feedtech/core/widgets/feedback.dart';
import 'package:feedtech/core/widgets/info_widgets.dart';
import 'package:feedtech/core/widgets/ios.dart';
import 'package:feedtech/core/widgets/motion.dart';
import 'package:feedtech/core/widgets/pickers.dart';
import 'package:feedtech/core/widgets/skeleton.dart';
import 'package:feedtech/features/catalog/domain/product.dart';
import 'package:feedtech/features/catalog/presentation/product_style.dart';
import 'package:feedtech/features/deals/domain/deal.dart';
import 'package:feedtech/features/deals/domain/deal_rules.dart';
import 'package:feedtech/features/deals/domain/use_cases.dart';
import 'package:feedtech/features/deals/presentation/order_pdf.dart';
import 'package:feedtech/features/deals/presentation/payment_widgets.dart';
import 'package:feedtech/features/profile/domain/me.dart';
import 'package:feedtech/features/profile/presentation/profile_screens.dart';
import 'package:feedtech/features/reports/presentation/report_screens.dart';
import 'package:feedtech/features/profile/presentation/activation.dart';

/// Where a negotiation stands, in one line: your turn, waiting, agreed, declined or cancelled.
class StatusLine extends StatelessWidget {
  const StatusLine(this.d, {super.key});
  final Deal d;
  @override
  Widget build(BuildContext context) => switch (d.status) {
        DealStatus.negotiating => d.turnOf(Me.uid)
            ? const Pill('دورك للرد على هذا السعر', icon: Symbols.reply_rounded, color: C.goldInk, bg: C.goldBg)
            : Pill('بانتظار رد ${d.otherCompany(Me.uid)}', icon: Symbols.hourglass_top_rounded, color: C.muted, bg: C.group),
        DealStatus.agreed => Pill(d.orderId == null ? 'تم الاتفاق، بقيت الطلبية' : 'تم الاتفاق، وأُنشئت الطلبية',
            icon: Symbols.handshake_rounded),
        DealStatus.declined => const Pill('تم رفض العرض', icon: Symbols.block_rounded, color: C.red, bg: C.redBg),
        DealStatus.cancelled => const Pill('تم إلغاء التفاوض', icon: Symbols.cancel_rounded, color: C.muted, bg: C.group),
      };
}

Future<void> _respond(BuildContext context, Deal d, DealAction a, String done, {int? price, int? qty}) async {
  if (await attempt(context, () => RespondToDeal(deps.deals, Me.uid)(d, a, price: price, qty: qty)) && context.mounted) {
    showDone(context, done);
  }
}

Future<void> acceptFlow(BuildContext context, Deal d) async {
  final ok = await confirm(
      context, 'هل توافق على ${perTon(d.price)} لـ ${tons(d.qty)}؟\nالإجمالي ${fmt(d.price * d.qty)} جنيه',
      yes: 'نعم، موافق');
  if (!ok || !context.mounted) return;
  await _respond(context, d, DealAction.accept,
      d.isBuyer(Me.uid) ? 'تم الاتفاق. أكمل الطلبية الآن' : 'تم الاتفاق. بانتظار أن يكمل المصنع الطلبية');
}

Future<void> counterFlow(BuildContext context, Deal d) async {
  var price = d.price, qty = d.qty;
  final send = await showSheet<bool>(
    context,
    title: 'اعرض سعراً آخر',
    builder: (c) => StatefulBuilder(
      builder: (c, setSheet) => ListView(padding: const EdgeInsets.symmetric(horizontal: 16), shrinkWrap: true, children: [
        Text('آخر سعر: ${perTon(d.price)}', style: tt(c).bodyMedium?.copyWith(color: C.muted)),
        const SizedBox(height: 12),
        NumberStepper(
          value: price,
          step: 50,
          min: Limits.minPrice,
          max: Limits.maxPrice,
          unit: 'جنيه للطن',
          quick: const [-500, -100, 100, 500],
          quickRelative: true,
          onChanged: (x) => setSheet(() => price = x),
        ),
        const SizedBox(height: 20),
        Text('الكمية', style: tt(c).titleMedium),
        const SizedBox(height: 8),
        NumberStepper(value: qty, step: 5, min: 1, max: Limits.maxTons, unit: 'طن', onChanged: (x) => setSheet(() => qty = x)),
      ]),
    ),
    action: (c) => FilledButton(key: const Key('counter-send'), onPressed: () => Navigator.pop(c, true), child: const Text('أرسل السعر')),
  );
  if (send != true || !context.mounted) return;
  await _respond(context, d, DealAction.counter, 'أرسلنا سعرك. سيصلك تنبيه عندما يرد', price: price, qty: qty);
}

const _stepWords = {'offer': 'عرض', 'counter': 'سعر جديد', 'accept': 'وافق', 'decline': 'رفض', 'cancel': 'ألغى'};

/// One negotiation: summary, current price, the full history, and what this user can do now.
class NegotiationScreen extends StatelessWidget with MembersOnly {
  const NegotiationScreen({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context) => LiveOne<Deal>(deps.deals.watch(id), builder: (context, d) {
        final c = Catalog.byId(d.materialId);
        final uid = Me.uid;
        final iAmBuyer = d.isBuyer(uid);
        bool can(DealAction a) => nextStatus(d.status, a, actorMadeLastOffer: d.lastBy == uid) != null;
        final actions = <Widget>[
          if (can(DealAction.accept))
            ActionButton(
                key: const Key('deal-accept'),
                onPressed: () => acceptFlow(context, d),
                icon: Symbols.check_rounded,
                label: 'اقبل السعر'),
          if (can(DealAction.counter))
            ActionButton(
                key: const Key('deal-counter'),
                kind: ButtonKind.outlined,
                onPressed: () => counterFlow(context, d),
                label: 'اعرض سعراً آخر'),
          if (can(DealAction.decline))
            ActionButton(
              kind: ButtonKind.text,
              destructive: true,
              onPressed: () async {
                if (await confirm(context, 'هل ترفض هذا العرض؟', destructive: true, yes: 'نعم، ارفض') && context.mounted) {
                  await _respond(context, d, DealAction.decline, 'تم رفض العرض');
                }
              },
              label: 'ارفض',
            )
          else if (can(DealAction.cancel))
            ActionButton(
              kind: ButtonKind.text,
              destructive: true,
              onPressed: () async {
                if (await confirm(context, 'هل تسحب عرضك وتلغي التفاوض؟', destructive: true, yes: 'نعم، اسحبه') &&
                    context.mounted) {
                  await _respond(context, d, DealAction.cancel, 'تم إلغاء التفاوض');
                }
              },
              label: 'اسحب عرضي',
            ),
          if (d.status == DealStatus.agreed)
            d.orderId != null
                ? FilledButton(
                    key: const Key('deal-open-order'),
                    onPressed: () => open(context, OrderScreen(id: d.orderId!)),
                    child: const Text('افتح الطلبية'))
                : iAmBuyer
                    ? FilledButton.icon(
                        key: const Key('deal-complete-order'),
                        onPressed: () => open(context, OrderFormScreen(deal: d)),
                        icon: const Icon(Symbols.receipt_long_rounded),
                        label: const Text('أكمل الطلبية'),
                      )
                    : Text('بانتظار أن يكمل المصنع الطلبية', style: tt(context).titleSmall, textAlign: TextAlign.center),
        ];
        final other = d.otherId(uid);
        return IosPage(
          title: 'تفاوض على ${c.name}',
          large: false,
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          bottomBar: actions.isEmpty ? null : BottomActions(children: actions),
          children: [
            Section(inset: 66, children: [
              IosTile(
                icon: iAmBuyer ? Symbols.storefront_rounded : Symbols.factory_rounded,
                title: d.otherCompany(uid),
                subtitle: iAmBuyer ? 'البائع · صفحة الشركة' : 'المصنع · صفحة الشركة',
                trailing: Verified.has(other) ? const VerifiedBadge() : null,
                chevron: true,
                onTap: () => open(context, ProfileScreen(uid: other)),
              ),
            ]),
            Panel(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                InfoRow(commodityIcon(c.icon), 'المنتج', [c.name, specsText(d.specs)].where((s) => s.isNotEmpty).join(' · ')),
                InfoRow(Symbols.event_rounded, 'التسليم', dayLabel(d.deliveryDate)),
                InfoRow(Symbols.location_on_rounded, 'المكان', placeLabel(d.place)),
              ]),
            ),
            const SizedBox(height: 12),
            Panel(
              color: C.greenBg,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('آخر سعر', style: tt(context).bodyMedium),
                PriceText(d.price, big: true),
                Text('${tons(d.qty)} · الإجمالي ${fmt(d.price * d.qty)} جنيه', style: tt(context).titleSmall),
                const SizedBox(height: 8),
                AnimatedSwitcher(duration: Motion.of(context), child: KeyedSubtree(key: ValueKey(d.status), child: StatusLine(d))),
              ]),
            ),
            const SizedBox(height: 20),
            const SectionTitle('سجل التفاوض'),
            Live<List<DealStep>>(deps.deals.watchSteps(d.id), loading: const SkeletonRows(count: 2), builder: (context, steps) {
              return Column(children: [
                for (final (i, s) in steps.indexed)
                  EnterAnimation(
                    key: ValueKey('${s.at.millisecondsSinceEpoch}${s.kind}'),
                    index: i,
                    child: Align(
                      alignment: s.by == uid ? AlignmentDirectional.centerStart : AlignmentDirectional.centerEnd,
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(12),
                        constraints: const BoxConstraints(maxWidth: 320),
                        decoration: BoxDecoration(
                          color: s.by == uid ? C.greenBg : C.group,
                          borderRadius: BorderRadius.circular(R.card),
                        ),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${s.by == uid ? 'أنت' : d.otherCompany(uid)}: ${_stepWords[s.kind] ?? ''}',
                              style: tt(context).titleSmall),
                          Text('${perTon(s.price)} · ${tons(s.qty)}', style: tt(context).bodyMedium),
                          if (s.note.isNotEmpty) Text(s.note, style: tt(context).bodyMedium),
                          Text(ago(s.at), style: tt(context).bodySmall),
                        ]),
                      ),
                    ),
                  ),
              ]);
            }),
          ],
        );
      });
}

class NegotiationsScreen extends StatelessWidget with MembersOnly {
  const NegotiationsScreen({super.key});
  @override
  Widget build(BuildContext context) => IosPage(title: 'المفاوضات', refreshable: true, children: [
        Live<List<Deal>>(deps.deals.watchMine(), loading: const SkeletonRows(), builder: (context, deals) {
          if (deals.isEmpty) {
            return const MessageView(
              icon: Symbols.handshake_rounded,
              title: 'لا توجد مفاوضات بعد',
              text: 'عندما ترسل سعراً على إعلان أو عرضاً على طلب سيظهر هنا',
            );
          }
          final uid = Me.uid;
          // Waiting for me first, then the rest by latest activity (the list comes newest first).
          final list = [...deals.where((d) => d.turnOf(uid)), ...deals.where((d) => !d.turnOf(uid))];
          return Section(inset: 66, children: [
            for (final (i, d) in list.indexed)
              EnterAnimation(
                key: ValueKey(d.id),
                index: i,
                child: IosTile(
                  key: ValueKey('deal-${d.id}'),
                  icon: commodityIcon(Catalog.byId(d.materialId).icon),
                  title: '${d.otherCompany(uid)} · ${Catalog.nameOf(d.materialId)}',
                  trailing: Verified.has(d.otherId(uid)) ? const VerifiedBadge() : null,
                  subtitle: '${perTon(d.price)} · ${tons(d.qty)} · ${switch (d.status) {
                    DealStatus.negotiating => d.turnOf(uid) ? 'دورك للرد' : 'بانتظار رده',
                    DealStatus.agreed => 'تم الاتفاق',
                    DealStatus.declined => 'مرفوض',
                    DealStatus.cancelled => 'ملغى',
                  }}',
                  badge: d.turnOf(uid) ? 1 : 0,
                  onTap: () => open(context, NegotiationScreen(id: d.id)),
                ),
              ),
          ]);
        }),
      ]);
}

/// After both sides agree, the buyer completes the order: quantity and price are fixed by
/// the agreement; payment, delivery day and place can be changed here.
class OrderFormScreen extends StatefulWidget with MembersOnly {
  const OrderFormScreen({super.key, required this.deal});
  final Deal deal;
  @override
  State<OrderFormScreen> createState() => _OrderFormScreenState();
}

class _OrderFormScreenState extends State<OrderFormScreen> {
  Deal get d => widget.deal;
  late String _payment = d.payment;
  late DateTime _date = d.deliveryDate;
  late String _place = d.place;
  String? _error;
  int _tick = 0;

  Future<void> _send() async {
    final problem = Validate.deliveryDay(_date) ?? Validate.text(_place, required: 'اختر مكان التسليم', max: Limits.place);
    setState(() {
      _error = problem;
      if (problem != null) _tick++;
    });
    if (problem != null) return;
    String? id;
    final ok = await attempt(context,
        () async => id = await PlaceOrder(deps.deals, Me.uid)(d, payment: _payment, deliveryDate: _date, place: _place));
    if (!ok || !mounted) return;
    showDone(context, 'تم إرسال الطلبية. عندما يؤكدها ${d.sellerCompany} يظهر لك رقم هاتفه');
    replaceWith(context, OrderScreen(id: id!));
  }

  @override
  Widget build(BuildContext context) {
    final c = Catalog.byId(d.materialId);
    return IosPage(
      title: 'أكمل الطلبية',
      large: false,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      bottomBar: BottomActions(children: [ActionButton(key: const Key('order-send'), onPressed: _send, label: 'أرسل الطلبية')]),
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(4, 0, 4, 12),
          child: Text('راجع الطلبية وأرسلها إلى ${d.sellerCompany}', style: tt(context).titleMedium),
        ),
        Section(header: 'ما اتفقتم عليه', inset: 66, children: [
          IosTile(icon: commodityIcon(c.icon), title: c.name, subtitle: specsText(d.specs).isEmpty ? null : specsText(d.specs)),
          IosTile(icon: Symbols.inventory_2_rounded, title: 'الكمية', value: tons(d.qty)),
          IosTile(icon: Symbols.sell_rounded, title: 'السعر', value: perTon(d.price)),
          IosTile(icon: Symbols.payments_rounded, title: 'الإجمالي', value: '${fmt(d.qty * d.price)} جنيه'),
        ]),
        Section(header: 'يمكنك تغيير هذه التفاصيل', inset: 66, children: [
          IosTile(
            icon: paymentIcons[_payment] ?? Symbols.payments_rounded,
            title: 'السداد',
            value: payments[_payment] ?? _payment,
            onTap: () async {
              final p = await pickOption<String>(context, 'كيف ستسدد؟',
                  [for (final e in payments.entries) Opt(e.key, e.value, icon: paymentIcons[e.key])], _payment);
              if (p != null) setState(() => _payment = p);
            },
          ),
          IosTile(
            icon: Symbols.event_rounded,
            title: 'يوم التسليم *',
            value: dayLabel(_date),
            onTap: () async {
              final ms = await showSheet<int>(
                context,
                title: 'يوم التسليم',
                builder: (c) => ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), shrinkWrap: true, children: [
                  DatePick(selected: _date.millisecondsSinceEpoch, onSelect: (x) => Navigator.pop(c, x)),
                ]),
              );
              if (ms != null) {
                setState(() {
                  _date = DateTime.fromMillisecondsSinceEpoch(ms);
                  _error = null;
                });
              }
            },
          ),
          IosTile(
            icon: Symbols.location_on_rounded,
            title: 'مكان التسليم *',
            value: placeLabel(_place),
            onTap: () async {
              final p = await pickPlace(context, gov: govOf(_place));
              if (p != null) {
                setState(() {
                  _place = p.$2;
                  _error = null;
                });
              }
            },
          ),
        ]),
        FieldError(_error, tick: _tick),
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
class OrderScreen extends StatelessWidget with MembersOnly {
  const OrderScreen({super.key, required this.id});
  final String id;

  Future<void> _move(BuildContext context, Order o, String to, String done) async {
    if (await attempt(context, () => MoveOrder(deps.deals, Me.uid)(o, to)) && context.mounted) showDone(context, done);
  }

  @override
  Widget build(BuildContext context) => LiveOne<Order>(deps.deals.watchOrder(id), builder: (context, o) {
        final c = Catalog.byId(o.materialId);
        final uid = Me.uid;
        final isSeller = o.isSeller(uid);
        final moves = orderMoves(o.status, isSeller: isSeller);
        return IosPage(
          title: 'الطلبية',
          large: false,
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          bottomBar: moves.isEmpty
              ? null
              : BottomActions(children: [
                  for (final m in moves)
                    if (m == 'cancelled')
                      ActionButton(
                        kind: ButtonKind.text,
                        destructive: true,
                        onPressed: () async {
                          if (await confirm(context, 'هل تلغي هذه الطلبية؟ سنبلغ ${o.otherCompany(uid)}.',
                                  destructive: true, yes: 'نعم، ألغِها') &&
                              context.mounted) {
                            await _move(context, o, m, 'تم إلغاء الطلبية');
                          }
                        },
                        label: 'ألغِ الطلبية',
                      )
                    else
                      ActionButton(
                        key: ValueKey('order-move-$m'),
                        onPressed: () => _move(context, o, m,
                            m == 'confirmed' ? 'تم تأكيد الطلبية. رقم المصنع يظهر لك الآن' : 'سجلنا تسليم البضاعة'),
                        icon: m == 'confirmed' ? Symbols.check_rounded : Symbols.inventory_rounded,
                        label: m == 'confirmed' ? 'أكّد الطلبية' : 'تم تسليم البضاعة',
                      ),
                ]),
          children: [
            Panel(child: _Tracker(o.status)),
            const SizedBox(height: 16),
            if (o.status == 'new')
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(isSeller ? 'المصنع بانتظار تأكيدك.' : 'بانتظار أن يؤكد ${o.sellerCompany} الطلبية.',
                    style: tt(context).titleMedium),
              ),
            if (o.status == 'confirmed' || o.status == 'delivered') _Contact(key: ValueKey(o.status), order: o),
            Panel(
              child: Column(children: [
                InfoRow(isSeller ? Symbols.factory_rounded : Symbols.storefront_rounded, isSeller ? 'المصنع' : 'البائع',
                    o.otherCompany(uid), verified: Verified.has(o.otherId(uid))),
                InfoRow(commodityIcon(c.icon), 'المنتج', [c.name, specsText(o.specs)].where((s) => s.isNotEmpty).join(' · ')),
                InfoRow(Symbols.inventory_2_rounded, 'الكمية', tons(o.qty)),
                InfoRow(Symbols.sell_rounded, 'السعر', perTon(o.price)),
                InfoRow(Symbols.payments_rounded, 'الإجمالي', '${fmt(o.total)} جنيه'),
                InfoRow(paymentIcons[o.payment] ?? Symbols.payments_rounded, 'السداد', payments[o.payment] ?? ''),
                InfoRow(Symbols.event_rounded, 'يوم التسليم', dayLabel(o.deliveryDate)),
                InfoRow(Symbols.location_on_rounded, 'مكان التسليم', placeLabel(o.place)),
                InfoRow(Symbols.tag_rounded, 'رقم الطلبية', o.ref),
              ]),
            ),
            const SizedBox(height: 16),
            PaymentPanel(order: o),
            Section(inset: 66, children: [
              IosTile(
                icon: Symbols.history_rounded,
                title: 'سجل التفاوض',
                onTap: () => open(context, NegotiationScreen(id: o.negotiationId)),
              ),
              IosTile(
                key: const Key('order-pdf'),
                icon: Symbols.picture_as_pdf_rounded,
                title: 'PDF للطلب',
                subtitle: 'تأكيد الطلبية للمشاركة أو الطباعة',
                onTap: () async {
                  // Without the payment record (offline, or rules not deployed yet) the PDF still goes out.
                  final pay = await deps.payments.watch(o.id).first.timeout(const Duration(seconds: 8)).catchError((Object _) => null);
                  if (context.mounted) await shareOrderPdf(context, o, pay, uid);
                },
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
            AnimatedSwitcher(
              duration: Motion.of(context),
              transitionBuilder: (child, a) => ScaleTransition(scale: a, child: child),
              child: Icon(i <= at ? Symbols.check_circle_rounded : Symbols.radio_button_unchecked_rounded,
                  key: ValueKey(i <= at), size: 36, fill: i <= at ? 1 : 0, color: i <= at ? C.green : C.edge),
            ),
            Text(orderLabels[s]!, style: tt(context).labelMedium?.copyWith(color: i <= at ? C.green : C.muted)),
          ]),
        ),
    ]);
  }
}

/// The other side's phone with call and WhatsApp (only readable after confirmation, by the rules).
class _Contact extends StatefulWidget {
  const _Contact({super.key, required this.order});
  final Order order;
  @override
  State<_Contact> createState() => _ContactState();
}

class _ContactState extends State<_Contact> {
  late final Future<String?> _phone = deps.deals.contactOf(widget.order, Me.uid);

  @override
  Widget build(BuildContext context) => FutureBuilder<String?>(
        future: _phone,
        builder: (context, s) {
          if (s.connectionState != ConnectionState.done) return const SizedBox();
          final o = widget.order;
          final product = [Catalog.nameOf(o.materialId), specsText(o.specs)].where((t) => t.isNotEmpty).join(' ');
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: ContactCard(
              name: o.otherCompany(Me.uid),
              uid: o.otherId(Me.uid),
              phone: s.data,
              message: contactMessage('طلبية $product - ${tons(o.qty)} (طلبية رقم ${o.ref})'),
              unavailable: s.hasError
                  ? 'تعذّر تحميل رقم الهاتف. تأكد من الإنترنت ثم افتح الطلبية مرة أخرى.'
                  : 'لم يعد رقم الهاتف متاحاً لهذه الطلبية.',
            ),
          );
        },
      );
}

class OrdersScreen extends StatelessWidget with MembersOnly {
  const OrdersScreen({super.key});
  @override
  Widget build(BuildContext context) => IosPage(
          title: 'الطلبيات',
          refreshable: true,
          trailing: LabeledIcon(
              key: const Key('orders-export'),
              icon: Symbols.table_view_rounded,
              label: 'إكسل',
              onTap: () => open(context, const ExportScreen())),
          children: [
        Live<List<Order>>(deps.deals.watchOrders(), loading: const SkeletonRows(), builder: (context, orders) {
          if (orders.isEmpty) {
            return const MessageView(
              icon: Symbols.local_shipping_rounded,
              title: 'لا توجد طلبيات بعد',
              text: 'عندما تتفق على سعر وتكمل الطلبية ستظهر هنا',
            );
          }
          final uid = Me.uid;
          return Section(inset: 66, children: [
            for (final (i, o) in orders.indexed)
              EnterAnimation(
                key: ValueKey(o.id),
                index: i,
                child: IosTile(
                  key: ValueKey('order-${o.id}'),
                  icon: commodityIcon(Catalog.byId(o.materialId).icon),
                  title: '${o.otherCompany(uid)} · ${tons(o.qty)} ${Catalog.nameOf(o.materialId)}',
                  trailing: Verified.has(o.otherId(uid)) ? const VerifiedBadge() : null,
                  subtitle: 'الطلبية ${orderLabels[o.status] ?? o.status} · ${fmt(o.total)} جنيه',
                  badge: o.status == 'new' && o.isSeller(uid) ? 1 : 0,
                  onTap: () => open(context, OrderScreen(id: o.id)),
                ),
              ),
          ]);
        }),
      ]);
}

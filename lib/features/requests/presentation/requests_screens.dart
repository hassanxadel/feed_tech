import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:feedtech/app/di.dart';
import 'package:feedtech/core/constants/app_constants.dart';
import 'package:feedtech/core/constants/egypt_places.dart';
import 'package:feedtech/core/data/drafts.dart';
import 'package:feedtech/core/theme/app_theme.dart';
import 'package:feedtech/core/utils/formatters.dart';
import 'package:feedtech/core/utils/validators.dart';
import 'package:feedtech/core/widgets/feedback.dart';
import 'package:feedtech/core/widgets/info_widgets.dart';
import 'package:feedtech/core/widgets/ios.dart';
import 'package:feedtech/core/widgets/motion.dart';
import 'package:feedtech/core/widgets/pickers.dart';
import 'package:feedtech/core/widgets/skeleton.dart';
import 'package:feedtech/core/widgets/step_flow.dart';
import 'package:feedtech/features/catalog/domain/product.dart';
import 'package:feedtech/features/catalog/presentation/product_style.dart';
import 'package:feedtech/features/deals/domain/deal.dart';
import 'package:feedtech/features/deals/domain/deal_rules.dart';
import 'package:feedtech/features/deals/domain/use_cases.dart';
import 'package:feedtech/features/deals/presentation/deals_screens.dart';
import 'package:feedtech/features/market/domain/ad.dart';
import 'package:feedtech/features/market/domain/market_rules.dart';
import 'package:feedtech/features/market/presentation/market_screens.dart';
import 'package:feedtech/features/market/presentation/my_ads_screens.dart';
import 'package:feedtech/features/notifications/presentation/notifications_screen.dart';
import 'package:feedtech/features/moderation/domain/moderation.dart';
import 'package:feedtech/features/moderation/presentation/moderation_widgets.dart';
import 'package:feedtech/features/profile/domain/me.dart';
import 'package:feedtech/features/profile/presentation/profile_screens.dart';
import 'package:feedtech/features/requests/domain/buy_request.dart';
import 'package:feedtech/features/requests/domain/use_cases.dart';
import 'package:feedtech/features/profile/presentation/activation.dart';

DateTime _day(Object? ms) => DateTime.fromMillisecondsSinceEpoch(ms as int);

/// "اطلب بضاعة": product → origin → quantity → specs → packaging → target price → day → place → payment → review.
/// The same answers drive smart matching (sellers whose ads fit).
class RequestFlow extends StatefulWidget with MembersOnly {
  const RequestFlow({super.key});
  @override
  State<RequestFlow> createState() => _RequestFlowState();
}

class _RequestFlowState extends State<RequestFlow> with DraftForm {
  bool _busy = false;
  int? _avg;
  @override
  String get draftKey => 'request';
  @override
  Map<String, dynamic> defaults() => {
        'materialId': null,
        'origin': null, // null = any origin ("إظهار الكل")
        'qty': 50,
        'specs': '',
        'packaging': null,
        'budget': null,
        'date': dayMillis(2),
        'area': Me.area,
        'gov': Me.gov,
        'payment': 'cash',
        'notes': '',
      };

  Commodity? get _c => v['materialId'] == null ? null : Catalog.byId(v['materialId'] as String);
  List<String> get _steps => [
        'product',
        if ((_c?.origins.length ?? 2) > 1) 'origin',
        'qty',
        'specs',
        'packaging',
        'budget',
        'date',
        'place',
        'payment',
        'review',
      ];
  String get _now => _steps[(step - 1).clamp(0, _steps.length - 1)];

  RequestInput get _input => RequestInput(
        materialId: v['materialId'] as String? ?? '',
        origin: v['origin'] as String?,
        qty: v['qty'] as int,
        specs: (v['specs'] as String).trim(),
        packaging: v['packaging'] as String?,
        budget: (v['budget'] ?? 0) as int,
        deliveryDate: _day(v['date']),
        payment: v['payment'] as String? ?? '',
        notes: (v['notes'] as String).trim(),
        area: v['area'] as String? ?? '',
        gov: v['gov'] as String? ?? '',
      );

  Future<void> _next() async {
    final problem = switch (_now) {
      'product' => _c == null ? 'اختر المنتج أولاً' : null,
      'origin' => null, // any origin is a fine answer; without this line the whole request was checked here
      'qty' => Validate.tons(v['qty'] as int),
      'specs' => Validate.text(v['specs'] as String, max: Limits.specs),
      'packaging' => v['packaging'] == null ? 'اختر طريقة التعبئة والتسليم' : null,
      'budget' => Validate.price(v['budget'] as int?),
      'date' => Validate.deliveryDay(_day(v['date'])),
      'place' => (v['area'] as String? ?? '').isEmpty ? 'اختر المكان' : null,
      'payment' => v['payment'] == null ? 'اختر طريقة السداد' : null,
      _ => _input.problem(),
    };
    if (fail(problem)) return;
    if (_now == 'product') {
      _avg = await marketAverage(_c!.id);
      if (!mounted || _now != 'product') return; // a second tap while waiting must not skip a step
      if (v['budget'] == null) set('budget', _avg ?? 20000);
    }
    if (step < _steps.length) return go(step + 1);
    setState(() => _busy = true);
    (String, int)? r;
    final input = _input;
    final ok = await attempt(context, () async => r = await PublishRequest(deps.requests)(input));
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) return;
    Drafts.clear(draftKey);
    final (id, sellers) = r!;
    replaceWith(
      context,
      DoneScreen(
        title: 'تم نشر طلبك',
        text: sellers == 0
            ? 'سيرى بائعو ${_c!.name} طلبك عند دخولهم. سيصلك تنبيه مع كل عرض.'
            : 'أرسلنا طلبك إلى ${count(sellers, sellersN)} لـ ${_c!.name}. سيصلك تنبيه مع كل عرض.',
        primary: 'عرض طلبك والعروض',
        onPrimary: (c) => replaceWith(c, RequestScreen(id: id)),
        child: MatchesList(want: _wantOf(input)),
      ),
    );
    askForNotifications(context);
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    final last = step == _steps.length;
    return StepFlow(
      title: 'اطلب بضاعة',
      step: step,
      total: _steps.length,
      busy: _busy,
      banner: restoredBanner,
      error: error,
      errorTick: errorTick,
      nextLabel: last ? 'انشر الطلب' : 'التالي',
      onNext: _next,
      onBack: back,
      extra: last
          ? TextButton.icon(
              onPressed: () => open(context,
                  IosPage(title: 'البائعون المناسبون', large: false, children: [MatchesList(want: _wantOf(_input))])),
              icon: const Icon(Symbols.auto_awesome_rounded),
              label: const Text('اعرض البائعين المناسبين دون نشر'),
            )
          : null,
      child: switch (_now) {
        'product' => Column(children: [
            const Ask('ماذا تحتاج؟ *', hint: 'اختر المنتج'),
            ProductGrid(
              selected: v['materialId'] as String?,
              onSelect: (id) {
                set('materialId', id);
                set('origin', null);
                set('budget', null);
              },
            ),
          ]),
        'origin' => Column(children: [
            Ask('ما المنشأ المطلوب لـ ${c!.name}؟'),
            Options<String?>(
              items: [
                const Opt(null, 'إظهار الكل', sub: 'أقبل أي منشأ', icon: Symbols.public_rounded),
                for (final o in c.origins) Opt(o, o),
              ],
              selected: v['origin'] as String?,
              onSelect: (o) => set('origin', o),
            ),
          ]),
        'qty' => Column(children: [
            Ask('كم طناً تحتاج من ${c!.name}؟ *'),
            NumberStepper(
              value: v['qty'] as int,
              step: 5,
              min: 1,
              max: Limits.maxTons,
              unit: 'طن',
              quick: const [10, 25, 50, 100],
              onChanged: (x) => set('qty', x),
            ),
          ]),
        'specs' => Column(children: [
            const Ask('المواصفات المطلوبة (اختياري)', hint: 'اكتب ما تحتاجه بكلماتك، أو اتركها فارغة'),
            KeyedSubtree(key: const Key('request-specs'), child: TextFormField(
              key: ValueKey('specs$restored'),
              initialValue: v['specs'] as String,
              textInputAction: TextInputAction.newline,
              maxLines: 4,
              maxLength: Limits.specs,
              style: tt(context).titleSmall,
              decoration: InputDecoration(hintText: specsExample(c)),
              onChanged: (t) => set('specs', t),
            )),
          ]),
        'packaging' => Column(children: [
            const Ask('التعبئة والتسليم *'),
            Options<String>(
              items: [for (final p in packagings.entries) Opt(p.key, p.value.label, sub: p.value.sub, icon: p.value.icon)],
              selected: v['packaging'] as String?,
              onSelect: (p) => set('packaging', p),
            ),
          ]),
        'budget' => Column(children: [
            Ask('بكم تريد شراء الطن؟ *',
                hint: _avg == null ? 'السعر الذي تستهدفه للطن' : 'متوسط سعر ${c!.name} اليوم ${perTon(_avg!)}'),
            NumberStepper(
              value: (v['budget'] ?? 20000) as int,
              step: 50,
              min: Limits.minPrice,
              max: Limits.maxPrice,
              unit: 'جنيه للطن',
              quick: const [-500, -100, 100, 500],
              quickRelative: true,
              onChanged: (x) => set('budget', x),
            ),
          ]),
        'date' => Column(children: [
            const Ask('متى تحتاجها؟ *'),
            DatePick(selected: v['date'] as int?, onSelect: (d) => set('date', d)),
          ]),
        'place' => Column(children: [
            const Ask('أين مكانك؟ *', hint: 'مكان المصنع أو التسليم. نرتب به البائعين الأقرب لك'),
            PlaceTile(
              city: v['area'] as String?,
              gov: v['gov'] as String?,
              hint: 'مكان التسليم',
              onPick: (g, city) {
                set('gov', g);
                set('area', city);
              },
            ),
          ]),
        'payment' => Column(children: [
            const Ask('كيف ستسدد؟ *'),
            Options<String>(
              items: [for (final p in payments.entries) Opt(p.key, p.value, icon: paymentIcons[p.key])],
              selected: v['payment'] as String?,
              onSelect: (p) => set('payment', p),
            ),
          ]),
        _ => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Ask('راجع طلبك'),
            Panel(
              child: Column(children: [
                InfoRow(commodityIcon(c!.icon), 'المنتج', '${tons(v['qty'] as int)} ${c.name}'),
                InfoRow(Symbols.public_rounded, 'المنشأ', (v['origin'] ?? 'أي منشأ') as String),
                if ((v['specs'] as String).trim().isNotEmpty)
                  InfoRow(Symbols.science_rounded, 'المواصفات', (v['specs'] as String).trim()),
                InfoRow(Symbols.local_shipping_rounded, 'التعبئة والتسليم', packagingLabel(v['packaging'])),
                InfoRow(Symbols.sell_rounded, 'السعر المستهدف', perTon(v['budget'] as int)),
                InfoRow(Symbols.event_rounded, 'التسليم', dayLabel(_day(v['date']))),
                InfoRow(Symbols.location_on_rounded, 'المكان', placeLabel(v['area'] as String?, v['gov'] as String?)),
                InfoRow(paymentIcons[v['payment']] ?? Symbols.payments_rounded, 'السداد', payments[v['payment']] ?? ''),
              ]),
            ),
            const SizedBox(height: 16),
            TextFormField(
              key: ValueKey('notes$restored'),
              initialValue: v['notes'] as String,
              textInputAction: TextInputAction.newline,
              maxLines: 3,
              maxLength: Limits.notes,
              decoration: const InputDecoration(labelText: 'ملاحظات للبائعين (اختياري)'),
              onChanged: (t) => set('notes', t),
            ),
          ]),
      },
    );
  }
}

Want _wantOf(RequestInput r) => Want(
      materialId: r.materialId,
      qty: r.qty,
      budget: r.budget,
      origin: r.origin,
      packaging: r.packaging,
      deliveryDate: r.deliveryDate,
      payment: r.payment,
      area: r.area,
      gov: r.gov.isEmpty ? govOf(r.area) : r.gov,
    );

class _RequestSummary extends StatelessWidget {
  const _RequestSummary(this.r);
  final BuyRequest r;
  @override
  Widget build(BuildContext context) {
    final c = Catalog.byId(r.materialId);
    final specs = specsText(r.specs);
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${tons(r.qty)} ${c.name}', style: tt(context).headlineSmall),
        CompanyName(r.buyerId, '${r.company} · ${ago(r.createdAt)}', style: tt(context).bodySmall),
        if (!r.open) ...[
          const SizedBox(height: 6),
          const Pill('هذا الطلب مغلق', icon: Symbols.lock_rounded, color: C.muted, bg: C.group),
        ],
        const Divider(height: 20),
        InfoRow(Symbols.public_rounded, 'المنشأ', r.origin ?? 'أي منشأ'),
        if (specs.isNotEmpty) InfoRow(Symbols.science_rounded, 'المواصفات', specs),
        if (r.packaging != null) InfoRow(Symbols.local_shipping_rounded, 'التعبئة والتسليم', packagingLabel(r.packaging)),
        InfoRow(Symbols.sell_rounded, 'السعر المستهدف', perTon(r.budget)),
        InfoRow(Symbols.event_rounded, 'التسليم', dayLabel(r.deliveryDate)),
        InfoRow(Symbols.location_on_rounded, 'مكان التسليم', placeLabel(r.area, r.gov)),
        InfoRow(paymentIcons[r.payment] ?? Symbols.payments_rounded, 'السداد', payments[r.payment] ?? ''),
        if (r.notes.isNotEmpty) InfoRow(Symbols.notes_rounded, 'ملاحظات', r.notes),
      ]),
    );
  }
}

/// A buyer request. The buyer compares offers and answers them; a seller sends or follows their offer.
class RequestScreen extends StatelessWidget with MembersOnly {
  const RequestScreen({super.key, required this.id});
  final String id;
  @override
  Widget build(BuildContext context) => LiveOne<BuyRequest>(deps.requests.watch(id), builder: (context, r) => BlockAware(builder: (context) {
        final mine = r.buyerId == Me.uid;
        // Guideline 1.2: what FeedTech hid, or a business I blocked posted, is not shown (its owner still sees it).
        if (!mine && (r.hidden || Blocked.has(r.buyerId))) {
          return IosPage(title: 'طلب ${r.company}', large: false, children: [
            UnavailableView(owner: r.buyerId, company: r.company, blocked: Blocked.has(r.buyerId)),
          ]);
        }
        return IosPage(
            title: mine ? 'طلبك' : 'طلب ${r.company}',
            large: false,
            refreshable: true,
            trailing:
                mine ? null : ContentMenu(type: ReportTarget.request, target: r.id, owner: r.buyerId, company: r.company),
            children: [
          Live<List<Deal>>(deps.deals.watchMine(), loading: const SkeletonList(count: 2), builder: (context, deals) {
            final offers = deals.where((d) => d.requestId == id).toList()..sort((a, b) => a.price.compareTo(b.price));
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _RequestSummary(r),
              const SizedBox(height: 20),
              if (mine && r.hidden)
                const MessageView(
                    icon: Symbols.visibility_off_rounded,
                    title: 'أخفى فريق فيد تك هذا الطلب',
                    text: 'بعد بلاغ عنه، لأنه يخالف شروط الاستخدام. تواصل معنا من حسابك إن كان ذلك خطأ.'),
              if (mine) ...[
                SectionTitle('العروض التي وصلتك (${offers.length})', sub: 'مرتبة من الأرخص إلى الأغلى'),
                if (offers.isEmpty)
                  const MessageView(
                      icon: Symbols.hourglass_empty_rounded,
                      title: 'لا توجد عروض بعد',
                      text: 'أرسلنا طلبك للبائعين. سيصلك تنبيه عندما يرسل أحدهم سعراً.')
                else
                  for (final (i, o) in offers.indexed)
                    EnterAnimation(
                        key: ValueKey(o.id), index: i, child: _OfferCard(deal: o, budget: r.budget, cheapest: i == 0)),
                const SizedBox(height: 24),
                MatchesList(want: r.want),
                if (r.open) ...[
                  const SizedBox(height: 16),
                  ActionButton(
                    kind: ButtonKind.text,
                    onPressed: () async {
                      if (!await confirm(context, 'هل تريد إغلاق الطلب؟ لن يتمكن البائعون من إرسال عروض جديدة عليه.')) return;
                      if (context.mounted && await attempt(context, () => deps.requests.close(r)) && context.mounted) {
                        showDone(context, 'تم إغلاق الطلب');
                      }
                    },
                    icon: Symbols.lock_rounded,
                    label: 'أغلق الطلب (وجدت ما أحتاجه)',
                  ),
                ],
              ] else ...[
                if (offers.isNotEmpty) ...[
                  const SectionTitle('عرضك'),
                  _OfferCard(deal: offers.first, budget: r.budget),
                ] else if (r.open)
                  FilledButton.icon(
                    key: const Key('request-send-offer'),
                    onPressed: () => open(context, OfferFlow.onRequest(request: r)),
                    icon: const Icon(Symbols.price_change_rounded),
                    label: const Text('أرسل عرضك'),
                  ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () => open(context, ProfileScreen(uid: r.buyerId)),
                  icon: const Icon(Symbols.factory_rounded),
                  label: const Text('عرض صفحة المصنع'),
                ),
              ],
            ]);
          }),
        ]);
      }));
}

/// One offer, with the price difference from the budget and the answer buttons right on it.
class _OfferCard extends StatelessWidget {
  const _OfferCard({required this.deal, required this.budget, this.cheapest = false});
  final Deal deal;
  final int budget;
  final bool cheapest;
  @override
  Widget build(BuildContext context) {
    final d = deal;
    final uid = Me.uid;
    final over = d.price - budget;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: PressScale(
        child: Card(
          key: ValueKey('offer-${d.id}'),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => open(context, NegotiationScreen(id: d.id)),
            highlightColor: C.pressed,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Expanded(child: Text(d.otherCompany(uid), style: tt(context).titleMedium)),
                  if (cheapest) const Pill('أرخص عرض', icon: Symbols.star_rounded),
                ]),
                PriceText(d.price),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Pill(budgetDiff(over), color: over > 0 ? C.red : C.green, bg: over > 0 ? C.redBg : C.greenBg),
                ),
                const SizedBox(height: 6),
                Text('${tons(d.qty)} · التسليم ${dayLabel(d.deliveryDate)}', style: tt(context).bodyMedium),
                Text('الإجمالي: ${fmt(d.qty * d.price)} جنيه', style: tt(context).bodyMedium),
                const SizedBox(height: 8),
                StatusLine(d),
                if (d.status == DealStatus.agreed && d.orderId == null && d.isBuyer(uid)) ...[
                  const SizedBox(height: 10),
                  FilledButton.icon(
                    onPressed: () => open(context, OrderFormScreen(deal: d)),
                    icon: const Icon(Symbols.receipt_long_rounded),
                    label: const Text('أكمل الطلبية'),
                  ),
                ],
                if (d.turnOf(uid)) ...[
                  const SizedBox(height: 10),
                  ActionButton(onPressed: () => acceptFlow(context, d), icon: Symbols.check_rounded, label: 'اقبل العرض'),
                  const SizedBox(height: 8),
                  Row(children: [
                    Expanded(
                      child: OutlinedButton(onPressed: () => counterFlow(context, d), child: const Text('سعر آخر')),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ActionButton(
                        kind: ButtonKind.text,
                        destructive: true,
                        onPressed: () async {
                          if (await confirm(context, 'هل ترفض عرض ${d.otherCompany(uid)}؟') && context.mounted) {
                            if (await attempt(context, () => RespondToDeal(deps.deals, uid)(d, DealAction.decline)) &&
                                context.mounted) {
                              showDone(context, 'تم رفض العرض');
                            }
                          }
                        },
                        label: 'ارفض',
                      ),
                    ),
                  ]),
                ],
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class MyRequestsScreen extends StatelessWidget with MembersOnly {
  const MyRequestsScreen({super.key});
  @override
  Widget build(BuildContext context) => IosPage(
        title: 'طلبات الشراء',
        refreshable: true,
        bottomBar: BottomActions(children: [
          FilledButton.icon(
            onPressed: () => open(context, const RequestFlow()),
            icon: const Icon(Symbols.add_rounded),
            label: const Text('طلب جديد'),
          ),
        ]),
        children: [
          Live<List<BuyRequest>>(deps.requests.watchMine(), loading: const SkeletonRows(), builder: (context, reqs) {
            if (reqs.isEmpty) {
              return MessageView(
                icon: Symbols.assignment_rounded,
                title: 'لا توجد لديك طلبات بعد',
                text: 'اكتب ما تحتاجه وسيرسل لك البائعون أسعارهم',
                action: 'اطلب بضاعة',
                onAction: () => open(context, const RequestFlow()),
              );
            }
            return Live<List<Deal>>(deps.deals.watchMine(), loading: const SkeletonRows(), builder: (context, deals) {
              final uid = Me.uid;
              return Section(inset: 66, children: [
                for (final (i, r) in reqs.indexed)
                  Builder(builder: (context) {
                    final offers = deals.where((d) => d.requestId == r.id);
                    final waiting = offers.where((d) => d.turnOf(uid)).length;
                    final c = Catalog.byId(r.materialId);
                    return EnterAnimation(
                      key: ValueKey(r.id),
                      index: i,
                      child: IosTile(
                        key: ValueKey('request-${r.id}'),
                        icon: commodityIcon(c.icon),
                        title: '${tons(r.qty)} ${c.name}',
                        subtitle: '${r.open ? 'مفتوح' : 'مغلق'} · ${count(offers.length, offersN)} · ${ago(r.createdAt)}',
                        badge: waiting,
                        onTap: () => open(context, RequestScreen(id: r.id)),
                      ),
                    );
                  }),
              ]);
            });
          }),
        ],
      );
}

/// For sellers: open buyer requests for the products they sell.
class SellerRequestsScreen extends StatelessWidget with MembersOnly {
  const SellerRequestsScreen({super.key});
  @override
  Widget build(BuildContext context) => IosPage(title: 'طلبات المصانع', refreshable: true, children: [
        Live<List<BuyRequest>>(deps.requests.watchOpen(), loading: const SkeletonRows(), builder: (context, reqs) {
          return Live<List<Deal>>(deps.deals.watchMine(), loading: const SkeletonRows(), builder: (context, deals) {
            final uid = Me.uid;
            final mats = Me.materials;
            final quoted = {for (final d in deals) d.requestId};
            final list = [
              for (final r in reqs)
                if (r.buyerId != uid && (mats.isEmpty || mats.contains(r.materialId))) r
            ];
            if (list.isEmpty) {
              return const MessageView(
                icon: Symbols.campaign_rounded,
                title: 'لا توجد طلبات جديدة الآن',
                text: 'سيصلك تنبيه عندما يطلب مصنع منتجاً تبيعه',
              );
            }
            return Section(
              inset: 66,
              footer: mats.isEmpty ? null : 'طلبات على: ${mats.map(Catalog.nameOf).join('، ')}',
              children: [
                for (final (i, r) in list.indexed)
                  EnterAnimation(
                    key: ValueKey(r.id),
                    index: i,
                    child: IosTile(
                      icon: quoted.contains(r.id) ? Symbols.check_circle_rounded : commodityIcon(Catalog.byId(r.materialId).icon),
                      title: '${r.company}: ${tons(r.qty)} ${Catalog.nameOf(r.materialId)}',
                      subtitle:
                          '${quoted.contains(r.id) ? 'أرسلت عرضاً · ' : ''}يريد ${perTon(r.budget)} · التسليم ${dayLabel(r.deliveryDate)}',
                      onTap: () => open(context, RequestScreen(id: r.id)),
                    ),
                  ),
              ],
            );
          });
        }),
      ]);
}

/// Send an offer: a seller on a buyer request, or a buyer on a seller ad (at their own price).
/// [quote] is the seller's private price on a hidden-price ad.
class OfferFlow extends StatefulWidget with MembersOnly {
  const OfferFlow.onRequest({super.key, required BuyRequest this.request})
      : ad = null,
        quote = null;
  const OfferFlow.onAd({super.key, required Ad this.ad, this.quote}) : request = null;
  final BuyRequest? request;
  final Ad? ad;
  final int? quote;
  @override
  State<OfferFlow> createState() => _OfferFlowState();
}

class _OfferFlowState extends State<OfferFlow> with DraftForm {
  bool _busy = false;
  Ad? get _ad => widget.ad;
  BuyRequest? get _req => widget.request;
  bool get _onAd => _ad != null;
  String get _id => _ad?.id ?? _req!.id;
  String get _materialId => _ad?.materialId ?? _req!.materialId;
  String get _company => _ad?.company ?? _req!.company;
  int get _ref => _onAd ? (widget.quote ?? _ad!.price ?? 20000) : _req!.budget;
  int get _minQty => _onAd ? _ad!.minOrder.clamp(1, _ad!.qty) : 1;
  int get _maxQty => _onAd ? _ad!.qty : Limits.maxTons;

  @override
  String get draftKey => 'offer:$_id';
  @override
  Map<String, dynamic> defaults() => {
        'price': _ref,
        'qty': _onAd ? _minQty : _req!.qty,
        'date': _onAd ? dayMillis(_ad!.deliveryDays.clamp(0, 365)) : _req!.deliveryDate.millisecondsSinceEpoch,
        'note': '',
      };

  DealInput get _input => DealInput(
        buyerId: _onAd ? Me.uid : _req!.buyerId,
        sellerId: _onAd ? _ad!.sellerId : Me.uid,
        buyerCompany: _onAd ? Me.company : _req!.company,
        sellerCompany: _onAd ? _ad!.company : Me.company,
        materialId: _materialId,
        specs: specsText(_ad?.specs ?? _req!.specs),
        price: v['price'] as int,
        qty: v['qty'] as int,
        deliveryDate: _day(v['date']),
        payment: _onAd ? (_ad!.payments.firstOrNull ?? 'cash') : _req!.payment,
        place: _onAd ? Me.area : _req!.area,
        note: (v['note'] as String).trim(),
        requestId: _req?.id,
        adId: _ad?.id,
      );

  Future<void> _next() async {
    final problem = switch (step) {
      1 => Validate.price(v['price'] as int),
      2 => Validate.number(v['qty'] as int, empty: 'من فضلك أدخل الكمية', min: _minQty, max: _maxQty, unit: 'طن'),
      3 => Validate.deliveryDay(_day(v['date'])),
      _ => _input.problem(),
    };
    if (fail(problem)) return;
    if (step < 4) return go(step + 1);
    setState(() => _busy = true);
    String? id;
    final ok = await attempt(context, () async => id = await StartDeal(deps.deals)(_input));
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) return;
    Drafts.clear(draftKey);
    replaceWith(
      context,
      DoneScreen(
        title: 'تم إرسال عرضك',
        text: 'سيصلك تنبيه عندما يرد $_company.',
        primary: 'عرض التفاوض',
        onPrimary: (c) => replaceWith(c, NegotiationScreen(id: id!)),
      ),
    );
    askForNotifications(context);
  }

  @override
  Widget build(BuildContext context) {
    final c = Catalog.byId(_materialId);
    return StepFlow(
      title: _onAd ? 'اعرض سعرك' : 'أرسل عرضك',
      step: step,
      total: 4,
      busy: _busy,
      banner: restoredBanner,
      error: error,
      errorTick: errorTick,
      nextLabel: step == 4 ? 'أرسل العرض' : 'التالي',
      onNext: _next,
      onBack: back,
      child: switch (step) {
        1 => Column(children: [
            Ask(_onAd ? 'بكم تريد شراء الطن؟ *' : 'بكم ستبيع الطن؟ *',
                hint: _onAd
                    ? (widget.quote != null ? 'السعر الذي أرسله لك البائع ${perTon(_ref)}' : 'البائع يطلب ${perTon(_ref)}')
                    : 'المصنع يريد في حدود ${perTon(_ref)}'),
            NumberStepper(
              value: v['price'] as int,
              step: 50,
              min: Limits.minPrice,
              max: Limits.maxPrice,
              unit: 'جنيه للطن',
              quick: const [-500, -100, 100, 500],
              quickRelative: true,
              onChanged: (x) => set('price', x),
            ),
          ]),
        2 => Column(children: [
            Ask(_onAd ? 'كم طناً تريد؟ *' : 'كم طناً ستورد؟ *',
                hint: _onAd
                    ? 'المتاح ${tons(_ad!.qty)}، وأقل كمية للطلب ${tons(_ad!.minOrder)}'
                    : 'المصنع يطلب ${tons(_req!.qty)}'),
            NumberStepper(
              value: v['qty'] as int,
              step: 5,
              min: _minQty,
              max: _maxQty,
              unit: 'طن',
              onChanged: (x) => set('qty', x),
            ),
          ]),
        3 => Column(children: [
            Ask(_onAd ? 'متى تحتاجها؟ *' : 'متى ستسلّم؟ *'),
            DatePick(selected: v['date'] as int?, onSelect: (x) => set('date', x)),
          ]),
        _ => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Ask('راجع عرضك'),
            Panel(
              child: Column(children: [
                InfoRow(commodityIcon(c.icon), 'المنتج', c.name),
                InfoRow(Symbols.sell_rounded, 'السعر', perTon(v['price'] as int)),
                InfoRow(Symbols.inventory_2_rounded, 'الكمية', tons(v['qty'] as int)),
                InfoRow(Symbols.payments_rounded, 'الإجمالي', '${fmt((v['price'] as int) * (v['qty'] as int))} جنيه'),
                InfoRow(Symbols.event_rounded, 'التسليم', dayLabel(_day(v['date']))),
                InfoRow(Symbols.storefront_rounded, _onAd ? 'البائع' : 'المصنع', _company),
              ]),
            ),
            const SizedBox(height: 16),
            TextFormField(
              key: ValueKey('note$restored'),
              initialValue: v['note'] as String,
              textInputAction: TextInputAction.newline,
              maxLines: 3,
              maxLength: Limits.notes,
              decoration: const InputDecoration(labelText: 'ملاحظة (اختياري)'),
              onChanged: (t) => set('note', t),
            ),
          ]),
      },
    );
  }
}

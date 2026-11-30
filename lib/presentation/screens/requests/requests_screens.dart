import 'package:flutter/material.dart';

import 'package:feedtech/domain/deal_rules.dart';
import 'package:feedtech/domain/market_rules.dart';
import 'package:feedtech/models/commodity.dart';
import 'package:feedtech/models/me.dart';
import 'package:feedtech/presentation/screens/ads/ads_screens.dart';
import 'package:feedtech/presentation/screens/deals/deals_screens.dart';
import 'package:feedtech/presentation/screens/home/home_screens.dart';
import 'package:feedtech/presentation/screens/market/market_screens.dart';
import 'package:feedtech/presentation/screens/profile/profile_screens.dart';
import 'package:feedtech/presentation/widgets/feedback.dart';
import 'package:feedtech/presentation/widgets/info_widgets.dart';
import 'package:feedtech/presentation/widgets/pickers.dart';
import 'package:feedtech/presentation/widgets/step_flow.dart';
import 'package:feedtech/services/deal_service.dart';
import 'package:feedtech/services/drafts_service.dart';
import 'package:feedtech/services/firebase_service.dart';
import 'package:feedtech/services/market_service.dart';
import 'package:feedtech/services/queries.dart';
import 'package:feedtech/shared/constants/app_constants.dart';
import 'package:feedtech/shared/constants/app_theme.dart';
import 'package:feedtech/shared/constants/egypt_places.dart';
import 'package:feedtech/shared/utils/formatters.dart';

Want wantOf(Json r) => Want(
      materialId: r['materialId'] as String,
      qty: (r['qty'] as num).toInt(),
      budget: (r['budget'] as num).toInt(),
      origin: r['origin'] as String?,
      packaging: r['packaging'] as String?,
      deliveryDate: r['date'] is int ? DateTime.fromMillisecondsSinceEpoch(r['date'] as int) : timeOf(r['deliveryDate']),
      payment: r['payment'] as String,
      area: (r['area'] ?? '') as String,
      gov: (r['gov'] as String?) ?? govOf(r['area'] as String?),
    );

/// "اطلب بضاعة": product → origin → quantity → specs → packaging → target price → day → place → payment → review.
/// The same answers drive smart matching (sellers whose ads fit).
class RequestFlow extends StatefulWidget {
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
  Json defaults() => {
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

  Future<void> _next() async {
    final problem = switch (_now) {
      'product' => _c == null ? 'اختر المنتج أولاً' : null,
      'packaging' => v['packaging'] == null ? 'اختر طريقة التعبئة والتسليم' : null,
      'place' => (v['area'] as String? ?? '').isEmpty ? 'اختر المكان' : null,
      _ => null,
    };
    if (problem != null) return showProblem(context, problem);
    if (_now == 'product') {
      _avg = await marketAverage(_c!.id);
      if (!mounted) return;
      if (v['budget'] == null) set('budget', _avg ?? 20000);
    }
    if (step < _steps.length) return go(step + 1);
    setState(() => _busy = true);
    (String, int)? r;
    final ok = await attempt(context, () async => r = await publishRequest(v));
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) return;
    Drafts.clear(draftKey);
    final want = wantOf(v);
    Navigator.of(context).pushReplacement(MaterialPageRoute(
      builder: (_) => DoneScreen(
        title: 'تم نشر طلبك',
        text: r!.$2 == 0
            ? 'سيرى بائعو ${_c!.name} طلبك عند دخولهم. سيصلك تنبيه مع كل عرض.'
            : 'أرسلنا طلبك إلى ${count(r!.$2, sellersN)} لـ ${_c!.name}. سيصلك تنبيه مع كل عرض.',
        primary: 'عرض طلبك والعروض',
        onPrimary: (c) => Navigator.of(c).pushReplacement(MaterialPageRoute(builder: (_) => RequestScreen(id: r!.$1))),
        child: MatchesList(want: want),
      ),
    ));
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
      nextLabel: last ? 'انشر الطلب' : 'التالي',
      onNext: _next,
      onBack: back,
      extra: last
          ? TextButton.icon(
              onPressed: () => open(
                  context,
                  Scaffold(
                    appBar: AppBar(title: const Text('البائعون المناسبون')),
                    body: ListView(padding: const EdgeInsets.all(16), children: [MatchesList(want: wantOf(v))]),
                  )),
              icon: const Icon(Icons.auto_awesome),
              label: const Text('اعرض البائعين المناسبين دون نشر'),
            )
          : null,
      child: switch (_now) {
        'product' => Column(children: [
            const Ask('ماذا تحتاج؟', hint: 'اختر المنتج'),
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
                const Opt(null, 'إظهار الكل', sub: 'أقبل أي منشأ', icon: Icons.public),
                for (final o in c.origins) Opt(o, o),
              ],
              selected: v['origin'] as String?,
              onSelect: (o) => set('origin', o),
            ),
          ]),
        'qty' => Column(children: [
            Ask('كم طناً تحتاج من ${c!.name}؟'),
            NumberStepper(
              value: v['qty'] as int,
              step: 5,
              min: 1,
              unit: 'طن',
              quick: const [10, 25, 50, 100],
              onChanged: (x) => set('qty', x),
            ),
          ]),
        'specs' => Column(children: [
            const Ask('المواصفات المطلوبة', hint: 'اكتب ما تحتاجه بكلماتك، أو اتركها فارغة'),
            TextFormField(
              key: ValueKey('specs$restored'),
              initialValue: v['specs'] as String,
              maxLines: 4,
              style: tt(context).titleSmall,
              decoration: InputDecoration(hintText: specsExample(c)),
              onChanged: (t) => set('specs', t),
            ),
          ]),
        'packaging' => Column(children: [
            const Ask('التعبئة والتسليم'),
            Options<String>(
              items: [for (final p in packagings.entries) Opt(p.key, p.value.label, sub: p.value.sub, icon: p.value.icon)],
              selected: v['packaging'] as String?,
              onSelect: (p) => set('packaging', p),
            ),
          ]),
        'budget' => Column(children: [
            Ask('بكم تريد شراء الطن؟',
                hint: _avg == null ? 'السعر الذي تستهدفه للطن' : 'متوسط سعر ${c!.name} اليوم ${perTon(_avg!)}'),
            NumberStepper(
              value: (v['budget'] ?? 20000) as int,
              step: 50,
              min: 100,
              unit: 'جنيه للطن',
              quick: const [-500, -100, 100, 500],
              quickRelative: true,
              onChanged: (x) => set('budget', x),
            ),
          ]),
        'date' => Column(children: [
            const Ask('متى تحتاجها؟'),
            DatePick(selected: v['date'] as int?, onSelect: (d) => set('date', d)),
          ]),
        'place' => Column(children: [
            const Ask('أين مكانك؟', hint: 'مكان المصنع أو التسليم. نرتب به البائعين الأقرب لك'),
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
            const Ask('كيف ستدفع؟'),
            Options<String>(
              items: [for (final p in payments.entries) Opt(p.key, p.value, icon: paymentIcons[p.key])],
              selected: v['payment'] as String?,
              onSelect: (p) => set('payment', p),
            ),
          ]),
        _ => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Ask('راجع طلبك'),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(children: [
                  InfoRow(commodityIcon(c!.icon), 'المنتج', '${tons(v['qty'] as int)} ${c.name}'),
                  InfoRow(Icons.public, 'المنشأ', (v['origin'] ?? 'أي منشأ') as String),
                  if ((v['specs'] as String).trim().isNotEmpty)
                    InfoRow(Icons.science_outlined, 'المواصفات', (v['specs'] as String).trim()),
                  InfoRow(Icons.local_shipping_outlined, 'التعبئة والتسليم', packagingLabel(v['packaging'])),
                  InfoRow(Icons.sell_outlined, 'السعر المستهدف', perTon(v['budget'] as int)),
                  InfoRow(Icons.event, 'التسليم', dayLabel(DateTime.fromMillisecondsSinceEpoch(v['date'] as int))),
                  InfoRow(Icons.place_outlined, 'المكان', placeLabel(v['area'] as String?, v['gov'] as String?)),
                  InfoRow(paymentIcons[v['payment']]!, 'الدفع', payments[v['payment']]!),
                ]),
              ),
            ),
            const SizedBox(height: 16),
            TextFormField(
              key: ValueKey('notes$restored'),
              initialValue: v['notes'] as String,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'ملاحظات للبائعين (اختياري)'),
              onChanged: (t) => set('notes', t),
            ),
          ]),
      },
    );
  }
}

class _RequestSummary extends StatelessWidget {
  const _RequestSummary(this.r);
  final Json r;
  @override
  Widget build(BuildContext context) {
    final c = Catalog.byId(r['materialId'] as String);
    final specs = specsText(r['specs']);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${tons(r['qty'] as num)} ${c.name}', style: tt(context).headlineSmall),
          CompanyName(r['buyerId'] as String?, '${r['company']} · ${ago(timeOf(r['createdAt']))}',
              style: tt(context).bodySmall),
          if (r['open'] != true) ...[
            const SizedBox(height: 6),
            const Pill('هذا الطلب مغلق', icon: Icons.lock_outline, color: C.muted, bg: C.surface),
          ],
          const Divider(height: 20),
          InfoRow(Icons.public, 'المنشأ', (r['origin'] ?? 'أي منشأ') as String),
          if (specs.isNotEmpty) InfoRow(Icons.science_outlined, 'المواصفات', specs),
          if (r['packaging'] != null)
            InfoRow(Icons.local_shipping_outlined, 'التعبئة والتسليم', packagingLabel(r['packaging'])),
          InfoRow(Icons.sell_outlined, 'السعر المستهدف', perTon(r['budget'] as num)),
          InfoRow(Icons.event, 'التسليم', dayLabel(timeOf(r['deliveryDate']))),
          InfoRow(Icons.place_outlined, 'مكان التسليم', placeLabel(r['area'] as String?, r['gov'] as String?)),
          InfoRow(paymentIcons[r['payment']] ?? Icons.payments, 'الدفع', payments[r['payment']] ?? ''),
          if ((r['notes'] ?? '').toString().isNotEmpty) InfoRow(Icons.notes, 'ملاحظات', r['notes'] as String),
        ]),
      ),
    );
  }
}

/// A buyer request. The buyer compares offers and answers them; a seller sends or follows their offer.
class RequestScreen extends StatelessWidget {
  const RequestScreen({super.key, required this.id});
  final String id;
  @override
  Widget build(BuildContext context) => LiveDoc(db.doc('requests/$id'), builder: (context, doc) {
        final r = doc.data()!;
        final mine = r['buyerId'] == myUid;
        return Scaffold(
          appBar: AppBar(title: Text(mine ? 'طلبك' : 'طلب ${r['company']}')),
          body: Live(myNegotiations, builder: (context, negos) {
            final offers = negos.where((n) => n.data()['requestId'] == id).toList()
              ..sort((a, b) => (a.data()['price'] as num).compareTo(b.data()['price'] as num));
            return ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 32), children: [
              _RequestSummary(r),
              const SizedBox(height: 20),
              if (mine) ...[
                SectionTitle('العروض التي وصلتك (${offers.length})', sub: 'مرتبة من الأرخص إلى الأغلى'),
                if (offers.isEmpty)
                  const MessageView(
                      icon: Icons.hourglass_empty,
                      title: 'لا توجد عروض بعد',
                      text: 'أرسلنا طلبك للبائعين. سيصلك تنبيه عندما يرسل أحدهم سعراً.')
                else
                  for (final (i, o) in offers.indexed) _OfferCard(doc: o, budget: (r['budget'] as num).toInt(), cheapest: i == 0),
                const SizedBox(height: 24),
                MatchesList(want: wantOf(r)),
                if (r['open'] == true) ...[
                  const SizedBox(height: 16),
                  TextButton.icon(
                    onPressed: () async {
                      if (!await confirm(context, 'هل تريد إغلاق الطلب؟ لن يتمكن البائعون من إرسال عروض جديدة عليه.')) return;
                      if (context.mounted && await attempt(context, () => doc.reference.update({'open': false})) && context.mounted) {
                        showDone(context, 'تم إغلاق الطلب');
                      }
                    },
                    icon: const Icon(Icons.lock_outline),
                    label: const Text('أغلق الطلب (وجدت ما أحتاجه)'),
                  ),
                ],
              ] else ...[
                if (offers.isNotEmpty) ...[
                  const SectionTitle('عرضك'),
                  _OfferCard(doc: offers.first, budget: (r['budget'] as num).toInt()),
                ] else if (r['open'] == true)
                  FilledButton.icon(
                    onPressed: () => open(context, OfferFlow.onRequest(id: id, request: r)),
                    icon: const Icon(Icons.price_change_outlined),
                    label: const Text('أرسل عرضك'),
                  ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () => open(context, ProfileScreen(uid: r['buyerId'] as String)),
                  icon: const Icon(Icons.factory_outlined),
                  label: const Text('عرض صفحة المصنع'),
                ),
              ],
            ]);
          }),
        );
      });
}

/// One offer, with the price difference from the budget and the answer buttons right on it.
class _OfferCard extends StatelessWidget {
  const _OfferCard({required this.doc, required this.budget, this.cheapest = false});
  final QDoc doc;
  final int budget;
  final bool cheapest;
  @override
  Widget build(BuildContext context) {
    final n = doc.data();
    final price = (n['price'] as num).toInt();
    final over = price - budget;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => open(context, NegotiationScreen(id: doc.id)),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Expanded(child: Text(otherCompany(n), style: tt(context).titleMedium)),
                if (cheapest) const Pill('أرخص عرض', icon: Icons.star),
              ]),
              PriceText(price),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Pill(budgetDiff(over), color: over > 0 ? C.red : C.green, bg: over > 0 ? C.redBg : C.greenBg),
              ),
              const SizedBox(height: 6),
              Text('${tons(n['qty'] as num)} · التسليم ${dayLabel(timeOf(n['deliveryDate']))}', style: tt(context).bodyMedium),
              Text('الإجمالي: ${fmt((n['qty'] as num) * price)} جنيه', style: tt(context).bodyMedium),
              const SizedBox(height: 8),
              StatusLine(n),
              if (n['status'] == 'agreed' && n['orderId'] == null && n['buyerId'] == myUid) ...[
                const SizedBox(height: 10),
                FilledButton.icon(
                  onPressed: () => open(context, OrderFormScreen(nego: doc)),
                  icon: const Icon(Icons.receipt_long),
                  label: const Text('أكمل الطلبية'),
                ),
              ],
              if (myTurn(n)) ...[
                const SizedBox(height: 10),
                FilledButton.icon(
                  onPressed: () => acceptFlow(context, doc),
                  icon: const Icon(Icons.check),
                  label: const Text('اقبل العرض'),
                ),
                const SizedBox(height: 8),
                Row(children: [
                  Expanded(
                    child: OutlinedButton(onPressed: () => counterFlow(context, doc), child: const Text('سعر آخر')),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextButton(
                      onPressed: () async {
                        if (await confirm(context, 'هل ترفض عرض ${otherCompany(n)}؟') && context.mounted) {
                          if (await attempt(context, () => negotiate(doc, DealAction.decline)) && context.mounted) {
                            showDone(context, 'تم رفض العرض');
                          }
                        }
                      },
                      child: const Text('ارفض'),
                    ),
                  ),
                ]),
              ],
            ]),
          ),
        ),
      ),
    );
  }
}

class MyRequestsScreen extends StatelessWidget {
  const MyRequestsScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('طلبات الشراء')),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => open(context, const RequestFlow()),
          icon: const Icon(Icons.add),
          label: const Text('طلب جديد'),
        ),
        body: Live(myRequestsQuery, builder: (context, reqs) {
          if (reqs.isEmpty) {
            return MessageView(
              icon: Icons.assignment_outlined,
              title: 'لا توجد لديك طلبات بعد',
              text: 'اكتب ما تحتاجه وسيرسل لك البائعون أسعارهم',
              action: 'اطلب بضاعة',
              onAction: () => open(context, const RequestFlow()),
            );
          }
          return Live(myNegotiations, builder: (context, negos) => ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                children: [
                  for (final r in newest(reqs))
                    Builder(builder: (context) {
                      final offers = negos.where((n) => n.data()['requestId'] == r.id);
                      final waiting = offers.where((n) => myTurn(n.data())).length;
                      final c = Catalog.byId(r.data()['materialId'] as String);
                      return ActionRow(
                        icon: commodityIcon(c.icon),
                        title: '${tons(r.data()['qty'] as num)} ${c.name}',
                        sub: '${r.data()['open'] == true ? 'مفتوح' : 'مغلق'} · ${count(offers.length, offersN)} · ${ago(timeOf(r.data()['createdAt']))}',
                        badge: waiting,
                        onTap: () => open(context, RequestScreen(id: r.id)),
                      );
                    }),
                ],
              ));
        }),
      );
}

/// For sellers: open buyer requests for the products they sell.
class SellerRequestsScreen extends StatelessWidget {
  const SellerRequestsScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('طلبات المصانع')),
        body: Live(openRequests, builder: (context, reqs) => Live(myNegotiations, builder: (context, negos) {
              final mats = Me.materials;
              final quoted = {for (final n in negos) n.data()['requestId']};
              final list = newest(reqs.where((r) =>
                  r.data()['buyerId'] != myUid && (mats.isEmpty || mats.contains(r.data()['materialId']))));
              if (list.isEmpty) {
                return const MessageView(
                  icon: Icons.campaign_outlined,
                  title: 'لا توجد طلبات جديدة الآن',
                  text: 'سيصلك تنبيه عندما يطلب مصنع منتجاً تبيعه',
                );
              }
              return ListView(padding: const EdgeInsets.all(16), children: [
                if (mats.isNotEmpty)
                  Text('طلبات على: ${mats.map((m) => Catalog.byId(m).name).join('، ')}', style: tt(context).bodyMedium),
                const SizedBox(height: 8),
                for (final r in list)
                  ActionRow(
                    icon: quoted.contains(r.id) ? Icons.check_circle : commodityIcon(Catalog.byId(r.data()['materialId'] as String).icon),
                    title: '${r.data()['company']}: ${tons(r.data()['qty'] as num)} ${Catalog.byId(r.data()['materialId'] as String).name}',
                    sub: '${quoted.contains(r.id) ? 'أرسلت عرضاً. · ' : ''}يريد ${perTon(r.data()['budget'] as num)} · التسليم ${dayLabel(timeOf(r.data()['deliveryDate']))}',
                    onTap: () => open(context, RequestScreen(id: r.id)),
                  ),
              ]);
            })),
      );
}

/// Send an offer: a seller on a buyer request, or a buyer on a seller ad (at their own price).
/// [quote] is the seller's private price on a hidden-price ad.
class OfferFlow extends StatefulWidget {
  const OfferFlow.onRequest({super.key, required this.id, required Json request})
      : data = request,
        onAd = false,
        quote = null;
  const OfferFlow.onAd({super.key, required this.id, required Json ad, this.quote})
      : data = ad,
        onAd = true;
  final String id;
  final Json data;
  final bool onAd;
  final int? quote;
  @override
  State<OfferFlow> createState() => _OfferFlowState();
}

class _OfferFlowState extends State<OfferFlow> with DraftForm {
  bool _busy = false;
  Json get d => widget.data;
  int get _ref => widget.onAd ? (widget.quote ?? priceOf(d) ?? 20000) : (d['budget'] as num).toInt();
  @override
  String get draftKey => 'offer:${widget.id}';
  @override
  Json defaults() => {
        'price': _ref,
        'qty': ((widget.onAd ? d['minOrder'] : d['qty']) as num).toInt(),
        'date': widget.onAd ? dayMillis((d['deliveryDays'] ?? 1) as int) : timeOf(d['deliveryDate']).millisecondsSinceEpoch,
        'note': '',
      };

  Future<void> _next() async {
    if (step < 4) return go(step + 1);
    setState(() => _busy = true);
    String? nid;
    final ok = await attempt(context, () async {
      nid = await startNegotiation(
        buyerId: widget.onAd ? myUid : d['buyerId'] as String,
        sellerId: widget.onAd ? d['sellerId'] as String : myUid,
        buyerCompany: widget.onAd ? Me.company : d['company'] as String,
        sellerCompany: widget.onAd ? d['company'] as String : Me.company,
        materialId: d['materialId'] as String,
        specs: specsText(d['specs']),
        price: v['price'] as int,
        qty: v['qty'] as int,
        dateMs: v['date'] as int,
        payment: widget.onAd ? ((d['payments'] as List).firstOrNull ?? 'cash') as String : d['payment'] as String,
        place: widget.onAd ? Me.area : d['area'] as String,
        note: v['note'] as String,
        requestId: widget.onAd ? null : widget.id,
        adId: widget.onAd ? widget.id : null,
      );
    });
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) return;
    Drafts.clear(draftKey);
    Navigator.of(context).pushReplacement(MaterialPageRoute(
      builder: (_) => DoneScreen(
        title: 'تم إرسال عرضك',
        text: 'سيصلك تنبيه عندما يرد ${d['company']}.',
        primary: 'عرض التفاوض',
        onPrimary: (c) => Navigator.of(c).pushReplacement(MaterialPageRoute(builder: (_) => NegotiationScreen(id: nid!))),
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final c = Catalog.byId(d['materialId'] as String);
    return StepFlow(
      title: widget.onAd ? 'اعرض سعرك' : 'أرسل عرضك',
      step: step,
      total: 4,
      busy: _busy,
      banner: restoredBanner,
      nextLabel: step == 4 ? 'أرسل العرض' : 'التالي',
      onNext: _next,
      onBack: back,
      child: switch (step) {
        1 => Column(children: [
            Ask(widget.onAd ? 'بكم تريد شراء الطن؟' : 'بكم ستبيع الطن؟',
                hint: widget.onAd
                    ? (widget.quote != null ? 'السعر الذي أرسله لك البائع ${perTon(_ref)}' : 'البائع يطلب ${perTon(_ref)}')
                    : 'المصنع يريد في حدود ${perTon(_ref)}'),
            NumberStepper(
              value: v['price'] as int,
              step: 50,
              min: 100,
              unit: 'جنيه للطن',
              quick: const [-500, -100, 100, 500],
              quickRelative: true,
              onChanged: (x) => set('price', x),
            ),
          ]),
        2 => Column(children: [
            Ask(widget.onAd ? 'كم طناً تريد؟' : 'كم طناً ستورد؟',
                hint: widget.onAd
                    ? 'المتاح ${tons(d['qty'] as num)}، وأقل كمية للطلب ${tons(d['minOrder'] as num)}'
                    : 'المصنع يطلب ${tons(d['qty'] as num)}'),
            NumberStepper(
              value: v['qty'] as int,
              step: 5,
              min: widget.onAd ? (d['minOrder'] as num).toInt() : 1,
              max: widget.onAd ? (d['qty'] as num).toInt() : 100000,
              unit: 'طن',
              onChanged: (x) => set('qty', x),
            ),
          ]),
        3 => Column(children: [
            Ask(widget.onAd ? 'متى تحتاجها؟' : 'متى ستسلّم؟'),
            DatePick(selected: v['date'] as int?, onSelect: (x) => set('date', x)),
          ]),
        _ => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Ask('راجع عرضك'),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(children: [
                  InfoRow(commodityIcon(c.icon), 'المنتج', c.name),
                  InfoRow(Icons.sell_outlined, 'السعر', perTon(v['price'] as int)),
                  InfoRow(Icons.inventory_2_outlined, 'الكمية', tons(v['qty'] as int)),
                  InfoRow(Icons.payments_outlined, 'الإجمالي', '${fmt((v['price'] as int) * (v['qty'] as int))} جنيه'),
                  InfoRow(Icons.event, 'التسليم', dayLabel(DateTime.fromMillisecondsSinceEpoch(v['date'] as int))),
                  InfoRow(Icons.storefront, widget.onAd ? 'البائع' : 'المصنع', d['company'] as String),
                ]),
              ),
            ),
            const SizedBox(height: 16),
            TextFormField(
              key: ValueKey('note$restored'),
              initialValue: v['note'] as String,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'ملاحظة (اختياري)'),
              onChanged: (t) => set('note', t),
            ),
          ]),
      },
    );
  }
}

import 'package:flutter/material.dart';

import 'package:feedtech/domain/market_rules.dart';
import 'package:feedtech/models/commodity.dart';
import 'package:feedtech/models/me.dart';
import 'package:feedtech/presentation/screens/home/home_screens.dart';
import 'package:feedtech/presentation/screens/market/market_screens.dart';
import 'package:feedtech/presentation/widgets/feedback.dart';
import 'package:feedtech/presentation/widgets/info_widgets.dart';
import 'package:feedtech/presentation/widgets/photos.dart';
import 'package:feedtech/presentation/widgets/pickers.dart';
import 'package:feedtech/presentation/widgets/step_flow.dart';
import 'package:feedtech/services/drafts_service.dart';
import 'package:feedtech/services/firebase_service.dart';
import 'package:feedtech/services/market_service.dart';
import 'package:feedtech/services/queries.dart';
import 'package:feedtech/shared/constants/app_constants.dart';
import 'package:feedtech/shared/constants/app_theme.dart';
import 'package:feedtech/shared/constants/egypt_places.dart';
import 'package:feedtech/shared/utils/formatters.dart';

/// Today's average price of a product from live ads (used to pre-fill price steppers).
Future<int?> marketAverage(String materialId) async {
  final q = await liveAdsQuery.get();
  return statsByProduct([for (final a in q.docs) a.data()], DateTime.now())[materialId]?.avg;
}

/// An example for the free-text specifications, by product family.
String specsExample(Commodity? c) => switch (c?.icon) {
      'corn' => 'مثال: رطوبة 14% كحد أقصى، نسبة كسر قليلة، خالية من الحشرات',
      'meal' || 'soy' => 'مثال: بروتين 46%، رطوبة 12%، ألياف 5%',
      'wheat' => 'مثال: بروتين 11.5%، رطوبة 12%، نظيف من الشوائب',
      'oil' => 'مثال: حموضة أقل من 0.1%، لون فاتح، التسليم في تنكات',
      _ => 'مثال: الرطوبة، البروتين، النظافة، طريقة التحميل',
    };

/// "اعرض بضاعتك" (or editing an ad): product → origin → specs → quantity → minimum order → price →
/// packaging and payment → place → review with photos. Publishing starts the ad's 24 hours.
class AdFlow extends StatefulWidget {
  const AdFlow({super.key, this.edit});
  final Doc? edit;
  @override
  State<AdFlow> createState() => _AdFlowState();
}

class _AdFlowState extends State<AdFlow> with DraftForm {
  bool _busy = false;
  int? _avg;
  Json? get _e => widget.edit?.data();
  @override
  String get draftKey => widget.edit == null ? 'ad' : 'ad:${widget.edit!.id}';
  @override
  Json defaults() => {
        'materialId': _e?['materialId'],
        'origin': _e?['origin'],
        'specs': specsText(_e?['specs']),
        'qty': ((_e?['qty'] ?? 100) as num).toInt(),
        'minOrder': ((_e?['minOrder'] ?? 10) as num).toInt(),
        'price': (_e?['price'] as num?)?.toInt(),
        'hidePrice': _e?['hidePrice'] == true,
        'packaging': _e?['packaging'] ?? 'bulk',
        'deliveryDays': ((_e?['deliveryDays'] ?? 1) as num).toInt(),
        'area': _e?['area'] ?? Me.area,
        'gov': _e?['gov'] ?? Me.gov,
        'payments': List<String>.from((_e?['payments'] ?? const ['cash']) as List),
        'photos': List<String>.from((_e?['photos'] ?? const []) as List),
        'notes': _e?['notes'] ?? '',
      };

  Commodity? get _c => v['materialId'] == null ? null : Catalog.byId(v['materialId'] as String);
  List<String> get _steps => [
        'product',
        if ((_c?.origins.length ?? 2) > 1) 'origin',
        'specs',
        'qty',
        'minOrder',
        'price',
        'terms',
        'place',
        'review',
      ];
  String get _now => _steps[(step - 1).clamp(0, _steps.length - 1)];

  Future<void> _next() async {
    final problem = switch (_now) {
      'product' => _c == null ? 'اختر المنتج أولاً' : null,
      'origin' => v['origin'] == null ? 'اختر المنشأ أو النوع' : null,
      'minOrder' => (v['minOrder'] as int) > (v['qty'] as int) ? 'أقل كمية للطلب يجب ألا تزيد عن الكمية المتاحة' : null,
      'terms' => (v['payments'] as List).isEmpty ? 'اختر طريقة دفع واحدة على الأقل' : null,
      'place' => (v['area'] as String? ?? '').isEmpty ? 'اختر مكان البضاعة' : null,
      _ => null,
    };
    if (problem != null) return showProblem(context, problem);
    if (_now == 'product') {
      _avg = await marketAverage(_c!.id);
      if (!mounted) return;
      if (v['price'] == null) set('price', _avg ?? 20000);
    }
    if (step < _steps.length) return go(step + 1);
    setState(() => _busy = true);
    String? id;
    final ok = await attempt(context, () async => id = await publishAd(v, editId: widget.edit?.id));
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) return;
    Drafts.clear(draftKey);
    if (widget.edit != null) {
      showDone(context, 'تم حفظ التعديلات، والإعلان ظاهر 24 ساعة');
      return Navigator.pop(context);
    }
    Navigator.of(context).pushReplacement(MaterialPageRoute(
      builder: (_) => DoneScreen(
        title: 'تم نشر إعلانك',
        text: 'يظهر إعلانك في السوق 24 ساعة. جدّده أو حدّث سعره من "إعلاناتي" ليبقى ظاهراً.',
        primary: 'عرض إعلانك',
        onPrimary: (c) => Navigator.of(c).pushReplacement(MaterialPageRoute(builder: (_) => AdScreen(id: id!))),
      ),
    ));
  }

  /// Hiding the price is allowed, after a friendly word on why showing it works better.
  Future<void> _toggleHide() async {
    if (v['hidePrice'] == true) {
      if (v['price'] == null) set('price', _avg ?? 20000);
      return set('hidePrice', false);
    }
    final hide = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('هل تريد إخفاء السعر؟'),
        content: const Text('الإعلانات التي تُظهر السعر تجذب المشترين أكثر وتمنحهم ثقة أكبر، '
            'وتدخل في متوسط أسعار اليوم. ننصحك بإظهار السعر.\n\n'
            'إذا أخفيته، يظهر إعلانك بعبارة "السعر عند الطلب" وترد على كل مشترٍ بسعره.'),
        actionsOverflowDirection: VerticalDirection.up,
        actions: [
          OutlinedButton(onPressed: () => Navigator.pop(c, true), child: const Text('أخفِ السعر')),
          FilledButton(onPressed: () => Navigator.pop(c, false), child: const Text('أظهر السعر')),
        ],
      ),
    );
    if (hide == true) set('hidePrice', true);
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    final last = step == _steps.length;
    return StepFlow(
      title: widget.edit == null ? 'اعرض بضاعتك' : 'تعديل الإعلان',
      step: step,
      total: _steps.length,
      busy: _busy,
      banner: restoredBanner,
      nextLabel: last ? (widget.edit == null ? 'انشر الإعلان' : 'احفظ التعديلات') : 'التالي',
      onNext: _next,
      onBack: back,
      child: switch (_now) {
        'product' => Column(children: [
            const Ask('ماذا تبيع؟', hint: 'اختر المنتج'),
            ProductGrid(
              selected: v['materialId'] as String?,
              onSelect: (id) {
                final p = Catalog.byId(id);
                set('materialId', id);
                set('origin', p.origins.length == 1 ? p.origins.first : null);
                set('price', null);
              },
            ),
          ]),
        'origin' => Column(children: [
            Ask('ما منشأ ${c!.name}؟', hint: 'اختر المنشأ أو النوع الفعلي لبضاعتك'),
            Options<String>(
              items: [for (final o in c.origins) Opt(o, o)],
              selected: v['origin'] as String?,
              onSelect: (o) => set('origin', o),
            ),
          ]),
        'specs' => Column(children: [
            const Ask('المواصفات (اختياري)', hint: 'اكتب مواصفات بضاعتك بكلماتك'),
            TextFormField(
              key: ValueKey('specs$restored'),
              initialValue: v['specs'] as String,
              maxLines: 4,
              style: tt(context).titleSmall,
              decoration: InputDecoration(hintText: specsExample(c)),
              onChanged: (t) => set('specs', t),
            ),
          ]),
        'qty' => Column(children: [
            const Ask('كم طناً متاحاً للبيع؟'),
            NumberStepper(
              value: v['qty'] as int,
              step: 25,
              min: 1,
              unit: 'طن',
              quick: const [50, 100, 200, 500],
              onChanged: (x) => set('qty', x),
            ),
          ]),
        'minOrder' => Column(children: [
            const Ask('ما أقل كمية تبيعها في الطلب الواحد؟'),
            NumberStepper(
              value: v['minOrder'] as int,
              step: 5,
              min: 1,
              unit: 'طن',
              quick: const [5, 10, 25, 50],
              onChanged: (x) => set('minOrder', x),
            ),
          ]),
        'price' => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Ask('كم سعر الطن؟',
                hint: _avg == null ? 'السعر بالجنيه للطن' : 'متوسط سعر ${c!.name} في السوق اليوم ${perTon(_avg!)}'),
            if (v['hidePrice'] != true)
              NumberStepper(
                value: (v['price'] ?? 20000) as int,
                step: 50,
                min: 100,
                unit: 'جنيه للطن',
                quick: const [-500, -100, 100, 500],
                quickRelative: true,
                onChanged: (x) => set('price', x),
              )
            else
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: C.goldBg, borderRadius: BorderRadius.circular(16)),
                child: Text('سيظهر إعلانك بعبارة "السعر عند الطلب". عندما يطلب مشترٍ السعر يصلك تنبيه، '
                    'وترسل له سعره فلا يراه غيره.', style: tt(context).bodyMedium?.copyWith(color: C.goldInk)),
              ),
            const SizedBox(height: 16),
            OptionTile(
              multi: true,
              icon: Icons.visibility_off_outlined,
              label: 'إخفاء السعر',
              sub: 'يظهر "السعر عند الطلب" بدلاً من السعر',
              selected: v['hidePrice'] == true,
              onTap: _toggleHide,
            ),
          ]),
        'terms' => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Ask('التعبئة والتسليم والدفع'),
            Options<String>(
              items: [for (final p in packagings.entries) Opt(p.key, p.value.label, sub: p.value.sub, icon: p.value.icon)],
              selected: v['packaging'] as String?,
              onSelect: (p) => set('packaging', p),
            ),
            if (v['packaging'] == 'delivered') ...[
              Text('خلال كم يوم تصل البضاعة؟', style: tt(context).titleMedium),
              const SizedBox(height: 8),
              ChipPick<int>(
                items: const [Opt(0, 'نفس اليوم'), Opt(1, 'يوم'), Opt(3, '3 أيام'), Opt(7, 'أسبوع')],
                selected: v['deliveryDays'] as int,
                onSelect: (x) => set('deliveryDays', x),
              ),
              const SizedBox(height: 16),
            ],
            Text('طرق الدفع التي تقبلها (واحدة أو أكثر)', style: tt(context).titleMedium),
            const SizedBox(height: 8),
            for (final p in payments.entries)
              OptionTile(
                multi: true,
                label: p.value,
                icon: paymentIcons[p.key],
                selected: (v['payments'] as List).contains(p.key),
                onTap: () {
                  final l = List<String>.from(v['payments'] as List);
                  l.contains(p.key) ? l.remove(p.key) : l.add(p.key);
                  set('payments', l);
                },
              ),
          ]),
        'place' => Column(children: [
            const Ask('أين البضاعة؟', hint: 'المكان الذي تخرج منه البضاعة أو يستلم منه المشتري'),
            PlaceTile(
              city: v['area'] as String?,
              gov: v['gov'] as String?,
              hint: 'مكان البضاعة',
              onPick: (g, city) {
                set('gov', g);
                set('area', city);
              },
            ),
          ]),
        _ => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Ask('راجع إعلانك', hint: 'يمكنك إضافة صور للبضاعة (اختياري)'),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(children: [
                  InfoRow(commodityIcon(c!.icon), 'المنتج', '${c.name}${v['origin'] == null ? '' : ' · ${v['origin']}'}'),
                  if ((v['specs'] as String).trim().isNotEmpty)
                    InfoRow(Icons.science_outlined, 'المواصفات', (v['specs'] as String).trim()),
                  InfoRow(Icons.sell_outlined, 'السعر',
                      v['hidePrice'] == true ? 'السعر عند الطلب' : perTon(v['price'] as int)),
                  InfoRow(Icons.inventory_2_outlined, 'الكمية',
                      '${tons(v['qty'] as int)} · أقل طلب ${tons(v['minOrder'] as int)}'),
                  InfoRow(Icons.local_shipping_outlined, 'التعبئة والتسليم', packagingLabel(v['packaging'])),
                  InfoRow(Icons.place_outlined, 'المكان', placeLabel(v['area'] as String?, v['gov'] as String?)),
                ]),
              ),
            ),
            const SizedBox(height: 16),
            Text('صور البضاعة', style: tt(context).titleMedium),
            const SizedBox(height: 8),
            Wrap(spacing: 10, runSpacing: 10, children: [
              for (final p in v['photos'] as List)
                Stack(children: [
                  PhotoBox(p as String, size: 100),
                  PositionedDirectional(
                    top: 0,
                    end: 0,
                    child: IconButton.filled(
                      tooltip: 'احذف الصورة',
                      style: IconButton.styleFrom(backgroundColor: C.red),
                      icon: const Icon(Icons.close),
                      onPressed: () => set('photos', List<String>.from(v['photos'] as List)..remove(p)),
                    ),
                  ),
                ]),
              if ((v['photos'] as List).length < 4)
                InkWell(
                  onTap: () async {
                    final id = await addPhoto(context);
                    if (id != null) set('photos', [...v['photos'] as List, id]);
                  },
                  child: const PhotoBox(null, size: 100, icon: Icons.add_a_photo_outlined, label: 'أضف صورة'),
                ),
            ]),
            const SizedBox(height: 16),
            TextFormField(
              key: ValueKey('notes$restored'),
              initialValue: v['notes'] as String,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'ملاحظات (اختياري)'),
              onChanged: (t) => set('notes', t),
            ),
          ]),
      },
    );
  }
}

/// Change (or confirm) an ad's price and quantity; this also renews the ad for 24 hours.
Future<void> updatePriceSheet(BuildContext context, Doc ad) async {
  final a = ad.data()!;
  var price = priceOf(a) ?? 20000, qty = (a['qty'] as num).toInt();
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (c) => StatefulBuilder(
      builder: (c, setSheet) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(c).size.height * 0.9),
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), shrinkWrap: true, children: [
            Text('سعر ${Catalog.byId(a['materialId'] as String).name} اليوم', style: tt(c).headlineSmall),
            Text('الحفظ يجدد الإعلان 24 ساعة، حتى لو لم يتغير السعر.', style: tt(c).bodySmall),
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
            const SizedBox(height: 16),
            Text('الكمية المتاحة', style: tt(c).titleMedium),
            NumberStepper(value: qty, step: 25, min: 1, unit: 'طن', onChanged: (x) => setSheet(() => qty = x)),
            const SizedBox(height: 16),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('احفظ وجدد الإعلان')),
          ]),
        ),
      ),
    ),
  );
  if (saved != true || !context.mounted) return;
  if (await attempt(context, () => refreshAd(ad, price: price, qty: qty)) && context.mounted) {
    showDone(context, 'تم تحديث السعر، والإعلان ظاهر 24 ساعة');
  }
}

/// One tap: the ad shows again for 24 hours at the same price.
Future<void> renewAd(BuildContext context, Doc ad) async {
  if (await attempt(context, () => refreshAd(ad)) && context.mounted) {
    showDone(context, 'تم تجديد الإعلان. يظهر في السوق 24 ساعة');
  }
}

/// "إعلاناتي": every ad with its status (active / expired) and one-tap actions,
/// plus price requests waiting for an answer.
class MyAdsTab extends StatelessWidget {
  const MyAdsTab({super.key});
  @override
  Widget build(BuildContext context) => Live(myAdsQuery, builder: (context, ads) {
        return Live(myPriceRequests, loading: const SizedBox(), builder: (context, reqs) {
          final waiting = newest(reqs.where((r) => waitingForMyPrice(r.data())), 'askedAt');
          final now = DateTime.now();
          // Active ads first (soonest to expire on top), then expired ones.
          final list = ads.toList()
            ..sort((a, b) {
              final la = isLive(a.data(), now), lb = isLive(b.data(), now);
              if (la != lb) return la ? -1 : 1;
              return expiryOf(a.data()).compareTo(expiryOf(b.data())) * (la ? 1 : -1);
            });
          return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
            FilledButton.icon(
              onPressed: () => open(context, const AdFlow()),
              icon: const Icon(Icons.add),
              label: const Text('إعلان جديد'),
            ),
            const SizedBox(height: 12),
            if (waiting.isNotEmpty) ...[
              SectionTitle('طلبات سعر بانتظار ردك (${waiting.length})'),
              for (final r in waiting)
                ActionRow(
                  icon: Icons.request_quote_outlined,
                  title: r.data()['buyerCompany'] as String,
                  sub: 'يطلب سعر ${Catalog.byId(r.data()['materialId'] as String).name} · ${ago(timeOf(r.data()['askedAt']))}',
                  badge: 1,
                  onTap: () => open(context, PriceRequestScreen(id: r.id)),
                ),
              const SizedBox(height: 8),
            ],
            if (list.isEmpty)
              MessageView(
                icon: Icons.sell_outlined,
                title: 'لا توجد لديك إعلانات بعد',
                text: 'اعرض بضاعتك وسعرك وسيراه المشترون في السوق',
                action: 'اعرض بضاعتك',
                onAction: () => open(context, const AdFlow()),
              )
            else ...[
              Text('يظهر الإعلان في السوق 24 ساعة. جدّده أو حدّث سعره ليبقى ظاهراً.', style: tt(context).bodySmall),
              const SizedBox(height: 10),
              for (final d in list) AdCard(id: d.id, ad: d.data(), extra: _MyAdActions(d)),
            ],
          ]);
        });
      });
}

class _MyAdActions extends StatelessWidget {
  const _MyAdActions(this.d);
  final QDoc d;
  @override
  Widget build(BuildContext context) {
    final a = d.data();
    final live = isLive(a, DateTime.now());
    final hidden = priceOf(a) == null;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (live && !hidden)
        FilledButton.icon(
            onPressed: () => updatePriceSheet(context, d), icon: const Icon(Icons.edit), label: const Text('تحديث السعر'))
      else
        FilledButton.icon(
            onPressed: () => renewAd(context, d), icon: const Icon(Icons.refresh), label: const Text('تجديد الإعلان 24 ساعة')),
      const SizedBox(height: 8),
      Row(children: [
        Expanded(
          child: OutlinedButton.icon(
              onPressed: () => open(context, AdFlow(edit: d)), icon: const Icon(Icons.tune), label: const Text('تعديل')),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(foregroundColor: C.red, side: const BorderSide(color: C.red, width: 2)),
            onPressed: () async {
              final yes = await confirm(context, 'هل تريد حذف هذا الإعلان نهائياً؟ لا يمكن التراجع عن الحذف.',
                  yes: 'نعم، احذفه');
              if (!yes) return;
              if (!context.mounted) return;
              if (await attempt(context, () => deleteAd(d)) && context.mounted) showDone(context, 'تم حذف الإعلان');
            },
            icon: const Icon(Icons.delete_outline),
            label: const Text('حذف'),
          ),
        ),
      ]),
    ]);
  }
}

/// Shown after publishing something: a clear confirmation and what happens next.
class DoneScreen extends StatelessWidget {
  const DoneScreen(
      {super.key, required this.title, required this.text, required this.primary, required this.onPrimary, this.child});
  final String title, text, primary;
  final void Function(BuildContext) onPrimary;
  final Widget? child;
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(automaticallyImplyLeading: false, title: const Text('تم')),
        body: ListView(padding: const EdgeInsets.all(20), children: [
          const Icon(Icons.check_circle, color: C.green, size: 96),
          const SizedBox(height: 8),
          Text(title, style: tt(context).headlineMedium, textAlign: TextAlign.center),
          const SizedBox(height: 8),
          Text(text, style: tt(context).bodyLarge, textAlign: TextAlign.center),
          const SizedBox(height: 20),
          FilledButton(onPressed: () => onPrimary(context), child: Text(primary)),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => Navigator.of(context).popUntil((r) => r.isFirst),
            icon: const Icon(Icons.home_outlined),
            label: const Text('العودة للرئيسية'),
          ),
          if (child != null) ...[const SizedBox(height: 28), child!],
        ]),
      );
}

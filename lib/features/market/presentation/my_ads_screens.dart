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
import 'package:feedtech/core/widgets/photos.dart';
import 'package:feedtech/core/widgets/pickers.dart';
import 'package:feedtech/core/widgets/skeleton.dart';
import 'package:feedtech/core/widgets/step_flow.dart';
import 'package:feedtech/features/catalog/domain/product.dart';
import 'package:feedtech/features/catalog/presentation/product_style.dart';
import 'package:feedtech/features/market/domain/ad.dart';
import 'package:feedtech/features/market/domain/market_rules.dart';
import 'package:feedtech/features/market/domain/use_cases.dart';
import 'package:feedtech/features/market/presentation/market_screens.dart';
import 'package:feedtech/features/notifications/presentation/notifications_screen.dart';
import 'package:feedtech/features/profile/domain/me.dart';
import 'package:feedtech/features/profile/presentation/activation.dart';

/// Today's average price of a product from live ads (used to pre-fill price steppers).
/// Only a hint: when it cannot be read it is null, and the form goes on without it.
Future<int?> marketAverage(String materialId) async {
  try {
    return statsByProduct(await deps.ads.liveNow(materialId: materialId), DateTime.now())[materialId]?.avg;
  } catch (_) {
    return null;
  }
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
class AdFlow extends StatefulWidget with MembersOnly {
  const AdFlow({super.key, this.edit});
  final Ad? edit;
  @override
  State<AdFlow> createState() => _AdFlowState();
}

class _AdFlowState extends State<AdFlow> with DraftForm {
  bool _busy = false;
  int? _avg;
  Ad? get _e => widget.edit;
  @override
  String get draftKey => _e == null ? 'ad' : 'ad:${_e!.id}';
  @override
  Map<String, dynamic> defaults() => {
        'materialId': _e?.materialId,
        'origin': _e?.origin,
        'specs': _e?.specs ?? '',
        'qty': _e?.qty ?? 100,
        'minOrder': _e?.minOrder ?? 10,
        'price': _e?.price,
        'hidePrice': _e != null && _e!.price == null,
        'packaging': _e?.packaging ?? 'bulk',
        'deliveryDays': _e?.deliveryDays ?? 1,
        'area': _e?.area ?? Me.area,
        'gov': _e?.gov ?? Me.gov,
        'payments': _e?.payments ?? const ['cash'],
        'photos': _e?.photos ?? const <String>[],
        'notes': _e?.notes ?? '',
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

  AdInput get _input => AdInput(
        materialId: v['materialId'] as String? ?? '',
        origin: v['origin'] as String?,
        specs: (v['specs'] as String).trim(),
        packaging: v['packaging'] as String? ?? '',
        qty: v['qty'] as int,
        minOrder: v['minOrder'] as int,
        price: v['hidePrice'] == true ? null : v['price'] as int?,
        payments: List<String>.from(v['payments'] as List),
        deliveryDays: v['packaging'] == 'delivered' ? v['deliveryDays'] as int : 0,
        photos: List<String>.from(v['photos'] as List),
        notes: (v['notes'] as String).trim(),
        area: v['area'] as String? ?? '',
        gov: v['gov'] as String? ?? '',
      );

  Future<void> _next() async {
    final problem = switch (_now) {
      'product' => _c == null ? 'اختر المنتج أولاً' : null,
      'origin' => v['origin'] == null ? 'اختر المنشأ أو النوع' : null,
      'specs' => Validate.text(v['specs'] as String, max: Limits.specs),
      'qty' => Validate.tons(v['qty'] as int),
      'minOrder' => Validate.number(v['minOrder'] as int,
          empty: 'من فضلك أدخل أقل كمية للطلب', max: v['qty'] as int, unit: 'طن'),
      'price' => v['hidePrice'] == true ? null : Validate.price(v['price'] as int?),
      'terms' => (v['payments'] as List).isEmpty ? 'اختر طريقة سداد واحدة على الأقل' : null,
      'place' => (v['area'] as String? ?? '').isEmpty ? 'اختر مكان البضاعة' : null,
      _ => _input.problem(),
    };
    if (fail(problem)) return;
    if (_now == 'product') {
      _avg = await marketAverage(_c!.id);
      if (!mounted || _now != 'product') return; // a second tap while waiting must not skip a step
      if (v['price'] == null) set('price', _avg ?? 20000);
    }
    if (step < _steps.length) return go(step + 1);
    setState(() => _busy = true);
    String? id;
    final ok = await attempt(context, () async => id = await PublishAd(deps.ads)(_input, editId: _e?.id));
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) return;
    Drafts.clear(draftKey);
    if (_e != null) {
      showDone(context, 'تم حفظ التعديلات، والإعلان ظاهر 24 ساعة');
      return closeScreen(context);
    }
    replaceWith(
      context,
      DoneScreen(
        title: 'تم نشر إعلانك',
        text: 'يظهر إعلانك في السوق 24 ساعة. جدّده أو حدّث سعره من "إعلاناتي" ليبقى ظاهراً.',
        primary: 'عرض إعلانك',
        onPrimary: (c) => replaceWith(c, AdScreen(id: id!)),
      ),
    );
    askForNotifications(context);
  }

  /// Hiding the price is allowed, after a friendly word on why showing it works better.
  Future<void> _toggleHide() async {
    if (v['hidePrice'] == true) {
      if (v['price'] == null) set('price', _avg ?? 20000);
      return set('hidePrice', false);
    }
    final hide = await actionSheet<bool>(
      context,
      title: 'هل تريد إخفاء السعر؟',
      message: 'الإعلانات التي تُظهر السعر تجذب المشترين أكثر وتمنحهم ثقة أكبر، وتدخل في متوسط أسعار اليوم. '
          'إذا أخفيته، يظهر إعلانك بعبارة "السعر عند الطلب" وترد على كل مشترٍ بسعره.',
      actions: [
        (false, 'أظهر السعر (ننصح به)', Symbols.visibility_rounded),
        (true, 'أخفِ السعر', Symbols.visibility_off_rounded),
      ],
    );
    if (hide == true) set('hidePrice', true);
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    final last = step == _steps.length;
    final photos = v['photos'] as List;
    return StepFlow(
      title: _e == null ? 'اعرض بضاعتك' : 'تعديل الإعلان',
      step: step,
      total: _steps.length,
      busy: _busy,
      banner: restoredBanner,
      error: error,
      errorTick: errorTick,
      nextLabel: last ? (_e == null ? 'انشر الإعلان' : 'احفظ التعديلات') : 'التالي',
      onNext: _next,
      onBack: back,
      child: switch (_now) {
        'product' => Column(children: [
            const Ask('ماذا تبيع؟ *', hint: 'اختر المنتج'),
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
            Ask('ما منشأ ${c!.name}؟ *', hint: 'اختر المنشأ أو النوع الفعلي لبضاعتك'),
            Options<String>(
              items: [for (final o in c.origins) Opt(o, o)],
              selected: v['origin'] as String?,
              onSelect: (o) => set('origin', o),
            ),
          ]),
        'specs' => Column(children: [
            const Ask('المواصفات (اختياري)', hint: 'اكتب مواصفات بضاعتك بكلماتك'),
            KeyedSubtree(key: const Key('ad-specs'), child: TextFormField(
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
        'qty' => Column(children: [
            const Ask('كم طناً متاحاً للبيع؟ *'),
            NumberStepper(
              value: v['qty'] as int,
              step: 25,
              min: 1,
              max: Limits.maxTons,
              unit: 'طن',
              quick: const [50, 100, 200, 500],
              onChanged: (x) => set('qty', x),
            ),
          ]),
        'minOrder' => Column(children: [
            const Ask('ما أقل كمية تبيعها في الطلب الواحد؟ *'),
            NumberStepper(
              value: v['minOrder'] as int,
              step: 5,
              min: 1,
              max: v['qty'] as int,
              unit: 'طن',
              quick: const [5, 10, 25, 50],
              onChanged: (x) => set('minOrder', x),
            ),
          ]),
        'price' => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Ask('كم سعر الطن؟ *',
                hint: _avg == null ? 'السعر بالجنيه للطن' : 'متوسط سعر ${c!.name} في السوق اليوم ${perTon(_avg!)}'),
            if (v['hidePrice'] != true)
              NumberStepper(
                value: (v['price'] ?? 20000) as int,
                step: 50,
                min: Limits.minPrice,
                max: Limits.maxPrice,
                unit: 'جنيه للطن',
                quick: const [-500, -100, 100, 500],
                quickRelative: true,
                onChanged: (x) => set('price', x),
              )
            else
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: C.goldBg, borderRadius: BorderRadius.circular(16)),
                child: Text(
                    'سيظهر إعلانك بعبارة "السعر عند الطلب". عندما يطلب مشترٍ السعر يصلك تنبيه، '
                    'وترسل له سعره فلا يراه غيره.',
                    style: tt(context).bodyMedium?.copyWith(color: C.goldInk)),
              ),
            const SizedBox(height: 16),
            Section(inset: 66, children: [
              SwitchTile(
                key: const Key('ad-hide-price'),
                icon: Symbols.visibility_off_rounded,
                title: 'إخفاء السعر',
                subtitle: 'يظهر "السعر عند الطلب" بدلاً من السعر',
                value: v['hidePrice'] == true,
                onChanged: (_) => _toggleHide(),
              ),
            ]),
          ]),
        'terms' => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Ask('التعبئة والتسليم والسداد *'),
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
            Text('طرق السداد التي تقبلها (واحدة أو أكثر)', style: tt(context).titleMedium),
            const SizedBox(height: 8),
            Section(inset: 66, children: [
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
                ).asRow(key: ValueKey('pay-${p.key}')),
            ]),
          ]),
        'place' => Column(children: [
            const Ask('أين البضاعة؟ *', hint: 'المكان الذي تخرج منه البضاعة أو يستلم منه المشتري'),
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
            Panel(
              child: Column(children: [
                InfoRow(commodityIcon(c!.icon), 'المنتج', '${c.name}${v['origin'] == null ? '' : ' · ${v['origin']}'}'),
                if ((v['specs'] as String).trim().isNotEmpty)
                  InfoRow(Symbols.science_rounded, 'المواصفات', (v['specs'] as String).trim()),
                InfoRow(Symbols.sell_rounded, 'السعر', v['hidePrice'] == true ? 'السعر عند الطلب' : perTon(v['price'] as int)),
                InfoRow(Symbols.inventory_2_rounded, 'الكمية', '${tons(v['qty'] as int)} · أقل طلب ${tons(v['minOrder'] as int)}'),
                InfoRow(Symbols.local_shipping_rounded, 'التعبئة والتسليم', packagingLabel(v['packaging'])),
                InfoRow(Symbols.location_on_rounded, 'المكان', placeLabel(v['area'] as String?, v['gov'] as String?)),
              ]),
            ),
            const SizedBox(height: 16),
            Text('صور البضاعة (حتى ${Limits.maxPhotos})', style: tt(context).titleMedium),
            const SizedBox(height: 8),
            Wrap(spacing: 10, runSpacing: 10, children: [
              for (final p in photos)
                Stack(key: ValueKey('ad-photo-$p'), children: [
                  PhotoBox(p as String, size: 100),
                  PositionedDirectional(
                    top: 0,
                    end: 0,
                    child: IconButton.filled(
                      tooltip: 'احذف الصورة',
                      style: IconButton.styleFrom(backgroundColor: C.red),
                      icon: const Icon(Symbols.close_rounded),
                      onPressed: () => set('photos', List<String>.from(photos)..remove(p)),
                    ),
                  ),
                ]),
              if (photos.length < Limits.maxPhotos)
                InkWell(
                  key: const Key('ad-add-photo'),
                  onTap: () async {
                    final id = await addPhoto(context);
                    if (id != null) set('photos', [...photos, id]);
                  },
                  child: const PhotoBox(null, size: 100, icon: Symbols.add_a_photo_rounded, label: 'أضف صورة'),
                ),
            ]),
            const SizedBox(height: 16),
            TextFormField(
              key: ValueKey('notes$restored'),
              initialValue: v['notes'] as String,
              textInputAction: TextInputAction.newline,
              maxLines: 3,
              maxLength: Limits.notes,
              decoration: const InputDecoration(labelText: 'ملاحظات (اختياري)'),
              onChanged: (t) => set('notes', t),
            ),
          ]),
      },
    );
  }
}

/// Change (or confirm) an ad's price and quantity; this also renews the ad for 24 hours.
Future<void> updatePriceSheet(BuildContext context, Ad ad) async {
  var price = ad.price ?? 20000, qty = ad.qty;
  final saved = await showSheet<bool>(
    context,
    title: 'سعر ${Catalog.nameOf(ad.materialId)} اليوم',
    builder: (c) => StatefulBuilder(
      builder: (c, setSheet) => ListView(padding: const EdgeInsets.symmetric(horizontal: 16), shrinkWrap: true, children: [
        Text('الحفظ يجدد الإعلان 24 ساعة، حتى لو لم يتغير السعر.', style: tt(c).bodySmall),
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
        const SizedBox(height: 16),
        Text('الكمية المتاحة', style: tt(c).titleMedium),
        NumberStepper(value: qty, step: 25, min: 1, max: Limits.maxTons, unit: 'طن', onChanged: (x) => setSheet(() => qty = x)),
      ]),
    ),
    action: (c) => FilledButton(
        key: const Key('price-sheet-save'), onPressed: () => Navigator.pop(c, true), child: const Text('احفظ وجدد الإعلان')),
  );
  if (saved != true || !context.mounted) return;
  if (await attempt(context, () => RenewAd(deps.ads)(ad, price: price, qty: qty)) && context.mounted) {
    showDone(context, 'تم تحديث السعر، والإعلان ظاهر 24 ساعة');
  }
}

/// One tap: the ad shows again for 24 hours at the same price.
Future<void> renewAd(BuildContext context, Ad ad) async {
  if (await attempt(context, () => RenewAd(deps.ads)(ad)) && context.mounted) {
    showDone(context, 'تم تجديد الإعلان. يظهر في السوق 24 ساعة');
  }
}

/// "إعلاناتي": every ad with its status (active / expired) and one-tap actions,
/// plus price requests waiting for an answer.
class MyAdsTab extends StatelessWidget {
  const MyAdsTab({super.key});
  @override
  Widget build(BuildContext context) => Live<List<Ad>>(deps.ads.watchBySeller(Me.uid), builder: (context, ads) {
        return Live<List<PriceRequest>>(deps.ads.watchMyPriceRequests(), loading: const SizedBox(), builder: (context, reqs) {
          final waiting = reqs.where((r) => r.waitingFor(Me.uid)).toList()..sort((a, b) => b.askedAt.compareTo(a.askedAt));
          final now = DateTime.now();
          // Active ads first (soonest to expire on top), then expired ones (latest first).
          final list = ads.toList()
            ..sort((a, b) {
              final la = a.isLiveAt(now), lb = b.isLiveAt(now);
              if (la != lb) return la ? -1 : 1;
              return a.expiresAt.compareTo(b.expiresAt) * (la ? 1 : -1);
            });
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (list.isNotEmpty) ...[
              // The empty state below has its own button: one main action at a time.
              FilledButton.icon(
                onPressed: () => open(context, const AdFlow()),
                icon: const Icon(Symbols.add_rounded),
                label: const Text('إعلان جديد'),
              ),
              const SizedBox(height: 12),
            ],
            if (waiting.isNotEmpty)
              Section(header: 'طلبات سعر بانتظار ردك (${waiting.length})', inset: 66, children: [
                for (final r in waiting)
                  IosTile(
                    key: ValueKey('price-request-${r.id}'),
                    icon: Symbols.request_quote_rounded,
                    iconColor: C.goldInk,
                    title: r.buyerCompany,
                    subtitle: 'يطلب سعر ${Catalog.nameOf(r.materialId)} · ${ago(r.askedAt)}',
                    badge: 1,
                    onTap: () => open(context, PriceRequestScreen(id: r.id)),
                  ),
              ]),
            if (list.isEmpty)
              MessageView(
                icon: Symbols.sell_rounded,
                title: 'لا توجد لديك إعلانات بعد',
                text: 'اعرض بضاعتك وسعرك وسيراه المشترون في السوق',
                action: 'اعرض بضاعتك',
                onAction: () => open(context, const AdFlow()),
              )
            else ...[
              Text('يظهر الإعلان في السوق 24 ساعة. جدّده أو حدّث سعره ليبقى ظاهراً.', style: tt(context).bodySmall),
              const SizedBox(height: 10),
              for (final (i, a) in list.indexed)
                EnterAnimation(key: ValueKey(a.id), index: i, child: AdCard(ad: a, extra: _MyAdActions(a))),
            ],
          ]);
        });
      }, loading: const SkeletonList());
}

class _MyAdActions extends StatelessWidget {
  const _MyAdActions(this.ad);
  final Ad ad;
  @override
  Widget build(BuildContext context) {
    final live = ad.isLiveAt(DateTime.now());
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (live && !ad.hidePrice)
        ActionButton(
            key: ValueKey('my-ad-update-${ad.id}'),
            onPressed: () => updatePriceSheet(context, ad),
            icon: Symbols.edit_rounded,
            label: 'تحديث السعر')
      else
        ActionButton(
            key: ValueKey('my-ad-renew-${ad.id}'),
            onPressed: () => renewAd(context, ad),
            icon: Symbols.refresh_rounded,
            label: 'تجديد الإعلان 24 ساعة'),
      const SizedBox(height: 8),
      Row(children: [
        Expanded(
          child: OutlinedButton.icon(
              onPressed: () => open(context, AdFlow(edit: ad)), icon: const Icon(Symbols.tune_rounded), label: const Text('تعديل')),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: ActionButton(
            kind: ButtonKind.outlined,
            destructive: true,
            onPressed: () async {
              final yes =
                  await confirm(context, 'هل تريد حذف هذا الإعلان نهائياً؟ لا يمكن التراجع عن الحذف.', yes: 'نعم، احذفه');
              if (!yes || !context.mounted || !await attempt(context, () => deps.ads.delete(ad))) return;
              Drafts.clear('ad:${ad.id}'); // an edit of it that was never saved keeps its photos
              if (context.mounted) showDone(context, 'تم حذف الإعلان');
            },
            icon: Symbols.delete_rounded,
            label: 'حذف',
          ),
        ),
      ]),
    ]);
  }
}

/// Shown after publishing something: a check mark that draws itself, and what happens next.
class DoneScreen extends StatelessWidget {
  const DoneScreen(
      {super.key, required this.title, required this.text, required this.primary, required this.onPrimary, this.child});
  final String title, text, primary;
  final void Function(BuildContext) onPrimary;
  final Widget? child;
  @override
  Widget build(BuildContext context) => IosPage(
        title: 'تم',
        large: false,
        leading: const SizedBox(), // finished: no way back into the form
        padding: const EdgeInsets.fromLTRB(20, 28, 20, 32),
        children: [
          const Center(child: SuccessCheck(size: 104)),
          const SizedBox(height: 16),
          Semantics(liveRegion: true, child: Text(title, style: tt(context).headlineMedium, textAlign: TextAlign.center)),
          const SizedBox(height: 8),
          Text(text, style: tt(context).bodyLarge, textAlign: TextAlign.center),
          const SizedBox(height: 20),
          FilledButton(key: const Key('done-primary'), onPressed: () => onPrimary(context), child: Text(primary)),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            key: const Key('done-home'),
            onPressed: () => Navigator.of(context).popUntil((r) => r.isFirst),
            icon: const Icon(Symbols.home_rounded),
            label: const Text('العودة للرئيسية'),
          ),
          if (child != null) ...[const SizedBox(height: 28), child!],
        ],
      );
}

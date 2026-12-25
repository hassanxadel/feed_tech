import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:feedtech/app/di.dart';
import 'package:feedtech/core/constants/app_constants.dart';
import 'package:feedtech/core/constants/egypt_places.dart';
import 'package:feedtech/core/theme/app_theme.dart';
import 'package:feedtech/core/utils/formatters.dart';
import 'package:feedtech/core/widgets/feedback.dart';
import 'package:feedtech/core/widgets/info_widgets.dart';
import 'package:feedtech/core/widgets/ios.dart';
import 'package:feedtech/core/widgets/motion.dart';
import 'package:feedtech/core/widgets/photos.dart';
import 'package:feedtech/core/widgets/pickers.dart';
import 'package:feedtech/core/widgets/skeleton.dart';
import 'package:feedtech/features/catalog/domain/product.dart';
import 'package:feedtech/features/catalog/presentation/product_style.dart';
import 'package:feedtech/features/deals/domain/deal.dart';
import 'package:feedtech/features/deals/domain/deal_rules.dart';
import 'package:feedtech/features/deals/presentation/deals_screens.dart';
import 'package:feedtech/features/market/domain/ad.dart';
import 'package:feedtech/features/market/domain/ad_search.dart';
import 'package:feedtech/features/market/domain/market_rules.dart';
import 'package:feedtech/features/market/domain/use_cases.dart';
import 'package:feedtech/features/market/presentation/market_controller.dart';
import 'package:feedtech/features/market/presentation/my_ads_screens.dart';
import 'package:feedtech/features/moderation/domain/moderation.dart';
import 'package:feedtech/features/moderation/presentation/moderation_widgets.dart';
import 'package:feedtech/features/notifications/presentation/notifications_screen.dart';
import 'package:feedtech/features/profile/domain/me.dart';
import 'package:feedtech/features/profile/presentation/profile_screens.dart';
import 'package:feedtech/features/requests/presentation/requests_screens.dart';
import 'package:feedtech/features/profile/presentation/activation.dart';

/// Browse and search live ads: words, product, filters, sort, saved searches, page by page.
class MarketScreen extends StatefulWidget with MembersOnly {
  const MarketScreen({super.key, this.materialId});
  final String? materialId;
  @override
  State<MarketScreen> createState() => _MarketScreenState();
}

class _MarketScreenState extends State<MarketScreen> {
  late final MarketController _m;
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    _m = MarketController(materialId: widget.materialId);
    _m.start().then((_) => _search.text = _m.filters.query);
  }

  @override
  void dispose() {
    _m.dispose();
    _search.dispose();
    super.dispose();
  }

  void _set(AdFilters f) {
    if (f.query != _search.text) _search.text = f.query;
    _m.update(f);
  }

  Future<void> _saveSearch() async {
    if (await attempt(context, () => deps.searches.save(_m.filters)) && mounted) {
      showDone(context, 'حفظنا البحث. سنخبرك عندما يُنشر إعلان يناسبه');
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: _m,
        builder: (context, _) {
          final f = _m.filters;
          final mat = f.materialId == null ? null : Catalog.byId(f.materialId!);
          final chips = filterChips(f);
          return NotificationListener<ScrollNotification>(
            onNotification: (n) {
              if (n.metrics.extentAfter < 600 && _m.hasMore) _m.loadMore();
              return false;
            },
            child: IosPage(
              title: 'السوق',
              refreshable: true,
              onRefresh: _m.refresh,
              trailing: LabeledIcon(
                icon: Symbols.bookmarks_rounded,
                label: 'المحفوظ',
                onTap: () async {
                  final picked = await open<AdFilters>(context, const SavedSearchesScreen());
                  if (picked != null) _set(picked.copyWith(sort: f.sort));
                },
              ),
              children: [
                CupertinoSearchTextField(
                  key: const Key('market-search'),
                  controller: _search,
                  placeholder: 'ابحث: منتج، شركة، منشأ، مدينة',
                  style: tt(context).bodyLarge,
                  placeholderStyle: tt(context).bodyLarge?.copyWith(color: C.muted),
                  padding: const EdgeInsetsDirectional.fromSTEB(8, 14, 8, 14),
                  itemSize: 24,
                  onChanged: _m.type,
                  onSubmitted: (t) => _m.update(f.copyWith(query: t)),
                ),
                const SizedBox(height: 14),
                Section(inset: 66, children: [
                  IosTile(
                    key: const Key('market-product'),
                    icon: mat == null ? Symbols.apps_rounded : commodityIcon(mat.icon),
                    title: mat?.name ?? 'كل المنتجات',
                    subtitle: 'المنتج · اضغط للتغيير',
                    onTap: () async {
                      final id = await pickProduct(context, f.materialId, allowAll: true);
                      // A different product has different origins.
                      if (id != null) _set(f.copyWith(materialId: id.isEmpty ? null : id, origin: null));
                    },
                  ),
                  IosTile(
                    key: const Key('market-filter'),
                    icon: Symbols.tune_rounded,
                    title: 'فلترة النتائج',
                    subtitle: f.count == 0 ? 'السعر، الكمية، المكان، التسليم، الموثّقون' : 'مفعّلة: ${f.count}',
                    badge: f.count,
                    onTap: () async {
                      final r = await showFilterSheet(context, f);
                      if (r != null) _set(r);
                    },
                  ),
                ]),
                Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(4, 0, 4, 8),
                  child: Text('ترتيب حسب', style: tt(context).titleSmall),
                ),
                Segmented<AdSort>(
                  items: const [
                    Opt(AdSort.price, 'الأرخص', icon: Symbols.sell_rounded),
                    Opt(AdSort.near, 'الأقرب', icon: Symbols.near_me_rounded),
                    Opt(AdSort.newest, 'الأحدث', icon: Symbols.schedule_rounded),
                  ],
                  selected: f.sort,
                  onSelect: (s) => _set(f.copyWith(sort: s)),
                ),
                if (f.sort == AdSort.near && Me.area.isNotEmpty)
                  Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(4, 8, 4, 0),
                    child: Text('الأقرب إلى ${placeLabel(Me.area, Me.gov)} أولاً (من بيانات حسابك)', style: tt(context).bodySmall),
                  ),
                const SizedBox(height: 14),
                if (chips.isNotEmpty) ...[
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final (label, remove) in chips)
                      InputChip(
                        label: Text(label, style: tt(context).labelMedium),
                        deleteIcon: const Icon(Symbols.close_rounded, size: 20),
                        deleteButtonTooltipMessage: 'إزالة $label',
                        onDeleted: () {
                          Haptic.select();
                          _set(remove());
                        },
                        onPressed: () async {
                          final r = await showFilterSheet(context, f);
                          if (r != null) _set(r);
                        },
                      ),
                    ActionChip(
                      avatar: const Icon(Symbols.filter_alt_off_rounded, size: 20, color: C.red),
                      label: Text('مسح الكل', style: tt(context).labelMedium?.copyWith(color: C.red)),
                      onPressed: () => _set(f.cleared()),
                    ),
                  ]),
                  const SizedBox(height: 12),
                ],
                if (_m.error != null)
                  errorView(_m.retry)
                else if (_m.loading)
                  const SkeletonList()
                else if (_m.results.isEmpty)
                  MessageView(
                    icon: Symbols.search_off_rounded,
                    title: 'لا توجد عروض بهذه الشروط',
                    text: f.count > 0
                        ? 'جرّب إزالة بعض الفلاتر، أو احفظ البحث وسنخبرك عندما يُنشر عرض يناسبه'
                        : 'اطلب البضاعة وسيرسل لك التجار عروضهم',
                    action: f.count > 0 ? 'إزالة الفلاتر' : 'اطلب بضاعة',
                    onAction: () => f.count > 0 ? _set(f.cleared()) : open(context, const RequestFlow()),
                  )
                else ...[
                  Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(4, 0, 4, 8),
                    child: Text(
                        _m.hasMore && f.pageable ? 'أحدث العروض' : 'وجدنا ${count(_m.results.length, offersN)}',
                        style: tt(context).titleMedium),
                  ),
                  for (final (i, a) in _m.results.take(_m.shown).indexed)
                    EnterAnimation(key: ValueKey(a.id), index: i % MarketController.page, child: AdCard(ad: a)),
                  if (_m.hasMore)
                    const Padding(padding: EdgeInsets.all(16), child: CupertinoActivityIndicator(radius: 14)),
                ],
                if (f.count > 0 || f.materialId != null) ...[
                  const SizedBox(height: 4),
                  ActionButton(
                    label: 'احفظ هذا البحث وأخبرني بالجديد',
                    icon: Symbols.bookmark_add_rounded,
                    kind: ButtonKind.outlined,
                    onPressed: _saveSearch,
                  ),
                ],
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(R.card),
                  child: ColoredBox(
                    color: C.greenBg,
                    child: IosTile(
                      icon: Symbols.auto_awesome_rounded,
                      title: 'تريد ما يناسبك تماماً؟',
                      subtitle: 'اكتب طلبك ونعرض لك البائعين المناسبين',
                      onTap: () => open(context, const RequestFlow()),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      );
}

/// One removable chip per active filter: (label, the filters without it).
List<(String, AdFilters Function())> filterChips(AdFilters f) => [
      if (f.query.trim().isNotEmpty) ('"${f.query.trim()}"', () => f.copyWith(query: '')),
      if (f.origin != null) (f.origin!, () => f.copyWith(origin: null)),
      if (f.packaging != null) (packagingLabel(f.packaging), () => f.copyWith(packaging: null)),
      if (f.gov != null || f.area != null) (placeLabel(f.area, f.gov), () => f.copyWith(gov: null, area: null)),
      if (f.minPrice != null || f.maxPrice != null)
        (rangeText(f.minPrice, f.maxPrice, 'جنيه'), () => f.copyWith(minPrice: null, maxPrice: null)),
      if (f.minQty != null || f.maxQty != null)
        (rangeText(f.minQty, f.maxQty, 'طن'), () => f.copyWith(minQty: null, maxQty: null)),
      if (f.deliverBy != null) ('يصل قبل ${dayLabel(f.deliverBy!)}', () => f.copyWith(deliverBy: null)),
      if (f.verifiedOnly) ('الموثّقون فقط', () => f.copyWith(verifiedOnly: false)),
      if (f.visiblePriceOnly) ('السعر ظاهر', () => f.copyWith(visiblePriceOnly: false)),
    ];

String rangeText(int? min, int? max, String unit) => min != null && max != null
    ? '${fmt(min)}–${fmt(max)} $unit'
    : (min != null ? 'من ${fmt(min)} $unit' : 'حتى ${fmt(max!)} $unit');

/// The filter sheet. Returns the new filters, or null when closed without applying.
Future<AdFilters?> showFilterSheet(BuildContext context, AdFilters start) {
  var f = start;
  return showSheet<AdFilters>(
    context,
    title: 'فلترة العروض',
    builder: (c) => StatefulBuilder(builder: (c, set) => _FilterBody(f: f, onChange: (x) => set(() => f = x))),
    action: (c) => Row(children: [
      Expanded(
          child: FilledButton(
              key: const Key('filter-apply'),
              // A range that ends below its start matches nothing: the sheet stays open with the error under it.
              onPressed: () => f.rangesOk ? Navigator.pop(c, f) : Haptic.warn(),
              child: const Text('تطبيق'))),
      const SizedBox(width: 10),
      Expanded(
          child: OutlinedButton(
              key: const Key('filter-clear'), onPressed: () => Navigator.pop(c, f.cleared()), child: const Text('مسح الكل'))),
    ]),
  );
}

class _FilterBody extends StatelessWidget {
  const _FilterBody({required this.f, required this.onChange});
  final AdFilters f;
  final ValueChanged<AdFilters> onChange;

  @override
  Widget build(BuildContext context) {
    final origins = f.materialId != null
        ? Catalog.byId(f.materialId!).origins
        : {for (final c in Catalog.all) ...c.origins}.toList();
    return ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 8), shrinkWrap: true, children: [
      Section(inset: 66, children: [
        IosTile(
          key: const Key('filter-gov'),
          icon: Symbols.location_on_rounded,
          title: 'المكان',
          value: f.gov == null && f.area == null ? 'كل الأماكن' : placeLabel(f.area, f.gov),
          onTap: () async {
            // '' = all of them: null means the list was closed without choosing, which changes nothing.
            final g = await pickOption<String>(context, 'المحافظة', [
              const Opt('', 'كل المحافظات'),
              if (Me.gov.isNotEmpty) Opt(Me.gov, Me.gov, sub: 'محافظتك'),
              for (final g in egyptPlaces.keys)
                if (g != Me.gov) Opt(g, g),
            ], f.gov ?? '');
            if (g != null) onChange(f.copyWith(gov: g.isEmpty ? null : g, area: null));
          },
        ),
        if (f.gov != null)
          IosTile(
            icon: Symbols.location_city_rounded,
            title: 'المدينة',
            value: f.area ?? 'كل مدن ${f.gov}',
            onTap: () async {
              final p = await pickPlace(context, gov: f.gov);
              if (p != null) onChange(f.copyWith(gov: p.$1, area: p.$2));
            },
          ),
        IosTile(
          icon: Symbols.event_rounded,
          title: 'يصل قبل',
          value: f.deliverBy == null ? 'أي موعد' : dayLabel(f.deliverBy!),
          onTap: () async {
            final now = DateTime.now();
            final today = DateTime(now.year, now.month, now.day);
            final d = await pickDay(context,
                initial: f.deliverBy ?? today.add(const Duration(days: 3)), first: today, last: today.add(const Duration(days: 120)));
            if (d != null) onChange(f.copyWith(deliverBy: DateTime(d.year, d.month, d.day)));
          },
        ),
        SwitchTile(
          key: const Key('filter-verified'),
          icon: Symbols.verified_rounded,
          title: 'الشركات الموثّقة فقط',
          value: f.verifiedOnly,
          onChanged: (v) => onChange(f.copyWith(verifiedOnly: v)),
        ),
        SwitchTile(
          key: const Key('filter-visible-price'),
          icon: Symbols.visibility_rounded,
          title: 'السعر ظاهر فقط',
          subtitle: 'إخفاء "السعر عند الطلب"',
          value: f.visiblePriceOnly,
          onChanged: (v) => onChange(f.copyWith(visiblePriceOnly: v)),
        ),
      ]),
      _Range(
        title: 'السعر (جنيه للطن)',
        min: f.minPrice,
        max: f.maxPrice,
        step: 500,
        start: 20000,
        unit: 'جنيه',
        onChange: (lo, hi) => onChange(f.copyWith(minPrice: lo, maxPrice: hi)),
      ),
      _Range(
        title: 'الكمية (طن)',
        min: f.minQty,
        max: f.maxQty,
        step: 10,
        start: 50,
        unit: 'طن',
        onChange: (lo, hi) => onChange(f.copyWith(minQty: lo, maxQty: hi)),
      ),
      if (origins.isNotEmpty) ...[
        Text('المنشأ أو النوع', style: tt(context).titleMedium),
        const SizedBox(height: 10),
        ChipPick<String?>(
          items: [const Opt(null, 'الكل'), for (final o in origins) Opt(o, o)],
          selected: f.origin,
          onSelect: (x) => onChange(f.copyWith(origin: x)),
        ),
        const SizedBox(height: 20),
      ],
      Text('التعبئة والتسليم', style: tt(context).titleMedium),
      const SizedBox(height: 10),
      ChipPick<String?>(
        items: [const Opt(null, 'الكل'), for (final p in packagings.entries) Opt(p.key, p.value.label)],
        selected: f.packaging,
        onSelect: (x) => onChange(f.copyWith(packaging: x)),
      ),
      const SizedBox(height: 8),
    ]);
  }
}

/// "من" and "إلى" for a price or quantity range, each off until switched on.
class _Range extends StatelessWidget {
  const _Range({
    required this.title,
    required this.min,
    required this.max,
    required this.step,
    required this.start,
    required this.unit,
    required this.onChange,
  });
  final String title, unit;
  final int? min, max;
  final int step, start;
  final void Function(int? min, int? max) onChange;

  @override
  Widget build(BuildContext context) {
    final error = AdFilters.rangeOk(min, max) ? null : 'الحد الأدنى أكبر من الحد الأعلى';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(title, style: tt(context).titleMedium),
      const SizedBox(height: 8),
      Section(children: [
        SwitchTile(
            key: Key('range-$unit-min'),
            title: 'من',
            value: min != null,
            onChanged: (v) => onChange(v ? (max ?? start) : null, max)),
        SwitchTile(
            key: Key('range-$unit-max'),
            title: 'إلى',
            value: max != null,
            onChanged: (v) => onChange(min, v ? (min ?? start) + step * 4 : null)),
      ]),
      if (min != null) ...[
        Text('من', style: tt(context).labelMedium),
        NumberStepper(value: min!, step: step, unit: unit, onChanged: (x) => onChange(x, max)),
        const SizedBox(height: 12),
      ],
      if (max != null) ...[
        Text('إلى', style: tt(context).labelMedium),
        NumberStepper(value: max!, step: step, unit: unit, onChanged: (x) => onChange(min, x)),
      ],
      FieldError(error),
      const SizedBox(height: 20),
    ]);
  }
}

/// Saved searches: tap one to search again; each sends a notification when a new ad fits it.
class SavedSearchesScreen extends StatelessWidget with MembersOnly {
  const SavedSearchesScreen({super.key});
  @override
  Widget build(BuildContext context) => IosPage(title: 'البحث المحفوظ', large: false, children: [
        Live<List<SavedSearch>>(deps.searches.watchSaved(), loading: const SkeletonRows(), builder: (context, saved) {
          if (saved.isEmpty) {
            return const MessageView(
              icon: Symbols.bookmarks_rounded,
              title: 'لا يوجد بحث محفوظ',
              text: 'في السوق، اختر المنتج والفلاتر ثم اضغط "احفظ هذا البحث". سنرسل لك تنبيهاً عند نشر إعلان يناسبه.',
            );
          }
          return Section(
            footer: 'يصلك تنبيه عند نشر إعلان جديد يناسب أي بحث هنا.',
            children: [
              for (final s in saved)
                IosTile(
                  icon: Symbols.manage_search_rounded,
                  title: s.filters.materialId == null ? 'كل المنتجات' : Catalog.nameOf(s.filters.materialId!),
                  subtitle: [for (final (label, _) in filterChips(s.filters)) label].join(' · ').ifEmpty('بدون فلاتر'),
                  onTap: () => Navigator.pop(context, s.filters),
                  trailing: IconButton(
                    tooltip: 'حذف هذا البحث',
                    icon: const Icon(Symbols.delete_rounded, color: C.red),
                    onPressed: () async {
                      if (await confirm(context, 'حذف هذا البحث المحفوظ؟', yes: 'حذف', destructive: true) && context.mounted) {
                        await attempt(context, () => deps.searches.delete(s.id));
                      }
                    },
                  ),
                ),
            ],
          );
        }),
      ]);
}

extension on String {
  String ifEmpty(String other) => isEmpty ? other : this;
}

/// One ad: product photo, product, origin and packaging, price, seller, place and when it was posted.
class AdCard extends StatelessWidget {
  const AdCard({super.key, required this.ad, this.extra});
  final Ad ad;
  final Widget? extra;
  @override
  Widget build(BuildContext context) {
    final c = Catalog.byId(ad.materialId);
    final mine = ad.sellerId == Me.uid;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: PressScale(
        child: Card(
          key: ValueKey('ad-${ad.id}'),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () {
              Haptic.tap();
              open(context, AdScreen(id: ad.id));
            },
            highlightColor: C.pressed,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  PhotoBox(ad.photos.firstOrNull, size: 84, icon: commodityIcon(c.icon), label: ''),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(c.name, style: tt(context).titleMedium),
                      Wrap(spacing: 6, runSpacing: 6, children: [
                        if (ad.origin != null) Pill(ad.origin!, color: C.ink, bg: C.group),
                        if (ad.packaging != null) Pill(packagingLabel(ad.packaging), color: C.ink, bg: C.group),
                      ]),
                      const SizedBox(height: 4),
                      PriceText(ad.price),
                    ]),
                  ),
                ]),
                const SizedBox(height: 10),
                Row(children: [
                  Avatar(ad.sellerLogo, size: 40),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      CompanyName(ad.sellerId, ad.company),
                      Text('${placeLabel(ad.area, ad.gov)} · متاح ${tons(ad.qty)}', style: tt(context).bodySmall),
                    ]),
                  ),
                ]),
                const SizedBox(height: 6),
                AdTime(ad, owner: mine),
                if (extra != null) ...[const SizedBox(height: 10), extra!],
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// One seller ad: photos, price (or "السعر عند الطلب"), details, the seller, and what the buyer can do.
class AdScreen extends StatelessWidget with MembersOnly {
  const AdScreen({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context) => LiveOne<Ad>(deps.ads.watch(id), builder: (context, a) => BlockAware(builder: (context) {
        final c = Catalog.byId(a.materialId);
        final mine = a.sellerId == Me.uid;
        final live = a.isLiveAt(DateTime.now());
        final specs = specsText(a.specs);
        // Guideline 1.2: what FeedTech hid, or a business I blocked posted, is not shown (its owner still sees it).
        if (!mine && (a.hidden || Blocked.has(a.sellerId))) {
          return IosPage(title: c.name, large: false, children: [
            UnavailableView(owner: a.sellerId, company: a.company, blocked: Blocked.has(a.sellerId)),
          ]);
        }
        return IosPage(
          title: c.name,
          large: false,
          trailing: mine ? null : ContentMenu(type: ReportTarget.ad, target: a.id, owner: a.sellerId, company: a.company),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          bottomBar: BottomActions(children: [
            mine
                ? ActionButton(
                    key: const Key('ad-owner-action'),
                    onPressed: () async => a.price == null || !live ? renewAd(context, a) : updatePriceSheet(context, a),
                    icon: a.price == null || !live ? Symbols.refresh_rounded : Symbols.edit_rounded,
                    label: a.price == null || !live ? 'تجديد الإعلان 24 ساعة' : 'تحديث السعر',
                  )
                : !live
                    ? const FilledButton(key: Key('ad-expired'), onPressed: null, child: Text('انتهى هذا الإعلان'))
                    : _BuyerAction(ad: a),
          ]),
          children: [
            if (mine && a.hidden) ...[
              const MessageView(
                  icon: Symbols.visibility_off_rounded,
                  title: 'أخفى فريق فيد تك هذا الإعلان',
                  text: 'بعد بلاغ عنه، لأنه يخالف شروط الاستخدام. تواصل معنا من حسابك إن كان ذلك خطأ.'),
              const SizedBox(height: 12),
            ],
            if (a.photos.isNotEmpty) ...[
              SizedBox(
                height: 220,
                child: PageView(children: [for (final p in a.photos) Center(child: PhotoBox(p, size: 220))]),
              ),
              if (a.photos.length > 1) Text('اسحب الصورة لترى الباقي', style: tt(context).bodySmall),
              const SizedBox(height: 12),
            ],
            Text(c.name, style: tt(context).headlineSmall),
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 6, children: [
              if (a.origin != null) Pill(a.origin!, color: C.ink, bg: C.group),
              if (a.packaging != null) Pill(packagingLabel(a.packaging), color: C.ink, bg: C.group),
            ]),
            const SizedBox(height: 10),
            PriceText(a.price, big: true),
            if (a.price == null && !mine) ...[const SizedBox(height: 10), _QuoteBox(adId: a.id)],
            const SizedBox(height: 8),
            AdTime(a, owner: mine),
            const SizedBox(height: 12),
            Panel(
              child: Column(children: [
                InfoRow(Symbols.science_rounded, 'المواصفات', specs.isEmpty ? 'لم يذكرها البائع' : specs),
                if (a.origin != null) InfoRow(Symbols.public_rounded, 'المنشأ أو النوع', a.origin!),
                InfoRow(
                  Symbols.local_shipping_rounded,
                  'التعبئة والتسليم',
                  a.packaging == null
                      ? (a.delivers ? 'يوصل البضاعة' : 'الاستلام من البائع')
                      : '${packagingLabel(a.packaging)}${a.packaging == 'delivered' ? ' · خلال ${a.deliveryDays == 0 ? 'نفس اليوم' : '${a.deliveryDays} يوم'}' : ''}',
                ),
                InfoRow(Symbols.inventory_2_rounded, 'الكمية المتاحة', tons(a.qty)),
                InfoRow(Symbols.scale_rounded, 'أقل كمية للطلب', tons(a.minOrder)),
                InfoRow(Symbols.location_on_rounded, 'مكان البضاعة', placeLabel(a.area, a.gov)),
                InfoRow(Symbols.payments_rounded, 'طرق السداد', [for (final p in a.payments) payments[p] ?? p].join('، ')),
                if (a.notes.isNotEmpty) InfoRow(Symbols.notes_rounded, 'ملاحظات', a.notes),
              ]),
            ),
            const SizedBox(height: 16),
            Section(header: 'البائع', children: [
              IosTile(
                leading: Avatar(a.sellerLogo, size: 48),
                title: a.company,
                subtitle: '${placeLabel(a.area, a.gov)} · صفحة الشركة',
                trailing: Verified.has(a.sellerId) ? const VerifiedBadge() : null,
                chevron: true,
                onTap: () => open(context, ProfileScreen(uid: a.sellerId)),
              ),
            ]),
          ],
        );
      }));
}

class _QuoteBox extends StatelessWidget {
  const _QuoteBox({required this.adId});
  final String adId;
  @override
  Widget build(BuildContext context) => StreamBuilder<PriceRequest?>(
        stream: deps.ads.watchMyQuote(adId),
        builder: (context, s) {
          final r = s.data;
          final (icon, text, color, bg) = r == null
              ? (Symbols.info_rounded, 'البائع يرسل السعر عند الطلب. اضغط "اطلب السعر" وسيصلك سعره الخاص بك.', C.goldInk, C.goldBg)
              : r.answered
                  ? (Symbols.lock_rounded, 'السعر الخاص بك: ${perTon(r.price ?? 0)}\nأرسله البائع لك وحدك.', C.green, C.greenBg)
                  : (Symbols.hourglass_top_rounded, 'طلبت السعر ${ago(r.askedAt)}. سيصلك تنبيه عندما يرد البائع.', C.goldInk, C.goldBg);
          return AnimatedContainer(
            duration: Motion.of(context),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(R.field)),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(icon, color: color, size: 28),
              const SizedBox(width: 10),
              Expanded(child: Text(text, style: tt(context).titleSmall?.copyWith(color: color))),
            ]),
          );
        },
      );
}

/// "اعرض سعرك", "أكمل التفاوض", or for a hidden price: "اطلب السعر" → waiting → offer at the quoted price.
class _BuyerAction extends StatelessWidget {
  const _BuyerAction({required this.ad});
  final Ad ad;
  @override
  Widget build(BuildContext context) =>
      Live<List<Deal>>(deps.deals.watchMine(), loading: const SizedBox(height: 60), builder: (context, deals) {
        final talk = deals.where((n) => n.adId == ad.id && n.status == DealStatus.negotiating).firstOrNull;
        if (talk != null) {
          return FilledButton(
              key: const Key('ad-continue-deal'),
              onPressed: () => open(context, NegotiationScreen(id: talk.id)),
              child: const Text('أكمل التفاوض'));
        }
        if (ad.price != null) {
          return FilledButton.icon(
            key: const Key('ad-make-offer'),
            onPressed: () => open(context, OfferFlow.onAd(ad: ad)),
            icon: const Icon(Symbols.price_change_rounded),
            label: const Text('اعرض سعرك'),
          );
        }
        return StreamBuilder<PriceRequest?>(
          stream: deps.ads.watchMyQuote(ad.id),
          builder: (context, s) {
            if (s.connectionState == ConnectionState.waiting) return const SizedBox(height: 60);
            final r = s.data;
            if (r == null) {
              return ActionButton(
                key: const Key('ad-ask-price'),
                onPressed: () async {
                  if (await attempt(context, () => deps.ads.askPrice(ad)) && context.mounted) {
                    showDone(context, 'أرسلنا طلبك للبائع. سيصلك السعر في التنبيهات');
                    askForNotifications(context);
                  }
                },
                icon: Symbols.request_quote_rounded,
                label: 'اطلب السعر',
              );
            }
            if (!r.answered) return const FilledButton(key: Key('ad-waiting-price'), onPressed: null, child: Text('بانتظار رد البائع'));
            return FilledButton.icon(
              key: const Key('ad-offer-quote'),
              onPressed: () => open(context, OfferFlow.onAd(ad: ad, quote: r.price)),
              icon: const Icon(Symbols.price_change_rounded),
              label: const Text('اعرض سعرك أو اطلب'),
            );
          },
        );
      });
}

/// A price request on a hidden-price ad. The seller answers with a price only that buyer sees.
class PriceRequestScreen extends StatefulWidget with MembersOnly {
  const PriceRequestScreen({super.key, required this.id});
  final String id;
  @override
  State<PriceRequestScreen> createState() => _PriceRequestScreenState();
}

class _PriceRequestScreenState extends State<PriceRequestScreen> {
  late final _stream = deps.ads.watchPriceRequest(widget.id);
  int? _price;
  bool _avgAsked = false;

  @override
  Widget build(BuildContext context) => LiveOne<PriceRequest>(_stream, builder: (context, r) {
        final c = Catalog.byId(r.materialId);
        final seller = r.sellerId == Me.uid;
        if (seller && !r.answered && !_avgAsked) {
          _avgAsked = true;
          marketAverage(c.id).then((avg) {
            if (mounted && _price == null) setState(() => _price = avg ?? 20000);
          });
        }
        return IosPage(
          title: 'طلب سعر',
          large: false,
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          bottomBar: BottomActions(children: [
            seller && !r.answered
                ? ActionButton(
                    key: const Key('price-answer-send'),
                    onPressed: _price == null
                        ? null
                        : () async {
                            if (await attempt(context, () => AnswerPrice(deps.ads)(r, _price!)) && context.mounted) {
                              showDone(context, 'أرسلنا السعر للمشتري');
                            }
                          },
                    label: 'أرسل السعر للمشتري',
                  )
                : OutlinedButton(onPressed: () => open(context, AdScreen(id: r.adId)), child: const Text('عرض الإعلان')),
          ]),
          children: [
            Panel(
              child: Column(children: [
                InfoRow(commodityIcon(c.icon), 'المنتج', c.name),
                InfoRow(seller ? Symbols.factory_rounded : Symbols.storefront_rounded, seller ? 'المشتري' : 'البائع',
                    seller ? r.buyerCompany : r.sellerCompany),
                InfoRow(Symbols.schedule_rounded, 'وقت الطلب', ago(r.askedAt)),
              ]),
            ),
            const SizedBox(height: 20),
            if (r.answered) ...[
              Text(seller ? 'السعر الذي أرسلته' : 'السعر الخاص بك', style: tt(context).titleMedium),
              PriceText(r.price, big: true),
              Text('هذا السعر يراه ${seller ? 'هذا المشتري' : 'أنت'} فقط.', style: tt(context).bodySmall),
            ] else if (seller) ...[
              Text('اكتب سعر الطن لهذا المشتري', style: tt(context).titleLarge),
              Text('يراه هذا المشتري وحده، ثم يمكنه أن يرسل عرضاً أو يطلب.', style: tt(context).bodyMedium),
              const SizedBox(height: 16),
              if (_price != null)
                NumberStepper(
                  value: _price!,
                  step: 50,
                  min: 100,
                  unit: 'جنيه للطن',
                  quick: const [-500, -100, 100, 500],
                  quickRelative: true,
                  onChanged: (x) => setState(() => _price = x),
                ),
            ] else
              const MessageView(
                  icon: Symbols.hourglass_top_rounded, title: 'بانتظار رد البائع', text: 'سيصلك تنبيه عندما يرسل البائع السعر'),
          ],
        );
      });
}

/// Ads that fit a buyer's request (see matchAds in market_rules.dart for the rules).
class MatchesList extends StatelessWidget {
  const MatchesList({super.key, required this.want});
  final Want want;
  @override
  Widget build(BuildContext context) =>
      Live<List<Ad>>(deps.ads.watchLive(materialId: want.materialId), builder: (context, ads) {
        final matches = matchAds([for (final a in ads) if (a.sellerId != Me.uid) a], want, DateTime.now(), packagingLabel);
        if (matches.isEmpty) {
          return const MessageView(
              icon: Symbols.search_off_rounded,
              title: 'لا يوجد بائعون لهذا المنتج الآن',
              text: 'سيصلهم طلبك عندما ينشرون عروضهم');
        }
        final full = matches.first.gaps.isEmpty;
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(full ? 'لدى ${count(matches.length, sellersN)} ما تريده' : 'لا يوجد تطابق كامل. هذه أقرب العروض لطلبك:',
              style: tt(context).titleMedium),
          const SizedBox(height: 8),
          for (final (i, m) in matches.indexed)
            EnterAnimation(
              key: ValueKey(m.ad.id),
              index: i,
              child: AdCard(
                ad: m.ad,
                extra: Wrap(spacing: 6, runSpacing: 6, children: [
                  if (m.overBudget != null)
                    Pill(budgetDiff(m.overBudget!),
                        icon: m.overBudget! > 0 ? Symbols.arrow_upward_rounded : Symbols.check_rounded,
                        color: m.overBudget! > 0 ? C.red : C.green,
                        bg: m.overBudget! > 0 ? C.redBg : C.greenBg),
                  for (final g in [...m.gaps, if (!m.payOk) 'لا يقبل ${payments[want.payment]}'])
                    Pill(g, icon: Symbols.info_rounded, color: C.goldInk, bg: C.goldBg),
                ]),
              ),
            ),
        ]);
      });
}

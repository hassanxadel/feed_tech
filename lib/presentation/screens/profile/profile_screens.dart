import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:feedtech/models/commodity.dart';
import 'package:feedtech/models/me.dart';
import 'package:feedtech/presentation/screens/deals/deals_screens.dart';
import 'package:feedtech/presentation/screens/home/home_screens.dart';
import 'package:feedtech/presentation/screens/market/market_screens.dart';
import 'package:feedtech/presentation/screens/my_orders/my_orders_screen.dart';
import 'package:feedtech/presentation/screens/requests/requests_screens.dart';
import 'package:feedtech/presentation/screens/verification/verification_screens.dart';
import 'package:feedtech/presentation/widgets/feedback.dart';
import 'package:feedtech/presentation/widgets/info_widgets.dart';
import 'package:feedtech/presentation/widgets/ios.dart';
import 'package:feedtech/presentation/widgets/photos.dart';
import 'package:feedtech/presentation/widgets/pickers.dart';
import 'package:feedtech/presentation/widgets/step_flow.dart';
import 'package:feedtech/services/account_service.dart';
import 'package:feedtech/services/app_services.dart';
import 'package:feedtech/services/drafts_service.dart';
import 'package:feedtech/services/firebase_service.dart';
import 'package:feedtech/services/photo_service.dart';
import 'package:feedtech/services/push_service.dart';
import 'package:feedtech/services/queries.dart';
import 'package:feedtech/services/verification_service.dart';
import 'package:feedtech/shared/constants/app_constants.dart';
import 'package:feedtech/shared/constants/app_theme.dart';
import 'package:feedtech/shared/constants/egypt_places.dart';

/// A company page: info, logo, product photos. Your own page also has your lists, settings and sign-out.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key, required this.uid});
  final String uid;

  @override
  Widget build(BuildContext context) => LiveDoc(db.doc('users/$uid'), builder: (context, doc) {
        final u = doc.data()!;
        final mine = uid == myUid;
        final gallery = List<String>.from((u['gallery'] ?? const []) as List);
        final mats = List<String>.from((u['materials'] ?? const []) as List);
        return IosPage(
          title: mine ? 'حسابي' : (u['company'] ?? '') as String,
          large: mine,
          children: [
            Panel(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Avatar(u['logo'] as String?, size: 84, kind: kindOf(u)),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text((u['company'] ?? '') as String, style: tt(context).titleLarge),
                      if (u['verified'] == true) const VerifiedBadge(),
                      if ((u['name'] ?? '').toString().isNotEmpty)
                        Text(u['name'] as String, style: tt(context).bodyMedium),
                      Text(placeLabel(u['area'] as String?, u['gov'] as String?),
                          style: tt(context).bodyMedium?.copyWith(color: C.muted)),
                    ]),
                  ),
                ]),
                const SizedBox(height: 12),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  Pill(kinds[kindOf(u)]!.label, icon: kinds[kindOf(u)]!.icon),
                  if (((u['years'] ?? 0) as num) > 0)
                    Pill('في السوق منذ ${u['years']} سنة', icon: Symbols.history_edu_rounded),
                  for (final m in mats) Pill(Catalog.byId(m).name, icon: commodityIcon(Catalog.byId(m).icon)),
                ]),
                if ((u['about'] ?? '').toString().isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(u['about'] as String, style: tt(context).bodyLarge),
                ],
                if (mine) ...[
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () => open(context, EditProfileScreen(profile: u)),
                    icon: const Icon(Symbols.edit_rounded),
                    label: const Text('تعديل بيانات الشركة'),
                  ),
                ],
              ]),
            ),
            if (mine) ...[
              const SizedBox(height: 16),
              VerificationCard(user: u),
              const SizedBox(height: 8),
            ],
            const SizedBox(height: 16),
            SectionTitle(mine ? 'صور منتجاتك' : 'صور المنتجات'),
            Wrap(spacing: 10, runSpacing: 10, children: [
              for (final p in gallery)
                Semantics(
                  button: true,
                  label: 'صورة منتج',
                  child: InkWell(
                    borderRadius: BorderRadius.circular(R.field),
                    onTap: () => _viewPhoto(context, p, mine ? doc : null),
                    child: PhotoBox(p, size: 104),
                  ),
                ),
              if (mine)
                InkWell(
                  borderRadius: BorderRadius.circular(R.field),
                  onTap: () async {
                    final id = await addPhoto(context);
                    if (id == null || !context.mounted) return;
                    if (await attempt(
                            context,
                            () => doc.reference.update({
                                  'gallery': FieldValue.arrayUnion([id])
                                })) &&
                        context.mounted) {
                      showDone(context, 'تمت إضافة الصورة');
                    }
                  },
                  child: const PhotoBox(null, size: 104, icon: Symbols.add_a_photo_rounded, label: 'أضف صورة'),
                )
              else if (gallery.isEmpty)
                Text('لم تُضف الشركة صوراً بعد', style: tt(context).bodyMedium?.copyWith(color: C.muted)),
            ]),
            const SizedBox(height: 24),
            if (mine) ...[
              Section(header: 'طلباتي', inset: 66, children: [
                if (Me.sells)
                  IosTile(
                    icon: Symbols.sell_rounded,
                    title: 'إعلاناتي',
                    subtitle: 'أسعارك والكميات وتجديد الإعلانات',
                    onTap: () => open(context, const MyOrdersScreen(initialTab: 1)),
                  ),
                if (Me.buys)
                  IosTile(
                    icon: Symbols.assignment_rounded,
                    title: 'طلبات الشراء',
                    subtitle: 'ما طلبته والعروض عليه',
                    onTap: () => open(context, const MyRequestsScreen()),
                  ),
                IosTile(
                  icon: Symbols.handshake_rounded,
                  title: 'المفاوضات',
                  subtitle: 'كل الأسعار التي أُرسلت',
                  onTap: () => open(context, const NegotiationsScreen()),
                ),
                IosTile(
                  icon: Symbols.local_shipping_rounded,
                  title: 'الطلبيات',
                  subtitle: 'من التأكيد حتى التسليم',
                  onTap: () => open(context, const OrdersScreen()),
                ),
              ]),
              Section(header: 'المساعدة والخصوصية', inset: 66, children: [
                IosTile(
                  icon: Symbols.privacy_tip_rounded,
                  title: 'سياسة الخصوصية',
                  trailing: const Icon(Symbols.open_in_new_rounded, color: C.muted, size: 22),
                  onTap: () => launchUrl(AppEnv.privacyUrl, mode: LaunchMode.inAppBrowserView),
                ),
                IosTile(
                  icon: Symbols.gavel_rounded,
                  title: 'شروط الاستخدام',
                  trailing: const Icon(Symbols.open_in_new_rounded, color: C.muted, size: 22),
                  onTap: () => launchUrl(AppEnv.termsUrl, mode: LaunchMode.inAppBrowserView),
                ),
              ]),
              Section(children: [
                IosTile(
                  icon: Symbols.logout_rounded,
                  title: 'تسجيل الخروج',
                  destructive: true,
                  chevron: false,
                  onTap: () async {
                    if (!await confirm(context, 'هل تريد الخروج من حسابك؟ ستدخل مرة أخرى برقم هاتفك والرقم السري.',
                        yes: 'نعم، اخرج')) {
                      return;
                    }
                    if (context.mounted) Navigator.of(context).popUntil((r) => r.isFirst);
                    await Push.forget();
                    await Drafts.clearAll();
                    await FirebaseAuth.instance.signOut();
                  },
                ),
              ]),
              Section(
                footer: 'يحذف بيانات شركتك وإعلاناتك وطلباتك وصورك نهائياً.',
                children: [
                  IosTile(
                    icon: Symbols.person_remove_rounded,
                    title: 'حذف الحساب',
                    destructive: true,
                    chevron: false,
                    onTap: () => deleteAccountFlow(context),
                  ),
                ],
              ),
            ] else ...[
              const SectionTitle('إعلانات الشركة'),
              Live(db.collection('ads').where('sellerId', isEqualTo: uid), builder: (context, all) {
                final ads = liveOnly(all);
                return ads.isEmpty
                    ? Text('لا توجد إعلانات الآن', style: tt(context).bodyMedium?.copyWith(color: C.muted))
                    : Column(children: [for (final a in ads) AdCard(id: a.id, ad: a.data())]);
              }),
            ],
          ],
        );
      });

  void _viewPhoto(BuildContext context, String id, Doc? ownProfile) => showDialog<void>(
        context: context,
        builder: (c) => Dialog(
          insetPadding: const EdgeInsets.all(12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(R.sheet)),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Padding(padding: const EdgeInsets.all(8), child: PhotoBox(id, size: MediaQuery.sizeOf(c).width - 60)),
            if (ownProfile != null)
              TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: C.red),
                onPressed: () async {
                  Navigator.pop(c);
                  if (await confirm(context, 'هل تحذف هذه الصورة؟', destructive: true, yes: 'نعم، احذفها') &&
                      context.mounted) {
                    await attempt(
                        context,
                        () => ownProfile.reference.update({
                              'gallery': FieldValue.arrayRemove([id])
                            }));
                  }
                },
                icon: const Icon(Symbols.delete_rounded),
                label: const Text('احذف الصورة'),
              ),
            TextButton(onPressed: () => Navigator.pop(c), child: const Text('إغلاق')),
          ]),
        ),
      );
}

/// Asks twice (a warning, then the PIN), then deletes the account and its data.
/// Asks twice (a confirmation, then the PIN) and deletes the account. Also offered to suspended accounts.
Future<void> deleteAccountFlow(BuildContext context) async {
  if (!await confirm(
    context,
    'هل تريد حذف حسابك نهائياً؟\nستُحذف بيانات شركتك وإعلاناتك وطلبات الشراء والصور، ولا يمكن استرجاعها.',
    yes: 'متابعة الحذف',
    destructive: true,
  )) {
    return;
  }
  if (!context.mounted) return;
  var pin = '';
  final go = await showSheet<bool>(
    context,
    title: 'تأكيد حذف الحساب',
    builder: (c) => Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(c).bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('اكتب الرقم السري لحسابك (6 أرقام) لتأكيد أنك صاحب الحساب.', style: tt(c).bodyLarge),
        const SizedBox(height: 12),
        TextField(
          autofocus: true,
          obscureText: true,
          keyboardType: TextInputType.number,
          maxLength: 6,
          textAlign: TextAlign.center,
          textDirection: TextDirection.ltr,
          style: tt(c).headlineSmall?.copyWith(letterSpacing: 8),
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: const InputDecoration(labelText: 'الرقم السري', counterText: ''),
          onChanged: (t) => pin = t,
        ),
        const SizedBox(height: 12),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: C.red),
          onPressed: () =>
              pin.length == 6 ? Navigator.pop(c, true) : showProblem(c, 'اكتب الرقم السري المكون من 6 أرقام'),
          child: const Text('احذف حسابي نهائياً'),
        ),
      ]),
    ),
  );
  if (go != true || !context.mounted) return;
  var wrongPin = false;
  final nav = Navigator.of(context);
  final ok = await attempt(context, () async {
    try {
      await deleteMyAccount(pin);
    } on WrongPin {
      wrongPin = true;
    }
  });
  if (!context.mounted) return;
  if (wrongPin) return showProblem(context, 'الرقم السري غير صحيح. لم يُحذف الحساب.');
  if (ok) {
    showDone(context, 'تم حذف حسابك وبياناتك');
    nav.popUntil((r) => r.isFirst);
  }
}

/// Shown instead of the app while FeedTech has suspended this business (users/{uid}.suspended, set by the
/// owner in the admin dashboard). The rules already stop it from posting; this says why and what to do.
class SuspendedScreen extends StatelessWidget {
  const SuspendedScreen({super.key});
  @override
  Widget build(BuildContext context) => StreamBuilder(
        // The reason is private to the business and staff (moderation/{uid}).
        stream: moderationOf(myUid).snapshots(),
        builder: (context, s) => _page(context, (s.data?.data()?['suspendReason'] ?? '') as String),
      );

  Widget _page(BuildContext context, String reason) => Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                MessageView(
                  icon: Symbols.block_rounded,
                  title: 'تم إيقاف حسابك مؤقتاً',
                  text: reason.isEmpty ? 'لا يمكنك نشر إعلانات أو طلبات أو عروض الآن.' : 'السبب: $reason',
                ),
                Text('للاستفسار أو لإعادة تفعيل الحساب راسلنا على support@feedtech.app',
                    textAlign: TextAlign.center, style: tt(context).bodyMedium),
                const SizedBox(height: 24),
                FilledButton.icon(
                  onPressed: () async {
                    await Drafts.clearAll();
                    await FirebaseAuth.instance.signOut();
                  },
                  icon: const Icon(Symbols.logout_rounded),
                  label: const Text('تسجيل الخروج'),
                ),
                const SizedBox(height: 8),
                TextButton(
                  style: TextButton.styleFrom(foregroundColor: C.red),
                  onPressed: () => deleteAccountFlow(context),
                  child: const Text('حذف الحساب'),
                ),
              ]),
            ),
          ),
        ),
      );
}

/// Edit company info. Saved as a draft while typing, so nothing is lost.
class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key, required this.profile});
  final Json profile;
  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> with DraftForm {
  bool _busy = false;
  @override
  String get draftKey => 'profile';
  @override
  Json defaults() => {
        'company': widget.profile['company'] ?? '',
        'name': widget.profile['name'] ?? '',
        'area': widget.profile['area'] ?? Me.area,
        'gov': widget.profile['gov'] ?? govOf(widget.profile['area'] as String?),
        'kind': kindOf(widget.profile),
        'years': ((widget.profile['years'] ?? 0) as num).toInt(),
        'about': widget.profile['about'] ?? '',
        'materials': List<String>.from((widget.profile['materials'] ?? const []) as List),
        'logo': widget.profile['logo'],
      };

  Widget _field(String key, String label, {int lines = 1, int max = 60}) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: TextFormField(
          key: ValueKey('$key$restored'),
          initialValue: v[key] as String,
          maxLines: lines,
          maxLength: max,
          decoration: InputDecoration(labelText: label, counterText: lines == 1 ? '' : null),
          onChanged: (t) => set(key, t),
        ),
      );

  Future<void> _save() async {
    if ((v['company'] as String).trim().length < 2) return showProblem(context, 'اكتب اسم الشركة');
    if ((v['area'] as String? ?? '').isEmpty) return showProblem(context, 'اختر المحافظة والمدينة');
    setState(() => _busy = true);
    final ok = await attempt(
        context,
        () => db.doc('users/$myUid').update({
              'company': (v['company'] as String).trim(),
              'name': (v['name'] as String).trim(),
              'area': v['area'],
              'gov': v['gov'],
              'kind': v['kind'],
              'role': kinds[v['kind']]!.role,
              'years': v['years'],
              'about': (v['about'] as String).trim(),
              'materials': v['materials'],
              'logo': v['logo'],
            }));
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) return;
    Drafts.clear(draftKey);
    showDone(context, 'تم حفظ بياناتك');
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => IosPage(
        title: 'بيانات الشركة',
        large: false,
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        bottomBar: BottomActions(children: [
          FilledButton(
            onPressed: _busy ? null : _save,
            child: _busy ? const LoadingDots() : const Text('احفظ'),
          ),
        ]),
        children: [
          if (restoredBanner != null) restoredBanner!,
          Center(
            child: InkWell(
              borderRadius: BorderRadius.circular(R.card),
              onTap: () async {
                final b = await pickAvatar(context);
                if (b == null || !context.mounted) return;
                String? id;
                if (await attempt(context, () async => id = await savePhoto(b))) set('logo', id);
              },
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Column(children: [
                  Avatar(v['logo'] as String?, size: 104, kind: v['kind'] as String?),
                  const SizedBox(height: 6),
                  Text('غيّر الصورة أو الشعار', style: tt(context).labelLarge?.copyWith(color: C.green)),
                ]),
              ),
            ),
          ),
          const SizedBox(height: 16),
          _field('company', 'اسم المصنع أو المحل أو الشركة'),
          _field('name', 'اسمك'),
          PlaceTile(
            city: v['area'] as String?,
            gov: v['gov'] as String?,
            onPick: (g, city) {
              set('gov', g);
              set('area', city);
            },
          ),
          const SizedBox(height: 8),
          Options<String>(
            header: 'من أنت؟',
            items: [for (final k in kinds.entries) Opt(k.key, k.value.label, sub: k.value.sub, icon: k.value.icon)],
            selected: v['kind'] as String?,
            onSelect: (k) => set('kind', k),
          ),
          Section(header: 'المنتجات التي تتعاملون فيها', inset: 66, children: [
            for (final c in Catalog.all)
              OptionTile(
                multi: true,
                icon: commodityIcon(c.icon),
                label: c.name,
                selected: (v['materials'] as List).contains(c.id),
                onTap: () {
                  final l = List<String>.from(v['materials'] as List);
                  l.contains(c.id) ? l.remove(c.id) : l.add(c.id);
                  set('materials', l);
                },
              ).asRow(),
          ]),
          Text('منذ كم سنة في السوق؟', style: tt(context).titleMedium),
          const SizedBox(height: 8),
          NumberStepper(value: v['years'] as int, min: 0, max: 100, unit: 'سنة', onChanged: (x) => set('years', x)),
          const SizedBox(height: 16),
          _field('about', 'نبذة عن الشركة (اختياري)', lines: 4, max: 500),
        ],
      );
}

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:feedtech/app/di.dart';
import 'package:feedtech/core/constants/app_constants.dart';
import 'package:feedtech/core/constants/egypt_places.dart';
import 'package:feedtech/core/data/drafts.dart';
import 'package:feedtech/core/data/photo_store.dart';
import 'package:feedtech/core/env/app_env.dart';
import 'package:feedtech/core/theme/app_theme.dart';
import 'package:feedtech/core/utils/arabic.dart';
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
import 'package:feedtech/features/auth/presentation/auth_screens.dart';
import 'package:feedtech/features/catalog/domain/product.dart';
import 'package:feedtech/features/catalog/presentation/product_style.dart';
import 'package:feedtech/features/deals/presentation/deals_screens.dart';
import 'package:feedtech/features/deals/presentation/my_orders_screen.dart';
import 'package:feedtech/features/home/presentation/about_screen.dart';
import 'package:feedtech/features/market/domain/ad.dart';
import 'package:feedtech/features/market/presentation/market_screens.dart';
import 'package:feedtech/features/notifications/presentation/notifications_screen.dart';
import 'package:feedtech/features/moderation/presentation/moderation_widgets.dart';
import 'package:feedtech/features/profile/domain/account.dart';
import 'package:feedtech/features/profile/domain/business.dart';
import 'package:feedtech/features/profile/domain/completeness.dart';
import 'package:feedtech/features/profile/domain/me.dart';
import 'package:feedtech/features/profile/presentation/activation.dart';
import 'package:feedtech/features/profile/presentation/completeness_card.dart';
import 'package:feedtech/features/profile/presentation/verification_screens.dart';
import 'package:feedtech/features/reports/presentation/report_screens.dart';
import 'package:feedtech/features/requests/presentation/requests_screens.dart';
import 'package:feedtech/core/widgets/keyboard.dart';

/// The screen that fills in [item] of my own profile.
Widget profileItemScreen(ProfileItem item) => switch (item) {
      ProfileItem.papers => const PapersScreen(),
      ProfileItem.gallery => ProfileScreen(uid: Me.uid),
      _ => EditProfileScreen(profile: Me.profile, focus: item),
    };

/// "كمّل دلوقتي": straight to what is missing.
void openProfileItem(BuildContext context, ProfileItem item) =>
    item == ProfileItem.gallery ? addProductPhoto(context) : open(context, profileItemScreen(item));

/// Takes or picks a photo of the goods for my company page.
Future<void> addProductPhoto(BuildContext context) async {
  final id = await addPhoto(context);
  if (id == null || !context.mounted) return;
  if (await attempt(context, () => deps.profiles.addToGallery(id)) && context.mounted) {
    showDone(context, 'تمت إضافة الصورة');
  }
}

/// A company page: info, logo, product photos. Your own page (حسابي) also has your lists, settings and sign-out;
/// another business's page belongs to the market, so it is for activated accounts.
class ProfileScreen extends StatelessWidget with MembersOnly {
  const ProfileScreen({super.key, required this.uid});
  final String uid;

  @override
  bool get membersOnly => uid != Me.uid;

  @override
  Widget build(BuildContext context) => LiveOne<Business>(deps.profiles.watch(uid), builder: (context, u) {
        final mine = uid == Me.uid;
        final gallery = u.gallery;
        final mats = u.materials;
        return IosPage(
          title: mine ? 'حسابي' : u.company,
          large: mine,
          refreshable: mine, // the activation and the papers' status
          children: [
            Panel(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Avatar(u.logo, size: 84, kind: u.kind),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(u.company, style: tt(context).titleLarge),
                      if (u.verified) const VerifiedBadge(),
                      if (u.name.isNotEmpty) Text(u.name, style: tt(context).bodyMedium),
                      Text(placeLabel(u.area, u.gov),
                          style: tt(context).bodyMedium?.copyWith(color: C.muted)),
                    ]),
                  ),
                ]),
                const SizedBox(height: 12),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final k in u.kinds)
                    if (kinds[k] != null) Pill(kinds[k]!.label, icon: kinds[k]!.icon),
                  if (u.years > 0) Pill('في السوق منذ ${u.years} سنة', icon: Symbols.history_edu_rounded),
                  for (final m in mats) Pill(Catalog.byId(m).name, icon: commodityIcon(Catalog.byId(m).icon)),
                ]),
                if (u.about.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(u.about, style: tt(context).bodyLarge),
                ],
                if (mine) ...[
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    key: const Key('profile-edit'),
                    onPressed: () => open(context, EditProfileScreen(profile: u)),
                    icon: const Icon(Symbols.edit_rounded),
                    label: const Text('تعديل بيانات الشركة'),
                  ),
                ],
              ]),
            ),
            if (mine) ...[
              const SizedBox(height: 16),
              CompletenessCard(profile: u),
              const ActivationCard(),
              VerificationCard(user: u),
              const SizedBox(height: 8),
              const SubscriptionCard(),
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
                    onTap: () => _viewPhoto(context, p, mine),
                    child: PhotoBox(p, size: 104),
                  ),
                ),
              if (mine)
                InkWell(
                  borderRadius: BorderRadius.circular(R.field),
                  onTap: () => addProductPhoto(context),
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
                    key: const Key('account-my-ads'),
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
                IosTile(
                  key: const Key('account-reports'),
                  icon: Symbols.table_view_rounded,
                  title: 'تقاريري وصادراتي',
                  subtitle: 'ملف إكسل بمشترياتك ومبيعاتك والمدفوع',
                  onTap: () => open(context, const ExportScreen()),
                ),
              ]),
              Section(header: 'الإعدادات', inset: 66, children: [
                // Google and Apple come with the codes sent by hand (or were linked before the backend's).
                if (deps.otp.manual || deps.auth.methods.length > 1)
                  IosTile(
                    key: const Key('account-methods'),
                    icon: Symbols.key_rounded,
                    title: 'طرق الدخول',
                    subtitle: AppEnv.android ? 'رقمك وكلمة السر، وGoogle' : 'رقمك وكلمة السر، وGoogle وApple',
                    onTap: () => open(context, const SignInMethodsScreen()),
                  )
                else
                  IosTile(
                    key: const Key('account-password'),
                    icon: Symbols.password_rounded,
                    title: 'كلمة السر',
                    subtitle: 'غيّر كلمة السر التي تدخل بها',
                    onTap: () => open(context, const ChangePasswordScreen()),
                  ),
                IosTile(
                  icon: Symbols.notifications_rounded,
                  title: 'التنبيهات',
                  subtitle: 'اختر ما يصلك على الهاتف',
                  onTap: () => open(context, const NotificationSettingsScreen()),
                ),
                IosTile(
                  key: const Key('account-blocked'),
                  icon: Symbols.block_rounded,
                  title: 'النشاطات المحظورة',
                  subtitle: 'من حظرتهم لا ترى ما ينشرونه',
                  onTap: () => open(context, const BlockedScreen()),
                ),
              ]),
              Section(header: 'المساعدة والخصوصية', inset: 66, children: [
                IosTile(
                  key: const Key('account-about'),
                  icon: Symbols.info_rounded,
                  title: 'عن فيد تك',
                  subtitle: 'إزاي تشتري وتبيع وتتفاوض',
                  onTap: () => open(context, const AboutScreen()),
                ),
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
                // Guidelines 1.2 and 1.5: a way to reach FeedTech from inside the app.
                IosTile(
                  key: const Key('account-contact'),
                  icon: Symbols.support_agent_rounded,
                  title: 'تواصل معنا',
                  subtitle: AppEnv.supportEmail,
                  trailing: const Icon(Symbols.open_in_new_rounded, color: C.muted, size: 22),
                  onTap: () => launchUrl(Uri(scheme: 'mailto', path: AppEnv.supportEmail, query: 'subject=FeedTech')),
                ),
              ]),
              Section(children: [
                IosTile(
                  key: const Key('account-logout'),
                  icon: Symbols.logout_rounded,
                  title: 'تسجيل الخروج',
                  destructive: true,
                  chevron: false,
                  onTap: () async {
                    if (!await confirm(context, 'هل تريد الخروج من حسابك؟ ستدخل مرة أخرى برقم هاتفك وكلمة السر.',
                        yes: 'نعم، اخرج')) {
                      return;
                    }
                    if (context.mounted) Navigator.of(context).popUntil((r) => r.isFirst);
                    await deps.push.forget();
                    await deps.auth.signOut();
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
              Live<List<Ad>>(deps.ads.watchBySeller(uid), loading: const SkeletonList(count: 2), builder: (context, all) {
                final now = DateTime.now();
                final ads = [for (final a in all) if (a.isLiveAt(now)) a];
                return ads.isEmpty
                    ? Text('لا توجد إعلانات الآن', style: tt(context).bodyMedium?.copyWith(color: C.muted))
                    : Column(children: [for (final a in ads) AdCard(ad: a)]);
              }),
            ],
          ],
        );
      });

  void _viewPhoto(BuildContext context, String id, bool mine) => showDialog<void>(
        context: context,
        builder: (c) => Dialog(
          insetPadding: const EdgeInsets.all(12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(R.sheet)),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Padding(padding: const EdgeInsets.all(8), child: PhotoBox(id, size: MediaQuery.sizeOf(c).width - 60)),
            if (mine)
              TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: C.red),
                onPressed: () async {
                  Navigator.pop(c);
                  if (await confirm(context, 'هل تحذف هذه الصورة؟', destructive: true, yes: 'نعم، احذفها') &&
                      context.mounted) {
                    await attempt(context, () => deps.profiles.removeFromGallery(id));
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

/// Asks twice (a confirmation, then the password) and deletes the account. Also offered to suspended accounts.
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
  var password = '';
  // Apple asks again itself: on phones whenever it is linked (on iPhone its answer also withdraws FeedTech's Apple
  // access), and on the web for an account without a password.
  final m = deps.auth.methods;
  if (!m.contains('password') || (m.contains('apple.com') && !kIsWeb)) return _delete(context, '');
  final go = await showSheet<bool>(
    context,
    title: 'تأكيد حذف الحساب',
    builder: (c) => SingleChildScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // Accounts made before passwords still use their 6-digit PIN here.
        Text('اكتب كلمة السر لتأكيد أنك صاحب الحساب.', style: tt(c).bodyLarge),
        const SizedBox(height: 12),
        PasswordField(
          key: const Key('delete-password'),
          controller: TextEditingController(),
          hint: 'كلمة السر',
          onChanged: (t) => password = westernDigits(t),
          onDone: closeKeyboard, // never deletes from the keyboard
        ),
      ]),
    ),
    action: (c) => FilledButton(
      style: FilledButton.styleFrom(backgroundColor: C.red),
      onPressed: () => password.isNotEmpty ? Navigator.pop(c, true) : showProblem(c, 'اكتب كلمة السر'),
      child: const Text('احذف حسابي نهائياً'),
    ),
  );
  if (go != true || !context.mounted) return;
  await _delete(context, password);
}

Future<void> _delete(BuildContext context, String password) async {
  String? problem; // empty: Google's or Apple's sheet was closed, nothing to say
  final nav = Navigator.of(context);
  final ok = await attempt(context, () async {
    try {
      await deps.push.forget();
      await deps.profiles.deleteAccount(password);
    } on AuthFailure catch (e) {
      if (const {'wrong-password', 'invalid-credential', 'invalid-login-credentials'}.contains(e.code)) {
        problem = 'كلمة السر غير صحيحة. لم يُحذف الحساب.';
      } else if (e.code == 'apple-again' || e.code == 'google-again' || signInCancelled(e)) {
        problem = signInCancelled(e) ? '' : authMessage(e);
      } else {
        rethrow;
      }
    }
  });
  if (!context.mounted) return;
  if (problem != null) return problem!.isEmpty ? null : showProblem(context, problem!);
  if (ok) {
    showDone(context, 'تم حذف حسابك وبياناتك');
    nav.popUntil((r) => r.isFirst);
  }
}

/// Shown instead of the app while staff have refused the account or switched it off (accounts/{uid}). Pending and
/// expired accounts get the app's free part instead (activation.dart).
class AccountGateScreen extends StatelessWidget {
  const AccountGateScreen({super.key, required this.access, required this.onRefresh});
  final Access access;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final (icon, title, text) = switch (access) {
      Access.rejected => (
          Symbols.cancel_rounded,
          'تعذّر تفعيل الحساب',
          'لم نتمكن من تفعيل حسابك. يرجى التواصل مع فريق خدمة العملاء.',
        ),
      _ => (Symbols.lock_rounded, 'الحساب غير مفعّل', 'حسابك غير مفعّل حالياً. يرجى التواصل مع فريق خدمة العملاء.'),
    };
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                MessageView(icon: icon, title: title, text: text),
                const SupportLink(),
                const SizedBox(height: 16),
                ActionButton(onPressed: () async => onRefresh(), icon: Symbols.refresh_rounded, label: 'تحديث'),
                const SizedBox(height: 8),
                ActionButton(
                  kind: ButtonKind.outlined,
                  onPressed: () async {
                    await deps.push.forget();
                    await deps.auth.signOut();
                  },
                  icon: Symbols.logout_rounded,
                  label: 'تسجيل الخروج',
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
      ),
    );
  }
}

/// حسابي, while the account is active: until when.
class SubscriptionCard extends StatelessWidget {
  const SubscriptionCard({super.key});

  // Pulled to refresh, the card builds again: a new listener, read from the server (the card stays meanwhile).
  Stream<Account?> _account(BuildContext context) {
    Refresh.of(context);
    return deps.profiles.watchAccount(Me.uid);
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<Account?>(
        stream: _account(context),
        builder: (context, s) {
          final a = s.data;
          final end = a?.expiresAt;
          if (a == null || accessFor(a, DateTime.now()) != Access.home) return const SizedBox.shrink();
          final left = end == null ? null : daysLeft(end, DateTime.now());
          return Panel(
            key: const Key('subscription-card'),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Icon(Symbols.verified_user_rounded, color: (left ?? 99) <= 3 ? C.goldInk : C.green),
                const SizedBox(width: 8),
                Text('تفعيل الحساب', style: tt(context).titleMedium),
              ]),
              const SizedBox(height: 6),
              Text(
                end == null
                    ? 'حسابك مفعّل.'
                    : 'مفعّل حتى ${dateText(end)} ${end.year}، ${switch (left!) {
                        <= 0 => 'وينتهي اليوم',
                        1 => 'باقٍ يوم واحد',
                        2 => 'باقٍ يومان',
                        < 11 => 'باقٍ $left أيام',
                        _ => 'باقٍ $left يوماً',
                      }}.',
                key: const Key('subscription-end'),
                style: tt(context).bodyLarge,
              ),
            ]),
          );
        },
      );
}

/// Shown instead of the app while FeedTech has suspended this business (users/{uid}.suspended, set by the
/// owner in the admin dashboard). The rules already stop it from posting; this says why and what to do.
class SuspendedScreen extends StatelessWidget {
  const SuspendedScreen({super.key});
  @override
  Widget build(BuildContext context) => StreamBuilder<Review?>(
        // The reason is private to the business and staff (moderation/{uid}).
        stream: deps.profiles.watchReview(),
        builder: (context, s) => _page(context, s.data?.suspendReason ?? ''),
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
                ActionButton(
                  onPressed: () async {
                    await deps.push.forget();
                    await deps.auth.signOut();
                  },
                  icon: Symbols.logout_rounded,
                  label: 'تسجيل الخروج',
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

/// Edit company info, scrolled to [focus]. Saved as a draft while typing, so nothing is lost.
class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key, required this.profile, this.focus});
  final Business profile;
  final ProfileItem? focus;
  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> with DraftForm {
  @override
  String get draftKey => 'profile';
  @override
  Map<String, dynamic> defaults() {
    final p = widget.profile;
    return {
      'company': p.company,
      'name': p.name,
      'area': p.area.isEmpty ? Me.area : p.area,
      'gov': p.gov.isEmpty ? govOf(p.area) : p.gov,
      'kinds': p.kinds,
      'years': p.years,
      'about': p.about,
      'materials': p.materials,
      'logo': p.logo,
    };
  }

  final _target = GlobalKey();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final c = _target.currentContext;
      if (c != null) Scrollable.ensureVisible(c, alignment: 0.05, duration: Motion.of(c), curve: Motion.curve);
    });
  }

  Widget _part(ProfileItem item, Widget child) => KeyedSubtree(key: item == widget.focus ? _target : null, child: child);

  // A draft saved before several kinds were allowed has `kind` instead.
  List<String> get _kinds => sortedKinds([for (final k in (v['kinds'] as List?) ?? [v['kind'] ?? 'trader']) '$k']);

  String? _fieldError(String key) => _shown.contains(key) ? _problemOf(key) : null;
  final _shown = <String>{};

  String? _problemOf(String key) => switch (key) {
        'company' => Validate.text(v['company'] as String, required: 'اكتب اسم الشركة أو النشاط', max: Limits.company, min: 2),
        'name' => Validate.text(v['name'] as String, required: 'اكتب اسمك', max: Limits.name, min: 2),
        'about' => Validate.text(v['about'] as String, max: Limits.about),
        _ => null,
      };

  BusinessInput get _input => BusinessInput(
        company: (v['company'] as String).trim(),
        name: (v['name'] as String).trim(),
        kinds: _kinds,
        role: roleOf(_kinds),
        area: v['area'] as String? ?? '',
        gov: v['gov'] as String? ?? '',
        materials: List<String>.from(v['materials'] as List),
        logo: v['logo'] as String?,
        years: v['years'] as int,
        about: (v['about'] as String).trim(),
      );

  Widget _field(String key, String label, {int lines = 1, int max = Limits.name}) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Focus(
            key: ValueKey('profile-$key'),
            onFocusChange: (f) {
              if (!f) setState(() => _shown.add(key)); // checked when the user leaves the field
            },
            child: TextFormField(
              key: ValueKey('$key$restored'),
              initialValue: v[key] as String,
              maxLines: lines,
              textInputAction: lines > 1 ? TextInputAction.newline : TextInputAction.next,
              onEditingComplete: lines > 1 ? null : nextField,
              maxLength: max,
              decoration: InputDecoration(labelText: label, counterText: lines == 1 ? '' : null),
              onChanged: (t) => set(key, t),
            ),
          ),
          FieldError(_fieldError(key), tick: errorTick),
        ]),
      );

  Future<void> _save() async {
    _shown.addAll(['company', 'name', 'about']);
    if (fail(_input.problem())) return;
    final ok = await attempt(context, () => deps.profiles.update(_input));
    if (!ok || !mounted) return;
    Drafts.clear(draftKey);
    showDone(context, 'تم حفظ بياناتك');
    closeScreen(context);
  }

  @override
  Widget build(BuildContext context) => IosPage(
        title: 'بيانات الشركة',
        large: false,
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        bottomBar: BottomActions(children: [ActionButton(key: const Key('profile-save'), onPressed: _save, label: 'احفظ')]),
        // One column, so every part is built and can be scrolled to.
        children: [Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (restoredBanner != null) restoredBanner!,
          Center(
            child: InkWell(
              borderRadius: BorderRadius.circular(R.card),
              onTap: () async {
                final b = await pickAvatar(context);
                if (b == null || !context.mounted) return;
                String? id;
                if (await attempt(context, () async => id = await savePhoto(b, logo: true))) set('logo', id);
              },
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Column(children: [
                  Avatar(v['logo'] as String?, size: 104, kind: v['kind'] as String?),
                  const SizedBox(height: 6),
                  Text((v['logo'] as String? ?? '').isEmpty ? photoLabel : 'غيّر الصورة أو اللوجو',
                      textAlign: TextAlign.center, style: tt(context).labelLarge?.copyWith(color: C.green)),
                  Text(photoHint, textAlign: TextAlign.center, style: tt(context).bodySmall),
                ]),
              ),
            ),
          ),
          const SizedBox(height: 16),
          _field('company', 'اسم المصنع أو المحل أو الشركة *', max: Limits.company),
          _field('name', 'اسمك *'),
          PlaceTile(
            city: v['area'] as String?,
            gov: v['gov'] as String?,
            onPick: (g, city) {
              set('gov', g);
              set('area', city);
            },
          ),
          const SizedBox(height: 8),
          KindsPicker(
            header: 'من أنت؟ (واحد أو أكثر)',
            selected: _kinds,
            // At least one stays chosen.
            onChanged: (l) => l.isEmpty ? Haptic.warn() : set('kinds', l),
          ),
          _part(ProfileItem.products, Section(header: 'المنتجات التي تتعاملون فيها', inset: 66, children: [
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
          ])),
          _part(ProfileItem.years, Text('منذ كم سنة في السوق؟', style: tt(context).titleMedium)),
          const SizedBox(height: 8),
          NumberStepper(value: v['years'] as int, min: 0, max: 100, unit: 'سنة', onChanged: (x) => set('years', x)),
          const SizedBox(height: 16),
          _part(ProfileItem.about, _field('about', 'نبذة عن الشركة (اختياري)', lines: 4, max: Limits.about)),
          FieldError(error, tick: errorTick),
        ])],
      );
}

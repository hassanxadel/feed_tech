// Who may use what. Every phone-verified account has the free part at once: home, البورصة (daily averages), حسابي.
// The market and the requests need an activated account (accounts/{uid} active and before expiresAt); firestore.rules
// refuse the same reads and writes, so this only decides what to show.
//
// FeedTech activates accounts by hand after a WhatsApp chat. Nothing here names a price, a plan or a way to pay
// (Google Play payments policy, App Store 3.1.1): those details are sent on WhatsApp only, outside the app.

import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:url_launcher/link.dart';

import 'package:feedtech/app/di.dart';
import 'package:feedtech/core/constants/app_constants.dart';
import 'package:feedtech/core/env/app_env.dart';
import 'package:feedtech/core/theme/app_theme.dart';
import 'package:feedtech/core/utils/phone.dart';
import 'package:feedtech/core/widgets/feedback.dart';
import 'package:feedtech/core/widgets/info_widgets.dart';
import 'package:feedtech/core/widgets/ios.dart';
import 'package:feedtech/core/widgets/motion.dart';
import 'package:feedtech/features/profile/domain/account.dart';
import 'package:feedtech/features/profile/domain/me.dart';
import 'package:feedtech/features/profile/presentation/profile_screens.dart' show deleteAccountFlow;

/// A screen for activated accounts only. [open] shows the activation popup instead while the account is not active.
mixin MembersOnly on Widget {
  bool get membersOnly => true;
}

/// The signed-in account's access, live from accounts/{uid} (ProfileGate in lib/app/auth_gate.dart).
abstract final class Membership {
  static final access = ValueNotifier<Access>(Access.pending);
  static bool get active => access.value == Access.home;
}

/// What an activated account can do: no price, no plan name.
const memberFeatures = [
  (Symbols.storefront_rounded, 'عرض بضاعتك في السوق'),
  (Symbols.factory_rounded, 'الشراء من المصانع والتجار'),
  (Symbols.price_check_rounded, 'أسعار كل مصنع ومورد'),
  (Symbols.assignment_rounded, 'الطلبات وطلبات الأسعار'),
  (Symbols.handshake_rounded, 'التفاوض والطلبيات'),
  (Symbols.call_rounded, 'تواصل مباشر بالاتصال والواتساب'),
];

/// Typed into the WhatsApp chat with customer service, so staff know who asks.
String activationMessage({required bool again}) {
  final roles = [for (final k in Me.profile.kinds) kinds[k]?.label ?? k].join('، ');
  return '${again ? 'أهلاً فيد تك، عايز أعيد تفعيل حسابي وأعرف التفاصيل.' : 'أهلاً فيد تك، عايز أفعّل حسابي وأعرف التفاصيل.'}\n'
      'الاسم: ${Me.name}\n'
      'النشاط: ${Me.company}\n'
      'النوع: $roles\n'
      'رقمي: ${localPhone(Me.phone)}';
}

/// Customer service's WhatsApp chat: the app on iPhone, wa.me elsewhere (WhatsApp or WhatsApp Business on Android,
/// WhatsApp Web on a laptop).
Uri supportChat(String digits, String text) => AppEnv.ios ? whatsappAppUri(digits, text) : whatsappWebUri(digits, text);

/// A WhatsApp chat with customer service (config/subscription.supportPhone), [message] typed in. A real link, followed
/// inside the tap: Safari and installed web apps refuse to open another app after a wait. Without a number it says
/// where to find support instead.
class SupportLink extends StatefulWidget {
  const SupportLink({
    super.key,
    this.message = 'أهلاً، عندي استفسار عن حسابي في فيد تك',
    this.label = 'تواصل معنا على واتساب',
    this.primary = false,
    this.onOpen,
  });
  final String message, label;

  /// The big filled button of the activation panel; otherwise a text button.
  final bool primary;

  /// Called right after the chat is opened, in the same tap.
  final VoidCallback? onOpen;

  @override
  State<SupportLink> createState() => _SupportLinkState();
}

class _SupportLinkState extends State<SupportLink> {
  late final Future<Plan> _plan = deps.profiles.plan().catchError((Object _) => const Plan());

  Widget _button(VoidCallback? onPressed) {
    const icon = FaIcon(FontAwesomeIcons.whatsapp, size: 22);
    return widget.primary
        ? FilledButton.icon(
            key: const Key('support-whatsapp'),
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
            onPressed: onPressed,
            icon: icon,
            label: Text(widget.label))
        : TextButton.icon(key: const Key('support-whatsapp'), onPressed: onPressed, icon: icon, label: Text(widget.label));
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Plan>(
        future: _plan,
        builder: (context, p) {
          if (!p.hasData) return _button(null); // the number is not here yet
          final digits = intlDigits(p.data!.supportPhone);
          if (digits == null) {
            return Padding(
              key: const Key('support-missing'),
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text('تواصل معانا من صفحة الدعم',
                  textAlign: TextAlign.center, style: tt(context).bodyMedium?.copyWith(color: C.muted)),
            );
          }
          return Link(
            uri: supportChat(digits, widget.message),
            target: LinkTarget.blank,
            builder: (context, follow) => _button(follow == null
                ? null
                : () {
                    follow(); // in this same tap
                    widget.onOpen?.call();
                  }),
          );
        },
      );
}

/// "حسابك لسه مش مفعّل": what an activated account can do, a WhatsApp chat to ask for it, "تحديث", sign-out and
/// account deletion. The popup on locked screens and the card in حسابي; the same words on every platform.
class ActivationPanel extends StatelessWidget {
  const ActivationPanel({super.key, this.popup = false});

  /// In the popup: its own title and a "بعدين" button that closes it.
  final bool popup;

  bool get _again => Membership.access.value == Access.expired;

  /// Re-reads the account from the server; activated by now, the market opens at once.
  Future<void> _refresh(BuildContext context) async {
    try {
      final a = await deps.profiles.watchAccount(Me.uid).first.timeout(const Duration(seconds: 20));
      final access = accessFor(a, DateTime.now());
      Membership.access.value = access; // ProfileGate's own listener says the same a moment later
      if (!context.mounted) return;
      if (access == Access.home) {
        if (popup) _close(context); // already closed if the live answer came first
        showDone(context, 'تم تفعيل حسابك');
      } else {
        showInfo(context, 'حسابك لسه مش مفعّل. سيصلك إشعار فور تفعيله.');
      }
    } catch (_) {
      if (context.mounted) showProblem(context, 'تعذّر التحديث. تأكد من الإنترنت وحاول مرة أخرى.');
    }
  }

  Future<void> _signOut(BuildContext context) async {
    if (popup) Navigator.of(context).pop();
    await deps.push.forget();
    await deps.auth.signOut();
  }

  @override
  Widget build(BuildContext context) {
    final again = _again;
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Center(child: IconCircle(Symbols.lock_rounded, size: popup ? 72 : 56, color: C.goldInk, bg: C.goldBg)),
      const SizedBox(height: 12),
      Text(
        popup ? 'السوق متاح للحسابات المفعّلة' : (again ? 'حسابك محتاج إعادة تفعيل' : 'حسابك لسه مش مفعّل'),
        key: const Key('activation-title'),
        textAlign: TextAlign.center,
        style: tt(context).titleLarge,
      ),
      const SizedBox(height: 6),
      Text(
        popup
            ? '${again ? 'حسابك محتاج إعادة تفعيل.' : 'حسابك لسه مش مفعّل.'} كلّمنا على واتساب وفريق فيد تك هيفعّل حسابك.'
            : 'السوق والطلبات متاحين للحسابات المفعّلة. كلّمنا على واتساب وفريق فيد تك هيفعّل حسابك.',
        textAlign: TextAlign.center,
        style: tt(context).bodyMedium?.copyWith(color: C.muted),
      ),
      const SizedBox(height: 14),
      for (final (icon, text) in memberFeatures)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(children: [
            Icon(icon, size: 22, color: C.green),
            const SizedBox(width: 10),
            Expanded(child: Text(text, style: tt(context).bodyLarge)),
          ]),
        ),
      const SizedBox(height: 8),
      SupportLink(
        primary: true,
        label: again ? 'اطلب إعادة التفعيل على واتساب' : 'اطلب التفعيل على واتساب',
        message: activationMessage(again: again),
        // For staff: "طلب تفعيل" in the dashboard's waiting list. Extra, so a failure says nothing.
        onOpen: () => deps.profiles.requestActivation().catchError((Object _) {}),
      ),
      const SizedBox(height: 8),
      ActionButton(
        key: const Key('activation-refresh'),
        kind: ButtonKind.outlined,
        onPressed: () => _refresh(context),
        icon: Symbols.refresh_rounded,
        label: 'تحديث',
      ),
      if (popup) ...[
        const SizedBox(height: 4),
        TextButton(key: const Key('activation-later'), onPressed: () => Navigator.of(context).pop(), child: const Text('بعدين')),
      ],
      const SizedBox(height: 4),
      // Wraps on a narrow phone: the theme gives text buttons a wide minimum.
      Wrap(alignment: WrapAlignment.center, children: [
        TextButton(
          key: const Key('activation-logout'),
          style: TextButton.styleFrom(foregroundColor: C.muted),
          onPressed: () => _signOut(context),
          child: const Text('تسجيل الخروج'),
        ),
        TextButton(
          key: const Key('activation-delete'),
          style: TextButton.styleFrom(foregroundColor: C.red),
          onPressed: () => deleteAccountFlow(context),
          child: const Text('حذف الحساب'),
        ),
      ]),
    ]);
  }
}

/// Closes the popup [context] is in, unless it is already closing.
void _close(BuildContext context) {
  final route = ModalRoute.of(context);
  if (route != null && route.isCurrent) Navigator.of(context).pop();
}

/// The centered popup a locked tab or screen shows instead of opening. It closes by itself when staff activate the
/// account while it is open.
Future<void> showActivation(BuildContext context) {
  Haptic.warn();
  return showDialog<void>(
    context: context,
    builder: (c) => _ClosesWhenActive(child: Dialog(
      key: const Key('activation-popup'),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(R.sheet)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: const SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(20, 24, 20, 12),
          child: ActivationPanel(popup: true),
        ),
      ),
    )),
  );
}

class _ClosesWhenActive extends StatefulWidget {
  const _ClosesWhenActive({required this.child});
  final Widget child;
  @override
  State<_ClosesWhenActive> createState() => _ClosesWhenActiveState();
}

class _ClosesWhenActiveState extends State<_ClosesWhenActive> {
  void _changed() {
    if (Membership.active && mounted) _close(context);
  }

  @override
  void initState() {
    super.initState();
    Membership.access.addListener(_changed);
  }

  @override
  void dispose() {
    Membership.access.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// حسابي while the account is not active: the same panel, as a card.
class ActivationCard extends StatelessWidget {
  const ActivationCard({super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<Access>(
        valueListenable: Membership.access,
        builder: (context, access, _) => access == Access.home
            ? const SizedBox.shrink()
            : const Panel(key: Key('activation-card'), child: ActivationPanel()),
      );
}

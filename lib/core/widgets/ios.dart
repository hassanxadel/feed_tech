// iOS building blocks used by every screen: large-title pages with pull-to-refresh, inset grouped
// sections and rows, a sticky bottom action bar, sheets, action sheets, alerts, a date wheel and haptics.
// Everything mirrors for Arabic (right to left) through Directionality.

import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:feedtech/core/env/app_env.dart';
import 'package:feedtech/core/theme/app_theme.dart';
import 'package:feedtech/core/widgets/feedback.dart';
import 'package:feedtech/features/profile/presentation/activation.dart';

TextTheme _tt(BuildContext c) => Theme.of(c).textTheme;

/// Light haptics on main actions (no-ops on the web).
class Haptic {
  static void tap() => HapticFeedback.lightImpact();
  static void select() => HapticFeedback.selectionClick();
  static void success() => HapticFeedback.mediumImpact();
  static void warn() => HapticFeedback.heavyImpact();
}

bool _rtl(BuildContext c) => Directionality.of(c) == TextDirection.rtl;

/// "Forward" chevron for rows (points left in Arabic).
IconData forwardIcon(BuildContext c) => _rtl(c) ? Symbols.chevron_left_rounded : Symbols.chevron_right_rounded;

const _hairline = BorderSide(color: C.line, width: 0.6);

/// A screen in the iOS style. With [large] (default) the title is large and shrinks into the
/// navigation bar on scroll; pushed screens get a "رجوع" back button and swipe-back.
/// [refreshable] adds pull-to-refresh: every Live() on the page listens again (Firestore reads it from the server),
/// and [onRefresh] reloads what is not a Live(): a list controller, a report read once. Then "تم التحديث", or what
/// went wrong. [slivers] instead of [children]: a page with its own pinned header under the bar (home).
class IosPage extends StatefulWidget {
  const IosPage({
    super.key,
    required this.title,
    this.children = const [],
    this.slivers,
    this.trailing,
    this.leading,
    this.refreshable = false,
    this.bottomBar,
    this.large = true,
    this.padding = const EdgeInsets.fromLTRB(16, 8, 16, 32),
    this.titleWidget,
    this.onRefresh,
  });
  final String title;
  final List<Widget> children;
  final List<Widget>? slivers;
  final Widget? trailing, leading, bottomBar, titleWidget;
  final bool refreshable, large;
  final EdgeInsets padding;
  final Future<void> Function()? onRefresh;
  @override
  State<IosPage> createState() => _IosPageState();
}

/// Pull-to-refresh, for the Live() widgets below a page: how many times it was pulled, and where each one hands
/// the wait for its new data.
class Refresh extends InheritedWidget {
  const Refresh({super.key, required this.gen, required this.wait, required super.child});
  final int gen;
  final void Function(Future<void>) wait;
  static Refresh? of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<Refresh>();
  @override
  bool updateShouldNotify(Refresh oldWidget) => gen != oldWidget.gen;
}

class _IosPageState extends State<IosPage> {
  var _gen = 0;
  final _waits = <Future<bool>>[];

  // Caught at once: an error nobody listens to yet would escape as an uncaught one.
  Future<bool> _ok(Future<void> f) => f.then((_) => true, onError: (Object _) => false);

  Future<void> _refresh() async {
    Haptic.select();
    if (!await Net.online()) {
      if (mounted) showProblem(context, 'لا يوجد اتصال بالإنترنت. اتصل بالإنترنت ثم اسحب للتحديث.');
      return;
    }
    _waits.clear();
    setState(() => _gen++); // every Live() below listens again, keeping its rows until the new ones come
    final own = widget.onRefresh == null ? null : _ok(widget.onRefresh!());
    await WidgetsBinding.instance.endOfFrame; // by now each Live() has handed its wait
    final ok = await Future.wait([..._waits, if (own != null) own])
        .timeout(const Duration(seconds: 20), onTimeout: () => const [false]);
    if (!mounted) return;
    ok.every((x) => x)
        ? showDone(context, 'تم التحديث', short: true)
        : showProblem(context, 'تعذّر التحديث. تأكد من الاتصال بالإنترنت ثم حاول مرة أخرى.');
  }

  // On iPhones, iPads and Macs the iOS control, elsewhere Android's; both in the app's green. [top]: where the
  // page's content starts below the bars, for Android's circle.
  Widget _scope(Widget scroll, {double top = 0}) => Refresh(
        gen: _gen,
        wait: (f) => _waits.add(_ok(f)),
        child: !widget.refreshable || AppEnv.appleDevice
            ? scroll
            : RefreshIndicator(
                key: const Key('page-refresh'),
                onRefresh: _refresh,
                color: C.green,
                backgroundColor: Colors.white,
                edgeOffset: top,
                child: scroll),
      );

  bool get _iosControl => widget.refreshable && AppEnv.appleDevice;

  // Room for the tab bar (pages scroll behind it) and the home indicator.
  Widget _bottomSpace(BuildContext c) => SliverToBoxAdapter(child: SizedBox(height: MediaQuery.paddingOf(c).bottom));

  @override
  Widget build(BuildContext context) {
    final canPop = ModalRoute.of(context)?.canPop ?? false;
    final body = widget.slivers ??
        [SliverPadding(padding: widget.padding, sliver: SliverList.list(children: widget.children))];
    if (!widget.large) {
      return Scaffold(
        appBar: CupertinoNavigationBar(
          middle: widget.titleWidget ?? Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis),
          leading: widget.leading,
          trailing: widget.trailing,
          previousPageTitle: canPop ? 'رجوع' : null,
          automaticallyImplyLeading: canPop,
          backgroundColor: const Color(0xF2FFFFFF),
          border: widget.slivers == null ? const Border(bottom: _hairline) : null, // else the pinned header has it
        ),
        body: _scope(CustomScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          physics: pagePhysics,
          slivers: [
            if (_iosControl) CupertinoSliverRefreshControl(onRefresh: _refresh, builder: _spinner),
            ...body,
            _bottomSpace(context),
          ],
        )),
        bottomNavigationBar: widget.bottomBar,
      );
    }
    return Scaffold(
      body: _scope(top: MediaQuery.paddingOf(context).top + 96, CustomScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        physics: pagePhysics,
        slivers: [
          CupertinoSliverNavigationBar(
            largeTitle: widget.titleWidget ?? Text(widget.title),
            middle: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis),
            alwaysShowMiddle: false,
            leading: widget.leading,
            trailing: widget.trailing,
            previousPageTitle: canPop ? 'رجوع' : null,
            automaticallyImplyLeading: canPop,
            backgroundColor: const Color(0xF2FFFFFF),
            border: const Border(bottom: _hairline),
            stretch: !_iosControl, // a stretching title would take the pull, and the spinner never showed
          ),
          if (_iosControl) CupertinoSliverRefreshControl(onRefresh: _refresh, builder: _spinner),
          ...body,
          _bottomSpace(context),
        ],
      )),
      bottomNavigationBar: widget.bottomBar,
    );
  }
}

/// Scrolling of the app's pages: iOS's bounce on iPhones, iPads and Macs, Android's own edge elsewhere. Under the
/// bounce, Android's refresh circle needed a pull of about half the screen; at Android's edge, a quarter.
ScrollPhysics get pagePhysics => AlwaysScrollableScrollPhysics(
    parent: AppEnv.appleDevice ? const BouncingScrollPhysics() : const ClampingScrollPhysics());

// The iOS pull-to-refresh spinner, in the app's green.
Widget _spinner(BuildContext context, RefreshIndicatorMode mode, double pulled, double trigger, double _) => Center(
      child: switch (mode) {
        RefreshIndicatorMode.inactive => null,
        RefreshIndicatorMode.drag => CupertinoActivityIndicator.partiallyRevealed(
            radius: 14, color: C.green, progress: (pulled / trigger).clamp(0.0, 1.0)),
        _ => const CupertinoActivityIndicator(radius: 14, color: C.green),
      },
    );

/// The page's main action(s), pinned above the home indicator, or above the keyboard while it is open (Scaffold leaves
/// its bottom bar behind the keyboard), with a frosted background.
class BottomActions extends StatelessWidget {
  const BottomActions({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: ClipRect(
          child: BackdropFilter(
            filter: ui.ImageFilter.blur(sigmaX: 20, sigmaY: 20),
            child: DecoratedBox(
              decoration: const BoxDecoration(color: Color(0xEFFFFFFF), border: Border(top: _hairline)),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                  child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    for (final (i, w) in children.indexed) ...[if (i > 0) const SizedBox(height: 8), w],
                  ]),
                ),
              ),
            ),
          ),
        ),
      );
}

/// iOS Settings-style icon: a white symbol on a coloured rounded square.
class IconSquare extends StatelessWidget {
  const IconSquare(this.icon, {super.key, this.color = C.green, this.onColor = Colors.white, this.size = 36});
  final IconData icon;
  final Color color, onColor;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(size * 0.26)),
        child: Icon(icon, color: onColor, size: size * 0.6, fill: 1, weight: 500),
      );
}

/// An inset grouped section: an optional header, rounded grey cells with hairline separators,
/// and an optional footer note.
class Section extends StatelessWidget {
  const Section({super.key, this.header, this.footer, required this.children, this.inset = 16, this.trailing});
  final String? header, footer;
  final List<Widget> children;
  final double inset; // where separators start (after the icon when rows have one)
  final Widget? trailing; // e.g. "عرض الكل" next to the header
  @override
  Widget build(BuildContext context) {
    // Empty placeholders (a hidden row returns SizedBox()) get no separator.
    final rows = children
        .where((w) => !(w is SizedBox && w.child == null && (w.width ?? 0) == 0 && (w.height ?? 0) == 0))
        .toList();
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (header != null || trailing != null)
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(4, 0, 0, 8),
            child: Row(children: [
              if (header != null) Expanded(child: Text(header!, style: _tt(context).titleMedium)),
              if (trailing != null) trailing!,
            ]),
          ),
        ClipRRect(
          borderRadius: BorderRadius.circular(R.card),
          child: ColoredBox(
            color: C.group,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final (i, w) in rows.indexed) ...[
                if (i > 0)
                  Padding(
                    padding: EdgeInsetsDirectional.only(start: inset),
                    child: const Divider(height: 0.8, thickness: 0.8, color: Color(0xFFDCDFE4)),
                  ),
                w,
              ],
            ]),
          ),
        ),
        if (footer != null)
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(4, 8, 4, 0),
            child: Text(footer!, style: _tt(context).bodySmall),
          ),
      ]),
    );
  }
}

/// One row in a [Section]: icon square, title and subtitle, optional value, badge and chevron.
class IosTile extends StatelessWidget {
  const IosTile({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    this.leading,
    this.iconColor = C.green,
    this.value,
    this.trailing,
    this.onTap,
    this.badge = 0,
    this.destructive = false,
    this.selected = false,
    this.chevron,
  });
  final String title;
  final String? subtitle, value;
  final IconData? icon;
  final Widget? leading; // instead of [icon], e.g. a round company photo
  final Color iconColor;
  final Widget? trailing;
  final VoidCallback? onTap;
  final int badge;
  final bool destructive, selected;
  final bool? chevron;
  @override
  Widget build(BuildContext context) {
    final showChevron = chevron ?? (onTap != null && trailing == null);
    return Semantics(
      button: onTap != null,
      selected: selected,
      child: Material(
        color: selected ? C.greenBg : Colors.transparent,
        child: InkWell(
          onTap: onTap == null
              ? null
              : () {
                  Haptic.tap();
                  onTap!();
                },
          highlightColor: C.pressed,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 60),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(children: [
                if (leading != null) ...[leading!, const SizedBox(width: 14)] else if (icon != null) ...[
                  IconSquare(icon!, color: destructive ? C.red : iconColor),
                  const SizedBox(width: 14),
                ],
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                    Text(title,
                        style: _tt(context).titleSmall?.copyWith(
                            color: destructive ? C.red : C.ink, fontWeight: FontWeight.w600, fontSize: 18.5)),
                    if (subtitle != null) Text(subtitle!, style: _tt(context).bodySmall),
                  ]),
                ),
                if (value != null) ...[
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(value!,
                        textAlign: TextAlign.end, style: _tt(context).bodyMedium?.copyWith(color: C.muted)),
                  ),
                ],
                if (badge > 0) ...[const SizedBox(width: 8), CountBadge(badge)],
                if (trailing != null) ...[const SizedBox(width: 8), trailing!],
                if (showChevron) ...[const SizedBox(width: 4), Icon(forwardIcon(context), color: C.edge, size: 24)],
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// A small red count badge ("3").
class CountBadge extends StatelessWidget {
  const CountBadge(this.n, {super.key});
  final int n;
  @override
  Widget build(BuildContext context) => Container(
        constraints: const BoxConstraints(minWidth: 26),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: const BoxDecoration(color: C.alert, borderRadius: BorderRadius.all(Radius.circular(13))),
        child: Text('$n', textAlign: TextAlign.center, style: _tt(context).labelSmall?.copyWith(color: Colors.white)),
      );
}

/// A row with an iOS switch.
class SwitchTile extends StatelessWidget {
  const SwitchTile({super.key, required this.title, this.subtitle, this.icon, required this.value, required this.onChanged});
  final String title;
  final String? subtitle;
  final IconData? icon;
  final bool value;
  final ValueChanged<bool> onChanged;
  @override
  Widget build(BuildContext context) => IosTile(
        title: title,
        subtitle: subtitle,
        icon: icon,
        chevron: false,
        onTap: () => onChanged(!value),
        trailing: CupertinoSwitch(
          value: value,
          activeColor: C.green,
          onChanged: (v) {
            Haptic.select();
            onChanged(v);
          },
        ),
      );
}

/// A sheet that slides up from the bottom, above the keyboard, with a grabber, a title and a close button.
Future<T?> showSheet<T>(BuildContext context,
        {required String title,
        required Widget Function(BuildContext) builder,
        Widget Function(BuildContext)? action}) =>
    showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (c) => Container(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(c).bottom),
        constraints: BoxConstraints(maxHeight: MediaQuery.of(c).size.height * 0.88),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 8, 4),
            child: Row(children: [
              Expanded(child: Text(title, style: _tt(c).titleLarge)),
              TextButton(key: const Key('sheet-close'), onPressed: () => Navigator.pop(c), child: const Text('إغلاق')),
            ]),
          ),
          Flexible(child: builder(c)),
          // The main button stays in view even when large text pushes the content into a scroll.
          if (action != null) Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 16), child: action(c)),
        ]),
      ),
    );

/// An iOS action sheet: a short list of choices and "إلغاء". Returns the chosen value.
Future<T?> actionSheet<T>(BuildContext context,
        {String? title, String? message, required List<(T, String, IconData?)> actions, T? destructive}) =>
    showCupertinoModalPopup<T>(
      context: context,
      builder: (c) => CupertinoActionSheet(
        title: title == null ? null : Text(title, style: _tt(c).titleSmall?.copyWith(color: C.muted)),
        message: message == null ? null : Text(message, style: _tt(c).bodyMedium?.copyWith(color: C.muted)),
        actions: [
          for (final (value, label, icon) in actions)
            CupertinoActionSheetAction(
              key: ValueKey('action-$value'),
              isDestructiveAction: value == destructive,
              onPressed: () => Navigator.pop(c, value),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                if (icon != null) ...[
                  Icon(icon, color: value == destructive ? C.red : C.green, size: 26),
                  const SizedBox(width: 10),
                ],
                Flexible(
                  child: Text(label,
                      style: _tt(c).titleMedium?.copyWith(
                          color: value == destructive ? C.red : C.green, fontWeight: FontWeight.w600)),
                ),
              ]),
            ),
        ],
        cancelButton: CupertinoActionSheetAction(
          key: const Key('action-cancel'),
          isDefaultAction: true,
          onPressed: () => Navigator.pop(c),
          child: Text('إلغاء', style: _tt(c).titleMedium?.copyWith(color: C.green)),
        ),
      ),
    );

/// An iOS alert with a plain question. Returns true only on [yes].
Future<bool> iosConfirm(BuildContext context, String question,
        {String yes = 'نعم', String no = 'لا، رجوع', bool destructive = false}) async =>
    await showCupertinoDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (c) => CupertinoAlertDialog(
        content: Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(question, style: _tt(c).bodyLarge?.copyWith(fontWeight: FontWeight.w600, height: 1.5)),
        ),
        actions: [
          CupertinoDialogAction(
            key: const Key('confirm-no'),
            onPressed: () => Navigator.pop(c, false),
            child: Text(no, style: _tt(c).titleSmall?.copyWith(color: C.green, fontWeight: FontWeight.w500)),
          ),
          CupertinoDialogAction(
            key: const Key('confirm-yes'),
            isDefaultAction: true,
            isDestructiveAction: destructive,
            onPressed: () {
              Haptic.tap();
              Navigator.pop(c, true);
            },
            child: Text(yes, style: _tt(c).titleSmall?.copyWith(color: destructive ? C.red : C.green)),
          ),
        ],
      ),
    ) ??
    false;

/// An iOS date wheel in a bottom popup with "تم". Returns the chosen day or null.
/// An [initial] outside the range (a day saved long ago) starts at [first]; the wheel itself refuses to open on it.
Future<DateTime?> pickDay(BuildContext context, {required DateTime initial, required DateTime first, required DateTime last}) {
  final start = initial.isBefore(first) || initial.isAfter(last) ? first : initial;
  var picked = start;
  return showCupertinoModalPopup<DateTime>(
    context: context,
    builder: (c) => Container(
      height: 340,
      decoration: const BoxDecoration(
          color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(R.sheet))),
      child: SafeArea(
        top: false,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
            child: Row(children: [
              TextButton(onPressed: () => Navigator.pop(c), child: const Text('إلغاء')),
              Expanded(child: Text('اختر اليوم', textAlign: TextAlign.center, style: _tt(c).titleMedium)),
              TextButton(key: const Key('day-done'), onPressed: () => Navigator.pop(c, picked), child: const Text('تم')),
            ]),
          ),
          Expanded(
            child: CupertinoDatePicker(
              mode: CupertinoDatePickerMode.date,
              initialDateTime: start,
              minimumDate: first,
              maximumDate: last,
              itemExtent: 44,
              onDateTimeChanged: (d) => picked = d,
            ),
          ),
        ]),
      ),
    ),
  );
}

/// The iOS sliding segmented control, sized for easy tapping (52pt) and larger text.
class Segments<T extends Object> extends StatelessWidget {
  const Segments({super.key, required this.items, required this.selected, required this.onSelect});
  final List<(T, String, IconData?)> items;
  final T selected;
  final ValueChanged<T> onSelect;
  @override
  Widget build(BuildContext context) => SizedBox(
        width: double.infinity,
        child: CupertinoSlidingSegmentedControl<T>(
          groupValue: selected,
          backgroundColor: const Color(0xFFE9EBEF),
          thumbColor: Colors.white,
          padding: const EdgeInsets.all(4),
          onValueChanged: (v) {
            if (v == null) return;
            Haptic.select();
            onSelect(v);
          },
          children: {
            for (final (value, label, icon) in items)
              value: ConstrainedBox(
                key: ValueKey('seg-${value is Enum ? value.name : value}'),
                constraints: const BoxConstraints(minHeight: 44),
                child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
                  if (icon != null) ...[
                    Icon(icon, size: 22, color: value == selected ? C.green : C.muted),
                    const SizedBox(width: 6),
                  ],
                  Flexible(
                    child: Text(label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _tt(context).labelMedium?.copyWith(color: value == selected ? C.green : C.ink)),
                  ),
                ]),
              ),
          },
        ),
      );
}

/// Opens a screen with the iOS slide and swipe-back.
Future<T?> open<T>(BuildContext context, Widget screen) =>
    _locked(screen) ? _activate<T>(context) : Navigator.of(context).push<T>(iosRoute<T>(screen));

/// A market screen while the account is not active: the activation popup instead, from any way in (a tab, a
/// notification, a link, a home shortcut).
bool _locked(Widget screen) => screen is MembersOnly && screen.membersOnly && !Membership.active;
Future<T?> _activate<T>(BuildContext context) => showActivation(context).then((_) => null);

Route<T> iosRoute<T>(Widget screen) => CupertinoPageRoute<T>(builder: (_) => screen);

// After a save, the screen that started it is replaced or closed. The user may have opened another screen on
// top meanwhile (a notification) or left it (back): only the screen of [context] changes, never the one on top.

/// Replaces the screen of [context] (the finished form) with [screen], sliding in the iOS way.
Future<T?> replaceWith<T>(BuildContext context, Widget screen) {
  if (_locked(screen)) return _activate<T>(context);
  final route = ModalRoute.of(context);
  if (route == null || route.isCurrent) return Navigator.of(context).pushReplacement<T, void>(iosRoute<T>(screen));
  if (route.isActive) Navigator.of(context).replace<T>(oldRoute: route, newRoute: iosRoute<T>(screen));
  return Future<T?>.value();
}

/// Closes the screen of [context].
void closeScreen(BuildContext context) {
  final route = ModalRoute.of(context);
  if (route == null || route.isCurrent) return Navigator.pop(context);
  if (route.isActive) Navigator.of(context).removeRoute(route);
}

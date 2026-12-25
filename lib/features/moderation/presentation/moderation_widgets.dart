// "⋯" on someone else's ad or request: report it, report the business, block or unblock it (App Store guideline
// 1.2); and حسابي ← النشاطات المحظورة.

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:feedtech/app/di.dart';
import 'package:feedtech/core/theme/app_theme.dart';
import 'package:feedtech/core/utils/validators.dart';
import 'package:feedtech/core/widgets/feedback.dart';
import 'package:feedtech/core/widgets/ios.dart';
import 'package:feedtech/core/widgets/motion.dart';
import 'package:feedtech/features/moderation/domain/moderation.dart';

/// Rebuilds [builder] when I block or unblock someone.
class BlockAware extends StatelessWidget {
  const BlockAware({super.key, required this.builder});
  final WidgetBuilder builder;
  @override
  Widget build(BuildContext context) =>
      ValueListenableBuilder<Map<String, String>>(valueListenable: Blocked.ids, builder: (context, _, __) => builder(context));
}

/// The "⋯" button for content another business posted.
class ContentMenu extends StatelessWidget {
  const ContentMenu({super.key, required this.type, required this.target, required this.owner, required this.company});
  final ReportTarget type; // ad or request
  final String target, owner, company;

  @override
  Widget build(BuildContext context) => IconButton(
        key: const Key('content-menu'),
        tooltip: 'المزيد',
        icon: const Icon(Symbols.more_horiz_rounded),
        onPressed: () => open(context),
      );

  Future<void> open(BuildContext context) async {
    final what = type == ReportTarget.ad ? 'الإعلان' : 'الطلب';
    final name = company.isEmpty ? 'هذا النشاط' : company;
    final blocked = Blocked.has(owner);
    final choice = await actionSheet<String>(context, actions: [
      ('report', 'بلّغ عن $what', Symbols.flag_rounded),
      ('report-user', 'بلّغ عن $name', Symbols.report_rounded),
      blocked ? ('unblock', 'إلغاء حظر $name', Symbols.lock_open_rounded) : ('block', 'احظر $name', Symbols.block_rounded),
    ], destructive: 'block');
    if (!context.mounted || choice == null) return;
    switch (choice) {
      case 'report':
        await reportSheet(context, type: type, target: target, owner: owner);
      case 'report-user':
        await reportSheet(context, type: ReportTarget.user, target: owner, owner: owner);
      case 'block':
        await blockFlow(context, owner, company);
      case 'unblock':
        if (await attempt(context, () => deps.moderation.unblock(owner)) && context.mounted) {
          showDone(context, 'ألغيت الحظر');
        }
    }
  }
}

/// Blocks [uid] after asking: its ads, requests and offers disappear for me, and it cannot send me offers.
Future<void> blockFlow(BuildContext context, String uid, String company) async {
  final name = company.isEmpty ? 'هذا النشاط' : company;
  if (!await confirm(context,
      'حظر $name؟ لن ترى إعلاناته وطلباته، ولن يستطيع أن يرسل لك عروضاً أو يسألك عن سعر. يمكنك إلغاء الحظر من حسابك.',
      yes: 'احظر', destructive: true)) {
    return;
  }
  if (context.mounted && await attempt(context, () => deps.moderation.block(uid, company)) && context.mounted) {
    showDone(context, 'تم الحظر');
  }
}

/// Asks why, then sends the report to FeedTech's team.
Future<void> reportSheet(BuildContext context,
    {required ReportTarget type, required String target, required String owner}) async {
  final title = switch (type) { ReportTarget.ad => 'بلّغ عن الإعلان', ReportTarget.request => 'بلّغ عن الطلب', _ => 'بلّغ عن النشاط' };
  final sent = await showSheet<bool>(context, title: title, builder: (c) => _ReportForm(type, target, owner));
  if (sent == true && context.mounted) showDone(context, 'وصل بلاغك إلى فريق فيد تك، وسنراجعه خلال 24 ساعة');
}

class _ReportForm extends StatefulWidget {
  const _ReportForm(this.type, this.target, this.owner);
  final ReportTarget type;
  final String target, owner;
  @override
  State<_ReportForm> createState() => _ReportFormState();
}

class _ReportFormState extends State<_ReportForm> {
  ReportReason? _reason;
  final _note = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final reason = _reason;
    if (reason == null) return setState(() => _error = 'اختر سبب البلاغ');
    final noteError = Validate.text(_note.text, max: 500);
    if (noteError != null) return setState(() => _error = noteError);
    var fresh = true;
    if (!await attempt(
        context,
        () async => fresh = await deps.moderation
            .report(type: widget.type, target: widget.target, owner: widget.owner, reason: reason, note: _note.text))) {
      return;
    }
    if (!mounted) return;
    if (!fresh) showDone(context, 'بلّغت عن هذا من قبل، وفريق فيد تك يراجعه');
    Navigator.pop(context, fresh);
  }

  @override
  Widget build(BuildContext context) =>
      Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Flexible(
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('يراجع فريق فيد تك كل بلاغ خلال 24 ساعة، ويحذف المحتوى المخالف ويوقف من ينشره. لا يعرف الطرف الآخر من بلّغ.',
                  style: tt(context).bodyMedium?.copyWith(color: C.muted)),
              const SizedBox(height: 12),
              for (final r in ReportReason.values)
                ListTile(
                  key: ValueKey('report-${r.name}'),
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                      _reason == r ? Symbols.radio_button_checked_rounded : Symbols.radio_button_unchecked_rounded,
                      color: _reason == r ? C.green : C.muted),
                  title: Text(r.label),
                  onTap: () => setState(() {
                    _reason = r;
                    _error = null;
                  }),
                ),
              const SizedBox(height: 8),
              TextField(
                key: const Key('report-note'),
                controller: _note,
                textInputAction: TextInputAction.newline,
                maxLines: 3,
                maxLength: 500,
                decoration: const InputDecoration(hintText: 'تفاصيل تساعدنا (اختياري)'),
              ),
            ]),
          ),
        ),
        // Under the scroll, so it stays above the keyboard.
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (_error != null) Text(_error!, key: const Key('report-error'), style: const TextStyle(color: C.red)),
            ActionButton(key: const Key('report-send'), onPressed: _send, icon: Symbols.send_rounded, label: 'أرسل البلاغ'),
          ]),
        ),
      ]);
}

/// Shown instead of an ad or request FeedTech hid, or one from a business I blocked.
class UnavailableView extends StatelessWidget {
  const UnavailableView({super.key, required this.owner, required this.company, required this.blocked});
  final String owner, company;
  final bool blocked;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        MessageView(
          icon: blocked ? Symbols.block_rounded : Symbols.visibility_off_rounded,
          title: blocked ? 'حظرت ${company.isEmpty ? 'هذا النشاط' : company}' : 'هذا المحتوى غير متاح',
          text: blocked ? 'لا ترى ما ينشره ولا يستطيع أن يرسل لك عروضاً.' : 'أزاله فريق فيد تك لمخالفته شروط الاستخدام.',
        ),
        if (blocked)
          ActionButton(
            key: const Key('unblock'),
            kind: ButtonKind.outlined,
            onPressed: () async {
              if (await attempt(context, () => deps.moderation.unblock(owner)) && context.mounted) {
                showDone(context, 'ألغيت الحظر');
              }
            },
            icon: Symbols.lock_open_rounded,
            label: 'إلغاء الحظر',
          ),
      ]);
}

/// حسابي ← النشاطات المحظورة.
class BlockedScreen extends StatelessWidget {
  const BlockedScreen({super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<Map<String, String>>(
        valueListenable: Blocked.ids,
        builder: (context, blocked, _) => IosPage(title: 'النشاطات المحظورة', children: [
          if (blocked.isEmpty)
            const MessageView(
                icon: Symbols.block_rounded,
                title: 'لم تحظر أحداً',
                text: 'من "⋯" على أي إعلان أو طلب يمكنك حظر من نشره، فلا ترى ما ينشره ولا يرسل لك عروضاً.')
          else
            for (final e in blocked.entries)
              ListTile(
                key: ValueKey('blocked-${e.key}'),
                leading: const Icon(Symbols.block_rounded, color: C.red),
                title: Text(e.value.isEmpty ? 'نشاط تجاري' : e.value),
                trailing: TextButton(
                  onPressed: () async {
                    if (await attempt(context, () => deps.moderation.unblock(e.key)) && context.mounted) {
                      showDone(context, 'ألغيت الحظر');
                    }
                  },
                  child: const Text('إلغاء الحظر'),
                ),
              ),
        ]),
      );
}

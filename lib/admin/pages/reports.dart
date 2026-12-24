// البلاغات: what businesses reported from "⋯" on an ad, a request or a business (App Store guideline 1.2), newest
// first, live. Staff hide the ad or request, or close the report as no violation; the owner can also suspend the
// account from here. Every decision is logged against the account (سجل النشاط ← البلاغات). Aim: within 24 hours,
// which the app and the terms promise.

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:feedtech/admin/data.dart';
import 'package:feedtech/admin/pages/users.dart';
import 'package:feedtech/admin/ui.dart';
import 'package:feedtech/core/utils/formatters.dart';

class ReportsPage extends StatefulWidget {
  const ReportsPage({super.key});
  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<ReportsPage> {
  late var _reports = watchReports();

  Future<void> _refresh() {
    final (reports, first) = watched(watchReports());
    setState(() => _reports = reports);
    return first;
  }
  bool _history = false;

  @override
  Widget build(BuildContext context) => AdminPage(
        title: 'البلاغات',
        onRefresh: _refresh,
        subtitle: 'راجع كل بلاغ خلال 24 ساعة: أخفِ المخالف أو أغلق البلاغ',
        children: [
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('جديدة'), icon: Icon(Symbols.flag_rounded)),
              ButtonSegment(value: true, label: Text('السجل'), icon: Icon(Symbols.history_rounded)),
            ],
            selected: {_history},
            onSelectionChanged: (s) => setState(() => _history = s.first),
          ),
          StreamBuilder<List<ReportRec>>(
            stream: _reports,
            builder: (context, s) {
              if (s.hasError) return const Box(child: ErrorBox());
              if (!s.hasData) return const Box(child: LoadingBox());
              final list = [for (final r in s.data!) if (r.open != _history) r];
              if (list.isEmpty) {
                return Box(
                    child: EmptyBox(
                        icon: _history ? Symbols.history_rounded : Symbols.task_alt_rounded,
                        title: _history ? 'لا يوجد سجل بعد' : 'لا توجد بلاغات جديدة'));
              }
              return Column(children: [for (final r in list) _ReportCard(key: ValueKey(r.id), report: r)]);
            },
          ),
        ],
      );
}

class _ReportCard extends StatefulWidget {
  const _ReportCard({super.key, required this.report});
  final ReportRec report;
  @override
  State<_ReportCard> createState() => _ReportCardState();
}

class _ReportCardState extends State<_ReportCard> {
  late final _owner = db.doc('users/${widget.report.owner}').get();
  late final _item = widget.report.path == null ? null : db.doc(widget.report.path!).get();

  @override
  Widget build(BuildContext context) {
    final r = widget.report;
    return FutureBuilder<DocumentSnapshot<Json>>(
      future: _owner,
      builder: (context, o) {
        final name = o.hasData ? company(o.data!.data() ?? const {}) : '…';
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Box(
            title: '${reportTypes[r.type] ?? r.type}: ${reportReasons[r.reason] ?? r.reason}',
            subtitle: '$name · ${r.at == null ? '' : ago(r.at!)}',
            actions: [
              r.open ? Tag.gold(reportStatuses['open']!, icon: Symbols.fiber_new_rounded) : Tag.grey(reportStatuses[r.status] ?? r.status),
            ],
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (r.note.isNotEmpty) KeyValue('ما كتبه المبلّغ', r.note),
              if (_item != null) _Item(future: _item, type: r.type),
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, children: [
                if (r.open && r.path != null)
                  FilledButton.icon(
                    key: const Key('report-hide'),
                    style: FilledButton.styleFrom(backgroundColor: C.red),
                    onPressed: () => _decide(name, hide: true),
                    icon: const Icon(Symbols.visibility_off_rounded),
                    label: Text(r.type == 'ad' ? 'أخفِ الإعلان' : 'أخفِ الطلب'),
                  ),
                if (r.open)
                  OutlinedButton.icon(
                    key: const Key('report-dismiss'),
                    onPressed: () => _decide(name, hide: false),
                    icon: const Icon(Symbols.done_rounded),
                    label: const Text('لا مخالفة'),
                  ),
                if (r.open && Staff.me.isOwner)
                  OutlinedButton.icon(
                    key: const Key('report-suspend'),
                    style: OutlinedButton.styleFrom(foregroundColor: C.red),
                    onPressed: () => _suspend(name),
                    icon: const Icon(Symbols.block_rounded),
                    label: const Text('أوقف الحساب'),
                  ),
                if (!r.open && r.status == 'hidden')
                  OutlinedButton.icon(
                    onPressed: () async {
                      if (await confirmDialog(context,
                              title: 'إظهار من جديد؟', text: 'يعود إلى السوق كما كان.', yes: 'أظهِر') &&
                          context.mounted) {
                        await act(context, () => unhide(r, name), done: 'عاد إلى السوق');
                      }
                    },
                    icon: const Icon(Symbols.visibility_rounded),
                    label: const Text('إظهار من جديد'),
                  ),
                TextButton.icon(
                  onPressed: () =>
                      Navigator.of(context).push(MaterialPageRoute(builder: (_) => UserPage(uid: r.owner))),
                  icon: const Icon(Symbols.person_rounded),
                  label: const Text('صفحة الحساب'),
                ),
              ]),
            ]),
          ),
        );
      },
    );
  }

  Future<void> _decide(String name, {required bool hide}) async {
    final r = widget.report;
    final ok = await confirmDialog(context,
        title: hide ? 'إخفاء من السوق؟' : 'إغلاق البلاغ بلا مخالفة؟',
        text: hide
            ? 'يختفي عن الجميع فوراً، ويراه صاحبه مكتوباً عليه أن فيد تك أخفاه. يمكنك إظهاره من السجل.'
            : 'يبقى المحتوى كما هو، وينتقل البلاغ إلى السجل.',
        yes: hide ? 'أخفِ' : 'أغلق البلاغ',
        danger: hide);
    if (ok && mounted) await act(context, () => decideReport(r, name, hide: hide), done: hide ? 'أُخفي' : 'أُغلق البلاغ');
  }

  Future<void> _suspend(String name) async {
    final r = widget.report;
    final reason = await reasonDialog(context,
        title: 'إيقاف $name؟',
        yes: 'أوقف الحساب',
        intro: 'يخرج من السوق فوراً وتنتهي إعلاناته، ويرى شاشة الحساب الموقوف.',
        presets: const ['محتوى مسيء', 'احتيال', 'بيانات غير حقيقية']);
    if (reason == null || !mounted) return;
    await act(context, () => stopAccount(AccountRec(r.owner, const {}), name, 'suspended', reason: reason, report: r),
        done: 'أُوقف الحساب');
  }
}

/// The reported ad or request, as the market shows it.
class _Item extends StatelessWidget {
  const _Item({required this.future, required this.type});
  final Future<DocumentSnapshot<Json>> future;
  final String type;
  @override
  Widget build(BuildContext context) => FutureBuilder<DocumentSnapshot<Json>>(
        future: future,
        builder: (context, s) {
          if (!s.hasData) return const SizedBox(height: 24);
          final d = s.data!.data();
          if (d == null) return const KeyValue('المحتوى', 'حذفه صاحبه');
          final text = [materialName(d['materialId']), d['specs'], d['notes']].whereType<String>().where((x) => x.isNotEmpty).join(' · ');
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            KeyValue(type == 'ad' ? 'الإعلان' : 'الطلب', text.isEmpty ? '—' : text),
            if (d['hidden'] == true) const KeyValue('الحالة', 'مخفي عن السوق'),
          ]);
        },
      );
}

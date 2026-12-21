// سجل النشاط (owner only): every staff action, who took it and when. Entries are written in the same
// batch as the change they describe, and nobody can edit or delete them (firestore.rules).

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:feedtech/admin/data.dart';
import 'package:feedtech/admin/download.dart';
import 'package:feedtech/admin/pages/users.dart';
import 'package:feedtech/admin/stats.dart';
import 'package:feedtech/admin/ui.dart';
import 'package:feedtech/core/env/feature_flags.dart';

final _kinds = {
  null: 'الكل',
  'verification': 'التوثيق',
  'account': 'إيقاف الحسابات',
  if (FeatureFlags.subscriptions) 'subscription': 'الاشتراكات',
  'settings': 'الإعدادات',
  'admin': 'المشرفون',
  'moderation': 'البلاغات',
};

IconData _icon(String? action) => switch (action) {
      'verify' => Symbols.verified_rounded,
      'hide' => Symbols.visibility_off_rounded,
      'unhide' => Symbols.visibility_rounded,
      'dismiss' => Symbols.flag_rounded,
      'reject' || 'revoke' || 'suspend' || 'staff-disable' => Symbols.block_rounded,
      'reactivate' || 'staff-enable' => Symbols.lock_open_rounded,
      'add' => Symbols.payments_rounded,
      'cancel' => Symbols.undo_rounded,
      'fee' => Symbols.tune_rounded,
      _ => Symbols.admin_panel_settings_rounded,
    };

/// What changed, beyond the action itself: the new fee, the amount paid.
String details(Json e) => switch (e['action']) {
      'fee' => 'من ${egp((e['from'] ?? 0) as num)} إلى ${egp((e['to'] ?? 0) as num)}',
      'add' => '${plans[e['months']] ?? ''}: ${egp((e['amount'] ?? 0) as num)}',
      _ => (e['reason'] ?? '') as String,
    };

/// Who did it: the name, then the role when it adds something (not for the setup script).
String who(Json e, [String between = '\n']) {
  final name = (e['byName'] ?? '') as String, role = roleName(e['role'] as String?);
  return role.isEmpty || role == name ? name : '$name$between$role';
}

/// Whether the entry is about a business (so it can open its page).
bool _aboutBusiness(Json e) => const {'verification', 'account', 'subscription'}.contains(e['kind']);

/// A short list of log entries (a business's history, the latest decisions).
class ActivityList extends StatelessWidget {
  const ActivityList({super.key, required this.entries, required this.empty});
  final List<Json> entries;
  final String empty;
  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty) return EmptyBox(icon: Symbols.history_rounded, title: empty);
    return Column(children: [
      for (final e in entries)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(_icon(e['action'] as String?), color: e['action'] == 'verify' ? C.green : C.muted, size: 22),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${actionNames[e['action']] ?? e['action']}: ${e['targetName'] ?? ''}',
                    style: tt(context).titleSmall),
                if (details(e).isNotEmpty) Text(details(e), style: tt(context).bodyMedium),
                Text('${who(e, ' · ')} · ${dmyHm(timeOrNull(e['at']))}', style: tt(context).bodySmall),
              ]),
            ),
          ]),
        ),
    ]);
  }
}

class ActivityPage extends StatefulWidget {
  const ActivityPage({super.key});
  @override
  State<ActivityPage> createState() => _ActivityPageState();
}

class _ActivityPageState extends State<ActivityPage> {
  static const _page = 50;
  String? _kind;
  final _rows = <QDoc>[];
  bool _loading = false, _more = true;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool reset = false}) async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
      if (reset) {
        _rows.clear();
        _more = true;
      }
    });
    try {
      Query<Json> q = db.collection('activity');
      if (_kind != null) q = q.where('kind', isEqualTo: _kind);
      q = q.orderBy('at', descending: true).limit(_page);
      if (_rows.isNotEmpty) q = q.startAfterDocument(_rows.last);
      final r = await q.get();
      _rows.addAll(r.docs);
      _more = r.docs.length == _page;
    } catch (e) {
      debugPrint('activity: $e');
      _error = e;
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _export() => saveCsv(
        csvName('activity'),
        toCsv([
          ['الوقت', 'بواسطة', 'الدور', 'الإجراء', 'الحساب', 'التفاصيل أو السبب'],
          for (final d in _rows)
            [
              dmyHm(timeOrNull(d.data()['at'])),
              d.data()['byName'],
              roleName(d.data()['role'] as String?),
              actionNames[d.data()['action']] ?? d.data()['action'],
              d.data()['targetName'],
              details(d.data()),
            ],
        ]),
      );

  @override
  Widget build(BuildContext context) => AdminPage(
        title: 'سجل النشاط',
        subtitle: 'كل إجراء يتخذه صاحب التطبيق أو المدير العام، ولا يمكن تعديله أو حذفه',
        actions: [
          OutlinedButton.icon(
            onPressed: _rows.isEmpty ? null : _export,
            icon: const Icon(Symbols.download_rounded),
            label: const Text('تصدير Excel'),
          ),
        ],
        children: [
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final k in _kinds.entries)
              ChoiceChip(
                label: Text(k.value),
                selected: _kind == k.key,
                showCheckmark: false,
                onSelected: (_) {
                  _kind = k.key;
                  _load(reset: true);
                },
              ),
          ]),
          Box(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (_error != null)
                ErrorBox(retry: () => _load())
              else if (_rows.isEmpty && _loading)
                const LoadingBox()
              else if (_rows.isEmpty)
                const EmptyBox(icon: Symbols.history_rounded, title: 'لا توجد إجراءات مسجلة بعد')
              else
                SortTable<QDoc>(
                  rows: _rows,
                  onTap: (d) => _aboutBusiness(d.data())
                      ? Navigator.of(context)
                          .push(MaterialPageRoute(builder: (_) => UserPage(uid: d.data()['target'] as String)))
                      : null,
                  cols: [
                    Col('الوقت', (d) => Text(dmyHm(timeOrNull(d.data()['at'])))),
                    Col('بواسطة', (d) => Text(who(d.data()))),
                    Col(
                        'الإجراء',
                        (d) => Row(mainAxisSize: MainAxisSize.min, children: [
                              Icon(_icon(d.data()['action'] as String?), size: 20, color: C.muted),
                              const SizedBox(width: 6),
                              Text(actionNames[d.data()['action']] ?? '${d.data()['action']}'),
                            ])),
                    Col('الحساب', (d) => Text((d.data()['targetName'] ?? '') as String, style: tt(context).titleSmall)),
                    Col(
                      'التفاصيل أو السبب',
                      (d) => ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 360),
                        child: Text(details(d.data()), maxLines: 2, overflow: TextOverflow.ellipsis),
                      ),
                    ),
                  ],
                ),
              if (_rows.isNotEmpty && _more)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Center(
                    child: OutlinedButton(
                      onPressed: _loading ? null : () => _load(),
                      child: Text(_loading ? 'جارٍ التحميل…' : 'عرض إجراءات أقدم'),
                    ),
                  ),
                ),
            ]),
          ),
        ],
      );
}

// طلبات التوثيق: businesses waiting for their papers to be checked (oldest first), the review page with
// both papers, and the verify / reject / remove-badge actions used here and on a business's page.

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:feedtech/admin/data.dart';
import 'package:feedtech/admin/doc_viewer.dart';
import 'package:feedtech/admin/export.dart';
import 'package:feedtech/admin/pages/activity.dart';
import 'package:feedtech/admin/pages/users.dart';
import 'package:feedtech/admin/ui.dart';
import 'package:feedtech/core/constants/egypt_places.dart';
import 'package:feedtech/core/env/feature_flags.dart';
import 'package:feedtech/core/utils/spreadsheet.dart';
import 'package:feedtech/features/reports/domain/report.dart';

Widget paperTag(Json u, Json? review) => switch (papersStatus(u, review)) {
      PapersStatus.verified => const Tag('موثّق', icon: Symbols.verified_rounded),
      PapersStatus.review => const Tag.gold('قيد المراجعة', icon: Symbols.hourglass_top_rounded),
      PapersStatus.rejected => const Tag.red('مرفوض'),
      PapersStatus.none => Tag.grey(FeatureFlags.papers ? 'لم يرفع المستندات' : 'غير موثّق'),
    };

/// The verification decisions a staff member can take on [user] in its current state ([review]: its
/// verification/{uid} record).
class PaperActions extends StatelessWidget {
  const PaperActions({super.key, required this.uid, required this.user, required this.review, this.onDone});
  final String uid;
  final Json user, review;
  final VoidCallback? onDone;

  Future<void> _decide(BuildContext context, String action, [String reason = '']) async {
    if (await act(context, () => decidePapers(uid, company(user), action: action, reason: reason),
        done: switch (action) {
          'verify' => 'تم توثيق الحساب وإبلاغ صاحبه',
          'reject' => 'تم رفض المستندات وإبلاغ صاحب الحساب بالسبب',
          _ => 'تمت إزالة التوثيق وإبلاغ صاحب الحساب',
        })) {
      refreshData();
      onDone?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final status = review['status'];
    final name = company(user);
    // Without uploads, staff check the papers outside the app and can verify any business.
    final canVerify = status == 'pending' || (!FeatureFlags.papers && user['verified'] != true);
    final canReject = status == 'pending';
    final canRevoke = user['verified'] == true && status != 'pending';
    if (!canVerify && !canReject && !canRevoke) {
      return Text('لم يرفع صاحب الحساب المستندات بعد.', style: tt(context).bodySmall);
    }
    return Wrap(spacing: 10, runSpacing: 10, children: [
      if (canVerify)
        FilledButton.icon(
          icon: const Icon(Symbols.verified_rounded, fill: 1),
          label: const Text('توثيق الحساب'),
          onPressed: () async {
            if (await confirmDialog(context,
                title: 'توثيق $name؟',
                text: 'تأكدت أن السجل التجاري والبطاقة الضريبية واضحان وساريان وباسم هذا النشاط. '
                    'ستظهر علامة "موثّق" بجانب اسمه وعلى إعلاناته وعروضه، ويصله إشعار بذلك.',
                yes: 'توثيق الحساب')) {
              if (context.mounted) await _decide(context, 'verify');
            }
          },
        ),
      if (canReject)
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(foregroundColor: C.red, backgroundColor: C.redBg),
          icon: const Icon(Symbols.block_rounded),
          label: const Text('رفض المستندات'),
          onPressed: () async {
            final r = await reasonDialog(context,
                title: 'رفض مستندات $name',
                intro: 'سيظهر السبب لصاحب الحساب مع زر لإعادة رفع المستندات.',
                presets: rejectReasons,
                yes: 'رفض المستندات');
            if (r != null && context.mounted) await _decide(context, 'reject', r);
          },
        ),
      if (canRevoke)
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(foregroundColor: C.red, backgroundColor: C.redBg),
          icon: const Icon(Symbols.remove_moderator_rounded),
          label: const Text('إزالة التوثيق'),
          onPressed: () async {
            final r = await reasonDialog(context,
                title: 'إزالة توثيق $name',
                intro: 'تختفي علامة "موثّق" من حسابه وإعلاناته وعروضه، ويصله إشعار بالسبب.',
                presets: const [
                  'انتهت صلاحية المستندات',
                  'تبيّن أن البيانات غير صحيحة',
                  'بناءً على شكوى تم التحقق منها'
                ],
                yes: 'إزالة التوثيق');
            if (r != null && context.mounted) await _decide(context, 'revoke', r);
          },
        ),
    ]);
  }
}

// ── The queue ───────────────────────────────────────────────────────────────

class QueuePage extends StatefulWidget {
  const QueuePage({super.key});
  @override
  State<QueuePage> createState() => _QueuePageState();
}

typedef _Waiting = ({String uid, Json user, Json review});

const _reviewNames = {'pending': 'قيد المراجعة', 'approved': 'موثّق', 'rejected': 'مرفوض'};

/// Every verification request sent in [p], with its decision.
XSheet verificationSheet(Snapshot s, ReportPeriod p) => XSheet('طلبات التوثيق', const [
      XCol('الشركة', width: 24),
      XCol('صاحب الحساب', width: 18),
      XCol('الهاتف', width: 15),
      XCol('النوع', width: 18),
      XCol('المحافظة', width: 12),
      XCol('أرسل المستندات', kind: Kind.dateTime, width: 17),
      XCol('الحالة', width: 13),
      XCol('تاريخ القرار', kind: Kind.dateTime, width: 17),
      XCol('سبب الرفض', width: 30),
    ], [
      for (final e in s.reviews.entries)
        if (timeOrNull(e.value['submittedAt']) case final at? when p.has(at))
          [
            s.users[e.key] == null ? 'حساب محذوف' : company(s.users[e.key]!),
            (s.users[e.key]?['name'] ?? '') as String,
            s.phoneOf(e.key),
            s.users[e.key] == null ? '' : kindName(s.users[e.key]!),
            s.users[e.key] == null ? '' : govName(s.users[e.key]!),
            at,
            _reviewNames[e.value['status']] ?? '${e.value['status'] ?? ''}',
            timeOrNull(e.value['decidedAt']),
            (e.value['rejectReason'] ?? '') as String,
          ],
    ]);

class _QueuePageState extends State<QueuePage> {
  // Waiting review records, each with its business's public profile.
  late var _waiting = _watch();

  // Pulled: the queue and the latest decisions read again.
  Future<void> _refresh() {
    final (waiting, first) = watched(_watch());
    setState(() {
      _waiting = waiting;
      _recent = _loadRecent();
    });
    return first;
  }

  Stream<List<_Waiting>> _watch() =>
      db.collection('verification').where('status', isEqualTo: 'pending').snapshots().asyncMap((q) async {
    final users = await Future.wait([for (final d in q.docs) db.doc('users/${d.id}').get()]);
    return <_Waiting>[
      for (final (i, d) in q.docs.indexed)
        if (users[i].exists) (uid: d.id, user: users[i].data()!, review: d.data()),
    ];
  });
  late Future<List<Json>> _recent = _loadRecent();

  Future<List<Json>> _loadRecent() async => [
        for (final d in (await db
                .collection('activity')
                .where('kind', isEqualTo: 'verification')
                .orderBy('at', descending: true)
                .limit(15)
                .get())
            .docs)
          d.data(),
      ];

  @override
  Widget build(BuildContext context) => StreamBuilder(
        stream: _waiting,
        builder: (context, snap) {
          if (snap.hasError) {
            return AdminPage(
                title: 'طلبات التوثيق', onRefresh: _refresh, children: [ErrorBox(retry: () => setState(() {}))]);
          }
          if (!snap.hasData) return const LoadingBox();
          final rows = snap.data!.toList()
            ..sort((a, b) => (timeOrNull(a.review['submittedAt']) ?? DateTime(3000))
                .compareTo(timeOrNull(b.review['submittedAt']) ?? DateTime(3000)));
          return AdminPage(
            title: 'طلبات التوثيق',
            onRefresh: _refresh,
            actions: [
              OutlinedButton.icon(
                key: const Key('verification-export'),
                onPressed: () async {
                  final s = await Snapshot.get();
                  if (context.mounted) await exportXlsx(context, 'verification', (p) => verificationSheet(s, p));
                },
                icon: const Icon(Symbols.download_rounded),
                label: const Text('تصدير إكسل'),
              ),
            ],
            subtitle:
                rows.isEmpty ? 'لا توجد طلبات تنتظر المراجعة' : '${count(rows.length, requestsN)} بانتظار المراجعة، الأقدم أولاً',
            children: [
              Box(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: rows.isEmpty
                    ? const EmptyBox(
                        icon: Symbols.task_alt_rounded,
                        title: 'كل الطلبات تمت مراجعتها',
                        text: 'يظهر هنا كل حساب يرفع السجل التجاري والبطاقة الضريبية.',
                      )
                    : SortTable<_Waiting>(
                        rows: rows,
                        onTap: (d) async {
                          await Navigator.of(context).push(MaterialPageRoute(builder: (_) => VerifyPage(uid: d.uid)));
                          if (mounted) setState(() => _recent = _loadRecent());
                        },
                        cols: [
                          Col('الشركة', (d) => Text(company(d.user), style: tt(context).titleSmall)),
                          Col('صاحب الحساب', (d) => Text((d.user['name'] ?? '') as String)),
                          Col('النوع', (d) => Text(kindName(d.user))),
                          Col('المحافظة', (d) => Text(govName(d.user))),
                          Col('أرسل المستندات', (d) => Text(dmyHm(timeOrNull(d.review['submittedAt'])))),
                          Col('ينتظر منذ', (d) => Text(sinceText(timeOrNull(d.review['submittedAt'])))),
                          Col('', (_) => const Icon(Symbols.chevron_left_rounded, color: C.muted)),
                        ],
                      ),
              ),
              Box(
                title: 'آخر القرارات',
                child: Loader(
                  future: _recent,
                  onRetry: () => setState(() => _recent = _loadRecent()),
                  builder: (context, list) => ActivityList(entries: list, empty: 'لم يُتخذ أي قرار توثيق بعد'),
                ),
              ),
            ],
          );
        },
      );
}

// ── Reviewing one business ──────────────────────────────────────────────────

class VerifyPage extends StatefulWidget {
  const VerifyPage({super.key, required this.uid});
  final String uid;
  @override
  State<VerifyPage> createState() => _VerifyPageState();
}

class _VerifyPageState extends State<VerifyPage> {
  late final _user = db.doc('users/${widget.uid}').snapshots();
  late final _review = db.doc('verification/${widget.uid}').snapshots();
  late final Future<String> _phone =
      db.doc('users/${widget.uid}/private/contact').get().then((d) => localPhone(d.data()?['phone'] as String?));
  late Future<List<Json>> _history = historyOf(widget.uid, papersOnly: true);

  @override
  Widget build(BuildContext context) => StreamBuilder(
        stream: _user,
        builder: (context, snap) {
          if (snap.hasError) {
            return AdminPage(title: 'مراجعة المستندات', children: [ErrorBox(retry: () => setState(() {}))]);
          }
          if (!snap.hasData) return const LoadingBox();
          final u = snap.data!.data();
          if (u == null) {
            return const AdminPage(
                title: 'مراجعة المستندات',
                children: [EmptyBox(icon: Symbols.person_off_rounded, title: 'تم حذف هذا الحساب')]);
          }
          return StreamBuilder(stream: _review, builder: (context, r) => _page(context, u, r.data?.data() ?? const {}));
        },
      );

  Widget _page(BuildContext context, Json u, Json review) {
    final name = company(u);
    final info = Box(
      title: 'بيانات الحساب',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        KeyValue('اسم النشاط', name),
        KeyValue('صاحب الحساب', (u['name'] ?? '') as String),
        FutureBuilder(future: _phone, builder: (context, p) => KeyValue('الهاتف', p.data ?? '…', ltr: true)),
        KeyValue('النوع', kindName(u)),
        KeyValue('رقم التسجيل الضريبي', (review['taxNumber'] ?? '—') as String, ltr: true),
        KeyValue('رقم السجل التجاري', (review['registerNumber'] ?? '—') as String, ltr: true),
        KeyValue('المكان', placeLabel(u['area'] as String?, u['gov'] as String?)),
        KeyValue('تاريخ التسجيل', dmy(timeOrNull(u['createdAt']))),
        const SizedBox(height: 10),
        Align(alignment: AlignmentDirectional.centerStart, child: paperTag(u, review)),
        if (review['status'] == 'rejected' && (review['rejectReason'] ?? '') != '') ...[
          const SizedBox(height: 6),
          Text('سبب الرفض السابق: ${review['rejectReason']}', style: tt(context).bodySmall),
        ],
      ]),
    );
    final decide = Box(
      title: 'القرار',
      subtitle: 'تأكد أن الاسم في المستندين هو "$name"',
      child: PaperActions(
        uid: widget.uid,
        user: u,
        review: review,
        onDone: () => setState(() => _history = historyOf(widget.uid, papersOnly: true)),
      ),
    );
    final history = Box(
      title: 'سجل التوثيق',
      child: Loader(
        future: _history,
        onRetry: () => setState(() => _history = historyOf(widget.uid, papersOnly: true)),
        builder: (context, list) => ActivityList(entries: list, empty: 'لا توجد قرارات سابقة على هذا الحساب'),
      ),
    );
    final docs = [
      Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: PapersViewer(key: ValueKey('${review['submittedAt']}'), uid: widget.uid)),
    ];
    return AdminPage(
      title: 'مراجعة مستندات $name',
      subtitle: 'أُرسلت ${dmyHm(timeOrNull(review['submittedAt']))}',
      actions: [
        OutlinedButton.icon(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => UserPage(uid: widget.uid))),
          icon: const Icon(Symbols.person_rounded),
          label: const Text('صفحة الحساب'),
        ),
      ],
      children: [
        LayoutBuilder(builder: (context, box) {
          if (box.maxWidth < 1100) {
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              info,
              const SizedBox(height: 16),
              decide,
              const SizedBox(height: 16),
              ...docs,
              history,
            ]);
          }
          return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: docs)),
            const SizedBox(width: 16),
            SizedBox(
              width: 380,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                info,
                const SizedBox(height: 16),
                decide,
                const SizedBox(height: 16),
                history,
              ]),
            ),
          ]);
        }),
      ],
    );
  }
}

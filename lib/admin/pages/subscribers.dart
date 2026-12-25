// المشتركون: one row per business with its current (or latest) subscription; the owner records payments.

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:feedtech/admin/data.dart';
import 'package:feedtech/admin/export.dart';
import 'package:feedtech/admin/pages/users.dart';
import 'package:feedtech/admin/stats.dart';
import 'package:feedtech/admin/ui.dart';
import 'package:feedtech/core/utils/spreadsheet.dart';

Widget subTag(SubStatus? s) => switch (s) {
      SubStatus.active => const Tag('نشط', icon: Symbols.check_circle_rounded),
      SubStatus.expired => const Tag.red('منتهي'),
      SubStatus.upcoming => const Tag.gold('لم يبدأ'),
      SubStatus.cancelled => const Tag.grey('ملغي'),
      null => const Tag.grey('غير مشترك'),
    };

typedef _Row = ({String uid, Sub sub, Json doc, Json? user, SubStatus status});

class SubscribersPage extends StatefulWidget {
  const SubscribersPage({super.key});
  @override
  State<SubscribersPage> createState() => _SubscribersPageState();
}

class _SubscribersPageState extends State<SubscribersPage> {
  String _q = '';
  int _show = 0; // all, active, ended

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: dataVersion,
        builder: (context, _, __) =>
            Loader(future: Snapshot.get(), onRetry: refreshData, builder: (context, s) => _body(s)),
      );

  Widget _body(Snapshot s) {
    final now = DateTime.now();
    final docOf = {for (var i = 0; i < s.subs.length; i++) s.subs[i]: s.subDocs[i].data()};
    final all = [
      for (final e in latestByUser(s.subs, now).entries)
        (uid: e.key, sub: e.value, doc: docOf[e.value]!, user: s.users[e.key], status: subStatus(e.value, now)),
    ];
    String name(_Row r) => r.user == null ? '${r.doc['company'] ?? ''} (حساب محذوف)' : company(r.user!);
    String owner(_Row r) => ((r.user ?? r.doc)['name'] ?? '') as String;
    String phone(_Row r) => r.user == null ? localPhone(r.doc['phone'] as String?) : s.phoneOf(r.uid);
    String gov(_Row r) => r.user == null ? (r.doc['gov'] ?? '') as String : govName(r.user!);

    final q = _q.trim();
    final rows = [
      for (final r in all)
        if ((_show == 0 || (_show == 1) == (r.status == SubStatus.active || r.status == SubStatus.upcoming)) &&
            (q.isEmpty || name(r).contains(q) || owner(r).contains(q) || phone(r).contains(q)))
          r,
    ];
    final active = all.where((r) => r.status == SubStatus.active).length;

    void export() => exportXlsx(
          context,
          'subscribers',
          (p) => XSheet('المشتركون', const [
            XCol('الشركة', width: 24),
            XCol('صاحب الحساب', width: 18),
            XCol('الهاتف', width: 15),
            XCol('المحافظة', width: 12),
            XCol('الخطة', width: 10),
            XCol('البداية', kind: Kind.date, width: 12),
            XCol('النهاية', kind: Kind.date, width: 12),
            XCol('المبلغ', kind: Kind.money, width: 14),
            XCol('الحالة', width: 12),
          ], [
            for (final r in rows)
              if (p.has(r.sub.start))
                [name(r), owner(r), phone(r), gov(r), plans[r.sub.months], r.sub.start, r.sub.end, r.sub.amount, subStatusNames[r.status]],
          ]),
        );

    return AdminPage(
      title: 'المشتركون',
      subtitle: '${fmt(active)} مشترك نشط من ${fmt(all.length)} نشاط اشترك من قبل',
      actions: [
        OutlinedButton.icon(
            onPressed: export, icon: const Icon(Symbols.download_rounded), label: const Text('تصدير إكسل')),
        if (Staff.me.isOwner)
          FilledButton.icon(
            onPressed: () async {
              final uid = await pickBusiness(context, s);
              if (uid != null && mounted) await addSubscriptionDialog(context, s, uid);
            },
            icon: const Icon(Symbols.add_rounded),
            label: const Text('تسجيل اشتراك'),
          ),
      ],
      children: [
        Wrap(spacing: 12, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
          SearchField(hint: 'ابحث بالاسم أو الشركة أو الهاتف', onChanged: (v) => setState(() => _q = v)),
          SegmentedButton<int>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: 0, label: Text('الكل')),
              ButtonSegment(value: 1, label: Text('نشط')),
              ButtonSegment(value: 2, label: Text('منتهي أو ملغي')),
            ],
            selected: {_show},
            onSelectionChanged: (v) => setState(() => _show = v.first),
          ),
        ]),
        Box(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: all.isEmpty
              ? const EmptyBox(
                  icon: Symbols.workspace_premium_rounded,
                  title: 'لا توجد اشتراكات بعد',
                  text: 'يسجّل صاحب التطبيق الاشتراك هنا عند استلام المبلغ.',
                )
              : SortTable<_Row>(
                  rows: rows,
                  sortCol: 5,
                  ascending: false,
                  onTap: (r) =>
                      Navigator.of(context).push(MaterialPageRoute(builder: (_) => UserPage(uid: r.uid, tab: 5))),
                  cols: [
                    Col('الشركة', (r) => Text(name(r), style: tt(context).titleSmall), sort: name),
                    Col('صاحب الحساب', (r) => Text(owner(r)), sort: owner),
                    Col('الهاتف', (r) => Text(phone(r), textDirection: TextDirection.ltr), sort: phone),
                    Col('المحافظة', (r) => Text(gov(r)), sort: gov),
                    Col('الخطة', (r) => Text(plans[r.sub.months] ?? ''), sort: (r) => r.sub.months),
                    Col('البداية', (r) => Text(dmy(r.sub.start)), sort: (r) => r.sub.start),
                    Col('النهاية', (r) => Text(dmy(r.sub.end)), sort: (r) => r.sub.end),
                    Col('المبلغ', (r) => Text(egp(r.sub.amount)), sort: (r) => r.sub.amount, numeric: true),
                    Col('الحالة', (r) => subTag(r.status), sort: (r) => r.status.index),
                  ],
                ),
        ),
      ],
    );
  }
}

/// Lets the owner find a business by name, company or phone. Returns its uid.
Future<String?> pickBusiness(BuildContext context, Snapshot s) => showDialog<String>(
      context: context,
      builder: (context) {
        var q = '';
        return StatefulBuilder(builder: (context, set) {
          final found = q.trim().length < 2
              ? <MapEntry<String, Json>>[]
              : s.users.entries
                  .where((e) =>
                      company(e.value).contains(q.trim()) ||
                      ((e.value['name'] ?? '') as String).contains(q.trim()) ||
                      s.phoneOf(e.key).contains(q.trim()))
                  .take(8)
                  .toList();
          return AlertDialog(
            scrollable: true,
            title: const Text('لأي حساب هذا الاشتراك؟'),
            content: SizedBox(
              width: 480,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                TextField(
                  autofocus: true,
                  textInputAction: TextInputAction.search,
                  decoration: const InputDecoration(
                      hintText: 'اكتب اسم الشركة أو صاحبها أو رقم الهاتف', prefixIcon: Icon(Symbols.search_rounded)),
                  onChanged: (v) => set(() => q = v),
                ),
                const SizedBox(height: 8),
                if (q.trim().length >= 2 && found.isEmpty)
                  const EmptyBox(icon: Symbols.search_off_rounded, title: 'لا يوجد حساب بهذا الاسم أو الرقم'),
                for (final e in found)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Symbols.storefront_rounded),
                    title: Text(company(e.value)),
                    subtitle: Text('${e.value['name'] ?? ''} · ${govName(e.value)} · ${s.phoneOf(e.key)}'),
                    onTap: () => Navigator.pop(context, e.key),
                  ),
              ]),
            ),
            actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('رجوع'))],
          );
        });
      },
    );

/// Owner only: records a payment for [uid] at the current fee. A renewal starts when the running one ends.
Future<void> addSubscriptionDialog(BuildContext context, Snapshot s, String uid) async {
  final user = s.users[uid];
  if (user == null) return;
  int fee;
  try {
    fee = await loadFee();
  } catch (e) {
    if (context.mounted) toast(context, 'تعذّر قراءة رسوم الاشتراك. تأكد من الاتصال.', error: true);
    return;
  }
  if (!context.mounted) return;
  var months = 1;
  var start = nextStart(s.subs.where((x) => x.uid == uid), DateTime.now());
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, set) => AlertDialog(
        title: Text('تسجيل اشتراك: ${company(user)}'),
        content: SizedBox(
          width: 480,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('المدة', style: tt(context).labelLarge),
            const SizedBox(height: 6),
            SegmentedButton<int>(
              showSelectedIcon: false,
              segments: [for (final e in plans.entries) ButtonSegment(value: e.key, label: Text(e.value))],
              selected: {months},
              onSelectionChanged: (v) => set(() => months = v.first),
            ),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(child: Text('يبدأ ${dmy(start)} وينتهي ${dmy(plusMonths(start, months))}')),
              TextButton(
                onPressed: () async {
                  final d = await showDatePicker(
                    context: context,
                    initialDate: start,
                    firstDate: DateTime.now().subtract(const Duration(days: 62)),
                    lastDate: DateTime.now().add(const Duration(days: 366)),
                  );
                  if (d != null) set(() => start = d);
                },
                child: const Text('تغيير البداية'),
              ),
            ]),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: C.goldBg, borderRadius: BorderRadius.circular(10)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('المبلغ المستلم', style: tt(context).labelMedium?.copyWith(color: C.goldInk)),
                Text(egp(fee * months), style: tt(context).headlineSmall),
                Text('${fmt(months)} × ${egp(fee)} (الرسوم الشهرية الحالية)', style: tt(context).bodySmall),
              ]),
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('رجوع')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('تسجيل الاشتراك')),
        ],
      ),
    ),
  );
  if (ok != true || !context.mounted) return;
  if (await act(context, () => addSubscription(uid, user, s.phones[uid] ?? '', months: months, start: start, fee: fee),
      done: 'تم تسجيل الاشتراك')) {
    refreshData();
  }
}

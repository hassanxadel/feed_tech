// الحسابات: find a business by name, company or phone; its page shows the profile, ads, requests,
// offers and orders, papers, subscriptions and the log. The owner can suspend or reactivate it.

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:feedtech/admin/data.dart';
import 'package:feedtech/admin/doc_viewer.dart';
import 'package:feedtech/admin/download.dart';
import 'package:feedtech/admin/pages/activity.dart';
import 'package:feedtech/admin/pages/subscribers.dart';
import 'package:feedtech/admin/pages/verification.dart';
import 'package:feedtech/admin/stats.dart';
import 'package:feedtech/admin/ui.dart';
import 'package:feedtech/core/constants/egypt_places.dart';
import 'package:feedtech/core/env/feature_flags.dart';
import 'package:feedtech/core/utils/formatters.dart' show perTon, tons;

class UsersPage extends StatefulWidget {
  const UsersPage({super.key});
  @override
  State<UsersPage> createState() => _UsersPageState();
}

const _filters = ['الكل', 'قيد المراجعة', 'موثّق', 'غير موثّق', 'موقوف'];

class _UsersPageState extends State<UsersPage> {
  String _q = '';
  int _filter = 0;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: dataVersion,
        builder: (context, _, __) =>
            Loader(future: Snapshot.get(), onRetry: refreshData, builder: (context, s) => _body(s)),
      );

  Widget _body(Snapshot s) {
    final now = DateTime.now();
    final latest = latestByUser(s.subs, now);
    final q = _q.trim();
    bool keep(MapEntry<String, Json> e) {
      final u = e.value;
      final ok = switch (_filter) {
        1 => s.reviewOf(e.key)['papers'] == 'sent',
        2 => u['verified'] == true,
        3 => u['verified'] != true,
        4 => u['suspended'] == true,
        _ => true,
      };
      return ok &&
          (q.isEmpty ||
              company(u).contains(q) ||
              ((u['name'] ?? '') as String).contains(q) ||
              s.phoneOf(e.key).contains(q.replaceAll(' ', '')));
    }

    final rows = s.users.entries.where(keep).toList();
    SubStatus? subOfUser(String uid) => latest[uid] == null ? null : subStatus(latest[uid]!, now);
    String name(MapEntry<String, Json> e) => (e.value['name'] ?? '') as String;
    DateTime joined(MapEntry<String, Json> e) => timeOrNull(e.value['createdAt']) ?? DateTime(2000);

    void export() => saveCsv(
          csvName('accounts'),
          toCsv([
            [
              ...['الشركة', 'صاحب الحساب', 'الهاتف', 'النوع', 'المحافظة', 'تاريخ التسجيل', 'التوثيق'],
              if (FeatureFlags.subscriptions) 'الاشتراك',
              'موقوف',
            ],
            for (final e in rows)
              [
                company(e.value),
                name(e),
                s.phoneOf(e.key),
                kindName(e.value),
                govName(e.value),
                dmy(timeOrNull(e.value['createdAt'])),
                switch (papersStatus(e.value, s.reviewOf(e.key))) {
                  PapersStatus.verified => 'موثّق',
                  PapersStatus.review => 'قيد المراجعة',
                  PapersStatus.rejected => 'مرفوض',
                  PapersStatus.none => FeatureFlags.papers ? 'لم يرفع المستندات' : 'غير موثّق',
                },
                if (FeatureFlags.subscriptions)
                  subOfUser(e.key) == null ? 'غير مشترك' : subStatusNames[subOfUser(e.key)],
                e.value['suspended'] == true ? 'نعم' : 'لا',
              ],
          ]),
        );

    return AdminPage(
      title: 'الحسابات',
      subtitle: '${fmt(s.users.length)} حساب مسجل',
      actions: [
        OutlinedButton.icon(
            onPressed: export, icon: const Icon(Symbols.download_rounded), label: const Text('تصدير Excel')),
      ],
      children: [
        Wrap(spacing: 12, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
          SearchField(hint: 'ابحث بالاسم أو الشركة أو الهاتف', onChanged: (v) => setState(() => _q = v)),
          for (var i = 0; i < _filters.length; i++)
            if (i != 1 || FeatureFlags.papers) // 1: waiting for review
              ChoiceChip(
                label: Text(_filters[i]),
                selected: _filter == i,
                showCheckmark: false,
                onSelected: (_) => setState(() => _filter = i),
              ),
        ]),
        Box(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: SortTable<MapEntry<String, Json>>(
            rows: rows,
            sortCol: 4,
            ascending: false,
            onTap: (e) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => UserPage(uid: e.key))),
            cols: [
              Col(
                'الشركة',
                (e) => Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(company(e.value), style: tt(context).titleSmall),
                      Text(kindName(e.value), style: tt(context).bodySmall),
                    ]),
                sort: (e) => company(e.value),
              ),
              Col('صاحب الحساب', (e) => Text(name(e)), sort: name),
              Col('الهاتف', (e) => Text(s.phoneOf(e.key), textDirection: TextDirection.ltr),
                  sort: (e) => s.phoneOf(e.key)),
              Col('المحافظة', (e) => Text(govName(e.value)), sort: (e) => govName(e.value)),
              Col('التسجيل', (e) => Text(dmy(timeOrNull(e.value['createdAt']))), sort: joined),
              Col('التوثيق', (e) => paperTag(e.value, s.reviewOf(e.key)),
                  sort: (e) => papersStatus(e.value, s.reviewOf(e.key)).index),
              if (FeatureFlags.subscriptions)
                Col('الاشتراك', (e) => subTag(subOfUser(e.key)), sort: (e) => subOfUser(e.key)?.index ?? 9),
              Col('الحالة', (e) => e.value['suspended'] == true ? const Tag.red('موقوف') : const Text('نشط'),
                  sort: (e) => e.value['suspended'] == true ? 0 : 1),
            ],
          ),
        ),
      ],
    );
  }
}

// ── One business ────────────────────────────────────────────────────────────

const _dealStatus = {'negotiating': 'جارٍ التفاوض', 'agreed': 'تم الاتفاق', 'declined': 'مرفوض', 'cancelled': 'ملغي'};
const _orderStatus = {'new': 'جديدة', 'confirmed': 'مؤكدة', 'delivered': 'تم التسليم', 'cancelled': 'ملغاة'};

class UserPage extends StatefulWidget {
  const UserPage({super.key, required this.uid, this.tab = 0});
  final String uid;
  final int tab;
  @override
  State<UserPage> createState() => _UserPageState();
}

class _UserPageState extends State<UserPage> {
  late final _doc = db.doc('users/${widget.uid}').snapshots();
  late final _review = db.doc('moderation/${widget.uid}').snapshots();
  late int _tab = widget.tab;
  late Future<List<Json>> _history = historyOf(widget.uid);

  void _reloadHistory() => setState(() => _history = historyOf(widget.uid));

  @override
  Widget build(BuildContext context) => StreamBuilder(
        stream: _doc,
        builder: (context, snap) {
          if (snap.hasError) return AdminPage(title: 'الحساب', children: [ErrorBox(retry: () => setState(() {}))]);
          if (!snap.hasData) return const LoadingBox();
          final u = snap.data!.data();
          if (u == null) {
            return const AdminPage(title: 'الحساب', children: [
              EmptyBox(
                  icon: Symbols.person_off_rounded,
                  title: 'تم حذف هذا الحساب',
                  text: 'حذف صاحبه حسابه وبياناته من التطبيق.'),
            ]);
          }
          return StreamBuilder(
            stream: _review,
            builder: (context, r) => ValueListenableBuilder(
              valueListenable: dataVersion,
              builder: (context, _, __) => Loader(
                  future: Snapshot.get(),
                  onRetry: refreshData,
                  builder: (context, s) => _body(s, u, r.data?.data() ?? const {})),
            ),
          );
        },
      );

  Widget _body(Snapshot s, Json u, Json review) {
    final uid = widget.uid;
    final now = DateTime.now();
    bool mine(QDoc d) => ((d.data()['parties'] as List?) ?? const []).contains(uid);
    final ads = s.ads.where((a) => a.data()['sellerId'] == uid).toList();
    final requests = s.requests.where((r) => r.data()['buyerId'] == uid).toList();
    final deals = s.negotiations.where(mine).toList();
    final orders = s.orders.where(mine).toList();
    final subs = [
      for (var i = 0; i < s.subs.length; i++)
        if (s.subs[i].uid == uid) (sub: s.subs[i], doc: s.subDocs[i]),
    ];
    final latest = latestByUser(subs.map((x) => x.sub), now)[uid];
    final name = company(u);
    final suspended = u['suspended'] == true;
    String other(Json d) => ((d['buyerId'] == uid ? d['sellerCompany'] : d['buyerCompany']) ?? '') as String;

    final header = Box(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          CircleAvatar(
            radius: 28,
            backgroundColor: C.greenBg,
            child: Text(name.characters.first, style: tt(context).headlineSmall?.copyWith(color: C.green)),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${u['name'] ?? ''} · ${kindName(u)} · ${placeLabel(u['area'] as String?, u['gov'] as String?)}',
                  style: tt(context).bodyMedium),
              Text('الهاتف ${s.phoneOf(uid)} · سجّل ${dmy(timeOrNull(u['createdAt']))}', style: tt(context).bodySmall),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 6, children: [
                paperTag(u, review),
                if (FeatureFlags.subscriptions) subTag(latest == null ? null : subStatus(latest, now)),
                if (suspended) const Tag.red('موقوف', icon: Symbols.block_rounded),
              ]),
            ]),
          ),
        ]),
        if (suspended) ...[
          const SizedBox(height: 12),
          Text('سبب الإيقاف: ${review['suspendReason'] ?? '—'}', style: tt(context).bodyMedium?.copyWith(color: C.red)),
        ],
        if (review['papers'] == 'rejected' && (review['papersReason'] ?? '') != '') ...[
          const SizedBox(height: 8),
          Text('سبب رفض المستندات: ${review['papersReason']}', style: tt(context).bodySmall),
        ],
        const Divider(height: 28),
        Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
          PaperActions(uid: uid, user: u, review: review, onDone: _reloadHistory),
          if (FeatureFlags.papers && review['papers'] == 'sent')
            TextButton.icon(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => VerifyPage(uid: uid))),
              icon: const Icon(Symbols.fact_check_rounded),
              label: const Text('صفحة المراجعة'),
            ),
          if (Staff.me.isOwner) _SuspendButton(uid: uid, name: name, suspended: suspended, onDone: _reloadHistory),
        ]),
      ]),
    );

    final tabs = {
      0: 'البيانات',
      1: 'الإعلانات (${fmt(ads.length)})',
      2: 'طلبات الشراء (${fmt(requests.length)})',
      3: 'العروض والطلبيات (${fmt(deals.length + orders.length)})',
      if (FeatureFlags.papers) 4: 'المستندات',
      if (FeatureFlags.subscriptions) 5: 'الاشتراك (${fmt(subs.length)})',
      6: 'السجل',
    };
    final shown = tabs.keys.toList();

    final content = switch (_tab) {
      1 => Box(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: SortTable<QDoc>(rows: ads, sortCol: 3, ascending: false, cols: [
            Col('الخامة', (a) => Text(materialName(a.data()['materialId'])),
                sort: (a) => materialName(a.data()['materialId'])),
            Col('الكمية', (a) => Text(tons((a.data()['qty'] ?? 0) as num))),
            Col('السعر',
                (a) => Text(a.data()['hidePrice'] == true ? 'عند الطلب' : perTon((a.data()['price'] ?? 0) as num))),
            Col('نُشر', (a) => Text(dmy(timeOrNull(a.data()['createdAt']))),
                sort: (a) => timeOrNull(a.data()['createdAt']) ?? DateTime(2000)),
            Col('ينتهي', (a) => Text(dmyHm(timeOrNull(a.data()['expiresAt'])))),
            Col(
                'الحالة',
                (a) => (timeOrNull(a.data()['expiresAt'])?.isAfter(now) ?? false)
                    ? const Tag('نشط')
                    : const Tag.grey('منتهي')),
          ]),
        ),
      2 => Box(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: SortTable<QDoc>(rows: requests, sortCol: 3, ascending: false, cols: [
            Col('الخامة', (r) => Text(materialName(r.data()['materialId']))),
            Col('الكمية', (r) => Text(tons((r.data()['qty'] ?? 0) as num))),
            Col('أقصى سعر', (r) => Text(r.data()['budget'] == null ? '—' : perTon(r.data()['budget'] as num))),
            Col('التاريخ', (r) => Text(dmy(timeOrNull(r.data()['createdAt']))),
                sort: (r) => timeOrNull(r.data()['createdAt']) ?? DateTime(2000)),
            Col('الحالة', (r) => r.data()['open'] == true ? const Tag('مفتوح') : const Tag.grey('مغلق')),
          ]),
        ),
      3 => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Box(
            title: 'العروض',
            padding: const EdgeInsets.fromLTRB(0, 16, 0, 8),
            child: SortTable<QDoc>(rows: deals, sortCol: 5, ascending: false, cols: [
              Col('الخامة', (d) => Text(materialName(d.data()['materialId']))),
              Col('الطرف الآخر', (d) => Text(other(d.data()))),
              Col('السعر', (d) => Text(perTon((d.data()['price'] ?? 0) as num))),
              Col('الكمية', (d) => Text(tons((d.data()['qty'] ?? 0) as num))),
              Col('الحالة', (d) => Text(_dealStatus[d.data()['status']] ?? '')),
              Col('التاريخ', (d) => Text(dmy(timeOrNull(d.data()['createdAt']))),
                  sort: (d) => timeOrNull(d.data()['createdAt']) ?? DateTime(2000)),
            ]),
          ),
          const SizedBox(height: 16),
          Box(
            title: 'الطلبيات',
            padding: const EdgeInsets.fromLTRB(0, 16, 0, 8),
            child: SortTable<QDoc>(rows: orders, sortCol: 4, ascending: false, cols: [
              Col('الخامة', (o) => Text(materialName(o.data()['materialId']))),
              Col('الطرف الآخر', (o) => Text(other(o.data()))),
              Col('الإجمالي', (o) => Text(egp((o.data()['total'] ?? 0) as num))),
              Col('الحالة', (o) => Text(_orderStatus[o.data()['status']] ?? '')),
              Col('التاريخ', (o) => Text(dmy(timeOrNull(o.data()['createdAt']))),
                  sort: (o) => timeOrNull(o.data()['createdAt']) ?? DateTime(2000)),
            ]),
          ),
        ]),
      4 => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final k in paperKeys)
            Padding(padding: const EdgeInsets.only(bottom: 16), child: DocViewer(key: ValueKey('$k ${review['papersAt']}'), uid: uid, paper: k)),
        ]),
      5 => Box(
          title: 'الاشتراكات',
          subtitle: 'الاشتراك الملغي يبقى في السجل ولا يُحسب في الأرقام',
          actions: [
            if (Staff.me.isOwner)
              FilledButton.icon(
                onPressed: () => addSubscriptionDialog(context, s, uid),
                icon: const Icon(Symbols.add_rounded),
                label: const Text('تسجيل اشتراك'),
              ),
          ],
          child: subs.isEmpty
              ? const EmptyBox(icon: Symbols.workspace_premium_rounded, title: 'لم يشترك هذا الحساب بعد')
              : SortTable<({Sub sub, QDoc doc})>(rows: subs, sortCol: 1, ascending: false, cols: [
                  Col('الخطة', (x) => Text(plans[x.sub.months] ?? '')),
                  Col('البداية', (x) => Text(dmy(x.sub.start)), sort: (x) => x.sub.start),
                  Col('النهاية', (x) => Text(dmy(x.sub.end))),
                  Col('المبلغ', (x) => Text(egp(x.sub.amount))),
                  Col('الحالة', (x) => subTag(subStatus(x.sub, now))),
                  Col('تاريخ التسجيل', (x) => Text(dmy(timeOrNull(x.doc.data()['createdAt'])))),
                  if (Staff.me.isOwner)
                    Col(
                        '',
                        (x) =>
                            x.sub.cancelled ? const SizedBox.shrink() : _CancelSub(doc: x.doc, onDone: _reloadHistory)),
                ]),
        ),
      6 => Box(
          title: Staff.me.isOwner ? 'كل الإجراءات على هذا الحساب' : 'قرارات التوثيق على هذا الحساب',
          child: Loader(
            future: _history,
            onRetry: _reloadHistory,
            builder: (context, list) => ActivityList(entries: list, empty: 'لم يُتخذ أي إجراء على هذا الحساب بعد'),
          ),
        ),
      _ => Box(
          title: 'بيانات الحساب',
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            KeyValue('اسم النشاط', name),
            KeyValue('صاحب الحساب', (u['name'] ?? '') as String),
            KeyValue('الهاتف', s.phoneOf(uid), ltr: true),
            KeyValue('النوع', kindName(u)),
            KeyValue('المكان', placeLabel(u['area'] as String?, u['gov'] as String?)),
            KeyValue('تاريخ التسجيل', dmyHm(timeOrNull(u['createdAt']))),
            KeyValue('الخامات التي يبيعها',
                [for (final m in (u['materials'] as List?) ?? const []) materialName(m)].join('، ')),
            KeyValue(
                'إعلانات نشطة', fmt(ads.where((a) => timeOrNull(a.data()['expiresAt'])?.isAfter(now) ?? false).length)),
            KeyValue('طلبيات تم تسليمها', fmt(orders.where((o) => o.data()['status'] == 'delivered').length)),
          ]),
        ),
    };

    return AdminPage(
      title: name,
      children: [
        header,
        DefaultTabController(
          length: tabs.length,
          initialIndex: shown.indexOf(_tab),
          child: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [for (final t in tabs.values) Tab(text: t)],
            onTap: (i) => setState(() => _tab = shown[i]),
          ),
        ),
        content,
      ],
    );
  }
}

class _SuspendButton extends StatelessWidget {
  const _SuspendButton({required this.uid, required this.name, required this.suspended, required this.onDone});
  final String uid, name;
  final bool suspended;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    if (suspended) {
      return OutlinedButton.icon(
        icon: const Icon(Symbols.lock_open_rounded),
        label: const Text('إعادة تفعيل الحساب'),
        onPressed: () async {
          if (!await confirmDialog(context,
              title: 'إعادة تفعيل $name؟',
              text: 'سيتمكن صاحب الحساب من استخدام التطبيق ونشر الإعلانات مرة أخرى.',
              yes: 'إعادة التفعيل')) {
            return;
          }
          if (context.mounted &&
              await act(context, () => setSuspended(uid, name, suspend: false), done: 'تمت إعادة تفعيل الحساب')) {
            refreshData();
            onDone();
          }
        },
      );
    }
    return OutlinedButton.icon(
      style: OutlinedButton.styleFrom(foregroundColor: C.red, backgroundColor: C.redBg),
      icon: const Icon(Symbols.block_rounded),
      label: const Text('إيقاف الحساب'),
      onPressed: () async {
        final r = await reasonDialog(context,
            title: 'إيقاف حساب $name',
            intro:
                'لن يتمكن صاحب الحساب من استخدام التطبيق، وتُرفع إعلاناته من السوق حتى تعيد تفعيله. يرى السبب عند فتح التطبيق.',
            presets: const ['مخالفة شروط الاستخدام', 'بيانات غير صحيحة', 'شكاوى متكررة من العملاء'],
            yes: 'إيقاف الحساب');
        if (r != null &&
            context.mounted &&
            await act(context, () => setSuspended(uid, name, suspend: true, reason: r), done: 'تم إيقاف الحساب')) {
          refreshData();
          onDone();
        }
      },
    );
  }
}

class _CancelSub extends StatelessWidget {
  const _CancelSub({required this.doc, required this.onDone});
  final QDoc doc;
  final VoidCallback onDone;
  @override
  Widget build(BuildContext context) => TextButton(
        style: TextButton.styleFrom(foregroundColor: C.red),
        onPressed: () async {
          final r = await reasonDialog(context,
              title: 'إلغاء هذا الاشتراك',
              intro: 'يبقى في السجل لكنه لا يُحسب في عدد المشتركين ولا في الإيراد.',
              presets: const ['سُجّل بالخطأ', 'تم رد المبلغ'],
              yes: 'إلغاء الاشتراك');
          if (r != null &&
              context.mounted &&
              await act(context, () => cancelSubscription(doc, r), done: 'تم إلغاء الاشتراك')) {
            refreshData();
            onDone();
          }
        },
        child: const Text('إلغاء'),
      );
}

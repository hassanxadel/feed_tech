// طلبات التفعيل: businesses waiting for staff to activate them (newest first), and every account by its state:
// active, ending within 7 days (whom to contact about renewing), expired, suspended, refused. The account page
// activates for 1, 3, 6 or 12 months or until a chosen day, extends, suspends, refuses, and keeps a staff note.

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:feedtech/admin/data.dart';
import 'package:feedtech/admin/stats.dart';
import 'package:feedtech/admin/ui.dart';
import 'package:feedtech/core/constants/egypt_places.dart';

Widget accountTag(AccountRec? a) => switch (a?.shown ?? 'pending') {
      'active' => Tag(accountStatusNames['active']!, icon: Symbols.check_circle_rounded),
      'pending' => Tag.gold(accountStatusNames['pending']!, icon: Symbols.hourglass_top_rounded),
      final s => Tag.red(accountStatusNames[s] ?? s),
    };

enum _Filter {
  pending('بانتظار التفعيل'),
  active('مفعّل'),
  ending('ينتهي خلال 7 أيام'),
  expired('منتهي'),
  suspended('موقوف'),
  rejected('مرفوض');

  const _Filter(this.label);
  final String label;

  bool has(AccountRec a) => switch (this) {
        ending => a.endsWithin(const Duration(days: 7)),
        _ => a.shown == name,
      };
}

typedef _Row = ({AccountRec account, Json user, String phone});

class AccountsPage extends StatefulWidget {
  const AccountsPage({super.key});
  @override
  State<AccountsPage> createState() => _AccountsPageState();
}

class _AccountsPageState extends State<AccountsPage> {
  _Filter _filter = _Filter.pending;
  final _users = <String, Json>{};
  late Future<Map<String, String>> _phones = loadPhones();

  // Each account with its business's public profile (fetched once per business while the page is open).
  late final Stream<List<_Row>> _rows = watchAccounts().asyncMap((list) async {
    final missing = [for (final a in list) if (!_users.containsKey(a.uid)) a.uid];
    final docs = await Future.wait([for (final id in missing) db.doc('users/$id').get()]);
    for (final d in docs) {
      _users[d.id] = d.data() ?? const {};
    }
    final phones = await _phones;
    return [for (final a in list) (account: a, user: _users[a.uid] ?? const {}, phone: phones[a.uid] ?? '')];
  });

  @override
  Widget build(BuildContext context) => StreamBuilder<List<_Row>>(
        stream: _rows,
        builder: (context, snap) {
          if (snap.hasError) {
            return AdminPage(title: 'طلبات التفعيل', children: [ErrorBox(retry: () => setState(() => _phones = loadPhones()))]);
          }
          if (!snap.hasData) return const LoadingBox();
          final all = snap.data!;
          final rows = all.where((r) => _filter.has(r.account)).toList()
            ..sort((a, b) => _filter == _Filter.ending
                ? a.account.expiresAt!.compareTo(b.account.expiresAt!) // soonest first
                : (b.account.createdAt ?? DateTime(0)).compareTo(a.account.createdAt ?? DateTime(0))); // newest first
          final waiting = all.where((r) => _Filter.pending.has(r.account)).length;
          return AdminPage(
            title: 'طلبات التفعيل',
            subtitle: waiting == 0 ? 'لا توجد حسابات بانتظار التفعيل' : '$waiting بانتظار التفعيل، الأحدث أولاً',
            children: [
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final f in _Filter.values)
                  ChoiceChip(
                    label: Text('${f.label} (${all.where((r) => f.has(r.account)).length})'),
                    selected: f == _filter,
                    onSelected: (_) => setState(() => _filter = f),
                  ),
              ]),
              Box(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: rows.isEmpty
                    ? EmptyBox(icon: Symbols.task_alt_rounded, title: 'لا توجد حسابات في "${_filter.label}"', text: '')
                    : SortTable<_Row>(
                        rows: rows,
                        onTap: (r) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => AccountPage(uid: r.account.uid))),
                        cols: [
                          Col('الشركة', (r) => Text(company(r.user), style: tt(context).titleSmall)),
                          Col('صاحب الحساب', (r) => Text((r.user['name'] ?? '') as String)),
                          Col('الهاتف', (r) => Text(r.phone, textDirection: TextDirection.ltr)),
                          Col('المحافظة', (r) => Text(govName(r.user))),
                          Col('التسجيل', (r) => Text(dmy(r.account.createdAt))),
                          Col('ينتهي', (r) => Text(dmy(r.account.expiresAt))),
                          Col('الحالة', (r) => accountTag(r.account)),
                          Col('', (_) => const Icon(Symbols.chevron_left_rounded, color: C.muted)),
                        ],
                      ),
              ),
            ],
          );
        },
      );
}

// ── One account ─────────────────────────────────────────────────────────────

class AccountPage extends StatefulWidget {
  const AccountPage({super.key, required this.uid});
  final String uid;
  @override
  State<AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends State<AccountPage> {
  late final Future<Json?> _user = db.doc('users/${widget.uid}').get().then((d) => d.data());
  late final Future<String> _phone =
      db.doc('users/${widget.uid}/private/contact').get().then((d) => (d.data()?['phone'] ?? '') as String);
  late final Stream<AccountRec?> _account = watchAccount(widget.uid);
  final _note = TextEditingController();
  late final Future<void> _noteLoaded = loadNote(widget.uid).then((n) => _note.text = n);

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  /// 1, 3, 6 or 12 months from [from], or a chosen day (until its end).
  Future<DateTime?> _pickEnd(DateTime from) async {
    const options = {1: 'شهر', 3: '3 أشهر', 6: '6 أشهر', 12: 'سنة'};
    final months = await showDialog<int>(
      context: context,
      builder: (c) => SimpleDialog(title: const Text('مدة التفعيل'), children: [
        for (final o in options.entries)
          SimpleDialogOption(
            onPressed: () => Navigator.pop(c, o.key),
            child: Text('${o.value} — حتى ${dmy(plusMonths(from, o.key))}'),
          ),
        SimpleDialogOption(onPressed: () => Navigator.pop(c, 0), child: const Text('تاريخ آخر…')),
      ]),
    );
    if (months == null || !mounted) return null;
    if (months > 0) return plusMonths(from, months);
    final now = DateTime.now();
    final day = await showDatePicker(
        context: context, firstDate: now, lastDate: now.add(const Duration(days: 3660)), initialDate: plusMonths(from, 1));
    return day == null ? null : DateTime(day.year, day.month, day.day, 23, 59);
  }

  Future<void> _activate(AccountRec a, String name) async {
    final until = await _pickEnd(a.renewFrom);
    if (until == null || !mounted) return;
    await act(context, () => activateAccount(a, name, until), done: 'تم الحفظ: مفعّل حتى ${dmy(until)}');
  }

  Future<void> _stop(AccountRec a, String name, String status) async {
    final suspend = status == 'suspended';
    final reason = await reasonDialog(context,
        title: suspend ? 'إيقاف الحساب' : 'رفض طلب التفعيل',
        yes: suspend ? 'إيقاف' : 'رفض',
        intro: 'السبب للسجل الداخلي فقط، ولا يظهر لصاحب الحساب.');
    if (reason == null || !mounted) return;
    await act(context, () => stopAccount(a, name, status, reason: reason), done: suspend ? 'تم إيقاف الحساب' : 'تم رفض الطلب');
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Json?>(
        future: _user,
        builder: (context, u) {
          if (u.hasError) return AdminPage(title: 'الحساب', children: [ErrorBox(retry: () => setState(() {}))]);
          if (u.connectionState != ConnectionState.done) return const LoadingBox();
          final user = u.data;
          if (user == null) {
            return const AdminPage(
                title: 'الحساب', children: [EmptyBox(icon: Symbols.person_off_rounded, title: 'تم حذف هذا الحساب')]);
          }
          final name = company(user);
          return StreamBuilder<AccountRec?>(
            stream: _account,
            builder: (context, s) {
              final a = s.data ?? AccountRec(widget.uid, const {});
              final owner = Staff.me.isOwner;
              final shown = a.shown;
              return AdminPage(title: name, subtitle: accountStatusNames[shown], children: [
                Box(
                  title: 'بيانات التسجيل',
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    KeyValue('اسم النشاط', name),
                    KeyValue('صاحب الحساب', (user['name'] ?? '') as String),
                    FutureBuilder(future: _phone, builder: (context, p) => KeyValue('الهاتف', p.data ?? '…', ltr: true)),
                    KeyValue('النوع', kindName(user)),
                    KeyValue('المكان', placeLabel(user['area'] as String?, user['gov'] as String?)),
                    KeyValue('الخامات', [for (final m in (user['materials'] as List?) ?? const []) materialName(m)].join('، ')),
                    KeyValue('عن النشاط', (user['about'] ?? '') as String),
                    KeyValue('تاريخ التسجيل', dmyHm(a.createdAt ?? timeOrNull(user['createdAt']))),
                  ]),
                ),
                Box(
                  title: 'التفعيل',
                  actions: [accountTag(a)],
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    KeyValue('الحالة', accountStatusNames[shown] ?? shown),
                    KeyValue('مفعّل منذ', dmy(a.activatedAt)),
                    KeyValue('ينتهي', a.expiresAt == null ? (shown == 'active' ? 'بدون تاريخ انتهاء' : '—') : dmyHm(a.expiresAt)),
                    KeyValue('آخر تغيير', dmyHm(a.updatedAt)),
                    const SizedBox(height: 12),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      if (a.activation != 'reactivate' || owner)
                        FilledButton.icon(
                          onPressed: () => _activate(a, name),
                          icon: const Icon(Symbols.how_to_reg_rounded),
                          label: Text(const {'activate': 'تفعيل', 'extend': 'تمديد', 'reactivate': 'إعادة تفعيل'}[a.activation]!),
                        ),
                      if (owner && shown == 'pending')
                        OutlinedButton.icon(
                          onPressed: () => _stop(a, name, 'rejected'),
                          icon: const Icon(Symbols.cancel_rounded),
                          label: const Text('رفض'),
                        ),
                      if (owner && (shown == 'active' || shown == 'expired'))
                        OutlinedButton.icon(
                          onPressed: () => _stop(a, name, 'suspended'),
                          icon: const Icon(Symbols.block_rounded),
                          label: const Text('إيقاف'),
                        ),
                    ]),
                  ]),
                ),
                Box(
                  title: 'ملاحظة داخلية',
                  subtitle: 'للفريق فقط، لا تظهر لصاحب الحساب',
                  child: FutureBuilder(
                    future: _noteLoaded,
                    builder: (context, n) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      TextField(controller: _note, maxLines: 4, maxLength: 1000, enabled: n.connectionState == ConnectionState.done),
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: FilledButton.tonal(
                          onPressed: () => act(context, () => saveNote(widget.uid, _note.text), done: 'تم حفظ الملاحظة'),
                          child: const Text('حفظ الملاحظة'),
                        ),
                      ),
                    ]),
                  ),
                ),
              ]);
            },
          );
        },
      );
}

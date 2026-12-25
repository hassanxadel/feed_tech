// تفعيل الحسابات: businesses waiting for activation (those who asked for it on WhatsApp from the app first, "طلب
// التفعيل"), and every account by
// its state: active, ending within 7 days (whom to remind), expired, suspended, refused. Activate, renew (+1 month)
// and reject go through the backend (backend/src/admin.mjs), which records the payment and sends the WhatsApp
// message; with codes sent by hand there is no backend, so they are written here (staffDecide) and staff send the
// WhatsApp message themselves. The owner still suspends and reactivates here, and anyone keeps a staff note.

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:feedtech/admin/data.dart';
import 'package:feedtech/admin/stats.dart';
import 'package:feedtech/admin/ui.dart';
import 'package:feedtech/core/constants/egypt_places.dart';
import 'package:feedtech/core/env/app_env.dart';

Widget accountTag(AccountRec? a) => switch (a?.shown ?? 'pending') {
      'active' => Tag(accountStatusNames['active']!, icon: Symbols.check_circle_rounded),
      'pending' => Tag.gold(accountStatusNames['pending']!, icon: Symbols.hourglass_top_rounded),
      final s => Tag.red(accountStatusNames[s] ?? s),
    };

/// "طلب التفعيل" and when, or a dash.
Widget requestTag(AccountRec a) => a.requestedAt == null
    ? const Text('—')
    : Tag.gold('طلب التفعيل ${dmy(a.requestedAt)}', icon: Symbols.chat_rounded);

/// After the backend's answer: saved, and whether the WhatsApp message went out.
Future<void> _decided(BuildContext context, Future<bool> Function() run, String done) async {
  var whatsApp = true;
  if (await act(context, () async => whatsApp = await run(), done: done) && !whatsApp && context.mounted) {
    AppEnv.usesBackend
        ? toast(context, 'تم الحفظ، لكن لم تصل رسالة واتساب. أبلغ صاحب الحساب بنفسك.', error: true)
        : toast(context, 'تم الحفظ. أبلغ صاحب الحساب على واتساب بنفسك.');
  }
}

/// Activate for the plan's months, with a payment record at the current price; or renew the same way.
Future<void> decideActivate(BuildContext context, AccountRec a, String name) async {
  final fee = await loadFee().catchError((Object _) => defaultFee);
  final renew = a.shown == 'active' || a.shown == 'expired';
  final until = plusMonths(a.renewFrom, 1);
  if (!context.mounted ||
      !await confirmDialog(context,
          title: renew ? 'تجديد اشتراك $name شهراً؟' : 'تفعيل $name؟',
          text: 'يصبح الحساب مفعّلاً حتى ${dmy(until)}، وتُسجّل دفعة ${egp(fee)}، '
              '${AppEnv.usesBackend ? 'وتصل لصاحب الحساب رسالة واتساب وإشعار في التطبيق.' : 'ويصل لصاحب الحساب إشعار في التطبيق، وتبلغه أنت على واتساب.'}',
          yes: renew ? 'تجديد' : 'تفعيل')) {
    return;
  }
  if (context.mounted) {
    await _decided(context, () => staffDecide(renew ? 'renew' : 'activate', a.uid),
        renew ? 'تم التجديد حتى ${dmy(until)}' : 'تم التفعيل حتى ${dmy(until)}');
  }
}

/// Refuse with a reason (kept in the log); the business gets a polite WhatsApp message with the support contact.
Future<void> decideReject(BuildContext context, AccountRec a, String name) async {
  final reason = await reasonDialog(context,
      title: 'رفض $name',
      yes: 'رفض',
      intro: AppEnv.usesBackend
          ? 'السبب للسجل الداخلي فقط. تصل لصاحب الحساب رسالة واتساب مهذبة برقم خدمة العملاء.'
          : 'السبب للسجل الداخلي فقط. أبلغ صاحب الحساب على واتساب بنفسك.');
  if (reason == null || !context.mounted) return;
  await _decided(context, () => staffDecide('reject', a.uid, reason: reason), 'تم رفض الطلب');
}

enum _Filter {
  pending('في انتظار الدفع'),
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
  late Stream<List<_Row>> _rows = _watch();

  // Pulled: the accounts, their businesses and phones read again.
  Future<void> _refresh() {
    _users.clear();
    _phones = loadPhones();
    final (rows, first) = watched(_watch());
    setState(() => _rows = rows);
    return first;
  }

  Stream<List<_Row>> _watch() => watchAccounts().asyncMap((list) async {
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
            return AdminPage(
                title: 'تفعيل الحسابات',
                onRefresh: _refresh,
                children: [ErrorBox(retry: () => setState(() => _phones = loadPhones()))]);
          }
          if (!snap.hasData) return const LoadingBox();
          final all = snap.data!;
          DateTime newest(_Row r) => r.account.createdAt ?? DateTime(0);
          final rows = all.where((r) => _filter.has(r.account)).toList()
            ..sort((a, b) => switch (_filter) {
                  _Filter.ending => a.account.expiresAt!.compareTo(b.account.expiresAt!), // soonest first
                  // "طلب التفعيل" first (the earliest request first), then the newest sign-ups
                  _Filter.pending || _Filter.expired when (a.account.requestedAt != null) != (b.account.requestedAt != null) =>
                    a.account.requestedAt != null ? -1 : 1,
                  _Filter.pending || _Filter.expired when a.account.requestedAt != null =>
                    a.account.requestedAt!.compareTo(b.account.requestedAt!),
                  _ => newest(b).compareTo(newest(a)),
                });
          final waiting = all.where((r) => _Filter.pending.has(r.account)).length;
          final asked = all.where((r) => _Filter.pending.has(r.account) && r.account.requestedAt != null).length;
          return AdminPage(
            title: 'تفعيل الحسابات',
            onRefresh: _refresh,
            subtitle: waiting == 0
                ? 'لا توجد حسابات في انتظار الدفع'
                : '$waiting في انتظار الدفع، منهم $asked طلبوا التفعيل على واتساب (أولاً في القائمة)',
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
                          Col('النوع', (r) => Text(kindName(r.user))),
                          Col('التسجيل', (r) => Text(dmy(r.account.createdAt))),
                          Col('طلب التفعيل', (r) => requestTag(r.account)),
                          Col('ينتهي', (r) => Text(dmy(r.account.expiresAt))),
                          Col('الحالة', (r) => accountTag(r.account)),
                          if (_filter == _Filter.pending)
                            Col('', (r) => Wrap(spacing: 6, children: [
                                  FilledButton(
                                      onPressed: () => decideActivate(context, r.account, company(r.user)),
                                      child: const Text('تفعيل')),
                                  OutlinedButton(
                                      onPressed: () => decideReject(context, r.account, company(r.user)),
                                      child: const Text('رفض')),
                                ])),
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
                    KeyValue('طلب التفعيل', a.requestedAt == null ? '—' : dmyHm(a.requestedAt)),
                    const SizedBox(height: 12),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      if (shown != 'suspended')
                        FilledButton.icon(
                          onPressed: () => decideActivate(context, a, name),
                          icon: const Icon(Symbols.how_to_reg_rounded),
                          label: Text(shown == 'active' || shown == 'expired' ? 'تجديد شهر' : 'تفعيل'),
                        ),
                      if (owner && shown == 'suspended')
                        FilledButton.icon(
                          onPressed: () => _activate(a, name),
                          icon: const Icon(Symbols.how_to_reg_rounded),
                          label: const Text('إعادة تفعيل'),
                        ),
                      if (shown == 'pending' || shown == 'expired')
                        OutlinedButton.icon(
                          onPressed: () => decideReject(context, a, name),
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
                      TextField(
                          controller: _note,
                          scrollPadding: const EdgeInsets.fromLTRB(20, 20, 20, 200), // "حفظ الملاحظة" too
                          maxLines: 4,
                          textInputAction: TextInputAction.newline,
                          maxLength: 1000,
                          enabled: n.connectionState == ConnectionState.done),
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

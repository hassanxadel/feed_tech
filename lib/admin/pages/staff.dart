// المشرفون (owner only): the head manager's account. Adding, disabling and temporary passwords run in
// Cloud Functions (functions/index.js), because only the server may create accounts or set roles. While
// FeatureFlags.staffFunctions is off, the page only lists the accounts and points to tool/admins.mjs.

import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:feedtech/admin/data.dart';
import 'package:feedtech/admin/ui.dart';
import 'package:feedtech/core/env/feature_flags.dart';
import 'package:feedtech/core/widgets/keyboard.dart';

class StaffPage extends StatefulWidget {
  const StaffPage({super.key});
  @override
  State<StaffPage> createState() => _StaffPageState();
}

class _StaffPageState extends State<StaffPage> {
  final _staff = db.collection('admins').snapshots();
  bool _busy = false;

  /// Runs a staff function; returns its result, or null after telling the owner what went wrong.
  Future<Json?> _call(String name, Json data) async {
    if (_busy) return null;
    setState(() => _busy = true);
    try {
      return await callStaff(name, data);
    } catch (e) {
      debugPrint('$name: $e');
      if (mounted) {
        toast(
          context,
          e is FirebaseFunctionsException
              ? switch (e.code) {
                  'already-exists' => 'هذا البريد مستخدم في حساب آخر.',
                  'invalid-argument' => 'تأكد من الاسم والبريد الإلكتروني.',
                  'permission-denied' => 'ليست لديك صلاحية لهذا الإجراء.',
                  'not-found' ||
                  'unavailable' ||
                  'internal' =>
                    'خدمة المشرفين غير مفعّلة بعد (تحتاج خطة Blaze ونشر Cloud Functions). استخدم tool/admins.mjs مؤقتاً.',
                  _ => 'تعذّر تنفيذ الطلب (${e.code}).',
                }
              : 'تعذّر تنفيذ الطلب. تأكد من الاتصال ثم حاول مرة أخرى.',
          error: true,
        );
      }
      return null;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _showPassword(String email, String password) => showDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('كلمة المرور المؤقتة'),
          content: SizedBox(
            width: 460,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              KeyValue('البريد الإلكتروني', email, ltr: true),
              Container(
                margin: const EdgeInsets.symmetric(vertical: 10),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: C.group, borderRadius: BorderRadius.circular(10)),
                child: Row(children: [
                  Expanded(
                    child: SelectableText(password,
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(fontFamily: 'monospace', fontSize: 18)),
                  ),
                  IconButton(
                    tooltip: 'نسخ',
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: password));
                      toast(context, 'تم النسخ');
                    },
                    icon: const Icon(Symbols.content_copy_rounded),
                  ),
                ]),
              ),
              const Text('أعطها للمدير بنفسك (مكالمة أو رسالة خاصة). سيُطلب منه اختيار كلمة مرور جديدة عند أول دخول. '
                  'لن تظهر هذه الكلمة مرة أخرى.'),
            ]),
          ),
          actions: [FilledButton(onPressed: () => Navigator.pop(context), child: const Text('تم'))],
        ),
      );

  Future<void> _add() async {
    final name = TextEditingController(), email = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('إضافة مدير عام'),
        content: SizedBox(
          width: 440,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
                controller: name,
                textInputAction: TextInputAction.next,
                onEditingComplete: nextField,
                decoration: const InputDecoration(labelText: 'الاسم')),
            const SizedBox(height: 12),
            TextField(
              controller: email,
              textDirection: TextDirection.ltr,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.done,
              decoration: const InputDecoration(labelText: 'البريد الإلكتروني'),
            ),
            const SizedBox(height: 10),
            Text('يستطيع المدير العام رؤية كل الأرقام وتوثيق الحسابات، ولا يستطيع إدارة المشرفين أو تغيير الإعدادات.',
                style: tt(context).bodySmall),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('رجوع')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('إنشاء الحساب')),
        ],
      ),
    );
    if (ok != true) return;
    final r = await _call('staffCreate', {'name': name.text.trim(), 'email': email.text.trim()});
    if (r != null && mounted) await _showPassword(email.text.trim(), r['password'] as String);
  }

  @override
  Widget build(BuildContext context) => StreamBuilder(
        stream: _staff,
        builder: (context, snap) {
          if (snap.hasError) return AdminPage(title: 'المشرفون', children: [ErrorBox(retry: () => setState(() {}))]);
          if (!snap.hasData) return const LoadingBox();
          final rows = snap.data!.docs.toList()
            ..sort((a, b) => (a.data()['role'] == 'owner' ? 0 : 1).compareTo(b.data()['role'] == 'owner' ? 0 : 1));
          return AdminPage(
            title: 'المشرفون',
            subtitle: 'من يستطيع الدخول إلى لوحة التحكم',
            actions: [
              if (FeatureFlags.staffFunctions)
                FilledButton.icon(
                  onPressed: _busy ? null : _add,
                  icon: const Icon(Symbols.person_add_rounded),
                  label: const Text('إضافة مدير عام'),
                ),
            ],
            children: [
              // Staff functions can take a few seconds (a cold start on the server).
              if (_busy) const LinearProgressIndicator(),
              Box(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: SortTable<QDoc>(rows: rows, cols: [
                  Col('الاسم', (d) => Text((d.data()['name'] ?? '') as String, style: tt(context).titleSmall)),
                  Col('البريد الإلكتروني',
                      (d) => Text((d.data()['email'] ?? '') as String, textDirection: TextDirection.ltr)),
                  Col('الدور', (d) => Text(roleName(d.data()['role'] as String?))),
                  Col('الحالة', (d) => d.data()['disabled'] == true ? const Tag.red('موقوف') : const Tag('نشط')),
                  Col(
                      'كلمة المرور',
                      (d) => d.data()['mustChangePassword'] == true
                          ? const Tag.gold('مؤقتة، لم تُغيّر بعد')
                          : Text(switch (timeOrNull(d.data()['passwordChangedAt'])) {
                              null => '—',
                              final at => 'غُيّرت ${dmy(at)}',
                            })),
                  Col('', (d) {
                    final x = d.data();
                    if (x['role'] != 'manager' || !FeatureFlags.staffFunctions) return const SizedBox.shrink();
                    final off = x['disabled'] == true;
                    return Row(mainAxisSize: MainAxisSize.min, children: [
                      TextButton(
                        onPressed: _busy
                            ? null
                            : () async {
                                if (!await confirmDialog(context,
                                    title: 'كلمة مرور مؤقتة جديدة لـ ${x['name']}؟',
                                    text:
                                        'تتوقف كلمة المرور الحالية فوراً ويخرج من لوحة التحكم، ويختار كلمة جديدة عند الدخول.',
                                    yes: 'إنشاء كلمة مؤقتة')) {
                                  return;
                                }
                                final r = await _call('staffResetPassword', {'uid': d.id});
                                if (r != null && mounted) {
                                  await _showPassword((x['email'] ?? '') as String, r['password'] as String);
                                }
                              },
                        child: const Text('كلمة مرور مؤقتة'),
                      ),
                      TextButton(
                        style: TextButton.styleFrom(foregroundColor: off ? C.green : C.red),
                        onPressed: _busy
                            ? null
                            : () async {
                                if (!await confirmDialog(context,
                                    title: off ? 'تفعيل حساب ${x['name']}؟' : 'إيقاف حساب ${x['name']}؟',
                                    text: off
                                        ? 'يستطيع الدخول إلى لوحة التحكم مرة أخرى بكلمة المرور الحالية.'
                                        : 'يخرج من لوحة التحكم فوراً ولا يستطيع الدخول حتى تعيد تفعيله.',
                                    yes: off ? 'تفعيل' : 'إيقاف',
                                    danger: !off)) {
                                  return;
                                }
                                if (await _call('staffSetDisabled', {'uid': d.id, 'disabled': !off}) != null &&
                                    context.mounted) {
                                  toast(context, off ? 'تم تفعيل الحساب' : 'تم إيقاف الحساب');
                                }
                              },
                        child: Text(off ? 'تفعيل' : 'إيقاف'),
                      ),
                    ]);
                  }),
                ]),
              ),
              Box(
                title: 'ملاحظات',
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text(FeatureFlags.staffFunctions
                      ? '• صاحب التطبيق يُنشأ بالسكربت tool/admins.mjs فقط، ولا يمكن إيقافه من هنا.'
                      : '• لإضافة مشرف أو إيقافه أو إعطائه كلمة مرور مؤقتة، شغّل السكربت tool/admins.mjs (الخطوات في docs/ADMIN.md).'),
                  const Text('• كل إضافة أو إيقاف أو كلمة مرور مؤقتة تُسجّل في سجل النشاط.'),
                ]),
              ),
            ],
          );
        },
      );
}

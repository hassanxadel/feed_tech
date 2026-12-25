// الإعدادات (owner only): the monthly subscription fee. Changing it is logged; subscriptions already
// recorded keep the fee they were paid at, so past revenue never changes.

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:feedtech/admin/data.dart';
import 'package:feedtech/admin/ui.dart';
import 'package:feedtech/core/env/feature_flags.dart';
import 'package:feedtech/core/utils/arabic.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late Future<int> _fee = loadFee();
  final _input = TextEditingController();
  String? _error;

  Future<void> _save(int from) async {
    final to = roundedAmount(_input.text);
    if (to == null || to < 1 || to > 1000000) return setState(() => _error = 'اكتب مبلغاً بالجنيه بين 1 و 1,000,000');
    if (to == from) return setState(() => _error = 'هذه هي الرسوم الحالية بالفعل');
    setState(() => _error = null);
    if (!await confirmDialog(context,
        title: 'تغيير رسوم الاشتراك الشهري؟',
        text: 'من ${egp(from)} إلى ${egp(to)} شهرياً. الاشتراكات التي تُسجّل بعد الآن تُحسب بالرسوم الجديدة، '
            'والاشتراكات المسجلة قبل ذلك تبقى بالرسوم التي دُفعت بها.',
        yes: 'تغيير الرسوم')) {
      return;
    }
    if (mounted && await act(context, () => saveFee(from, to), done: 'تم تغيير رسوم الاشتراك')) {
      _input.clear();
      setState(() => _fee = loadFee());
      refreshData();
    }
  }

  @override
  Widget build(BuildContext context) => AdminPage(
        title: 'الإعدادات',
        children: [
          if (FeatureFlags.subscriptions)
            Box(
              title: 'رسوم الاشتراك الشهري',
              subtitle: 'تُحسب بها الاشتراكات الجديدة. الاشتراكات المسجلة قبلها تبقى بالرسوم التي دُفعت',
              child: Loader(
                future: _fee,
                onRetry: () => setState(() => _fee = loadFee()),
                builder: (context, fee) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(egp(fee), style: tt(context).displaySmall?.copyWith(color: C.green)),
                  const SizedBox(height: 16),
                  Wrap(spacing: 12, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    SizedBox(
                      width: 240,
                      child: TextField(
                        controller: _input,
                        scrollPadding: const EdgeInsets.fromLTRB(20, 20, 20, 110), // "حفظ" too, below it on a phone
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        textInputAction: TextInputAction.done,
                        decoration: InputDecoration(labelText: 'الرسوم الجديدة بالجنيه', errorText: _error),
                        onSubmitted: (_) => _save(fee),
                      ),
                    ),
                    FilledButton(onPressed: () => _save(fee), child: const Text('حفظ')),
                  ]),
                ]),
              ),
            ),
          const Box(
            title: 'الأمان',
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _Fact(Symbols.timer_rounded, 'تسجيل الخروج تلقائياً بعد 30 دقيقة دون نشاط، وعند إغلاق نافذة المتصفح.'),
              _Fact(Symbols.password_rounded,
                  'كلمات المرور 12 حرفاً على الأقل، ويُطلب تغيير كلمة المرور المؤقتة عند أول دخول.'),
              _Fact(Symbols.shield_lock_rounded,
                  'الصلاحيات محفوظة في الخادم: حسابات التطبيق العادية لا تستطيع قراءة بيانات لوحة التحكم ولا تعديلها.'),
              _Fact(Symbols.history_rounded, 'كل توثيق وإيقاف وتغيير يجريه المشرفون يُسجّل في سجل النشاط.'),
            ]),
          ),
        ],
      );
}

class _Fact extends StatelessWidget {
  const _Fact(this.icon, this.text);
  final IconData icon;
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, color: C.green, size: 22),
          const SizedBox(width: 10),
          Expanded(child: Text(text)),
        ]),
      );
}

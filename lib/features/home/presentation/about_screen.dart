// "عن فيد تك": what the app is, who it is for and how it works, from the strip at the end of home and from حسابي.
// No price, plan or payment word here (test/unit/no_payment_words_test.dart).

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:feedtech/core/env/app_env.dart';
import 'package:feedtech/core/theme/app_theme.dart';
import 'package:feedtech/core/widgets/app_logo.dart';
import 'package:feedtech/core/widgets/feedback.dart';
import 'package:feedtech/core/widgets/info_widgets.dart';
import 'package:feedtech/core/widgets/ios.dart';
import 'package:feedtech/features/profile/presentation/activation.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  static const _who = [
    (Symbols.factory_rounded, 'مصانع الأعلاف', 'اطلب خاماتك مرة واحدة، وقارن العروض اللي توصلك.'),
    (Symbols.storefront_rounded, 'التجار', 'اشتري وبيع من مكان واحد، واعرف متوسط السوق كل يوم.'),
    (Symbols.local_shipping_rounded, 'الموردون والمستوردون', 'اعرض بضاعتك على المصانع والتجار في كل المحافظات.'),
  ];
  static const _how = [
    (Symbols.shopping_cart_rounded, 'الشراء', 'اكتب المنتج والكمية ومكان التسليم، والبائعون يبعتولك عروضهم. أو ابحث في السوق واختار الإعلان المناسب.'),
    (Symbols.sell_rounded, 'البيع', 'انزل إعلان ببضاعتك وصورها وسعرها. الإعلان يفضل ظاهر 24 ساعة، وتقدر تعيد نشره بضغطة.'),
    (Symbols.handshake_rounded, 'التفاوض', 'ابعت سعرك على أي إعلان أو طلب. الطرف التاني يوافق، أو يرفض، أو يرد بسعر جديد.'),
    (Symbols.receipt_long_rounded, 'الطلبيات', 'بعد الاتفاق تتحول الصفقة لطلبية، وتتابعها من التأكيد لحد التسليم.'),
  ];
  static const _trust = [
    (Symbols.verified_rounded, 'التوثيق', 'علامة "موثّق" معناها إننا راجعنا البطاقة الضريبية والسجل التجاري للشركة.'),
    (Symbols.query_stats_rounded, 'مؤشر الأسعار', 'متوسط سعر الطن لكل منتج كل يوم، والتغيّر عن اليوم السابق. متوسطات فقط، بدون سعر أي شركة بعينها.'),
  ];

  static Section _section(String header, List<(IconData, String, String)> items) =>
      Section(header: header, inset: 66, children: [
        for (final (icon, title, sub) in items) IosTile(icon: icon, title: title, subtitle: sub),
      ]);

  static IosTile _page(IconData icon, String title, Uri url) => IosTile(
        icon: icon,
        title: title,
        trailing: const Icon(Symbols.open_in_new_rounded, color: C.muted, size: 22),
        onTap: () => launchUrl(url, mode: LaunchMode.inAppBrowserView),
      );

  @override
  Widget build(BuildContext context) => IosPage(
        title: 'عن فيد تك',
        large: false,
        padding: const EdgeInsets.fromLTRB(16, 24, 16, 32),
        children: [
          const Center(child: AppLogo(size: 72)),
          const SizedBox(height: 12),
          Text('فيد تك',
              textAlign: TextAlign.center, style: tt(context).headlineSmall?.copyWith(color: C.green, height: 1.3)),
          const SizedBox(height: 4),
          Text('سوق خامات الأعلاف في مصر: المصانع والتجار والموردون يبيعون ويشترون ويتفاوضون في مكان واحد، من الموبايل.',
              textAlign: TextAlign.center, style: tt(context).bodyMedium),
          const SizedBox(height: 24),
          _section('لمين فيد تك؟', _who),
          _section('إزاي بيشتغل؟', _how),
          _section('ثقة وشفافية', _trust),
          const SectionTitle('محتاج مساعدة؟'),
          const SupportLink(primary: true),
          const SizedBox(height: 24),
          Section(children: [
            _page(Symbols.privacy_tip_rounded, 'سياسة الخصوصية', AppEnv.privacyUrl),
            _page(Symbols.gavel_rounded, 'شروط الاستخدام', AppEnv.termsUrl),
          ]),
        ],
      );
}

// The home tab with data like the live app's: five products with prices, banners, unread notifications.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:feedtech/app/activity.dart';
import 'package:feedtech/app/di.dart';
import 'package:feedtech/app/main_shell.dart';
import 'package:feedtech/core/utils/dates.dart';
import 'package:feedtech/features/catalog/domain/product.dart';
import 'package:feedtech/features/home/domain/promo_banner.dart';
import 'package:feedtech/features/notifications/domain/app_notification.dart';
import 'package:feedtech/features/profile/domain/business.dart';
import 'package:feedtech/features/profile/domain/me.dart';

import 'fakes.dart';

/// Just signed up: only what sign-up asks for.
const newBusiness = Business(
    id: 'me', company: 'مصنع النور للأعلاف', name: 'محمود عبد الله', area: 'السادات', gov: 'المنوفية', kinds: ['trader']);

/// Yesterday's and older averages of five products: up, down and flat.
Map<String, Map<String, int>> samplePrices() => {
      for (final (id, base, step) in [
        ('yellow_corn', 14500, 200),
        ('soy_46', 27800, -350),
        ('sunflower_36', 16900, 120),
        ('bran', 11200, 0),
        ('soy_oil', 68500, 900),
      ])
        id: {
          for (var d = 1; d <= 28; d++)
            dayKey(dayFromToday(-d)): d == 1 ? base : base - step - ((d * 37) % 11 - 5) * base ~/ 900,
        },
    };

const _banners = [
  PromoBanner(id: 'b1', image: 'banners/prices.jpg', title: 'كل أسعار الأعلاف في جيبك', sub: 'متوسط سعر 20 منتجاً يومياً',
      button: 'شاهد الأسعار', link: 'app:prices', alt: 'حبوب ذرة صفراء'),
  PromoBanner(id: 'b2', image: 'banners/request.jpg', title: 'اطلب مرة واحدة والعروض تصلك', sub: 'اكتب طلبك وتصلك الأسعار',
      button: 'اطلب بضاعة', link: 'app:request', alt: 'أجولة حبوب في مخزن'),
];

late Activity _activity;

/// Installs the fakes and signs in as [me].
void homeFixture({Business me = newBusiness}) {
  useFakes();
  Me.uid = 'me';
  Me.phone = '+201012345678';
  Me.profile = me;
  shellTab.value = 0;
  Catalog.all = const [
    Commodity('yellow_corn', 'ذرة صفراء', icon: 'corn'),
    Commodity('soy_46', 'كسب صويا 46%', icon: 'soy'),
    Commodity('sunflower_36', 'كسب عباد الشمس 36%', icon: 'meal'),
    Commodity('bran', 'ردة', icon: 'bran'),
    Commodity('soy_oil', 'زيت صويا', icon: 'oil'),
  ];
  (deps.prices as FakePrices).days = samplePrices();
  (deps.profiles as FakeProfiles).business = me; // حسابي reads it itself
  banners = _banners;
  notifications.mine = [
    for (final (i, read) in [false, false, false, true].indexed)
      AppNotification(
          id: 'n$i',
          type: i == 0 ? 'offer' : 'order-new',
          title: i == 0 ? 'عرض جديد على إعلانك' : 'طلبية جديدة',
          text: 'الدلتا للأعلاف: ذرة صفراء. اضغط لترى التفاصيل.',
          kind: 'negotiation',
          target: 't',
          read: read,
          at: DateTime.now().subtract(Duration(hours: i * 5 + 1))),
  ];
  _activity = Activity('me')..start();
}

/// The signed-in tabs, on home.
Widget homeTab({Business? me}) =>
    ActivityScope(activity: _activity, child: MainShell(key: const Key('home'), profile: me ?? Me.profile));

/// A phone of [size] with a [notch], online.
Future<void> phone(WidgetTester t, Size size, {double notch = 0}) async {
  t.view
    ..devicePixelRatio = 1
    ..physicalSize = size
    ..padding = FakeViewPadding(top: notch)
    ..viewPadding = FakeViewPadding(top: notch);
  addTearDown(t.view.reset);
  t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('dev.fluttercommunity.plus/connectivity'), (_) async => ['wifi']);
  t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (_) async => null);
}

// The home tab: the fixed bar, the two actions that shrink into pills, "كمّل بياناتك", the price grid, the services
// strip and "عن فيد تك"; and the red counts, wherever they are. Pictures: test/shots/home_shots_test.dart.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:feedtech/app/main_shell.dart';
import 'package:feedtech/app/self_reminders.dart';
import 'package:feedtech/core/theme/app_theme.dart';
import 'package:feedtech/core/widgets/charts.dart';
import 'package:feedtech/core/widgets/ios.dart';
import 'package:feedtech/core/widgets/photos.dart';
import 'package:feedtech/features/catalog/domain/product.dart';
import 'package:feedtech/features/catalog/presentation/product_style.dart';
import 'package:feedtech/features/home/presentation/about_screen.dart';
import 'package:feedtech/features/market/presentation/my_ads_screens.dart';
import 'package:feedtech/features/notifications/presentation/notifications_screen.dart';
import 'package:feedtech/features/prices/presentation/prices_screens.dart';
import 'package:feedtech/features/profile/domain/account.dart';
import 'package:feedtech/features/profile/domain/business.dart';
import 'package:feedtech/features/profile/domain/completeness.dart';
import 'package:feedtech/features/profile/domain/me.dart';
import 'package:feedtech/features/profile/presentation/activation.dart';
import 'package:feedtech/features/profile/presentation/profile_screens.dart';
import 'package:feedtech/features/requests/presentation/requests_screens.dart';

import '../support/fakes.dart';
import '../support/home.dart';
import '../support/screens.dart';

const iphoneSe = Size(375, 667), iphone15 = Size(393, 852), android = Size(360, 800), smallest = Size(320, 568);
const tablet = Size(1024, 1366);

/// Nothing is missing.
const complete = Business(
    id: 'me', company: 'مصنع النور', name: 'محمود', area: 'السادات', gov: 'المنوفية', kinds: ['trader'], logo: 'logos/me.jpg',
    materials: ['yellow_corn'], years: 5, about: 'نبذة', gallery: ['g/1.jpg'], verified: true);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() {
    Me.clear();
    shellTab.value = 0;
  });

  Future<void> home(WidgetTester t,
      {Size size = iphone15, Business me = newBusiness, double notch = 0, bool ads = false}) async {
    homeFixture(me: me);
    // Their photos come from the website; a test gets a 400, thrown once a page covers them.
    if (!ads) banners = const [];
    await phone(t, size, notch: notch);
    await t.pumpWidget(inApp(homeTab()));
    await settle(t);
  }

  Future<void> scroll(WidgetTester t, double dy) async {
    await t.drag(find.byType(CustomScrollView).first, Offset(0, -dy));
    await settle(t);
  }

  testWidgets('TC-WIDGET-118 the logo, the name and the bell stay in the bar while the page scrolls', (t) async {
    await home(t, notch: 59);
    final logo = t.getRect(find.text('فيد تك').first), bell = t.getRect(byKey('home-notifications'));
    expect(logo.top, greaterThanOrEqualTo(59), reason: 'under the notch');
    expect(logo.center.dx, greaterThan(393 / 2), reason: 'the name on the right, where Arabic starts');
    expect(bell.center.dx, lessThan(393 / 2));
    expect(logo.center.dy, moreOrLessEquals(bell.center.dy, epsilon: 6), reason: 'on one level');
    await scroll(t, 700);
    expect(t.getRect(find.text('فيد تك').first), logo);
    expect(t.getRect(byKey('home-notifications')), bell);
    await tapKey(t, 'home-notifications');
    expect(find.byType(NotificationsScreen), findsOneWidget);
  });

  testWidgets('TC-WIDGET-119 the two actions shrink into pinned pills, grow back at the top, and open in both states', (t) async {
    await home(t);
    Rect at(String key) => t.getRect(byKey(key));
    final big = at('home-request');
    expect(big.height, greaterThan(120));
    expect(at('home-sell').size, big.size);
    expect(find.text('اطلب الخامة اللي محتاجها والمصانع تبعتلك عروض'), findsOneWidget);
    expect(find.text('اعرض بضاعتك لكل المصانع والتجار'), findsOneWidget);
    await tapKey(t, 'home-request');
    expect(find.byType(RequestFlow), findsOneWidget);
    await t.pageBack();
    await settle(t);

    // Part of the way: between the two. (Jumped to: a drag goes on by itself after the finger.)
    t.state<ScrollableState>(find.byType(Scrollable).first).position.jumpTo(big.top - 60 + 100);
    await t.pump();
    expect(at('home-request').height, inExclusiveRange(48, big.height));
    await scroll(t, 900);
    final small = at('home-request');
    expect(small.height, 48);
    expect(small.top, lessThan(big.top), reason: 'pinned right under the bar');
    expect(find.text('اطلب بضاعتك').hitTestable(), findsOneWidget);
    expect(find.text('اعرض بضاعتك').hitTestable(), findsOneWidget);
    await tapKey(t, 'home-sell');
    expect(find.byType(AdFlow), findsOneWidget);
    await t.pageBack();
    await settle(t);
    expect(at('home-request'), small, reason: 'back where it was');

    await scroll(t, -2000);
    expect(at('home-request'), big);
  });

  testWidgets('TC-WIDGET-120 an account that is not active gets the activation popup from both, as before', (t) async {
    homeFixture();
    Membership.access.value = Access.pending;
    await phone(t, iphone15);
    await t.pumpWidget(inApp(homeTab()));
    await settle(t);
    for (final key in ['home-request', 'home-sell']) {
      await tapKey(t, key);
      expect(byKey('activation-popup'), findsOneWidget, reason: key);
      await tapKey(t, 'activation-later');
    }
  });

  group('TC-WIDGET-121 the price grid', () {
    Finder inBox(String id, Finder f) => find.descendant(of: byKey('price-$id'), matching: f);

    testWidgets('two equal boxes a row with everything the row showed; the sixth opens all prices', (t) async {
      await home(t, size: iphoneSe);
      t.view.physicalSize = const Size(375, 3000);
      await settle(t);
      Rect at(String id) => t.getRect(byKey(id == 'all' ? 'price-all' : 'price-$id'));
      final boxes = [
        for (final e in find.byWidgetPredicate((w) => '${w.key}'.contains('price-')).evaluate())
          if (e.widget.key case ValueKey<String>(:final value) when value.startsWith('price-')) value.substring(6),
      ];
      expect(boxes, hasLength(6));
      expect(boxes.last, 'all');
      for (var i = 0; i < 6; i += 2) {
        final right = at(boxes[i]), left = at(boxes[i + 1]);
        expect(right.top, left.top);
        expect(right.size, left.size);
        expect(right.left, greaterThan(left.right), reason: 'the first one on the right');
      }
      expect(at(boxes[2]).top, greaterThan(at(boxes[0]).bottom));

      expect(inBox('soy_oil', find.text('زيت صويا')), findsOneWidget);
      expect(inBox('soy_oil', find.byIcon(commodityIcon('oil'))), findsOneWidget);
      expect(inBox('soy_oil', find.text('68,500')), findsOneWidget);
      expect(inBox('soy_oil', find.textContaining('آخر متوسط: ')), findsOneWidget);
      expect(inBox('soy_oil', find.byType(Sparkline)), findsOneWidget);
      expect(inBox('soy_oil', find.byType(ChangeText)), findsOneWidget);
      expect(inBox('soy_oil', find.textContaining('%)')), findsOneWidget);
      expect(t.widget<Text>(inBox('soy_oil', find.textContaining('%)'))).style?.color, C.green);
      expect(t.widget<Text>(inBox('soy_46', find.textContaining('%)'))).style?.color, C.red);

      await tapKey(t, 'price-soy_oil');
      expect(t.widget<PriceAnalysisScreen>(find.byType(PriceAnalysisScreen)).focus, 'soy_oil');
      await t.pageBack();
      await settle(t);
      await tapKey(t, 'price-all');
      expect(t.widget<PriceAnalysisScreen>(find.byType(PriceAnalysisScreen)).focus, isNull);
    });

    testWidgets('four products: the last box takes the whole row; three columns on a tablet', (t) async {
      homeFixture();
      Catalog.all = Catalog.all.take(4).toList();
      await phone(t, const Size(393, 3000));
      await t.pumpWidget(inApp(homeTab()));
      await settle(t);
      expect(t.getSize(byKey('price-all')).width, 393 - 32);
      t.view.physicalSize = const Size(1024, 3000);
      await settle(t);
      final tops = [for (final c in Catalog.all) t.getRect(byKey('price-${c.id}')).top];
      expect(tops.toSet(), hasLength(2), reason: 'three in the first row, one with "عرض كل الأسعار" in the second');
    });
  });

  group('TC-WIDGET-122 "كمّل بياناتك" on home', () {
    testWidgets('names the first two missing things and opens the first; ✕ hides it for a day, not for good', (t) async {
      await home(t);
      expect(byKey('completeness-card'), findsOneWidget);
      expect(find.textContaining('بياناتك مكتملة'), findsOneWidget);
      expect(find.text(ProfileItem.photo.short), findsOneWidget);
      expect(find.text(ProfileItem.products.short), findsOneWidget);
      expect(find.text(ProfileItem.years.short), findsNothing);
      await tapKey(t, 'completeness-go');
      expect(find.byType(EditProfileScreen), findsOneWidget);
      await t.pageBack();
      await settle(t);
      await tapKey(t, 'completeness-hide');
      expect(byKey('completeness-card'), findsNothing);
      Future<void> restart() async {
        await t.pumpWidget(const SizedBox());
        await t.pumpWidget(inApp(homeTab()));
        await settle(t);
      }

      await restart();
      expect(byKey('completeness-card'), findsNothing, reason: 'the phone remembers');
      SharedPreferences.setMockInitialValues({});
      await restart();
      expect(byKey('completeness-card'), findsOneWidget);
    });

    testWidgets('only the photo is missing: only the photo is asked for', (t) async {
      await home(t, me: Business(
          id: 'me', company: complete.company, name: complete.name, area: complete.area, gov: complete.gov, kinds: complete.kinds,
          materials: complete.materials, years: 5, about: 'نبذة', gallery: complete.gallery, verified: true));
      expect(find.text(ProfileItem.photo.short), findsOneWidget);
      expect(find.text(ProfileItem.products.short), findsNothing);
    });

    testWidgets('nothing is missing: no card', (t) async {
      await home(t, me: complete);
      expect(byKey('completeness-card'), findsNothing);
    });
  });

  testWidgets('TC-WIDGET-123 counts are red with a white number; an unread notification has a red side and dot', (t) async {
    await home(t);
    expect(C.alert, const Color(0xFFD32F2F));
    final tab = find.byType(CountBadge);
    final box = find.descendant(of: tab, matching: find.byType(Container)).first;
    expect((t.widget<Container>(box).decoration! as BoxDecoration).color, C.alert);
    expect(t.widget<Text>(find.descendant(of: tab, matching: find.text('3'))).style?.color, Colors.white);
    // The bell's comes from the theme, as every Badge does.
    final bell = find.descendant(of: byKey('home-notifications'), matching: find.byType(Badge));
    expect(t.widget<Badge>(bell).backgroundColor, isNull);
    expect(find.descendant(of: bell, matching: find.text('3')), findsOneWidget);
    final badge = Theme.of(t.element(bell)).badgeTheme;
    expect((badge.backgroundColor, badge.textColor), (C.alert, Colors.white));
    await tapKey(t, 'home-notifications');
    BoxDecoration look(String id) => t
        .widget<DecoratedBox>(find.ancestor(of: byKey('notification-$id'), matching: find.byType(DecoratedBox)).first)
        .decoration as BoxDecoration;
    expect((look('n0').border! as BorderDirectional).start.color, C.alert);
    expect(look('n3').border, isNull, reason: 'read');
    expect(find.bySemanticsLabel(RegExp('غير مقروء')), findsNWidgets(3));
  });

  testWidgets('TC-WIDGET-124 the photo is asked for as the company\'s photo or logo; the avatar opens it', (t) async {
    await home(t);
    expect(find.text('م ن'), findsOneWidget, reason: 'the initials until there is a photo');
    await tapKey(t, 'home-avatar');
    expect(find.byType(EditProfileScreen), findsOneWidget);
    expect(find.text('أضف صورة أو لوجو شركتك'), findsWidgets);
    expect(find.text('استخدم لوجو شركتك أو صورة تعبر عن نشاطك'), findsOneWidget);
    expect(photoLabel, 'أضف صورة أو لوجو شركتك');
    expect(find.textContaining('مصنعك'), findsNothing);
  });

  testWidgets('TC-WIDGET-125 "عن فيد تك" opens from home and from حسابي, with support and the legal pages', (t) async {
    await home(t);
    await t.scrollUntilVisible(byKey('home-about'), 300, scrollable: find.byType(Scrollable).first);
    await settle(t);
    await tapKey(t, 'home-about');
    expect(find.byType(AboutScreen), findsOneWidget);
    t.view.physicalSize = const Size(393, 4000);
    await settle(t);
    expect(byKey('support-whatsapp'), findsOneWidget);
    for (final words in ['لمين فيد تك؟', 'إزاي بيشتغل؟', 'التوثيق', 'مؤشر الأسعار', 'سياسة الخصوصية', 'شروط الاستخدام']) {
      expect(find.text(words), findsOneWidget, reason: words);
    }
    await t.pageBack();
    await settle(t);
    await t.tap(byKey('tab-3'));
    await settle(t);
    expect(byKey('completeness-card').hitTestable(), findsOneWidget, reason: 'the same card in حسابي, without the ✕');
    expect(byKey('completeness-hide').hitTestable(), findsNothing);
    await tapKey(t, 'account-about');
    expect(find.byType(AboutScreen), findsOneWidget);
  });

  testWidgets('TC-WIDGET-126 one "كمّل بياناتك" notification: written once, changed with what is missing, then removed', (t) async {
    homeFixture();
    final r = ProfileReminder();
    addTearDown(r.stop);
    r.update(newBusiness);
    await t.pump();
    r.update(newBusiness); // the profile came again: nothing new
    await t.pump();
    expect(notifications.profile, hasLength(1));
    expect(notifications.profile.single!.target, 'photo');
    expect(notifications.profile.single!.title, 'كمّل بياناتك');
    r.update(const Business(id: 'me', company: 'مصنع النور', name: 'محمود', area: 'السادات', gov: 'المنوفية',
        kinds: ['trader'], logo: 'logos/me.jpg'));
    await t.pump();
    expect(notifications.profile.last!.target, 'products');
    r.update(complete);
    await t.pump();
    expect(notifications.profile, hasLength(3));
    expect(notifications.profile.last, isNull);
  });

  group('TC-WIDGET-127 home fits, down to the bottom', () {
    for (final (name, size, scale) in [
      ('iPhone SE', iphoneSe, 1.0),
      ('iPhone 15', iphone15, 1.0),
      ('Android', android, 1.0),
      ('the narrowest phone', smallest, 1.0),
      ('iPad', tablet, 1.0),
      ('iPhone SE with large text', iphoneSe, 1.5),
      ('the narrowest phone with large text', smallest, 1.5),
    ]) {
      testWidgets(name, (t) async {
        t.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
        await home(t, size: size, ads: true);
        final page = t.state<ScrollableState>(find.byType(Scrollable).first).position;
        for (var at = 0.0; at < page.maxScrollExtent; at += size.height / 2) {
          page.jumpTo(at); // an overflow anywhere fails the test
          await settle(t);
        }
        page.jumpTo(page.maxScrollExtent);
        await settle(t);
        expect(byKey('home-about').hitTestable(), findsOneWidget);
        expect(t.getSize(byKey('home-request')).height, greaterThanOrEqualTo(44));
        expect(t.getSize(byKey('home-about')).height, greaterThanOrEqualTo(44));
      });
    }
  });

  testWidgets('TC-WIDGET-128 pulling home down still refreshes it', (t) async {
    await home(t);
    await t.fling(find.byType(CustomScrollView).first, const Offset(0, 500), 1000);
    for (var i = 0; i < 12; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('تم التحديث'), findsOneWidget);
    expect(byKey('price-soy_oil'), findsOneWidget);
  });
}

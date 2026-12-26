// What a profile still misses: the one answer behind the home card, حسابي and the "كمّل بياناتك" notification.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:feedtech/core/env/feature_flags.dart';
import 'package:feedtech/core/utils/arabic.dart';
import 'package:feedtech/features/notifications/domain/reminders.dart';
import 'package:feedtech/features/profile/domain/business.dart';
import 'package:feedtech/features/profile/domain/completeness.dart';

const _new = Business(id: 'me', company: 'مصنع النور', name: 'محمود', area: 'السادات', gov: 'المنوفية', kinds: ['trader']);
const _full = Business(
    id: 'me', company: 'مصنع النور', name: 'محمود', area: 'السادات', gov: 'المنوفية', kinds: ['trader'], logo: 'l.jpg',
    materials: ['yellow_corn'], years: 5, about: 'نبذة', gallery: ['g.jpg'], verified: true);

void main() {
  test('TC-UNIT-118 a new business misses what sign-up does not ask for, the photo first; a full one misses nothing', () {
    final (:missing, :percent) = completeness(_new, null);
    expect(missing, [
      ProfileItem.photo, ProfileItem.products, ProfileItem.years, ProfileItem.about, //
      if (FeatureFlags.papers) ProfileItem.papers,
      ProfileItem.gallery,
    ]);
    expect(percent, inInclusiveRange(1, 99));
    expect(completeness(_full, null).missing, isEmpty);
    expect(completeness(_full, null).percent, 100);
    // Blank words are not a description.
    expect(completeness(const Business(id: 'me', about: '  '), null).missing, contains(ProfileItem.about));
  });

  test('TC-UNIT-118 papers under review count as sent; refused ones are asked for again', () {
    if (!FeatureFlags.papers) return;
    bool asked(String status) => completeness(_new, PaperReview(status: status)).missing.contains(ProfileItem.papers);
    expect(asked('pending'), isFalse);
    expect(asked('approved'), isFalse);
    expect(asked('rejected'), isTrue);
  });

  test('TC-UNIT-119 the notification says what is missing and opens the first; the rules know every item', () {
    final r = profileReminder([ProfileItem.years, ProfileItem.about])!;
    expect((r.type, r.kind, r.target), ('profile', 'profile', 'years'));
    expect(r.text, allOf(contains(ProfileItem.years.label), contains(ProfileItem.about.label)));
    expect(profileReminder(const []), isNull);
    expect(profileReminder(ProfileItem.values)!.text.length, lessThan(500), reason: 'the limit in the rules');
    final rules = File('firestore.rules').readAsStringSync();
    expect(rules, contains("n.target in [${ProfileItem.values.map((i) => "'${i.name}'").join(', ')}]"));
  });

  test('TC-UNIT-120 the greeting uses the first name, with its title; the avatar uses the initials', () {
    expect(firstName('محمود عبد الله'), 'محمود');
    expect(firstName('عبد الله محمود'), 'عبد الله');
    expect(firstName('الحاج أحمد علي'), 'الحاج أحمد');
    expect(firstName('  '), '');
    expect(initials('مصنع النور للأعلاف'), 'م ن');
    expect(initials('Delta Feed'), 'D F');
    expect(initials(''), '');
  });
}

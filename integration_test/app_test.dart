// Every test on a phone or emulator. One entry point, so the Android test APK (adb shell am instrument) holds
// them all; each test makes and deletes its own data, so they pass in any order and can be run again.
//
// The full workflows run against the Firebase emulators (never live data):
//   flutter test integration_test/app_test.dart -d <device>
//   or test_automation/run_tests.ps1 / run_tests.sh, which also start the emulators and collect the logs.
//
// The unit and widget tests normally run on the computer (flutter test). They are here too for the test package,
// which has no code to run them from: `adb shell setprop debug.feedtech.tests unit,widget,integration`.

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import '../test/unit/ad_search_test.dart' as ad_search;
import '../test/unit/admin_stats_test.dart' as admin_stats;
import '../test/unit/arabic_test.dart' as arabic;
import '../test/unit/deal_rules_test.dart' as deal_rules;
import '../test/unit/formatters_test.dart' as formatters;
import '../test/unit/kinds_test.dart' as kinds;
import '../test/unit/market_rules_test.dart' as market_rules;
import '../test/unit/notifications_test.dart' as notifications;
import '../test/unit/paper_image_test.dart' as paper_image;
import '../test/unit/phone_test.dart' as phone;
import '../test/unit/photos_test.dart' as photos;
import '../test/unit/prices_test.dart' as prices;
import '../test/unit/use_cases_test.dart' as use_cases;
import '../test/unit/validators_test.dart' as validators;
import '../test/widget/ad_form_test.dart' as ad_form;
import '../test/widget/contact_card_test.dart' as contact_card;
import '../test/widget/login_and_forms_test.dart' as login_and_forms;
import '../test/widget/market_test.dart' as market;
import '../test/widget/papers_flag_test.dart' as papers_flag;
import '../test/widget/request_form_test.dart' as request_form;
import '../test/widget/sign_up_test.dart' as sign_up;
import '../test/widget/verification_test.dart' as verification;
import 'flows/account_flows.dart';
import 'flows/auth_flows.dart';
import 'flows/buyer_flows.dart';
import 'flows/deal_flows.dart';
import 'flows/seller_flows.dart';
import 'support/harness.dart';

void main() {
  setUpDevice();
  final wanted = _wanted();
  // The workflows go first: the other tests replace the app's data and the phone's services with stand-ins.
  if (wanted.contains('integration')) {
    group('integration', () {
      setUpHarness();
      authFlows();
      buyerFlows();
      sellerFlows();
      dealFlows();
      accountFlows();
    });
  }
  // Each file in a group of its own, so that its setUp and tearDown stay its own.
  if (wanted.contains('widget')) {
    group('ad_form', ad_form.main);
    group('contact_card', contact_card.main);
    group('login_and_forms', login_and_forms.main);
    group('market', market.main);
    group('papers_flag', papers_flag.main);
    group('request_form', request_form.main);
    group('sign_up', sign_up.main);
    group('verification', verification.main);
  }
  if (wanted.contains('unit')) {
    group('ad_search', ad_search.main);
    group('admin_stats', admin_stats.main);
    group('arabic', arabic.main);
    group('deal_rules', deal_rules.main);
    group('formatters', formatters.main);
    group('kinds', kinds.main);
    group('market_rules', market_rules.main);
    group('notifications', notifications.main);
    group('paper_image', paper_image.main);
    group('phone', phone.main);
    group('photos', photos.main);
    group('prices', prices.main);
    group('use_cases', use_cases.main);
    group('validators', validators.main);
  }
}

/// The types of tests to run; only the workflows unless the phone's debug.feedtech.tests says otherwise.
Set<String> _wanted() {
  final asked = kIsWeb ? '' : (Process.runSync('getprop', ['debug.feedtech.tests']).stdout as String).trim();
  return asked.isEmpty ? {'integration'} : asked.split(',').toSet();
}

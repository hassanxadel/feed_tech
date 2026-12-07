// The full-workflow tests, run on a phone or emulator against the Firebase emulators (never live data).
// One entry point, so the Android test APK (adb shell am instrument) runs them all; each test makes and
// deletes its own users and data, so they pass in any order and can be run again.
//
//   flutter test integration_test/app_test.dart --flavor dev -d <device>
//   or test_automation/run_tests.ps1 / run_tests.sh, which also start the emulators and collect the logs.

import 'flows/account_flows.dart';
import 'flows/auth_flows.dart';
import 'flows/buyer_flows.dart';
import 'flows/deal_flows.dart';
import 'flows/seller_flows.dart';
import 'support/harness.dart';

void main() {
  setUpHarness();
  authFlows();
  buyerFlows();
  sellerFlows();
  dealFlows();
  accountFlows();
}

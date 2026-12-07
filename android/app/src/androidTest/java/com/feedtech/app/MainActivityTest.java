package com.feedtech.app;

import androidx.test.rule.ActivityTestRule;
import dev.flutter.plugins.integration_test.FlutterTestRunner;
import org.junit.Rule;
import org.junit.runner.RunWith;

// Runs the Dart integration tests (integration_test/app_test.dart) as Android instrumentation tests:
//   adb shell am instrument -w -r com.feedtech.app.dev.test/androidx.test.runner.AndroidJUnitRunner
// Each Dart test is reported as one JUnit test. See test_automation/README.md.
@RunWith(FlutterTestRunner.class)
public class MainActivityTest {
  @Rule
  public ActivityTestRule<MainActivity> rule = new ActivityTestRule<>(MainActivity.class, true, false);
}

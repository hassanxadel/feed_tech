# FeedTech automatic tests

One command runs all of FeedTech's tests on an Android phone or emulator and saves the results, without anybody
touching the computer or the phone. Both scripts do the same: `run_tests.ps1` on Windows, `run_tests.sh` on Linux and
macOS. What each test checks is in `TEST_CASES.md` (in the project: `docs/TEST_CASES.md`).

## Run them in 3 steps

1. **Install what is needed** (the script says what is missing):

   | | Test package | Project |
   |---|:---:|:---:|
   | [Node.js](https://nodejs.org) 20 or newer | ✓ | ✓ |
   | [adb](https://developer.android.com/tools/releases/platform-tools) (Android SDK Platform-Tools) | ✓ | ✓ |
   | Firebase CLI: `npm install -g firebase-tools` (no sign-in needed) | ✓ | ✓ |
   | [Java](https://adoptium.net) 21 or newer, for the Firebase emulators | ✓ | ✓ |
   | [Flutter](https://docs.flutter.dev/get-started/install) 3.24 and the Android SDK | | ✓ |

   The first run also needs the internet, to download the Firebase emulators and a few packages.

2. **Connect a phone** with Android 6 or newer: switch on *USB debugging* in its developer options, connect it, accept
   the question on its screen and leave it unlocked. Without a phone, the script starts the first Android emulator
   of Android Studio by itself.

3. **Run** in this folder:

   ```
   powershell -ExecutionPolicy Bypass -File run_tests.ps1
   ```
   ```
   bash run_tests.sh
   ```

The exit code is 0 when every test passed, 1 when a test failed, 2 when the script could not start.

## Options

| Windows | Linux, macOS | |
|---|---|---|
| `-Device ID` | `--device ID` | The phone to use, from `adb devices`. Default: the first one |
| `-Tests TYPE` | `--tests TYPE` | `all` (default), `unit`, `widget` or `integration` |
| `-Out FOLDER` | `--out FOLDER` | Where the results go. Default: `test_results` |
| `-Package` | `--package` | Project only: make the test package (below) |

## The results

Each run makes a folder such as `test_results/2026-12-06_11-00/`:

| File | |
|---|---|
| `summary.log` | Start here: device, app version, passed / failed / skipped, time, and every failed test with its error |
| `unit.log`, `widget.log`, `integration.log` | Every test of that type |
| `logcat.log` | What the phone logged during the tests |
| `TC-….png` | The phone's screen at the moment that test failed |
| `junit.xml` | The same results for CI servers |
| `build.log`, `firebase.log`, `*-debug.log` | What the build and the Firebase emulators said, for when those fail |

## What the script does

- It finds the phone, wakes it, switches animations off, installs a debug build of the app (`com.feedtech.app`),
  clears its data and grants its permissions. At the end it puts the phone's settings back. On a phone that has the
  store app, that build replaces it and its sign-in is lost: use an Android Studio emulator or a spare phone.
- It starts its own Firebase emulators with the product list in `seed.json`, and stops them at the end. They use other
  ports than usual (`firebase.test.json`), so emulators you already have open are left alone. No live data is touched.
- It runs the tests on the phone with `adb shell am instrument`. In the project, the unit and widget tests run on the
  computer, which is faster. The package has no code, so there they run on the phone as well.

## Make the test package

In the project, this runs the unit and widget tests, builds the app and makes `build/FeedTech_TestPackage.zip`, with
everything above except the project itself:

```
powershell -ExecutionPolicy Bypass -File test_automation\run_tests.ps1 -Package
```
```
bash test_automation/run_tests.sh --package
```

Whoever gets it unpacks it and follows the 3 steps.

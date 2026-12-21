# Test report: App Store audit and security work (21 Dec 2026)

What was tested, how, and what came out, for the App Store work and the security fixes of 21 December 2026.
The attacks are reported apart in [SECURITY_TEST_REPORT.md](SECURITY_TEST_REPORT.md). The test cases themselves are
described in [TEST_CASES.md](TEST_CASES.md); the fixes in [FIXES.md](../FIXES.md).

## Result

**All 297 automated tests pass, and the analyzer finds no issues.** The manual checks at iPhone and iPad sizes and on
the dashboard found one display fault (fixed, below). Production was checked read-only after the deploy.

| Suite | Command | Tests | Passed | Failed | Time |
|---|---|---:|---:|---:|---:|
| Static analysis | `flutter analyze` | — | no issues | — | 153 s |
| Unit | `node test_automation/run_tests.mjs --tests unit` | 109 | 109 | 0 | 75 s |
| Widget | `node test_automation/run_tests.mjs --tests widget` | 82 | 82 | 0 | 63 s |
| Firestore and Storage rules | `node --test rules.test.mjs` (in `tool`) | 85 | 85 | 0 | 15 s |
| Attacks on the rules | `node --test pentest.test.mjs` | 11 | 11 | 0 | 4 s |
| Rollout scripts | `node --test rollout.test.mjs` | 3 | 3 | 0 | 5 s |
| Staff code mailer | `node --test otp-mailer.test.mjs` | 2 | 2 | 0 | 5 s |
| Demo data and reviewer account | `node --test demo.test.mjs` | 3 | 3 | 0 | 146 s |
| Backup and restore | `node --test backup.test.mjs` | 2 | 2 | 0 | 34 s |
| **Total** | | **297** | **297** | **0** | |

The unit and widget runs also check that TEST_CASES.md describes exactly the tests there are, under their names: it
does (109 unit, 82 widget).

## What was tested

- **Code:** `main` at f89bd4f. The one-line dashboard fix found by the manual checks (234763e) was checked with the
  analyzer and on screen; no automated test covers dashboard pages.
- **Computer:** Windows 11 Pro x64. Flutter 3.24.3 (Dart 3.5.3), Node 22.16.0, firebase-tools 15.37.0.
- **Database:** the Firebase emulators (Auth 9099, Firestore 8085, Storage 9199) with the project's real
  `firestore.rules` and `storage.rules`. Nothing in these runs wrote to production.
- **Order:** one suite after another. The demo and backup suites empty the emulator; it was seeded again afterwards
  (`node seed.mjs --emulator`).

## Tests added in this work

| ID | File | What it proves |
|---|---|---|
| TC-WIDGET-076 | test/widget/account_gate_test.dart | On iPhone: no price, no way to pay, no call to pay or renew; the team gets in touch (App Store 3.1.1) |
| TC-WIDGET-077 | test/widget/moderation_test.dart | Reporting an ad needs a reason, reaches FeedTech once, and the seller is not told |
| TC-WIDGET-078 | test/widget/moderation_test.dart | Blocking a business asks first, its ad disappears at once, unblocking brings it back |
| TC-WIDGET-079 | test/widget/moderation_test.dart | Hidden content: others see "not available", the owner sees why; no menu on your own ad |
| TC-WIDGET-080 | test/widget/moderation_test.dart | Words FeedTech does not publish are refused in every free-text field, whatever their spelling |
| TC-WIDGET-081 | test/widget/moderation_test.dart | Account deletion asks twice; a password account confirms with its password; Apple accounts go to Apple |
| TC-WIDGET-082 | test/widget/moderation_test.dart | Lists leave out hidden content and blocked businesses, and change when someone is blocked |
| 4 rules tests | tool/rules.test.mjs, "App Store guideline 1.2" | Reports are private; a blocked business cannot send offers or price questions; only staff hide, always logged |
| S-01 … S-11 | tool/pentest.test.mjs | Eleven attacks, each refused (see the security report) |
| TC-REVIEW-001 | tool/demo.test.mjs | The App Review account: a dry run writes nothing; then active a year, verified, phone proved, never removed by the demo cleanup |
| TC-BACKUP-001 | tool/backup.test.mjs | Every document and value type comes back from a backup; the file is encrypted; restore lists unless `--apply` and never deletes |
| TC-BACKUP-002 | tool/backup.test.mjs | A short passphrase is refused; a backup stops before it would use too many free reads |

## Emulator suites, test by test

**Attacks** (tool/pentest.test.mjs): all 11 pass. S-01 to S-04 read leaks, S-05 and S-06 privilege escalation, S-07
someone else's data, S-08 impersonation, S-09 bad data, S-10 floods, S-11 reports naming the wrong business.

**Rules** (tool/rules.test.mjs): 85 pass, in these groups:

| Group | Tests |
|---|---:|
| account activation: nothing of the market before staff activate it | 7 |
| an app user calling the database directly gets nothing of the dashboard | 9 |
| head manager: numbers and verification only | 4 |
| owner: everything, always logged | 3 |
| a suspended business | 1 |
| the server checks every form like the app does | 4 |
| the app's own writes pass | 3 |
| an order's contact card takes the account's own contact record, and no other number | 1 |
| a deal is exactly what both sides agreed to | 5 |
| daily averages: today only, in the price range | 2 |
| only a phone login counts as a phone number | 1 |
| Storage: a disabled manager cannot open papers with an old sign-in | 1 |
| a deleted order or negotiation reads as missing, not as an error | 1 |
| notifications written by phones (Spark plan) | 8 |
| photos cannot fill the free 1 GiB | 2 |
| switched-off features (papers, subscriptions) and the notification switch | 3 |
| subscriptions: a proved phone, "دفعت", the plan, and what only the backend touches | 6 |
| manual WhatsApp codes: asked anonymously, made by staff, checked by the rules | 15 |
| sanity: the run ids are unique | 1 |
| payment records: each side keeps its own; the other side and strangers can neither read nor write it | 4 |
| App Store guideline 1.2: reports, blocks, and content staff hide | 4 |

**Demo data and reviewer account** (tool/demo.test.mjs): 3 pass. The app could have written every demo document
under the rules; TC-REVIEW-001; seeding twice and cleaning up leaves the catalogue, staff and real users as they were.

**Backup** (tool/backup.test.mjs): TC-BACKUP-001 and TC-BACKUP-002 pass. TC-BACKUP-001 backs up 312 documents
(timestamps, places, references, bytes, numbers; nested collections; more than one page), restores them, and
checks they are identical.

**Rollout and staff code mailer:** 3 and 2 pass (unchanged by this work; run to show nothing broke).

## Manual checks on screen

On the emulator builds, signed in as the reviewer account (created on the emulator only) and, for the dashboard, as
the seed owner. iPhone size is 375 × 812, iPad 768 × 1024. The banner at the bottom of each picture is Firebase's
emulator warning.

| # | Check | Result | Picture |
|---|---|---|---|
| 1 | Home at iPhone size: prices of the day, chart, buttons fit | Pass | [01](screenshots/app-store/01-iphone-home.jpg) |
| 2 | An ad's ⋯ menu: report the ad, report the business, block it (in red) | Pass | [02](screenshots/app-store/02-iphone-ad-menu.jpg) |
| 3 | Report sheet: five reasons, an optional note, the 24-hour promise, the other side is not told | Pass | [03](screenshots/app-store/03-iphone-report-reasons.jpg) |
| 4 | Sending a report: "وصل بلاغك إلى فريق فيد تك، وسنراجعه خلال 24 ساعة" | Pass | [04](screenshots/app-store/04-iphone-report-sent.jpg) |
| 5 | The reviewer account: verified badge, its own description, active | Pass | [05](screenshots/app-store/05-iphone-reviewer-account.jpg) |
| 6 | Account menu: blocked businesses, privacy policy, terms, contact (support@feedtech.app), sign out, delete account | Pass | [06](screenshots/app-store/06-iphone-account-menu.jpg) |
| 7 | Delete account: the first question says what is deleted; cancelled, nothing deleted | Pass | [07](screenshots/app-store/07-iphone-delete-account.jpg) |
| 8 | iPad: a buy request and its ⋯ menu lay out across the width | Pass | [08](screenshots/app-store/08-ipad-request-menu.jpg) |
| 9 | Dashboard: the report from step 4 arrives with "hide", "no violation" and "suspend" | Pass after a fix: it first showed the product as "bran" instead of ردة (fixed in 234763e) | [09](screenshots/app-store/09-dashboard-report-new.jpg) |
| 10 | Dashboard: hiding the ad moves the report to History, with "show again" | Pass | [10](screenshots/app-store/10-dashboard-report-hidden.jpg) |
| 11 | Live app after the deploy with the new security headers: the sign-in page loads, no console errors | Pass | [11](screenshots/app-store/11-live-sign-in.jpg) |

## Production after the deploy (read only)

Both sites were deployed from 234763e and checked:

| Check | App (feedtech-prod.web.app) | Dashboard (feedtech-prod-admin.web.app) |
|---|---|---|
| Served build is the one built here (SHA-256 of `main.dart.js`) | Same (0fb8a594…) | Same (c5d8417e…) |
| Content-Security-Policy | Yes; `frame-ancestors 'self'` | Yes; `frame-ancestors 'none'` |
| X-Frame-Options | SAMEORIGIN | DENY |
| X-Content-Type-Options | nosniff | nosniff |
| Referrer-Policy | strict-origin-when-cross-origin | no-referrer |
| Strict-Transport-Security | Yes (Firebase's own value for web.app: one year, subdomains, preload) | Yes |
| Permissions-Policy | camera only for the app itself; microphone, location, payment, USB off | Same |
| X-Robots-Tag | — | noindex, nofollow |
| Console errors on load | None | None |

Without signing in, reading `users`, `accounts`, `reports` and `otpRequests` from production is refused
(PERMISSION_DENIED).

## Problems found while testing

1. **Four holes in the database rules** (S-06, S-08, S-10, S-11). Each attack succeeded before its fix and is refused
   after it. Details: [SECURITY_TEST_REPORT.md](SECURITY_TEST_REPORT.md).
2. **The new Content-Security-Policy blocked Firebase's own scripts** on a production build: the Firebase libraries
   add inline scripts. Found before the deploy; the policy allows inline scripts, and the page's own inline script
   moved to `web/boot.js`.
3. **demo.test.mjs had failed since 9d3657f.** Its replay made profiles without claiming the phone in the same batch,
   which the rules require since then. The test now does what the app does.
4. **One failure of demo.test.mjs that could not be reproduced.** Its third test failed once, while the Flutter tests
   ran at the same time; the output was not kept. It then passed five times in a row, including in the same order
   and in this run. If it fails again, keep the output (`node --test demo.test.mjs > demo.log`).
5. **The dashboard's Reports page named the product by its internal id** ("bran"). Fixed in 234763e and deployed.

## Not covered by this round

- **The 13 integration tests on an Android phone** (they need the phone emulator): not run in this round.
- **iOS itself.** No iPhone build was made: that needs a Mac or Codemagic. The iPhone payment screens were checked by
  TC-WIDGET-076, which runs the app as iOS; the web app on an iPhone-sized screen is not iOS.
- **Sign in with Apple** (switched off), **real WhatsApp messages**, and **App Check on a device**.
- **Writes, deletes and floods on production**: not allowed by design; they ran on the emulators only.

## Running the tests again

In the project folder, with the emulators running (`firebase emulators:start --only auth,firestore,storage`):

```powershell
flutter analyze
```
```powershell
node test_automation/run_tests.mjs --tests unit
```
```powershell
node test_automation/run_tests.mjs --tests widget
```

In the `tool` folder, one suite at a time (they share the emulator; the demo and backup suites empty it):

```powershell
node --test rules.test.mjs
```
```powershell
node --test pentest.test.mjs
```
```powershell
node --test rollout.test.mjs
```
```powershell
node --test otp-mailer.test.mjs
```
```powershell
node --test demo.test.mjs
```
```powershell
node --test backup.test.mjs
```
```powershell
node seed.mjs --emulator
```

Always pass `--emulator` to `seed.mjs`: without it the script writes to production.

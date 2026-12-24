# Security review and penetration test (21 Dec 2026)

Authorised by the owner for the FeedTech app and the feedtech-prod Firebase project. Everything that writes, deletes,
floods or guesses passwords ran only against the local Firebase emulators with the real `firestore.rules`. Production
got read-only checks without any account (security headers; unauthenticated reads, which must be refused). No
third-party service (Meta/WhatsApp, Apple, Google, InstaPay) was attacked.

The run itself, attack by attack with before and after: [SECURITY_TEST_REPORT.md](SECURITY_TEST_REPORT.md).

Severity: **High** = data of other businesses or staff powers; **Medium** = abuse that harms the business or hides
abuse; **Low** = needs unusual conditions or gives little.

## Findings

| ID | Area | Severity | Finding | Status |
|---|---|---|---|---|
| S-06 | Rules | Medium | A suspended business could delete `accounts/{uid}` and create a new pending record, so staff no longer saw the suspension | **Fixed** |
| S-08 | Rules | Medium | Ads and requests could carry another company's name or logo (impersonation) | **Fixed** |
| S-10 | Rules / OTP | Medium | One anonymous sign-in could queue code requests for unlimited numbers: staff would WhatsApp strangers, risking the business number. PoC: 10/10 requests for 10 numbers queued | **Fixed** (6 a day per sign-in) |
| S-11 | Rules | Medium | A report could name any business as the owner of what it reports; the dashboard would then offer staff to suspend that innocent business. PoC: a report of the victim's ad, blamed on a third business, was accepted. Found by the automated review of the moderation commit | **Fixed** |
| H-01 | Web | Medium | The app site sent no CSP or anti-framing headers (clickjacking; no limit on script sources). The dashboard had no CSP | **Fixed** |
| D-01 | Data loss | Medium | No backup of the database | **Fixed** (nightly, encrypted, 14 days: [BACKUP.md](BACKUP.md)) |
| D-02 | Data loss | Low | `cleanup-demo-data.mjs` deleted unless given `--dry-run` | **Fixed** (lists unless `--apply`) |
| M-01 | Android | Low | `allowBackup` let adb backup or a device transfer copy the signed-in session | **Fixed** |
| S-01–05, S-07, S-09 | Rules | — | Read leaks, staff-only data, anonymous and pending reads, privilege escalation, IDOR, bad data | **Pass**: every attack refused |

Each attack is a test in `tool/pentest.test.mjs` (run: [TEST_CASES.md](TEST_CASES.md), last section). Before the fixes
S-06, S-08, S-10 and S-11 failed; after them all eleven pass, with the 85 rules tests.

| Test | Attack (as the attacker) | Result |
|---|---|---|
| S-01 | Read another business's phone (`users/{x}/private`), its account record, papers, notifications and negotiations; collection-group query over all `private` | Refused |
| S-02 | Read OTP codes and requests, staff list, activity log, payments | Refused |
| S-03 | With an anonymous sign-in (the one used to ask for a code): read the market | Refused (only "does this phone have an account", on purpose) |
| S-04 | With an account waiting for activation: read the market | Refused |
| S-05 | Make yourself staff, active, verified; change the subscription price or app config; write the activity log | Refused |
| S-06 | Suspended: delete your account record and make a new pending one | Refused after the fix |
| S-07 | Edit or delete another's ad; move your ad to another's `sellerId` | Refused |
| S-08 | Publish an ad or request with another company's name or logo | Refused after the fix; your own renamed company may still renew an old ad |
| S-09 | Oversized text, negative or huge numbers, wrong types, extra fields | Refused |
| S-10 | One sign-in asks for codes for 7+ numbers in a day | 7th refused after the fix |
| S-11 | Report another business's ad, or a business, naming a third business as the owner | Refused after the fix |

## Checked and passed

- **Secrets:** the working tree and the whole git history hold no private key, service-account file, token or
  password. The only keys are Firebase API keys (public identifiers by design, see the steps below) and a placeholder
  in `backend/.env.example`. `.gitignore` covers `.env*`, keys, keystores, `.p8`, `.p12` and provisioning profiles.
- **XSS:** both sites are Flutter (drawn on a canvas, no HTML from data); the legal pages are static.
- **Spreadsheet injection:** CSV cells that start with `= + - @` get a leading `'`; the Excel writer stores text as
  text, never as a formula.
- **Backend** (`backend/`, not live): ID tokens are checked with revocation; the cron secret is compared in
  constant time; CORS is per route. **Apps Script** (`tool/apps-script/otp-mailer.gs`): no web endpoint, its key in
  Script Properties.
- **Crashes from bad data:** parsers use `as T?` with defaults; the rules type-check every field the app writes;
  Flutter and platform errors go to Crashlytics (`lib/main.dart`).
- **iOS:** no App Transport Security exceptions; no tracking SDK; Crashlytics off in debug and without a user id.
- **Logs:** no phone number, code or password is printed.

## Accepted risks (not fixed in code)

| ID | Risk | Why it stays | Severity |
|---|---|---|---|
| R-01 | Anyone signed in (also anonymously) can ask whether a phone has an account (`phoneIndex` get) | Sign-up needs to say "this number already has an account" before sending a code | Low |
| R-02 | Someone can create a login with another person's phone-based email first (login squatting) | Blocking it needs Auth blocking functions (paid plan). The squatter gets no profile without the phone's code. Staff delete the empty login in the Firebase console (Authentication → search the number) | Low |
| R-03 | Accounts from before passwords still have a 6-digit PIN | Firebase throttles repeated wrong sign-ins; the app asks those accounts for a stronger password | Low |
| R-04 | A suspended business can delete its account and register again with the same phone | It needs staff to activate it again, after paying | Low |
| R-05 | A new anonymous sign-in gets a new daily limit of 6 code requests | Bounded by Firebase's sign-up limit per IP address; App Check closes it | Low |
| R-06 | App Check is not enforced, so a script with the public API key can use the free quota | Enforcing now would lock out clients that send no token yet (step 6 below) | Medium |
| R-07 | `npm audit`: high in `@grpc/grpc-js` and `websocket-driver` (via `firebase` 11) and moderate in `uuid` (via `firebase-admin` 13) | Only in `tool/` scripts run on the owner's PC and the backend that is not live; fixing needs major upgrades | Low |
| R-08 | The CSP allows inline scripts | FlutterFire's web loader injects inline scripts; the policy still limits script hosts, framing, plugins and `<base>` | Low |
| R-09 | An active business can write a lot (ads, offers) and eat the free daily writes | Only paid, staff-activated, identified businesses write to the market; staff suspend | Low |
| R-10 | Flutter 3.24.3 / Dart 3.5 are from 2024 | Upgrading is its own task (see APP_STORE.md, top risks) | Medium |

## Your steps (consoles; nothing here can be done from code)

1. **Restrict the API keys.** [Google Cloud → Credentials](https://console.cloud.google.com/apis/credentials?project=feedtech-prod):
   - *Browser key*: Application restrictions → Websites → `feedtech-prod.web.app/*`, `feedtech-prod.firebaseapp.com/*`,
     `feedtech-prod-admin.web.app/*`, `feedtech-prod-admin.firebaseapp.com/*`.
   - *Android key*: Android apps → package `com.feedtech.app` with your release and debug SHA-1 (Firebase console →
     Project settings → Android app).
   - *iOS key*: iOS apps → bundle ID `com.feedtech.app`.
   - On each: API restrictions → only Identity Toolkit, Token Service, Cloud Firestore, Firebase Installations,
     FCM Registration, Firebase App Check, Cloud Storage for Firebase.
   - The git history has keys of older test projects. If those projects still exist, delete them.
2. **Authorized domains:** Firebase → Authentication → Settings → Authorized domains: keep `localhost`, the two
   `web.app` and two `firebaseapp.com` domains; remove anything else.
3. **Sign-in providers:** keep Email/Password and Anonymous (used to ask for a code). Google: on since 23 Dec 2026
   (a Google account still proves a phone before anything else, docs/APPLE_SIGN_IN.md). Phone: turn off if on.
   Apple: only when you set it up (docs/APPLE_SIGN_IN.md).
4. **Email enumeration protection:** Authentication → Settings → User actions → turn it on.
5. **Password policy:** Authentication → Settings → Password policy: minimum length 8, require a number, mode
   **Notify**. Do not require lowercase (Arabic letters are allowed) and do not use Require mode while 6-digit PIN
   accounts remain, since it may refuse them.
6. **App Check:** once the App Store and Play builds are live and the web build has a reCAPTCHA v3 key
   (`--dart-define=RECAPTCHA_KEY=`), watch App Check → APIs → Cloud Firestore for a week; when almost all requests are
   verified, press *Enforce*. Do the same for Authentication.
7. **Backups:** the 10-minute setup in [BACKUP.md](BACKUP.md).
8. **Apps Script key:** give its service account only *Cloud Datastore User* and *Firebase Cloud Messaging API Admin*.

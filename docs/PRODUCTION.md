# Going live: production Firebase, store builds, store forms

| | Production (`feedtech-prod`) |
|---|---|
| Data | real users, and until the launch the demo data of step 8 |
| App on the web | https://feedtech-prod.web.app |
| Dashboard | https://feedtech-prod-admin.web.app |
| Dart options | `lib/firebase_options.dart` |
| Android / iOS | `com.feedtech.app` |

It is the Firebase CLI's default project (`.firebaserc`); the commands below still name it with `--project`.

## Running on Spark
The project is on Firebase's free Spark plan. It has no Cloud Functions and no Cloud Storage, so:

| | On Spark (now) | On Blaze |
|---|---|---|
| Notifications | The phone that makes a change writes the other side's notification; the security rules check it. Each phone writes its own reminders. They show in the app, and on the phone while the app still runs in the background | Cloud Functions write them and push them to closed apps too |
| Photos | In Firestore, at most 220 KB each and 40 per account | The same, or moved to Storage |
| Verification papers | Photos shrunk on the phone and stored in Firestore (one page per document, at most 900 KB; [ADMIN.md](ADMIN.md), "Verification"); reviewed in the dashboard | The same, or `FeatureFlags.papersInStorage` moves new uploads to Storage |
| Account activation | Every account with a proved phone (a sign-up code sent by hand, [MANUAL_OTP.md](MANUAL_OTP.md)) has the free part at once: home, البورصة (daily averages only), حسابي. Staff activate a business in تفعيل الحسابات ([ADMIN.md](ADMIN.md)) to open the market and the requests; "طلب التفعيل" there shows who asked from the app's WhatsApp button. The app names no price, plan or way to pay (Google Play, App Store 3.1.1). An account past its end is blocked from the market at once by the rules, and marked expired when the dashboard opens | The nightly `expireAccounts` function marks them, and `onAccountActivated` pushes "account activated" to closed phones |
| Subscriptions | `FeatureFlags.subscriptions` is off | Recorded in the dashboard only; the app never mentions them |
| Staff accounts | `FeatureFlags.staffFunctions` is off: use `tool/admins.mjs` ([ADMIN.md](ADMIN.md)) | Managed in the dashboard |

The flags are in `lib/core/env/feature_flags.dart`. After moving to Blaze:
1. Firebase console → Storage → Get started, then `firebase deploy --only storage,functions --project feedtech-prod`.
2. In Firestore, set `notifications` in the document `config/app` to `functions`. Every installed app follows at once, and
   nothing is sent twice.
3. Turn the flags on and publish new builds.

## 1. The production project
`feedtech-prod` exists, with Firestore and Email/Password sign-in (phone + password becomes a hidden login name like
`201000000001@phone.feedtech.invalid`; nobody can own a `.invalid` domain, so no password reset can reach a stranger).
Keep every other sign-in method off. Privacy and terms links and banner photos come from its site
(`lib/core/env/app_env.dart`).

## 2. The app's connection
Already done. To repeat it, for example for another project:
```
dart pub global activate flutterfire_cli
flutterfire configure --project=feedtech-prod --out=lib/firebase_options.dart --platforms=android,ios,web --android-package-name=com.feedtech.app --ios-bundle-id=com.feedtech.app --android-out=android/app/google-services.json --ios-out=ios/Runner/GoogleService-Info.plist
```
Then run `git diff`: only those two files, `lib/firebase_options.dart` and `firebase.json` should change.

## 3. Rules, websites, catalogue
The build commands, with the build id for "نسخة جديدة متاحة", are in the README (Firebase Hosting, rules and indexes).
```
firebase deploy --only hosting,firestore:rules,firestore:indexes --project feedtech-prod
```
The app's site hosts `privacy.html`, `terms.html` and the banner photos that the phone apps open.

Catalogue (the app needs the 20 products): Authentication → Sign-in method → **Anonymous** on for a minute, then
```
cd tool
npm install
node seed.mjs
```
then turn Anonymous off again. It writes the products, the 3 home banners and `config/app` (who writes notifications),
never demo data.

Staff accounts for the dashboard: [ADMIN.md](ADMIN.md), step 3.

## 4. Push notifications (Blaze)
- Functions: `npm install` in `functions/`, then `firebase deploy --only functions --project feedtech-prod`.
- iPhone: developer.apple.com → Keys → + → Apple Push Notifications service → download the `.p8` (a secret: keep it
  out of the repository). Firebase → Project settings → Cloud Messaging → Apple app → upload it with Key ID and Team ID.
- In the app: التنبيهات → "فعّل التنبيهات", then send an offer from another account.

## 5. App Check
Firebase → App Check: Android → Play Integrity (SHA-256 from Play Console → App integrity); iOS → App Attest;
web → reCAPTCHA v3 and build web with `--dart-define=RECAPTCHA_KEY=<site key>` (a public key).
Debug builds print a debug token: add it under "Manage debug tokens". Turn on **Enforce** for Firestore only after
the store versions have been live for about a week, or older installs stop working.

## 6. Builds
**Android (Windows is fine)**
```
keytool -genkeypair -v -keystore C:\Users\<you>\keys\feedtech-upload.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```
Create `android/key.properties` (git-ignored) as described at the top of `android/app/build.gradle`, and back up
the `.jks` and its passwords in a password manager. Then:
```
flutter build appbundle --release
```
Upload `build/app/outputs/bundle/release/app-release.aab` (keep Play App Signing on).
Raise `version:` in `pubspec.yaml` (the `+N` part) for every upload.

**iOS (needs a Mac with Xcode and CocoaPods)**
1. `flutter pub get`, then `cd ios && pod install`.
2. `open ios/Runner.xcworkspace` → Runner → Signing & Capabilities: choose your Team; add **Push Notifications**
   and **App Attest**. Bundle ID is `com.feedtech.app`.
3. `flutter build ipa --release`, then upload with the Transporter app
   (or Xcode → Product → Archive → Distribute App).

## 7. Store privacy forms
Nothing is used for tracking or advertising, and nothing is sold. Firebase acts as our service provider.

**Apple App Privacy** (all for *App Functionality*):
- Contact Info: Name, Phone Number, Physical Address (only governorate and city). Linked to the user.
- User Content: Photos (products, logo, tax card, commercial register), Other User Content (ads, requests, offers,
  company description). Linked to the user.
- Identifiers: User ID; Device ID (push token). Linked to the user.
- Diagnostics: Crash Data. Not linked to the user.

**Google Play Data safety**:
- Personal info: Name, Phone number, Address (governorate/city). Required. App functionality, Account management.
- Photos: optional. App functionality.
- App activity: Other user-generated content. App functionality.
- App info and performance: Crash logs, Diagnostics. App functionality.
- Device or other IDs: push token. App functionality.
- Encrypted in transit: yes. Users can delete their account: yes, in the app (حسابي ← حذف الحساب).
  Deletion link: `https://feedtech-prod.web.app/privacy.html#delete`.

## 8. Demo data, and removing it before launch
To show the app to clients, `tool/seed-demo-prod.mjs` fills production with 10 invented businesses and about 370 documents
(10 MB): ads with photos, 30 days of prices, requests, negotiations, orders and notifications. Every document has
`isTestData: true`, and the logins are `demo01` to `demo10`, named "DEMO …". The contact number on all of them is
01325727681, so a tap on Call or WhatsApp reaches no client.

Both scripts need a service-account key: Firebase console → feedtech-prod → Project settings → Service accounts → Generate
new private key. It is a **secret**: save it outside the project folder, and delete it in the console when you are done.
In PowerShell:
```
$env:GOOGLE_APPLICATION_CREDENTIALS = "C:\keys\feedtech-prod-key.json"
cd tool
npm install
node seed-demo-prod.mjs --pin <6-digit PIN>
```
It prints the 10 phone numbers. Choose a PIN strangers can't guess: this guide and the site are public.

**On the morning of each demo** run `node seed-demo-prod.mjs` again, without `--pin`. Ads live for 24 hours, so this puts
them back on the market, and it removes what the demo accounts did last time. Nothing is written twice.

### Before launch
```
node cleanup-demo-data.mjs
node cleanup-demo-data.mjs --apply
```
The first command only lists what would go; the second deletes it, and that cannot be undone. It removes every tagged
document with its subcollections, what the demo accounts added in the app, their price averages and the 10 logins. The
products, banners, staff and real users stay. Anything a real user shares with a demo account, such as an offer, is
listed and kept. Use a new key file and delete it afterwards.

Tested on the emulators with `npm run test:demo` in `tool/` (the command that starts them is at the top of
`tool/demo.test.mjs`).

## 9. WhatsApp codes and account activation
New accounts prove their phone with a WhatsApp code and use the free part at once; staff activate them for the market
after the details are agreed on WhatsApp (ADMIN.md, "Account activation and the monthly subscription"). The price and
payment details are sent on WhatsApp only, never shown in the app. The backend that sends the codes and messages is in `backend/`. Go live in this order; each
script lists what it would do first and writes only with `--apply`.

**Now, on Spark, without the backend:** staff send the codes by hand ([MANUAL_OTP.md](MANUAL_OTP.md),
`OTP_PROVIDER=manual`, the default). Then skip step 1 and the backend parts of steps 6 and 7, and do MANUAL_OTP.md's
"One-time setup" with steps 3 to 5 (step 4 also lists every existing number in `phoneIndex`).

1. **Backend, Meta and the daily job:** `backend/README.md`, steps 1 to 5. Keep `WHATSAPP_ALLOWED_TO` = your test
   numbers until step 7.
2. **The header image:** it is `web/wa/plan.png`, published with the web app in step 5
   (`https://feedtech-prod.web.app/wa/plan.png`). To change it, edit `tool/wa-card/plan.html` and run the command at
   its top.
3. **Kinds:** every profile gets the list `kinds` (a business may be a factory owner, a trader and a supplier at once).
   ```
   cd tool
   node migrate-roles.mjs
   node migrate-roles.mjs --apply
   ```
4. **Existing businesses and the plan:** the `phoneVerified` claim for every phone account (the new rules require it
   for profile changes), **one free month** for every active business (then it pays like everyone else; demo accounts
   keep no end), the plan document `config/subscription`, with your customer-service WhatsApp number, and a
   `phoneIndex` entry for every phone account (no second account for a number):
   ```
   node rollout-subscriptions.mjs
   node rollout-subscriptions.mjs --apply --support 01XXXXXXXXX
   ```
   Phones that are signed in pick up the claim within the hour (or at once after signing in again).
5. **Rules and websites:**
   ```
   cd ..
   flutter build web --release --pwa-strategy=none
   flutter build web --release --pwa-strategy=none -t lib/admin/main.dart -o build/admin --dart-define=VAPID_KEY=<key>
   firebase deploy --only hosting,firestore:rules --project feedtech-prod
   ```
6. **Test with your own numbers** (the test number of step 1 sends only to them): sign up on the web app and on a phone,
   the code, the welcome message, **اطلب التفعيل على واتساب** ("طلب التفعيل" in the dashboard), activate and renew from
   the dashboard (the market opens in the open app), "نسيت كلمة السر", and an old account
   with its 6-digit PIN (it is asked once for a stronger password). Run the daily job by hand (GitHub → Actions →
   Run workflow) after setting an account's `expiresAt` to 3 days ahead in the console.
7. **Open it to everyone:** the sender number (backend/README.md, step 3), then empty `WHATSAPP_ALLOWED_TO` in Netlify
   and redeploy. Then publish the phone builds (section 6); they need no extra settings. Old app builds can still
   sign in, but cannot sign up any more.

`OTP_PROVIDER=cloudApi` (`--dart-define`) switches the apps from codes sent by hand to the backend (MANUAL_OTP.md,
"Switching"). Flags, for local runs only (`--dart-define=NAME=false`): `OTP_ENABLED` (sign-up without a WhatsApp code; the rules then
refuse the profile, so only with the emulators' stand-in), `BACKEND_URL` (default `https://feedtech-api.netlify.app`).

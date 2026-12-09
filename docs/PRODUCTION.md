# Going live: production Firebase, store builds, store forms

| | Test (`feedtech-fabe2`) | Production (`feedtech-prod`) |
|---|---|---|
| Data | dummy data, test accounts | real users, and until the launch the demo data of step 8 |
| App on the web | https://feedtech-fabe2.web.app | https://feedtech-prod.web.app |
| Dashboard | https://feedtech-admin-test.web.app | https://feedtech-prod-admin.web.app |
| Dart options | `lib/firebase_options.dart` | `lib/firebase_options_prod.dart` |
| Android | `--flavor dev` (app "فيد تك تجربة", `com.feedtech.app.dev`) | `--flavor prod` (`com.feedtech.app`) |
| iOS / web | default | `--dart-define=ENV=prod` |

Always pass `--project` to the Firebase CLI: the two projects share one folder and no project is the default.

## Running on Spark
Both projects are on Firebase's free Spark plan. It has no Cloud Functions and no Cloud Storage, so:

| | On Spark (now) | On Blaze |
|---|---|---|
| Notifications | The phone that makes a change writes the other side's notification; the security rules check it. Each phone writes its own reminders. They show in the app, and on the phone while the app still runs in the background | Cloud Functions write them and push them to closed apps too |
| Photos | In Firestore, at most 220 KB each and 40 per account | The same, or moved to Storage |
| Verification papers | `FeatureFlags.papers` is off: sign-up ends at the photo. Staff give and remove the "موثّق" badge from a business's page | Uploaded to Storage and reviewed in the dashboard |
| Subscriptions | `FeatureFlags.subscriptions` is off; nothing in the app is limited | Recorded in the dashboard, with a reminder before one ends |
| Staff accounts | `FeatureFlags.staffFunctions` is off: use `tool/admins.mjs` ([ADMIN.md](ADMIN.md)) | Managed in the dashboard |

The flags are in `lib/core/env/feature_flags.dart`. After moving a project to Blaze:
1. Firebase console → Storage → Get started, then `firebase deploy --only storage,functions --project <project>`.
2. In Firestore, set `notifications` in the document `config/app` to `functions`. Every installed app follows at once, and
   nothing is sent twice.
3. Turn the flags on and publish new builds.

## 1. The production project
`feedtech-prod` exists, with Firestore and Email/Password sign-in (phone + PIN becomes a hidden login name like
`201000000001@phone.feedtech.invalid`; nobody can own a `.invalid` domain, so no password reset can reach a stranger).
Keep every other sign-in method off. Privacy and terms links and banner photos come from its site
(`lib/core/env/app_env.dart`).

## 2. The app's connection
Already done. To repeat it, for example for another project:
```
dart pub global activate flutterfire_cli
flutterfire configure --project=feedtech-prod --out=lib/firebase_options_prod.dart --platforms=android,ios,web --android-package-name=com.feedtech.app --ios-bundle-id=com.feedtech.app --android-out=android/app/src/prod/google-services.json --ios-out=ios/prod/GoogleService-Info.plist
```
Then run `git diff`: only those two files and `lib/firebase_options_prod.dart` should change. If `firebase.json`
or `lib/firebase_options.dart` changed, restore them with `git checkout -- <file>`.

## 3. Rules, websites, catalogue
```
flutter build web --release --pwa-strategy=none --dart-define=ENV=prod
flutter build web --release --pwa-strategy=none --dart-define=ENV=prod -t lib/admin/main.dart -o build/admin
firebase deploy --only hosting,firestore:rules,firestore:indexes --project feedtech-prod
```
The app's site hosts `privacy.html`, `terms.html` and the banner photos that the phone apps open.

Catalogue (the app needs the 20 products): Authentication → Sign-in method → **Anonymous** on for a minute, then
```
cd tool
npm install
node seed.mjs --prod
```
then turn Anonymous off again. It writes the products, the 3 home banners and `config/app` (who writes notifications),
never demo data.

Staff accounts for the dashboard: [ADMIN.md](ADMIN.md), step 3, with `--prod`.

## 4. Push notifications (Blaze)
- Functions: `npm install` in `functions/`, then `firebase deploy --only functions --project feedtech-prod`.
- iPhone: developer.apple.com → Keys → + → Apple Push Notifications service → download the `.p8` (a secret: keep it
  out of the repository). Firebase → Project settings → Cloud Messaging → Apple app → upload it with Key ID and Team ID.
  Do the same in the test project to test push on an iPhone.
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
flutter build appbundle --flavor prod --release
```
Upload `build/app/outputs/bundle/prodRelease/app-prod-release.aab` (keep Play App Signing on).
Raise `version:` in `pubspec.yaml` (the `+N` part) for every upload.

**iOS (needs a Mac with Xcode and CocoaPods)**
1. `flutter pub get`, then `cd ios && pod install`.
2. For the store build: `cp ios/prod/GoogleService-Info.plist ios/Runner/GoogleService-Info.plist`.
3. `open ios/Runner.xcworkspace` → Runner → Signing & Capabilities: choose your Team; add **Push Notifications**
   and **App Attest**. Bundle ID is `com.feedtech.app`.
4. `flutter build ipa --release --dart-define=ENV=prod`, then upload with the Transporter app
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
node cleanup-demo-data.mjs --dry-run
node cleanup-demo-data.mjs
```
The first command only lists what would go; the second deletes it, and that cannot be undone. It removes every tagged
document with its subcollections, what the demo accounts added in the app, their price averages and the 10 logins. The
products, banners, staff and real users stay. Anything a real user shares with a demo account, such as an offer, is
listed and kept. Use a new key file and delete it afterwards.

Tested on the emulators with `npm run test:demo` in `tool/` (the command that starts them is at the top of
`tool/demo.test.mjs`).

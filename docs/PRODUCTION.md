# Going live: production Firebase, store builds, store forms

| | Test (`feedtech-fabe2`) | Production (you create it) |
|---|---|---|
| Data | dummy data, test accounts | real users only |
| Dart options | `lib/firebase_options.dart` | `lib/firebase_options_prod.dart` (placeholder until step 2) |
| Android | `--flavor dev` (app "فيد تك تجربة", `com.feedtech.app.dev`) | `--flavor prod` (`com.feedtech.app`) |
| iOS / web | default | `--dart-define=ENV=prod` |

## 1. Create the production project (once)
1. console.firebase.google.com → Add project → ID e.g. `feedtech-prod`. Google Analytics: off (not used).
   If the ID is different, change `https://feedtech-prod.web.app` in `lib/services/app_services.dart`
   (privacy/terms links and banner photos come from that site).
2. Authentication → Sign-in method → **Email/Password** on (phone + PIN becomes an email-style login; no emails are sent).
3. Firestore → Create database → production mode → same location as the test project (cannot be changed later).
4. Upgrade to **Blaze** and set a budget alert (push notifications need Cloud Functions).

## 2. Connect the app
```
dart pub global activate flutterfire_cli
flutterfire configure --project=<prod-id> --out=lib/firebase_options_prod.dart --platforms=android,ios,web --android-package-name=com.feedtech.app --ios-bundle-id=com.feedtech.app --android-out=android/app/src/prod/google-services.json --ios-out=ios/prod/GoogleService-Info.plist
```
Then run `git diff`: only the two new files and `lib/firebase_options_prod.dart` should change. If `firebase.json`
or `lib/firebase_options.dart` changed, restore them with `git checkout -- <file>`.

## 3. Rules, website, catalogue
```
flutter build web --release --pwa-strategy=none --dart-define=ENV=prod
firebase deploy --only hosting,firestore:rules,firestore:indexes --project <prod-id>
```
The site hosts `privacy.html`, `terms.html` and the banner photos that the phone apps open.

Catalogue (the app needs the 20 products): Authentication → Sign-in method → **Anonymous** on for a minute, then
```
cd tool && npm install && node seed.mjs --prod
```
then turn Anonymous off again. It writes only the products and the 3 home banners, never demo data.

Admin dashboard and staff accounts: docs/ADMIN.md, step 7 (the `feedtech-admin` site, accounts created with
`tool/admins.mjs --prod`).

## 4. Push notifications
- Functions: `cd functions && npm install && cd .. && firebase deploy --only functions --project <prod-id>`.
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
  Deletion link: `https://<prod-id>.web.app/privacy.html#delete`.

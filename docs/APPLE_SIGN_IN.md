# Sign in with Apple

"تسجيل الدخول باستخدام Apple" on the sign-in screen, and "المتابعة باستخدام Apple" on the new-account screen, under the
phone form. **It is off** until the steps below are done: the flag `APPLE_SIGN_IN_ENABLED`
(`lib/core/env/app_env.dart`) hides the button, so nobody sees a button that cannot work yet.

## How it works

- **A phone is required.** An Apple account has no login name: Firebase only knows its Apple e-mail, often a
  "Hide My Email" relay such as `abc@privaterelay.appleid.com`. Before it can use the app it proves a phone with the
  same WhatsApp code as a phone sign-up (docs/MANUAL_OTP.md). Staff see the request in "طلبات التفعيل" as usual.
  Then come the usual steps: the profile (the name Apple gave is already filled in), what the business does, the
  activation and payment screen, and the optional papers.
- **Closed half-way?** The next open goes back to the phone step (`PhoneGate`, `lib/app/auth_gate.dart`). An
  account without a proved phone never gets further.
- **The rules enforce it, not just the screens.** For an Apple sign-in, `firestore.rules` takes the phone from
  `phoneVerifications/{uid}`, and that record exists only after a correct code. Until then the account cannot write
  a profile, contact, account record, phone claim, papers, ad, request, offer or order. Even if staff activated it, it
  could not read the market (`member()`). The tests are in `tool/rules.test.mjs`, under "Sign in with Apple".
- **The optional password.** After the code, "اعمل كلمة سر عشان تقدر تدخل برقمك كمان" adds the phone's login name and a
  password to the same account, so it can sign in either way. It can be skipped, and added later from
  حسابي ← طرق الدخول.
- **The number already has an account.** If the phone is already registered, nothing new is created. The app
  says "الرقم ده عليه حساب بالفعل…". The person signs in with that phone and password, the fresh Apple sign-in is
  deleted (it has no data yet), and Apple is linked to the existing account.
- **حسابي ← طرق الدخول** lists the ways in (phone + password, Apple) and adds or removes them. The last one cannot be
  removed.
- **Deleting the account.** On iPhone, Apple asks again, and its answer is used to withdraw FeedTech's Apple access,
  which the App Store requires (`revokeTokenWithAuthorizationCode`). See the gaps below for the web and Android.

**Platforms**

- **iPhone:** Apple's own sheet, through Firebase (`signInWithProvider(AppleAuthProvider())`).
- **Android:** Apple's page in a browser tab, through Firebase's handler.
- **The web on a computer:** a popup.
- **The web on a phone or tablet:** Safari blocks popups, so the whole page goes to Apple and comes back. That
  includes the home-screen app. `lib/main.dart` uses the site's own domain as the auth domain, because Safari and
  Firefox block the storage a redirect would need on another domain. Firebase Hosting serves `/__/auth/handler` on
  every domain of the project.

## What you need to do

You need the paid Apple Developer Program membership. Never put the `.p8` key, or any Apple secret, in the
repository. Keep it in your password manager. Firebase stores its own copy.

### 1. Apple Developer (developer.apple.com → Account → Certificates, IDs & Profiles)

1. **App ID.** Go to **Identifiers**.
   - If **com.feedtech.app** is in the list: click it, tick **Sign In with Apple**, then **Save** → **Confirm**.
   - If it isn't: click **+** → **App IDs** → **Continue** → **App** → **Continue**. Description `FeedTech`,
     Bundle ID **Explicit** `com.feedtech.app`. Tick **Sign In with Apple** (leave "Enable as a primary App ID"),
     then **Continue** → **Register**.
2. **Services ID** (the web and Android).
   1. Go to **Identifiers** → **+** → **Services IDs** → **Continue**. Description `FeedTech sign-in`, Identifier
      `com.feedtech.app.signin` → **Continue** → **Register**.
   2. Click `com.feedtech.app.signin` in the list, tick **Sign In with Apple**, then **Configure**.
   3. Set **Primary App ID** to `com.feedtech.app`.
   4. **Domains and Subdomains:** `feedtech-prod.firebaseapp.com,feedtech-prod.web.app`
   5. **Return URLs:**
      `https://feedtech-prod.firebaseapp.com/__/auth/handler,https://feedtech-prod.web.app/__/auth/handler`
      (Android uses the first, the web app the second.)
   6. **Next** → **Done** → **Continue** → **Save**.
3. **Key.** Go to **Keys** → **+**.
   1. Key Name `FeedTech Sign in with Apple`. Tick **Sign in with Apple** → **Configure** → Primary App ID
      `com.feedtech.app` → **Save**.
   2. **Continue** → **Register** → **Download**. The `AuthKey_XXXXXXXXXX.p8` file downloads only once.
   3. Note the **Key ID** shown on that page.
4. **Team ID.** **Membership details**, at the top of the Account page: 10 characters.
5. **E-mail relay.** Only needed if FeedTech ever e-mails its users. Today it uses WhatsApp only, so skip this. If you
   ever add e-mail: **Services** → **Sign in with Apple for Email Communication** → **Configure** → **+** → add the
   sending domain and address. The domain needs SPF. Without this, e-mails to `@privaterelay.appleid.com` addresses
   bounce.

### 2. Firebase (console.firebase.google.com → feedtech-prod)

1. Go to **Build → Authentication → Sign-in method → Add new provider → Apple** and switch **Enable** on.
   - **Services ID:** `com.feedtech.app.signin`
   - Under **OAuth code flow configuration:** your **Apple team ID**, the **Key ID**, and the **Private key**. For
     the private key, open the `.p8` file in Notepad and paste all of it, including the BEGIN and END lines.
   - Click **Save**.
2. Go to **Authentication → Settings → Authorized domains** and check that the list has `feedtech-prod.firebaseapp.com`
   and `feedtech-prod.web.app`. They are there by default. Add any custom domain you put the app on later.

### 3. Turn it on

The flag is in `lib/core/env/app_env.dart`. To turn it on everywhere (the web and the phone builds), change
this one line:

```dart
  static bool appleSignIn = const bool.fromEnvironment('APPLE_SIGN_IN_ENABLED', defaultValue: true);
```

To turn it on for one build only, keep the line as it is and add `--dart-define=APPLE_SIGN_IN_ENABLED=true` to that
build. Then deploy the web app:

```powershell
flutter build web --release --pwa-strategy=none --dart-define=ENV=prod --dart-define=APPLE_SIGN_IN_ENABLED=true
```

```powershell
firebase deploy --only hosting:app --project feedtech-prod
```

The rules for Apple accounts are already live, since they shipped with this change.

### 4. iPhone (on a Mac, with Xcode)

The entitlement is already in `ios/Runner/Runner.entitlements` (`com.apple.developer.applesignin`).

1. Open `ios/Runner.xcworkspace` in Xcode.
2. Select the **Runner** target → **Signing & Capabilities**, and choose your **Team**.
3. **Sign in with Apple** should be listed. If it isn't, click **+ Capability** → **Sign in with Apple**.
4. Build to an iPhone, tap the Apple button, and check that Apple's sheet appears and that the phone step follows.

Android needs nothing more.

### 5. Check it live

Do this with one of your own Apple IDs and test numbers.

1. Open https://feedtech-prod.web.app and tap the Apple button: a popup on a computer, or Apple's page on a phone.
2. A new Apple ID lands on "أكّد رقم موبايلك". Ask for the code, send it from the dashboard, and enter it. Skip the
   password or set one. Then the profile, with Apple's name filled in, and then the activation screen.
3. Sign out, then sign in with Apple again: it goes straight in. If you set a password, sign in with the phone and
   password: it is the same account.

## Known gaps

- **Withdrawing Apple's access on the web and Android.** That needs a server: a client secret signed with the
  `.p8` key, sent to `https://appleid.apple.com/auth/revoke`. The Spark plan has no Cloud Functions, so on those
  platforms the account and its data are deleted but Apple's access stays. The person can remove FeedTech under
  their Apple ID's "Sign in with Apple" settings. The App Store rule applies to the iPhone app, which does withdraw
  it. On Blaze, a small function could do the same for the web and Android.
- **Deleting an Apple-only account on the web** needs a sign-in from the last few minutes. A popup after the
  confirmation questions would be blocked, so the app says to sign out and in with Apple again first.
- **Accounts older than `phoneIndex`.** The rules cannot read Firebase Authentication, so an Apple account could
  prove the phone of an old account that has no `phoneIndex` record, and that phone would end up with two accounts.
  This needs the code on that phone, so it is the same person. Filling in `phoneIndex` for old accounts closes the
  gap (an admin script, not written yet).
- **Apple's name on the web and Android.** Apple sends the name only at the first sign-in. On iPhone, Firebase saves
  it. On the web it may not reach the app, and then the person types their name. Check this on the first live test.
- **Not yet tried on real devices:** Apple's real sheet and pages (Apple isn't set up yet), and the home-screen app
  on iPhone. The flows were tested against the Firebase emulators with a simulated Apple account.
- **Font.** The button uses the app's Arabic font (Cairo). Apple's guidelines suggest the system font. If App Review
  objects, change it in `AppleButton` (`lib/features/auth/presentation/auth_screens.dart`).

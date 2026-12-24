# Sign in with Google and Apple

Under the phone form on the sign-in and new-account screens, after "أو": **"المتابعة باستخدام Google"** and
**"المتابعة باستخدام Apple"**. Phone and password stay the main way in. Whichever button is used, **the account still
proves a phone** with the WhatsApp code, and the phone stays the account's identity everywhere else.

**Today (23 Dec 2026): Google is live, Apple is hidden.** Apple needs the paid Apple Developer Program ($99 a year).
The steps after paying are below, and then one switch turns it on.

## Which buttons each platform shows

| Where | Buttons |
|---|---|
| Android app | Google |
| iPhone/iPad app from the App Store or TestFlight (built with the Apple entitlement) | Apple, then Google. Google only together with Apple (App Store guideline 4.8) |
| iPhone app installed with Sideloadly (no entitlement) | Google |
| Browser on an iPhone, iPad or Mac (also the home-screen app) | Apple, then Google |
| Browser on any other device | Google, then Apple |

A button shows only if `config/auth` switches it on (below). The buttons also need the codes sent by hand
(`OTP_PROVIDER` manual, the default). The code is `offeredFor()` in `lib/features/auth/presentation/auth_screens.dart`.
The buttons follow Google's and Apple's guidelines: Google is white with the four-colour G and a grey border (dark:
#131314), Apple is black (white on a dark screen). Both are as tall as the main button.

## The switch: `config/auth` in Firestore

One document, readable by everyone, so the sign-in screen can read it before anyone signs in. Only you change it,
from the Firebase console; the rules refuse every app write.

| Field | Missing | Meaning |
|---|---|---|
| `google` | on | `false` hides the Google button everywhere |
| `apple` | off | `true` shows the Apple button (on the iPhone app only in a build with the entitlement) |

The document does not exist yet, so Google is on and Apple is off. The app reads it once each time it opens: a change
shows at the next open, with no new build.

## How it works

- **A phone is required.** A Google or Apple account has no login name: Firebase only knows its e-mail (for Apple,
  often a "Hide My Email" relay). Before it can use the app it proves a phone with the same WhatsApp code as a phone
  sign-up (docs/MANUAL_OTP.md): "أكّد رقم موبايلك", staff send the code from "طلبات التفعيل", and the code writes
  `phoneVerifications/{uid}`. Then come the usual steps: the profile (the name Google or Apple gave is filled in;
  the profile has no e-mail field), what the business does (several kinds), the activation and payment screen, and
  the optional papers. The profile step claims `phoneIndex/{phone}`.
- **Closed half-way?** The next open goes back to the phone step (`PhoneGate`, `lib/app/auth_gate.dart`). An account
  without a proved phone never gets further.
- **The rules enforce it, not just the screens.** For a Google or Apple sign-in, `firestore.rules` takes the phone
  from `phoneVerifications/{uid}`, which exists only after a correct code. Until then the account cannot write a
  profile, contact, account record, phone claim, papers, ad, request, offer or order, and even if staff activated it,
  it cannot read the market (`member()`). Tests: `tool/rules.test.mjs` ("Sign in with Google/Apple…", each run for
  both) and `tool/google-flow.test.mjs` (real sign-ins against the emulators).
- **The optional password.** After the code, "اعمل كلمة سر عشان تقدر تدخل برقمك كمان" adds the phone's login name and a
  password to the same account. It can be skipped, and added later from حسابي ← طرق الدخول.
- **The number already has an account.** Nothing new is created. The app says the number has an account and asks
  for its password; the fresh Google or Apple sign-in is deleted (it has no data yet), the person is signed in with
  the phone and password, and Google or Apple is linked to that account (`linkWithCredential`). From then on the
  button opens that account.
- **حسابي ← طرق الدخول** lists the ways in (phone + password, Google, Apple where offered) and links or unlinks them.
  The last one cannot be removed.
- **Signing out** also signs out of Google on the phone, so the next sign-in can pick another Google account.
- **Deleting the account** asks for a fresh sign-in (password, or Google's or Apple's sheet), then withdraws
  FeedTech's access: Google on Android and iPhone (`disconnect`), Apple on iPhone
  (`revokeTokenWithAuthorizationCode`, required by the App Store). See the gaps below for the web.

**How each platform signs in**

- **Android and iPhone apps, Google:** Google's own account picker (`google_sign_in` 6.2.1), then Firebase.
- **iPhone app, Apple:** Apple's own sheet, through Firebase.
- **Browser on a computer:** a popup. **Browser on a phone, tablet or Mac:** Safari blocks popups, so the whole page
  goes to Google or Apple and comes back (`signInWithRedirect`, then `getRedirectResult` when the app opens).
  `lib/main.dart` uses the site's own domain as the auth domain, because Safari and Firefox block the storage a
  redirect would need on another domain. Firebase Hosting serves `/__/auth/handler` on every domain of the project.

## Google: what is set up (23 Dec 2026)

- Firebase → Authentication → Sign-in method: **Google enabled**, support e-mail feedtech2027@gmail.com, public name
  "FeedTech" (it was "project-46602944359", which Google's account picker showed).
- The Android app has the debug key's SHA-1 and SHA-256. `android/app/google-services.json` was downloaded again and
  now has the Android OAuth client. There is no upload or release keystore yet: release builds are signed with the
  debug key. **When you make a release keystore, or Google Play signs the app,** add those SHA-1 and SHA-256 in
  Firebase → Project settings → Android app, and download `google-services.json` again.
- `ios/Runner/GoogleService-Info.plist` was downloaded again; `ios/Runner/Info.plist` has the reversed client ID as a
  URL scheme and `GIDClientID`. Without the scheme, Google Sign-In stops the app the moment the button is tapped.
- The web OAuth client (Google Cloud → Google Auth Platform → Clients → "Web client") now also allows
  `https://feedtech-prod.web.app` and its `/__/auth/handler`. Before, only the `firebaseapp.com` handler was listed,
  so a sign-in from the site would have stopped at Google's "redirect_uri_mismatch".
- Authorized domains: `localhost`, `feedtech-prod.firebaseapp.com`, `feedtech-prod.web.app`. The dashboard
  (`feedtech-prod-admin.web.app`) signs in with e-mail and password only, so it is not needed there.

## Apple: why it is hidden, and the steps after paying

It is hidden because three things are missing, all of which need the paid membership: the Apple provider in
Firebase (it needs a Services ID and a key), a build signed with the Sign in with Apple entitlement (the unsigned
Sideloadly build cannot keep it; it is in `ios/Runner/Runner.entitlements`), and `config/auth.apple`. The code, the
rules and their tests are already in place.

Never put the `.p8` key, or any Apple secret, in the repository. Keep it in your password manager. Firebase keeps
its own copy.

### 1. Apple Developer (developer.apple.com → Account → Certificates, IDs & Profiles)

1. **App ID.** Go to **Identifiers**.
   - If **com.feedtech.app** is in the list: click it, tick **Sign In with Apple**, then **Save** → **Confirm**.
   - If it isn't: click **+** → **App IDs** → **Continue** → **App** → **Continue**. Description `FeedTech`,
     Bundle ID **Explicit** `com.feedtech.app`. Tick **Sign In with Apple** (leave "Enable as a primary App ID"),
     then **Continue** → **Register**.
2. **Services ID** (the web and Android).
   1. **Identifiers** → **+** → **Services IDs** → **Continue**. Description `FeedTech sign-in`, Identifier
      `com.feedtech.app.signin` → **Continue** → **Register**.
   2. Click `com.feedtech.app.signin`, tick **Sign In with Apple**, then **Configure**.
   3. **Primary App ID:** `com.feedtech.app`.
   4. **Domains and Subdomains:** `feedtech-prod.firebaseapp.com,feedtech-prod.web.app`
   5. **Return URLs:**
      `https://feedtech-prod.firebaseapp.com/__/auth/handler,https://feedtech-prod.web.app/__/auth/handler`
   6. **Next** → **Done** → **Continue** → **Save**.
3. **Key.** **Keys** → **+**.
   1. Key Name `FeedTech Sign in with Apple`. Tick **Sign in with Apple** → **Configure** → Primary App ID
      `com.feedtech.app` → **Save**.
   2. **Continue** → **Register** → **Download**. The `AuthKey_XXXXXXXXXX.p8` file downloads only once.
   3. Note the **Key ID** on that page.
4. **Team ID.** **Membership details**, at the top of the Account page: 10 characters.
5. **E-mail relay.** Skip: FeedTech does not e-mail its users. (If it ever does: **Services** → **Sign in with Apple
   for Email Communication** → add the sending domain, which needs SPF.)

### 2. Firebase (console.firebase.google.com → feedtech-prod)

1. **Build → Authentication → Sign-in method → Add new provider → Apple** → **Enable**.
   - **Services ID:** `com.feedtech.app.signin`
   - **OAuth code flow configuration:** the **Team ID**, the **Key ID**, and the **Private key** (open the `.p8` in
     Notepad and paste all of it, including the BEGIN and END lines).
   - **Save**.

### 3. The iPhone app (Codemagic)

The `ios-testflight` workflow in `codemagic.yaml` already builds with `--dart-define=APPLE_SIGN_IN_ENABLED=true` and
keeps the entitlement. In Codemagic, connect your App Store Connect API key (Teams → Integrations) and the signing
files the workflow names, then run **ios-testflight**. Do not add the flag to the unsigned Sideloadly workflow: a free
Apple ID cannot sign the entitlement, and that build keeps showing Google only.

### 4. The one switch

Firebase console → **Firestore Database** → collection **config** → document **auth** (create it if missing: **Start
collection** / **Add document**, ID `auth`) → field **apple**, type **boolean**, value **true** → **Save**.

The web shows Apple at its next open, and the TestFlight build does too. No new web build is needed. To hide it again,
set it to `false`.

### 5. Check it live

With one of your own Apple IDs and test numbers:

1. Open https://feedtech-prod.web.app and tap the Apple button: a popup on a computer, Apple's page on a phone.
2. A new Apple ID lands on "أكّد رقم موبايلك". Ask for the code, send it from the dashboard, enter it. Skip the
   password or set one. Then the profile with Apple's name filled in, then the activation screen.
3. Sign out, then sign in with Apple again: it goes straight in.
4. On the TestFlight build: Apple's sheet appears, and deleting the account asks Apple again.

## Known gaps

- **Withdrawing Google's or Apple's access on the web**, and Apple's on Android, needs a server (Apple: a secret
  signed with the `.p8`, sent to `appleid.apple.com/auth/revoke`). The Spark plan has no Cloud Functions, so there the
  account and its data are deleted but the grant stays; the person can remove FeedTech in their Google account
  (Security → Third-party access) or Apple ID settings. The App Store rule covers the iPhone app, which withdraws it.
- **Deleting a Google- or Apple-only account on the web** needs a sign-in from the last few minutes. A popup after the
  confirmation questions would be blocked, so the app asks to sign out and in again first.
- **Accounts older than `phoneIndex`.** The rules cannot read Firebase Authentication, so a Google or Apple account
  could prove the phone of an old account that has no `phoneIndex` record. That needs the code sent to that phone, so
  it is the same person. Filling in `phoneIndex` for old accounts closes it (an admin script, not written yet).
- **Apple's name on the web and Android.** Apple sends the name only at the first sign-in. On the web it may not reach
  the app, and then the person types it.
- **Font.** The buttons use the app's Arabic font (Cairo). Apple's guidelines suggest the system font. If App Review
  objects, change it in `IdpButton` (`lib/features/auth/presentation/auth_screens.dart`).

# FeedTech on the App Store

Audit against the App Store Review Guidelines (version of 16 Oct 2026) of the iPhone app `com.feedtech.app`
(فيد تك), with what was fixed, the review notes, the store listing and your steps to TestFlight and release.
What each fix changed: [FIXES.md](../FIXES.md), "App Store review and security audit". Security:
[SECURITY.md](SECURITY.md).

## Guideline table

PASS = already fine. FIXED = changed in this work. NEEDS YOU = a step only you can take (listed at the end).

| Guideline | Check | Result |
|---|---|---|
| 1.2 User-generated content | Report content and businesses, block, filter, staff act within 24 h, published contact | FIXED: ⋯ menu on ads, requests and businesses; blocked list; word filter; dashboard Reports page (hide / dismiss / suspend); contact in the app |
| 1.2 | Terms (EULA) with zero tolerance, accepted at sign-up | FIXED: web/terms.html §5 `#zero-tolerance`; sign-up and sign-in screens link Terms and Privacy |
| 1.5 Developer information | Easy way to contact you | FIXED: "تواصل معنا" (support@feedtech.app) in the account menu. NEEDS YOU: the mailbox must exist |
| 2.1 App completeness | A demo account that reaches every feature, no dead ends | FIXED: `tool/reviewer-account.mjs`. NEEDS YOU: run it with your password |
| 2.1 | No crash on iPad (iPhone apps run there too) | FIXED: share sheet of the Excel file and the order PDF |
| 2.3.1 Hidden features | Same app for review and for users | PASS: the app shows no payment on any platform; nothing switches during review |
| 2.3 Metadata | Name, description, screenshots match the app | Below; NEEDS YOU: upload |
| 2.4.1 Hardware | iPhone-only build, portrait | PASS (`TARGETED_DEVICE_FAMILY = 1`) |
| 2.5.1 Public APIs | No private APIs | PASS (Flutter and Firebase plugins) |
| 3.1.1 / 3.1.3 Payments | No price, plan, payment link or "I paid" button for activation | FIXED on every platform (25 Dec 2026): activation is asked for on WhatsApp with our team; the app has a free part (البورصة: daily average prices) and the market for activated accounts (TC-WIDGET-096 to 099, 102, TC-UNIT-111). Relies on 3.1.3(f), below |
| 4.2 Minimum functionality | A real marketplace, not a web wrapper | PASS |
| 4.8 Login services | Sign in with Apple needed only with a third-party login | PASS: the account is FeedTech's own (phone + password). The optional Apple button uses Apple's black style, same height as the main button (TC-WIDGET-070) |
| 5.1.1(i) Privacy policy | Link in the app and in App Store Connect | PASS in the app (sign-in, sign-up, account menu). NEEDS YOU: the URL in App Store Connect |
| 5.1.1(ii) Permissions | Asked only when needed, explained | PASS: camera/photos only when adding a picture; notifications after an explanation screen. FIXED: purpose strings in Arabic and English |
| 5.1.1(iii) Data minimisation | Verification papers optional | PASS: the badge is optional, the app explains what the papers are for |
| 5.1.1(v) Account deletion | In the app, deletes the data; revokes Sign in with Apple | PASS (FIXED: block list, suspension record; TC-WIDGET-081) |
| 5.1.2 Data use | Privacy manifest | FIXED: ios/Runner/PrivacyInfo.xcprivacy |
| 5.1.2 / ATT | Tracking | PASS: no tracking, no ad SDK, no analytics SDK: no App Tracking Transparency prompt needed |
| 5.1.1 Nutrition label | App Privacy answers | Below; NEEDS YOU: enter them |
| Encryption export | `ITSAppUsesNonExemptEncryption` | PASS (false: only HTTPS) |
| SDK | Built with Xcode 26 / iOS 26 SDK (required since 28 Apr 2026) | NEEDS YOU: build on Codemagic or a Mac (below). See risk 1 |
| Icons | 1024 px, no transparency | PASS (all RGB, no alpha) |
| IPv6 | No IPv4 literals | PASS (Firebase and backend by host name) |
| Debug | No debug flags in release | PASS: emulator mode only with `--dart-define=EMULATOR=true`; App Check debug provider only in debug builds |
| App Check | Real attestation on iOS | PASS: App Attest with DeviceCheck fallback. NEEDS YOU (optional): App Attest capability in Xcode |
| Links | tel: and WhatsApp | PASS: `LSApplicationQueriesSchemes` has `whatsapp` and `tel`; links open without `canLaunchUrl` |

## Top risks

1. **Flutter 3.24.3 with Xcode 26.** Apple has required the iOS 26 SDK since 28 April 2026; this Flutter release
   predates Xcode 26 and may fail to build or run there. If the first Codemagic build fails in Xcode, upgrading
   Flutter (and the Firebase plugins with it) is a separate task, done and tested on its own before release.
2. **3.1.1, activation.** The app sells nothing and shows no price, plan or way to pay, on any platform: an account
   that is not active sees البورصة (daily average prices) and حسابي, and a popup on the market saying it is for
   activated accounts, with a button to ask FeedTech's team on WhatsApp. Activation happens with the team, outside the
   app. This is the "free stand-alone companion to a paid service" case of 3.1.3(f). A reviewer may still ask for
   In-App Purchase; the plan for that is below. Do not answer by adding payment screens to the app.
3. **1.2, moderation speed.** You promise to act on reports within 24 hours. Someone must open the dashboard's
   Reports page every day.
4. **The demo account's market.** The reviewer sees the market as it is on the day. If the demo businesses were
   removed and few real ads are live, run `reviewer-account.mjs --apply` the day you submit so at least its own ad
   is live.

## App Review information (App Store Connect → the version → App Review Information)

- **Sign-in required:** yes.
- **User name:** `01000009090` (type it in the phone number field).
- **Password:** the one you set with `reviewer-account.mjs` (below). Never put it in this repository.
- **Contact:** your name, phone (+966597976116) and email.
- **Notes** (paste as is):

```
FeedTech (فيد تك) is a B2B marketplace for animal-feed raw materials in Egypt. Feed mills, farms, traders and
importers publish sale ads and buy requests, compare daily prices, negotiate and confirm orders. The interface is
Arabic (right to left).

DEMO ACCOUNT: phone 01000009090 and the password above, on the first screen ("رقم هاتفك المحمول" and "كلمة السر",
then "دخول"). It is an active, verified business. No SMS or WhatsApp code is needed to sign in.

WHERE THINGS ARE (bottom tabs, right to left): الرئيسية Home (daily average prices, the free part) · السوق Market (sale ads) ·
طلباتي My orders (buy requests, offers, negotiations, orders) · حسابي Account.
- Report or block: open any ad or buy request, tap "⋯" at the top: report the ad, report the business, or block it.
  Blocked businesses: حسابي → الإعدادات → النشاطات المحظورة. We review reports within 24 hours and remove content
  and suspend accounts that break our terms (zero tolerance, Terms §5).
- Account deletion: حسابي → حذف الحساب (asks twice, then the password).
- Privacy policy and terms: حسابي → المساعدة والخصوصية, and on the sign-in screen.
- Contact us: حسابي → تواصل معنا.

PAYMENTS: the app contains no In-App Purchase, no prices and no payment links, on any platform. Every account gets
the free part at once: daily average prices of feed materials (no single company's price), notifications and the
account pages. The market and buy requests are for accounts activated by our team; activation happens with our team
outside the app (a new account can ask for it with a WhatsApp button, which opens a chat with customer service). The
app is a free companion to that service (guideline 3.1.3(f)). The demo account is already active, so you can use
every feature.

The demo account's own ad and request are marked as tests. Please do not delete the account; if you test deletion,
tell us and we will recreate it.
```

## The reviewer account (once, then on the day you submit)

The script creates an active business, verified, phone proved, active for a year, with one ad (24 hours) and one buy
request, under the name "FeedTech App Review". It is not demo data: the demo cleanup never removes it
(TC-REVIEW-001). In PowerShell, in the project's `tool` folder, with your admin key:

```powershell
$env:GOOGLE_APPLICATION_CREDENTIALS = 'C:\keys\feedtech-prod-key.json'
```
```powershell
$env:REVIEWER_PASSWORD = Read-Host 'Password for the reviewer (8+ characters, letters and digits)'
```
```powershell
node reviewer-account.mjs
```
```powershell
node reviewer-account.mjs --apply
```

The first only lists what it would write. Run `node reviewer-account.mjs --apply` again (no password needed) on the
day you submit, so its ad is live. To remove it after approval: dashboard → the business → delete, or keep it for
the next review.

## Store listing

- **Name:** FeedTech - فيد تك · **Subtitle (ar):** سوق خامات الأعلاف في مصر · **(en):** Feed raw materials market
- **Category:** Business; secondary: Shopping (or none).
- **Primary language:** Arabic; add English (the listing only; the app stays Arabic).
- **Privacy policy URL:** https://feedtech-prod.web.app/privacy.html · **Support URL:** https://feedtech-prod.web.app/terms.html
  (it lists the support email) · **Copyright:** © 2026 FeedTech
- **Price:** Free. **Availability:** Egypt (add others later).

**Description (ar):**
```
فيد تك سوق خامات الأعلاف لمصانع العلف والمزارع والتجار والمستوردين في مصر.
• أسعار اليوم لكل خامة: الذرة الصفراء، كسب الصويا، القمح، الردة، الزيوت وغيرها، مع متوسط السعر وتغيره.
• اعرض بضاعتك في إعلان، أو اطلب بضاعة وتصلك عروض البائعين.
• تفاوض على السعر والكمية والتسليم، وأكد الطلبية في التطبيق.
• شركات موثقة بأوراقها، وإبلاغ وحظر لأي محتوى أو حساب مخالف.
• تنبيهات بالطلبات والعروض والأسعار التي تهمك.
```
**Description (en):**
```
FeedTech is the marketplace for animal-feed raw materials in Egypt, for feed mills, farms, traders and importers.
• Today's prices for every material: yellow corn, soybean meal, wheat, bran, oils and more, with the daily average.
• Publish a sale ad, or post a buy request and receive sellers' offers.
• Negotiate price, quantity and delivery, and confirm the order in the app.
• Verified businesses, and report and block for any content or account that breaks the rules.
• Alerts for the requests, offers and prices you follow.
```
**Keywords (ar):** `أعلاف,ذرة,صويا,كسب,ردة,قمح,خامات,مصانع,دواجن,تجار` · **(en):** `feed,corn,soybean,meal,wheat,bran,poultry,b2b,egypt,traders`

**Age rating** (App Store Connect questionnaire): no violence, sexual content, profanity, gambling, alcohol, drugs or
medical content; *user-generated content / messaging*: **yes** (businesses publish ads and exchange offers; moderated);
unrestricted web access: no. Apple computes the rating from these answers.

**Screenshots** (6.9-inch iPhone, 1320 × 2868, 3 to 10, Arabic captions): 1. Home, today's prices ·
2. Market with filters · 3. An ad · 4. A buy request with "أرسل عرضك" · 5. A negotiation · 6. The account with the
verified badge. Take them from the demo account on the iOS Simulator (iPhone 16 Pro Max) of the TestFlight build, so no
price or payment screen appears. `docs/screenshots/` has Android/web versions for reference only.

## App Privacy answers (App Store Connect → App Privacy)

Tracking: **No**. For each type below: *linked to the user*, *not used for tracking*, purpose **App Functionality**
(and nothing else), matching PrivacyInfo.xcprivacy.

| Data type | What it is in FeedTech |
|---|---|
| Contact Info → Name | Person's and company's name |
| Contact Info → Phone Number | The login and contact number |
| Contact Info → Email Address | Only with Sign in with Apple (Apple's relay email) |
| Contact Info → Physical Address | Business city and governorate |
| User Content → Photos or Videos | Product photos, logo, verification papers |
| User Content → Other User Content | Ads, requests, offers, negotiation messages, reports |
| Purchases → Purchase History | Activation status and dates (arranged outside the app) |
| Identifiers → User ID | Account id |
| Identifiers → Device ID | Push notification token |
| Other Data → Other Data Types | Tax card and commercial register numbers |
| Diagnostics → Crash Data | Crashlytics; **not linked** to the user |

## If Apple asks for In-App Purchase (not built)

1. An auto-renewable subscription in App Store Connect ("FeedTech membership", monthly, the price tier nearest
   1,800 EGP; enrol in the Small Business Program for a 15% commission).
2. The `in_app_purchase` plugin; on iOS the activation popup and card offer the purchase (TC-UNIT-111 must then allow
   it in those files).
3. A server checks each purchase with the App Store Server API and App Store Server Notifications v2, then sets
   `accounts/{uid}` to active with `expiresAt` (as staff do now). On the free plan that server is the Netlify backend
   (`backend/`), which is not live yet.
4. Staff activation stays for web and Android; an account paid through Apple shows "via App Store" in the dashboard.
5. Restore purchases button, and the subscription terms and links on the purchase screen (guideline 3.1.2).

## Build and upload

**Codemagic (no Mac needed).** codemagic.yaml, workflow `ios-testflight`:
1. Sign up at codemagic.io with GitHub and add this repository (free tier: 500 macOS minutes a month).
2. Teams → Integrations → Developer Portal: add an App Store Connect API key (App Store Connect → Users and Access →
   Integrations → Keys, role App Manager) and name it **FeedTech ASC**.
3. **First** turn on Push Notifications (and Sign in with Apple) for the App ID `com.feedtech.app` at
   developer.apple.com ([NOTIFICATIONS.md](NOTIFICATIONS.md), "After the Apple Developer account"): a profile carries only
   what the App ID had when it was made. Then Code signing identities: let Codemagic create an Apple Distribution certificate and an App Store profile for
   `com.feedtech.app`.
4. App Store Connect → My Apps → + New App (bundle id `com.feedtech.app`, Arabic, SKU `feedtech-ios`).
5. Firebase console → Project settings → Cloud Messaging → your Apple app: upload the APNs key (.p8), with its Key ID
   and Team ID.
6. Start the workflow. It runs the analyzer and tests, builds with `--obfuscate`, and uploads to TestFlight.

**On a Mac** (Xcode 26):
```
flutter pub get && cd ios && pod install && cd ..
flutter build ipa --release --dart-define=ENV=prod --obfuscate --split-debug-info=build/symbols
```
Then open `build/ios/archive/Runner.xcarchive` in Xcode → Distribute App → App Store Connect. In Xcode, Signing &
Capabilities: your team; optionally **+ App Attest** (stronger App Check than DeviceCheck).

**Before each upload:** raise `version:` in pubspec.yaml (1.0.0+1 → 1.0.0+2 for a new build, 1.0.1+3 for a new
version); Codemagic sets the build number itself.

## TestFlight checklist

1. The build appears in TestFlight (10 to 30 minutes after upload); answer the encryption question if asked (none).
2. Internal testing: add yourself; install TestFlight on an iPhone.
3. Sign in with the reviewer account: الرئيسية, السوق, an ad's ⋯ menu (report, block), طلباتي, حسابي.
4. Make a new account with your own spare number: home and البورصة open; السوق and طلباتي show a lock and the popup
   "السوق متاح للحسابات المفعّلة" **with no price, no plan and no InstaPay**, and "اطلب التفعيل على واتساب" opens a
   chat with customer service. Activate it from the dashboard: the market opens without restarting the app.
5. Report an ad; check it reaches the dashboard's Reports page; hide it; check it disappears for others.
6. Block a business, see its ads disappear, unblock it from حسابي → الإعدادات → النشاطات المحظورة.
7. حسابي → التنبيهات → "فعّل التنبيهات" → Allow → "جرّب التنبيه", close the app: it arrives within about a minute. Then an
   order from another account, and tap it.
8. Share an order PDF and an Excel report (also on an iPad if you have one).
9. Delete the test account you made in step 4.
10. App Store Connect: listing, screenshots, App Privacy, age rating, App Review information; submit.

## Your steps, in order

1. Create the mailbox **support@feedtech.app** (or change `AppEnv.supportEmail` and the two legal pages to an address you have).
2. Apple Developer Program membership (organisation, with a D-U-N-S number, so the seller name is the company).
3. App Store Connect: the app record, listing, privacy answers, age rating (above).
4. Codemagic or a Mac (above); APNs key in Firebase.
5. The reviewer account (above), on submission day too.
6. TestFlight checklist; then submit.
7. After approval: check the dashboard's Reports page every day.

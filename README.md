<div align="center">

<img src="assets/icon/app_icon.png" alt="FeedTech logo" width="112">

# FeedTech · فيد تك

**The Egyptian marketplace for animal-feed raw materials: today's prices, offers and orders in one Arabic app.**

<p dir="rtl">سوق خامات الأعلاف في مكان واحد: أسعار اليوم، والعروض، والطلبيات.</p>

[Live app](https://feedtech-prod.web.app) · [Screenshots](#screenshots) · [Getting started](#getting-started) · [Deployment](#deployment)

</div>

---

## Contents

[Overview](#overview) · [Screenshots](#screenshots) · [Features](#features) · [Tech stack](#tech-stack) ·
[Architecture](#architecture) · [Getting started](#getting-started) · [Testing](#testing) · [Deployment](#deployment) ·
[Project structure](#project-structure) · [Roadmap](#roadmap) · [Team and contact](#team-and-contact) · [License](#license)

## Overview

**The problem.** A feed factory buys corn, soybean meal, bran and oils every few days, and prices move daily. Finding
a good price means dozens of phone calls to traders and suppliers, with notes on paper and no way to compare. Sellers
have the same problem from the other side: they repeat today's price all day and miss buyers who never call.

**The solution.** FeedTech puts both sides in one market:

- A buyer writes **one request** and sees the sellers that fit it at once.
- A seller publishes **one ad**, which every buyer sees for 24 hours at today's price.
- They agree on price and quantity in the app, and exchange phone numbers once the seller confirms the order.
- Everybody sees the **average market price** of each product, with a 30-day chart.

Every account whose phone is proved gets the free part at once: home, the daily average prices (البورصة) and its own
account pages. The market and the requests open once FeedTech's team activates the account; the app asks for that on
WhatsApp and names no price, plan or way to pay on any platform.

The app is made for experienced traders who rarely use smartphones: large text and buttons, one question per screen,
and choosing instead of typing.

## Screenshots

Taken from the Android app and the admin dashboard, running on local Firebase emulators with demo data. Every company,
name and phone number in them is invented.

| Sign in | Sign up | Home: today's prices |
|:---:|:---:|:---:|
| <img src="docs/screenshots/01-login.png" width="250" alt="Sign in with phone number and password"> | <img src="docs/screenshots/02-sign-up.png" width="250" alt="Sign-up step: factory, trader or supplier"> | <img src="docs/screenshots/03-home-prices.png" width="250" alt="Home page with today's price and its 30-day chart"> |
| Phone number and password | Factory, trader or supplier | Today's average and its 30-day chart |

| Home: products and banners | Home: latest ads and services | Price analysis |
|:---:|:---:|:---:|
| <img src="docs/screenshots/04-home-banners.png" width="250" alt="Most traded products and the banner carousel"> | <img src="docs/screenshots/05-home-latest-ads-services.png" width="250" alt="Latest ads and services"> | <img src="docs/screenshots/06-price-analysis.png" width="250" alt="Price analysis of one product"> |
| The five most traded products | The newest ads, then the services | Lowest, highest and average by origin |

| Market | Filters | Ad details |
|:---:|:---:|:---:|
| <img src="docs/screenshots/07-market.png" width="250" alt="Market with search and sorting"> | <img src="docs/screenshots/08-market-filters.png" width="250" alt="Market filters"> | <img src="docs/screenshots/09-ad-details.png" width="250" alt="Ad details with the verified seller"> |
| Cheapest, nearest or newest first | Place, delivery, price, quantity, origin | Specifications, terms and the seller |

| Request goods (اطلب بضاعة) | One question per screen | Review and publish |
|:---:|:---:|:---:|
| <img src="docs/screenshots/10-request-product.png" width="250" alt="Request form: choose the product"> | <img src="docs/screenshots/11-request-quantity.png" width="250" alt="Request form: quantity"> | <img src="docs/screenshots/12-request-review.png" width="250" alt="Request form: review"> |
| Choose from 20 products | Large − and + buttons | Publish, or only see matching sellers |

| Offer goods (اعرض بضاعتك) | Review the ad | My ads (إعلاناتي) |
|:---:|:---:|:---:|
| <img src="docs/screenshots/13-sell-price.png" width="250" alt="Ad form: price with today's average"> | <img src="docs/screenshots/14-sell-review.png" width="250" alt="Ad form: review with photos"> | <img src="docs/screenshots/15-my-ads.png" width="250" alt="The seller's own ads"> |
| Today's average next to the price | Up to 4 photos | Time left, new price, renewal |

| Negotiation | Order details | My requests (طلباتي) |
|:---:|:---:|:---:|
| <img src="docs/screenshots/16-negotiation.png" width="250" alt="Negotiation with the last price"> | <img src="docs/screenshots/17-order-details.png" width="250" alt="Order with call and WhatsApp buttons"> | <img src="docs/screenshots/18-my-requests.png" width="250" alt="Requests, negotiations and orders"> |
| Accept, suggest another price or refuse | Call and WhatsApp, once the order is confirmed | What waits for an answer |

| Notifications | Profile | Verification |
|:---:|:---:|:---:|
| <img src="docs/screenshots/19-notifications.png" width="250" alt="Notifications list"> | <img src="docs/screenshots/20-profile.png" width="250" alt="Profile of a verified supplier"> | <img src="docs/screenshots/21-verification.png" width="250" alt="Uploading the verification papers"> |
| Offers, prices, requests and orders | Company page with the "موثّق" badge | Commercial register and tax card \* |

**Admin dashboard**

| Analytics |
|:---:|
| <img src="docs/screenshots/22-dashboard-overview.png" width="780" alt="Dashboard overview with numbers and charts"> |

| A verification request \* |
|:---:|
| <img src="docs/screenshots/23-dashboard-verification.png" width="780" alt="Reviewing the papers of a business"> |

\* Built, but switched off in the live app while it runs on Firebase's free plan ([Roadmap](#roadmap)). Staff give the
badge from a business's page instead.

## Features

**For buyers**
- Request goods in short steps: product, origin, quantity, specifications, delivery, target price, day, place and
  payment. Unfinished forms are kept.
- Matching sellers right after the request, or the closest ones with what differs.
- A market with search, three ways to sort, filters, and saved searches that report new ads.
- Ask for the price of an ad whose price is hidden. Only that buyer sees the answer.

**For sellers**
- Publish an ad in short steps with specifications, minimum order, delivery, payment methods and photos.
- Today's market average next to the price field, and the choice to hide the price.
- Ads stay in the market for 24 hours, so prices are always fresh. One tap renews an ad or updates its price.
- Buyers' requests for the products they sell, to answer with an offer.

**Market prices and analytics**
- The daily average price of 20 products, with the change since the previous day: free for every account, and never a
  single company's price. Activated accounts' apps save each day's average from the live ads.
- A 30-day chart for each product.

**Access**
- Locked tabs and screens (the market, طلباتي, ads, requests, negotiations, orders, other companies' pages) carry a
  lock and open the popup "السوق متاح للحسابات المفعّلة", with a WhatsApp button to customer service. The security
  rules refuse the same reads and writes.
- Activation in the dashboard opens the market in the open app at once, with no restart. A home banner (made in code:
  `tool/banner-ads`) shows only until then.

**Offers and orders**
- Negotiation in clear turns: offer, new price, accept, refuse. Every step is kept.
- An accepted offer becomes an order: new, confirmed, delivered or cancelled.
- Phone numbers appear only after the seller confirms, with a call button and a WhatsApp button that opens the chat
  with a ready message.

**Notifications**
- New requests, offers, prices and orders, ads about to expire, new ads for a saved search, and account news.
- Each one opens what it is about. Each of the seven topics can be switched off for the phone's notification list.

**Profile and verification**
- A public company page with logo, description, products and photos.
- The "موثّق" (verified) badge on the profile, ads and offers, given by staff.
- Deleting the account, with its data, from inside the app.

**Admin dashboard** (a separate web app for staff, [docs/ADMIN.md](docs/ADMIN.md))
- Accounts and market activity for any period, with charts and an export for Excel.
- Verifying and suspending businesses, two staff roles, and an activity log that nobody can change.

**Arabic and accessibility**
- Arabic and right-to-left everywhere, with search that ignores spelling variants (أ/ا، ة/ه، ى/ي).
- Text never below 18 px, buttons 60 px high, and the phone's own text size up to 1.5×.
- Numbers are accepted in both Arabic and Western digits. A strip says when the phone is offline.
- Colours, sizes and the reasons behind them: [DESIGN.md](DESIGN.md).

## Tech stack

| Part | Built with |
|---|---|
| App | [Flutter](https://flutter.dev) 3.24 and Dart 3.5, for Android 6+, iOS and the web |
| Admin dashboard | Flutter web, its own entry point and website |
| Database | Cloud Firestore, protected by [security rules](firestore.rules) |
| Sign-in | Firebase Authentication (phone number and password; the phone is proved by a WhatsApp code, through [backend/](backend/README.md)) |
| Websites | Firebase Hosting, one site for the app and one for the dashboard |
| Crash reports, app integrity | Firebase Crashlytics, Firebase App Check |
| Server code, files | Cloud Functions (Node.js 22), Cloud Storage and Cloud Messaging: ready, they need Firebase's Blaze plan |
| Tests | `flutter_test`, `integration_test`, Firebase Emulator Suite, Node's test runner |

## Architecture

```mermaid
flowchart LR
  subgraph Clients
    A["App<br/>Android, iOS, web"]
    D["Admin dashboard<br/>web"]
  end
  subgraph Firebase
    AU[Authentication]
    R{{Security rules}}
    F[(Cloud Firestore)]
    H[Hosting]
    C["Cloud Functions, Storage, Messaging<br/>(Blaze plan)"]
  end
  A --> AU
  D --> AU
  A --> R
  D --> R
  R --> F
  F -.-> C
  H --> A
  H --> D
```

Each feature in `lib/features/` has three layers:

| Layer | Holds | May use |
|---|---|---|
| `domain/` | Entities, rules, use cases and repository interfaces. Pure Dart, unit-tested | Other `domain/` code |
| `data/` | The Firebase implementations of those interfaces | `domain/`, Firebase |
| `presentation/` | Screens and their state | `domain/`, through `deps` in `lib/app/di.dart` |

- **Screens never talk to Firebase.** They call use cases and repositories, so tests replace them with fakes.
- **The rules are the server.** The free plan has no server code, so `firestore.rules` check every write: who may make
  it, its fields and limits, and that a notification matches the change it reports.
- **Feature flags** (`lib/core/env/feature_flags.dart`) switch off what the free plan cannot run.

More in [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md): the data model, how requests are matched with ads, and the banners.

## Getting started

### 1. Requirements

| | Needed for |
|---|---|
| [Flutter](https://docs.flutter.dev/release/archive) **3.24** (some packages are pinned to it) | Everything |
| [Android Studio](https://developer.android.com/studio) with Android SDK 36, and JDK 17 | Android |
| A Mac with Xcode and CocoaPods | iOS |
| [Node.js](https://nodejs.org) 22 and the Firebase CLI: `npm install -g firebase-tools` | Emulators, demo data, deploying |
| [JDK 21](https://adoptium.net) or newer | Firebase emulators |

`flutter doctor` shows what is missing.

### 2. Clone

```
git clone https://github.com/hassanxadel/feed_tech.git
cd feed_tech
flutter pub get
```

### 3. Run the app

Connected to the live **production** project, with real users' data:

```
flutter run
```

```
flutter run -d chrome
```

To try things out without touching real data, use the local emulators (next step).

### 4. Run it on the local Firebase emulators

Nothing online is read or changed. Start the emulators (with JDK 21 in `JAVA_HOME`):

```
cd functions
npm install
cd ..
firebase emulators:start --only auth,firestore,storage,functions --project feedtech-prod
```

In a second terminal, fill them with demo data:

```
cd tool
npm install
node seed.mjs --emulator
cd ..
```

Then start the app in an Android emulator or in Chrome:

```
flutter run --dart-define=EMULATOR=true
```

```
flutter run -d chrome --dart-define=EMULATOR=true
```

Test accounts, full of demo data:

| | Phone | PIN |
|---|---|---|
| Buyer (a factory) | `01000000001` | `123456` |
| Seller (a supplier, verified) | `01000000002` | `123456` |

### 5. Use your own Firebase project

The repository holds the connection files of the team's project: `lib/firebase_options.dart`, `google-services.json`
and `GoogleService-Info.plist`. They contain public identifiers that every installed app carries, not passwords; the
security rules protect the data.

To connect your own project:

1. Create it in the [Firebase console](https://console.firebase.google.com) with **Cloud Firestore** and the
   **Email/Password** sign-in method.
2. Write its connection files:
   ```
   dart pub global activate flutterfire_cli
   flutterfire configure --project=YOUR_PROJECT --out=lib/firebase_options.dart --platforms=android,ios,web --android-package-name=com.feedtech.app --ios-bundle-id=com.feedtech.app --android-out=android/app/google-services.json --ios-out=ios/Runner/GoogleService-Info.plist
   ```
3. Publish the rules and indexes:
   ```
   firebase deploy --only firestore:rules,firestore:indexes --project YOUR_PROJECT
   ```

**Never commit** service-account keys, `android/key.properties`, keystores (`.jks`), Apple keys (`.p8`, `.p12`) or
`.env` files. `.gitignore` lists them; keep them outside the project folder.

## Testing

| | Command | Checks |
|---|---|---|
| Code style | `flutter analyze` | Analyzer warnings |
| Unit and widget tests | `flutter test` | Rules, calculations, forms and screens |
| Security rules | `cd tool`, then `npm run test:rules` | Who may read and write what (the emulators of step 4 must be running) |
| Demo data for production | `cd tool`, then `npm run test:demo` | Loading it twice and removing it, on the emulators ([docs/PRODUCTION.md](docs/PRODUCTION.md), step 8) |
| Cloud Functions | `npm test --prefix functions` | Matching saved searches |
| Everything on a phone | The scripts below | Unit, widget and full workflow tests |

**One command for all app tests** on a connected Android phone, or on an Android emulator that it starts itself. It
starts and stops its own Firebase emulators, so no online data is touched:

Windows:

```
powershell -ExecutionPolicy Bypass -File test_automation\run_tests.ps1
```

Linux and macOS:

```
bash test_automation/run_tests.sh
```

The results are saved in **`test_results/<date>_<time>/`**. Start with `summary.log`. Next to it are the log of each test
type, the phone's own log, `junit.xml` for CI servers, and a screenshot of the phone for every failed test.

- Options, and a package that runs the tests without the project: [test_automation/README.md](test_automation/README.md)
- What each test does: [docs/TEST_CASES.md](docs/TEST_CASES.md)

## Deployment

| | |
|---|---|
| Firebase project | `feedtech-prod` |
| App | https://feedtech-prod.web.app |
| Admin dashboard | https://feedtech-prod-admin.web.app |

**Firebase Hosting, rules and indexes** (after `firebase login`):

```powershell
$id = "$((Get-Date).ToUniversalTime().ToString('yyyyMMddTHHmm'))-$(git rev-parse --short HEAD)"
flutter build web --release --pwa-strategy=none --dart-define=ENV=prod --dart-define=BUILD_ID=$id --dart-define=VAPID_KEY=<key>
Set-Content -NoNewline -Encoding ascii build/web/build-id.txt $id
flutter build web --release --pwa-strategy=none -t lib/admin/main.dart -o build/admin --dart-define=VAPID_KEY=<key>
firebase deploy --only hosting,firestore:rules,firestore:indexes --project feedtech-prod
```

Keep `--pwa-strategy=none`: Flutter's own service worker kept showing old versions after an update. `BUILD_ID` and
`build/web/build-id.txt` hold the same text: a web app left open (the home-screen app) asks for that file every 15
minutes and shows "نسخة جديدة متاحة" once the site serves a newer build. Without them nothing breaks; it just never
asks. `VAPID_KEY` is the public web push key (Firebase → Project settings → Cloud Messaging → Web Push certificates);
without it browsers get no notifications ([docs/NOTIFICATIONS.md](docs/NOTIFICATIONS.md)).

**Android.** Create an upload key and `android/key.properties` once ([docs/PRODUCTION.md](docs/PRODUCTION.md), part 6),
raise the version in `pubspec.yaml`, then build the file for Google Play:

```
flutter build appbundle --release
```

It is saved as `build/app/outputs/bundle/release/app-release.aab`. Without `key.properties` the build is signed
with the debug key: fine for testing, refused by Google Play.

**iOS** (on a Mac). Choose your team in Xcode once, as described in the same part, then:

```
flutter build ipa --release
```

**Cloud Functions and Storage** need the Blaze plan: `firebase deploy --only storage,functions --project feedtech-prod`.
What else to change then: [docs/PRODUCTION.md](docs/PRODUCTION.md), "Running on Spark".

## Project structure

```
feed_tech/
├── lib/
│   ├── main.dart                 the app's start: Firebase, crash reports, theme
│   ├── firebase_options*.dart    connection to the test and production projects
│   ├── app/                      wiring of the repositories, sign-in gate, bottom bar
│   ├── core/                     constants, environment, theme, utilities, shared widgets
│   ├── features/                 auth, catalog, deals, home, market, notifications, prices, profile, requests
│   │   └── <feature>/            domain/ · data/ · presentation/
│   └── admin/                    the staff dashboard (its own web build)
├── test/                         unit and widget tests
├── integration_test/             full workflows on a phone
├── test_automation/              the one-command test scripts for Windows, Linux and macOS
├── functions/                    Cloud Functions: notifications, reminders, staff accounts
├── tool/                         demo data, staff accounts, security-rules tests, icons
├── assets/ · web/                icon images · web page, banners, privacy policy and terms
├── android/ · ios/               platform projects
├── docs/                         architecture, production, admin dashboard, test cases, screenshots
├── firestore.rules               who may read and write what
├── firestore.indexes.json        database indexes
├── storage.rules                 access to uploaded papers
├── firebase.json · .firebaserc   Hosting sites, emulators, deploy targets
└── DESIGN.md                     colours, type, components and why
```

## Roadmap

- [ ] Publish on Google Play, then on the App Store
- [ ] Reset a forgotten PIN by SMS
- [ ] Two-step sign-in for staff
- [ ] With Firebase's Blaze plan (already built, switched off):
  - [ ] Notifications that reach the phone while the app is closed
  - [ ] Subscriptions in the dashboard
  - [ ] Managing staff accounts from the dashboard

## Team and contact

| Name | Role | Contact |
|---|---|---|
| _Your name_ | _Role_ | _E-mail or profile link_ |
| _Partner's name_ | _Role_ | _E-mail or profile link_ |

Questions and bug reports: [GitHub Issues](https://github.com/hassanxadel/feed_tech/issues).

## License

_To be decided. Add a `LICENSE` file and name it here. Until then, all rights are reserved by the authors._

Photos of the home banners: Unsplash License, sources in [web/banners/CREDITS.txt](web/banners/CREDITS.txt).

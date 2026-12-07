# فيد تك (FeedTech): Egyptian feed-materials marketplace

A Flutter app for **Android and iOS** (plus a web build for testing), in Arabic, right-to-left, where feed
factories, traders and suppliers trade 20 feed materials (yellow corn, soybean meal 44/46/47%, wheat, bran,
oils…). Built for older users who rarely use smartphones: simple Modern Standard Arabic, 18px+ text,
56–60px buttons, one question per screen, pickers and steppers instead of typing.

Test link (test data): https://feedtech-fabe2.web.app

Look and feel: an iOS-style app (Apple's Human Interface Guidelines) with white pages, green for actions,
gold for highlights and the Cairo font. Colours, type scale, components and the reasons behind them are in
[DESIGN.md](DESIGN.md). Going live (production Firebase, signing, store builds, store privacy forms):
[docs/PRODUCTION.md](docs/PRODUCTION.md).

## Test accounts (sign-in is phone + 6-digit PIN)
| Role | Phone | PIN | Company |
|------|-------|-----|---------|
| Buyer (factory) | 01000000001 | 123456 | مصنع النور للأعلاف |
| Seller (supplier) | 01000000002 | 123456 | الدلتا لكسب الصويا |

After `seed.mjs` each account opens with things to do. The buyer has offers to compare, a counter-offer,
an order to complete and a private price answered on a hidden-price ad. The seller has requests to quote,
a counter-offer, an order to confirm, a price request to answer, an ad expiring within hours (a reminder
arrives) and an expired ad to renew. The seller is verified ("موثّق"); the buyer is not.

## What the app does
- **Tab bar** (iOS style, 4 labelled tabs): الرئيسية · السوق · طلباتي (requests, offers, negotiations,
  orders, and the "إعلاناتي" tab) · حسابي. A badge counts what waits for a reply.
- **Home**, top to bottom: logo and "FeedTech" (right), notifications (left); the two main buttons
  (اطلب بضاعة / اعرض بضاعتك); a one-line "بانتظار ردك" strip when something waits; **أسعار اليوم** like a
  stock market (a 30-day chart with a product selector, then the five most-traded products with
  sparkline, today's average and the change in EGP and %); "عرض الكل" opens the **price analysis page**
  (every product: 30-day chart, today's average, lowest, highest, average by origin); a **banner carousel**;
  the 3 **latest ads**; **خدماتنا**.
- **Products**: 20 products stored in `materials`; the grade is part of the product ("كسب صويا 46%").
  Each product has its own origin/type options (e.g. ذرة صفراء: أرجنتيني، برازيلي، أوكراني، أمريكي).
- **Request goods** (up to 10 short steps, draft saved on every tap): product cards → origin (or "إظهار الكل")
  → quantity → free-text specifications → packaging and delivery (صب أرضه / معبأ أرضه / معبأ واصل) → target
  price → day → place → payment → review. Matching sellers are shown right away.
- **Show your goods** (up to 9 steps): product → actual origin → specs → quantity → minimum order → price
  (or "إخفاء السعر", after a short note on why a visible price works better) → packaging and payment →
  place → review with photos. Steps with a single option (e.g. a product with one origin) are skipped.
- **Ads last 24 hours** from their last publish or price update, then leave the market. They stay in
  "إعلاناتي" marked "منتهي" with one-tap "تجديد"; updating the price also renews. Sellers get a reminder
  4 hours before expiry. Every price is kept in `priceHistory`; the charts use the daily averages.
- **Hidden prices**: the ad shows "السعر عند الطلب" and "اطلب السعر". The seller is notified and answers
  with a price only that buyer sees (`priceRequests`); the buyer can then make an offer as usual.
  Hidden prices are left out of all averages and sort after priced ads.
- **Market**: product picker, two big sort buttons (الأقل سعراً / الأقرب لي: same city, then same
  governorate), and a filter sheet (max price, governorate, minimum quantity, packaging) with
  "تطبيق" and "مسح الكل"; the filter button shows how many filters are on.
- **Places**: two-level searchable picker, all 27 governorates and their cities and industrial areas
  (`lib/core/constants/egypt_places.dart`). Typing a city finds it in any governorate.
- **Sign-up**: phone + PIN, then name → who you are (صاحب مصنع / تاجر / مورد) → business name → place →
  optional profile photo or logo (camera or gallery, cropped to a circle, compressed) → optional tax card
  and commercial register for the "موثّق" badge. The photo shows on the profile and on the user's ads.
- **Negotiation and orders**: every offer/counter/accept/decline is a new step; after agreement the buyer
  completes the order; each side's phone appears only after the seller confirms, with two equal buttons,
  اتصال and واتساب (`lib/core/widgets/contact_card.dart`, the only place a phone is shown). WhatsApp opens the
  chat with a ready message naming the product, quantity and order number; without the WhatsApp app it opens
  wa.me in the browser. Numbers go through one formatter (`lib/core/utils/phone.dart`, unit-tested).
- **Notifications**: stored in Firestore; phone push (needs the Blaze plan, see below). Push tokens are kept
  in `users/{uid}/private/push`, readable only by their owner.
- **Account**: privacy policy and terms (`web/privacy.html`, `web/terms.html`) open from sign-up and حسابي;
  حسابي → حذف الحساب deletes the account and its data after the PIN is typed again.

### Smart matching (`lib/features/market/domain/market_rules.dart`, tested in `test/unit/market_rules_test.dart`)
A live ad fully matches when: same product; the wanted origin (any, with "إظهار الكل"); the wanted
packaging/delivery; enough quantity; the buyer reaches the minimum order; delivery by the requested day;
price at most 10% above the budget. Ranking: 100 points, −4 per % above budget, +1 per % below it (up
to +10), −5 for a hidden price, −10 if the seller does not take the buyer's payment, +5 same city or +3
same governorate. With no full match, the 5 closest ads are shown with what differs.

## Code layout (`lib/`)
```
main.dart, firebase_options.dart (test project), firebase_options_prod.dart (production, see docs/PRODUCTION.md)
app/           di.dart (the one place that wires repositories: `deps`), auth_gate, main_shell (bottom bar)
core/          constants/ (payments, packaging, business types, egypt_places), env/ (test/production switch,
               connectivity, crash reports), theme/, utils/ (numbers, Arabic digits and search, dates,
               validators), data/ (drafts), widgets/ (iOS components, motion, skeletons, pickers, feedback)
features/<f>/  auth, catalog, deals, home, market, notifications, prices, profile, requests — each with
               domain/ (entities, rules, repository interfaces, use cases: pure Dart, unit-tested),
               data/ (Firebase implementations) and presentation/ (screens)
admin/         the staff dashboard (its own web build)
```
Screens never import Firebase: they call use cases or repositories through `deps`. `domain/` never imports
from `data/` or `presentation/`.

## Data model (Firestore)
`materials` (name, icon, order, origins) · `prices/{materialId}` ({days: {"2026-11-30": 24200}}) ·
`banners` (image, title?, sub?, button?, link, order, active, start?, end?) · `users/{uid}` (`kind`, `role`,
`area` (city) + `gov`, `logo`; `verified` and `suspended` set by staff only; `private/contact` phone) ·
`moderation/{uid}` (verification status, reasons; only that business and staff read it) · `admins/{uid}`,
`activity`, `subscriptions`, `settings/app` (the admin dashboard, staff only) · `photos` · `ads` (origin, free-text specs,
packaging, hidePrice, price, publishedAt, expiresAt, sellerLogo, area + gov) · `priceHistory` ·
`priceRequests/{adId}_{buyerId}` · `requests` (origin or null = any, packaging) · `negotiations` (+ `steps`) ·
`orders` (+ `contacts`) · `notifications`.
Security: `firestore.rules`. Notably: an ad cannot be set to last more than ~24 hours; a hidden price is
never stored in the ad; only the two sides read a price request; only staff edit banners. Rules tests:
`cd tool && npm run test:rules` (on the emulators).

## Commands
```
flutter analyze && flutter test
flutter run --flavor dev                                  # Android phone, test data
flutter build web --release --pwa-strategy=none           # the test link
firebase deploy --only hosting,firestore:rules,firestore:indexes --project feedtech-fabe2
```
`--pwa-strategy=none` matters: Flutter's own service worker delayed start-up and kept serving old builds.
Store builds use the production project: `flutter build appbundle --flavor prod --release` and, on a Mac,
`flutter build ipa --release --dart-define=ENV=prod` (see docs/PRODUCTION.md).

**Test locally without touching live data** (needs JDK 21 for the Firestore emulator):
```
firebase emulators:start --only auth,firestore,storage,functions --project feedtech-fabe2
cd tool && node seed.mjs --emulator
flutter build web --release --pwa-strategy=none --dart-define=EMULATOR=true -o <absolute path>/build/web_emu
```
Then serve `build/web_emu` (e.g. `python -m http.server 8094 --directory build/web_emu`) and sign in with
the test accounts. The emulator build never talks to the live database and keeps no saved sign-in (a reload
signs you out). Never deploy `build/web_emu`. The admin dashboard's emulator build: docs/ADMIN.md.

**Seed / refresh the demo data** (both test accounts must exist on the live project):
```
cd tool && npm install && node seed.mjs
```
It replaces only the demo data (the `seller_`/`buyer_` companies, the two test accounts, and everything
between them), writes the catalogue, banners, 30 days of prices and ads published "now", and moves real
users' data to the new product ids. Demo ads expire 24 hours later, so run it again before a demo.
It opens a temporary rule for its own anonymous sign-in and always restores `firestore.rules`.

## Banners
Home banners are documents in `banners`. Ours are a photo with a headline and a button; a paid banner can
be a single finished image (leave `title` empty). `link` is `app:prices`, `app:request`, `app:sell`,
`app:market` or an `https://` page; `start`/`end` (timestamps) limit the dates; `order` sets the order.
Staff can add them from the Firebase console. Our photos are in `web/banners/` (Unsplash
License, sources in `web/banners/CREDITS.txt`).

## Admin dashboard (verification, subscribers, numbers)
A separate web app for the owner and the head manager: https://feedtech-admin-test.web.app (code in
`lib/admin/`). Accounts, roles, setup and deploy: **docs/ADMIN.md**. App users cannot open it or read its data.

## Free-plan limits and how to lift them (Blaze plan)
- **Sign-in**: phone + PIN without SMS (Firebase SMS needs Blaze).
- **Photos** (products, profile photos): stored compressed in Firestore because Firebase Storage needs Blaze
  for new projects. Move them to Storage after upgrading.
- **Verification papers** go to Cloud Storage (private), so uploading them needs Blaze; on Spark the app says
  so and sign-up still works. Steps in docs/ADMIN.md.
- **Staff accounts from the dashboard** (add, disable, temporary password) are Cloud Functions; until Blaze,
  `tool/admins.mjs` does the same (docs/ADMIN.md).
- **Expiry reminders** are created when the seller opens the app; a scheduled Cloud Function would also
  reach sellers who do not open it.
- **Daily averages** are saved by the app when it computes them; a scheduled Cloud Function would be stricter.
- **Phone push**: `functions/index.js` sends a push for each notification
  (`cd functions && npm install && cd .. && firebase deploy --only functions --project feedtech-fabe2`).

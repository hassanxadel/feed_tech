# Architecture details

The layers and the big picture are in the [README](../README.md#architecture). This page holds what a developer needs next.

## Data model (Firestore)

| Collection | One document is | Notes |
|---|---|---|
| `materials` | a product of the catalogue | Name, icon, order, and its own origins or types. The grade is part of the product ("كسب صويا 46%") |
| `prices/{materialId}` | a product's daily averages | `{days: {"2026-11-30": 24200}}`, saved by the app when it computes today's average |
| `priceHistory` | one price a seller set | |
| `banners` | a home banner | See below |
| `users/{uid}` | a business's public profile | `verified` and `suspended` are set by staff only. `private/contact` holds the phone, `private/push` the devices and switched-off topics, `searches` the saved searches |
| `moderation/{uid}` | a business's review | Status and reasons; only that business and staff read it |
| `photos` | a photo, compressed | In Firestore, because Cloud Storage needs the Blaze plan |
| `ads` | an offer in the market | Origin, free-text specifications, packaging, price, `publishedAt`, `expiresAt` |
| `priceRequests/{adId}_{buyerId}` | a question about a hidden price | Only the two sides read it |
| `requests` | a buyer's request | No origin or packaging means any |
| `negotiations` | a deal being discussed | Every offer, answer and refusal is a document in `steps` |
| `orders` | an accepted deal | `contacts` holds the phone numbers, readable after the seller confirms |
| `notifications` | one message to one business | `pushedAt`: sent to the reader's devices, written by the sender only. See [NOTIFICATIONS.md](NOTIFICATIONS.md) |
| `accounts/{uid}` | whether a business may use the app | Set by staff; until it is `active` (and not past `expiresAt`) the rules allow no market data. See [ADMIN.md](ADMIN.md) |
| `config/subscription` | the monthly plan: price, features, InstaPay link and handle, support number | Read by every signed-in user; written by the owner. See [ADMIN.md](ADMIN.md) |
| `otpCodes`, `otpSends`, `otpIps`, `otpTokens`, `reminders` | WhatsApp codes (hashed), send limits, confirmation tokens, reminders already sent | Only the backend ([backend/](../backend/README.md)); no app access |
| `config/app` | app-wide switches | `notifications`: who writes and pushes them, `appsScript` (or the older `app`, Spark), `functions` (Blaze) or `off`; `supportPhone`, `supportEmail` |
| `admins`, `activity`, `subscriptions`, `settings` | the dashboard's data | Staff only, see [ADMIN.md](ADMIN.md) |

`firestore.rules` guard all of it. For example, an ad cannot be made to last longer than about 24 hours, a hidden price is
never stored in the ad, and only staff edit banners. Their tests are in `tool/rules.test.mjs`.

## Matching a request with ads

`lib/features/market/domain/market_rules.dart`, tested in `test/unit/market_rules_test.dart`.

A live ad **fits** when it has the same product, the wanted origin and packaging (or any), enough quantity, a minimum
order the buyer reaches, delivery by the requested day, and a price at most 10% above the budget.

The ads that fit are sorted by points. Each starts at 100:

| | Points |
|---|---|
| Each % above the budget | −4 |
| Each % below the budget | +1, up to +10 |
| Hidden price | −5 |
| The seller does not take the buyer's payment method | −10 |
| Same city / same governorate | +5 / +3 |

When no ad fits, the 5 closest are shown with what differs.

## Ads and prices

- An ad leaves the market 24 hours after it was published, renewed or given a new price. It stays in "إعلاناتي" as
  "منتهي", with a button to renew it. The seller is reminded 4 hours before.
- Today's average counts the live ads that show a price. Ads with a hidden price are left out, and come after the others
  when sorting by price.

## Notifications

On the free plan there is no server to write them. The phone that makes a change writes the other side's notification
in the same batch, with figures only. The rules compare those figures with the change, and the reader's phone turns them
into words (`notification_text.dart`). Reminders are written by each phone for itself (`lib/app/self_reminders.dart`).

With Cloud Functions, `functions/notify.js` writes all of them and `functions/index.js` pushes them to the phones.

## Home banners

Documents in `banners`, added by staff in the Firebase console, so a new banner needs no app update:

| Field | |
|---|---|
| `image` | The photo. Ours are in `web/banners/` |
| `title`, `sub`, `button` | Text on the banner. A finished picture leaves `title` empty |
| `link` | `app:prices`, `app:request`, `app:sell`, `app:market`, or an `https://` page |
| `order`, `active`, `start`, `end` | The order, on or off, and the dates between which it shows |

## Demo data

`tool/seed.mjs` writes the catalogue, banners, 30 days of prices, fresh ads, and requests, negotiations and orders for
the two test accounts.

| Command, in `tool/` | Writes to |
|---|---|
| `node seed.mjs --emulator` | The local emulators. Also creates the test accounts and two dashboard accounts |
| `node seed.mjs` | Production: the catalogue, the banners and `config/app`, never demo data ([PRODUCTION.md](PRODUCTION.md)) |
| `node seed-demo-prod.mjs` | Production, until the launch: 10 invented businesses to show the app with. `node cleanup-demo-data.mjs --apply` removes them (without `--apply` it only lists them) ([PRODUCTION.md](PRODUCTION.md), step 8) |

It replaces only demo data and keeps real users' data. To write online it opens a temporary rule for its own sign-in, and
always puts `firestore.rules` back.

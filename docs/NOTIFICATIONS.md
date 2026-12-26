# Notifications

Every notification is a document in `notifications`, and always shows in the app's list (the bell). A push also puts it
on the phone's or the browser's own list, with sound, while the app is closed.

## How it works

1. **Written.** The phone that makes a change (an offer, an answer, an order…) writes the other side's notification in
   the same step, and `firestore.rules` checks it. Reminders (a new request for what you sell, a saved search, an ad
   about to end) are written by each business's own app, while it runs.
2. **Sent.** One sender reads the new documents, marks each `pushedAt`, and sends it to the reader's devices through
   Firebase Cloud Messaging (FCM, free on every plan). A document is marked before it is sent, by one sender only, so
   nothing arrives twice.
3. **Shown and tapped.** The tap opens the order, negotiation, request or ad it is about.

| Part | Where |
|---|---|
| The device: permission, token, taps | `lib/features/notifications/data/push_service.dart`; web: `web/firebase-messaging-sw.js` |
| The settings screen (حسابي → التنبيهات): the real state on this device, "فعّل التنبيهات", "جرّب التنبيه", a switch per kind | `lib/features/notifications/presentation/notifications_screen.dart` |
| The devices of a business | `users/{uid}/private/push`: `tokens` (the 10 added last are used), `muted` (the kinds switched off); only its owner writes it |
| The text, and the iPhone, Android and web fields | `functions/push-payload.js`, the same file for both senders |
| Sender on Spark | `tool/apps-script/push-sender.gs`, in the same Apps Script as the sign-up codes |
| Sender on Blaze | the Cloud Function `pushNotification` (`functions/index.js`) |

**Permission** is asked for only when someone taps "فعّل التنبيهات", never when the app opens. A token is saved then,
replaced when Firebase renews it, and removed at sign-out, at account deletion, and when Firebase says the app is gone
from that device.

**The lock screen** shows what happened, the other company and the product: "طلبية جديدة · مصنع النور: كسب صويا 44%". No
price, quantity, reason or phone number, and anything that looks like a phone number is cut from the text.

**While the app is open** its own banner slides down at once (with a sound on the web), so the system one is not shown
on top of it. Opening the app clears its notifications from the phone's list.

## Who sends: one switch

Firestore → `config/app` → `notifications`:

| Value | Who writes the documents | Who sends them |
|---|---|---|
| `appsScript` (or the older `app`, or nothing) | the phones | the Apps Script. **Now, on Spark** |
| `functions` | the Cloud Functions | the Cloud Function. For Blaze |
| `off` | the phones | nobody: the in-app list only |

Both senders read the switch, so only one ever sends, and every installed app follows it at once. The live project says
`app`. **Leave it** until every installed app is from 26 Dec 2026 or later: older builds stop writing notifications when
it is any other word, `appsScript` included.

**Moving to Blaze:** `npm install` in `functions/`, `firebase deploy --only functions --project feedtech-prod`, then set
the switch to `functions`. The script goes on with the sign-up codes and sends no more pushes. Going back: set it to
`app`.

## The Apps Script (Spark)

It is the project "FeedTech OTP" of [MANUAL_OTP.md](MANUAL_OTP.md), with the same service account and the same
1-minute trigger: codes first, then pushes. It needs three files:

| File in Apps Script | Paste |
|---|---|
| `Code.gs` | `tool/apps-script/otp-mailer.gs` |
| `push-sender.gs` | `tool/apps-script/push-sender.gs` |
| `push-payload.gs` | `functions/push-payload.js` |

**To install or update** (script.google.com, signed in as feedtech2027@gmail.com):

1. Open the project **FeedTech OTP** → `Code.gs` → select everything (Ctrl+A) → paste the new `otp-mailer.gs` → Save.
2. Files → **+** → **Script** → name it `push-sender` → replace what is there with `push-sender.gs` → Save.
3. Files → **+** → **Script** → name it `push-payload` → replace what is there with `push-payload.js` → Save.
4. Choose `setUp` in the function list → **Run**. If Google asks: Review permissions → the FeedTech account → Advanced →
   Go to FeedTech OTP → Allow. It makes the trigger again (one only) and runs once.
5. **Triggers** (clock icon): one line, `run`, every minute. **Executions**: the new runs say Completed.
6. Test: in the app, حسابي → التنبيهات → "فعّل التنبيهات" → "جرّب التنبيه", and close the app. It arrives within about a
   minute.

The first run starts from now: nothing old is sent. After a stop longer than an hour, only the last hour is sent; the
rest stays in the app's list. It keeps its place and the day's count in two script properties it makes itself, `PUSH_FROM`
and `PUSH_SENT`.

### Limits and capacity (free plans)

| Limit | Per day | Used |
|---|---|---|
| Apps Script triggers (Gmail account) | 90 minutes | about 1 to 2 seconds a run, 1,440 runs: 25 to 50 minutes |
| Apps Script web calls | 20,000 | 2 a run with nothing new (about 2,900), 2 more in a busy minute, and 1 per device |
| Firestore reads (Spark, shared with the app) | 50,000 | about 3 per notification |
| Firestore writes | 20,000 | 1 per notification |
| FCM | no daily limit | |

The script stops at **12,000 pushes a day** (`PUSH_PER_DAY`), so the sign-up codes always have their web calls;
Firestore's own limits usually come first. A notification waits up to a minute, plus a few
seconds. A burst sends one person at most 5 per 100 new notifications; the rest are in the list. An account that
floods the list on purpose: suspend it in the dashboard, and the rules refuse its writes at once. Past these numbers, or
when a minute is too long, it is time for Blaze: the function sends within seconds.

**Not pushed to a closed app on Spark:** the three reminders (a new request for what you sell, a saved search, an ad
about to end). Each business's own app writes them, so they appear when it next opens. Offers, answers, orders, price
requests and account notices reach a closed app. On Blaze the functions write the reminders too.

**Never pushed, on any plan:** "كمّل بياناتك" (type `profile`), which lists what the profile still misses. The business's own
app keeps one, `notifications/{uid}_profile`, changes it with the profile and removes it when nothing is missing. A script
pasted before 26 Dec 2026's home redesign does not know this type: paste the new `push-payload.js` (step 3 above).

## Android

- Needs nothing more for Google Play. On Android 13 and later "فعّل التنبيهات" shows the system's question.
- The channel "تنبيهات فيد تك" (`feedtech`) is high importance with sound; the icon is white on the app's green.

## Web

- `VAPID_KEY` in the build ([README](../README.md), Deployment) is the public web push key (Firebase → Project settings →
  Cloud Messaging → Web Push certificates). Without it the settings screen says this browser is not supported.
- On an iPhone, Safari allows push only for a site added to the home screen (iOS 16.4 and later); the settings screen
  says so.
- A new version of the push service worker takes over on installed devices by itself: the app asks for it at every start,
  and it replaces the old one at once.
- **No notification on a Windows computer?** Windows Settings → System → Notifications → Google Chrome must be **On**.

## iPhone

Everything is in the app: `UIBackgroundModes` → `remote-notification`, `aps-environment` in `Runner.entitlements`,
the wait for Apple's token before Firebase's, the taps. The Sideloadly build cannot receive pushes, because a free Apple
ID cannot sign the push entitlement; its workflow removes it, and the TestFlight one keeps it.

### After the Apple Developer account

1. **App ID.** developer.apple.com → Certificates, Identifiers & Profiles → Identifiers → `com.feedtech.app` → tick
   **Push Notifications** (and Sign in with Apple) → Save. **Do this before the provisioning profile is made**: a profile
   carries what the App ID had on the day it was made. If one already exists, make it again.
2. **APNs key.** Keys → **+** → name "FeedTech APNs", tick **Apple Push Notifications service (APNs)** (Sandbox &
   Production) → Continue → Register → **Download** the `.p8` (once only). Write down the **Key ID**, and the **Team ID**
   (Membership details). It is a secret: never in this folder.
3. **Firebase.** Console → Project settings → Cloud Messaging → Apple app configuration → `com.feedtech.app` → APNs
   Authentication Key → **Upload**: the `.p8`, Key ID, Team ID.
4. **Codemagic.** Set up signing once ([APP_STORE.md](APP_STORE.md), "Build and upload"), then run **iPhone → TestFlight**.
5. **Test from TestFlight.** حسابي → التنبيهات → "فعّل التنبيهات" → Allow → "جرّب التنبيه" → close the app. Then an order
   from another account: it arrives within about a minute, and the tap opens it.

Nothing else, and no code changes.

## Something does not arrive

1. حسابي → التنبيهات on that device: is it on? Is the kind switched on?
2. Firestore → `users/{uid}/private/push`: is there a token? `notifications/{id}`: is there a `pushedAt`?
   - No `pushedAt`: the sender. Apps Script → Executions (an error? a trigger?), and the switch in `config/app`.
   - `pushedAt` but nothing on the phone: the phone's own settings for the app (or Windows, above); on an iPhone, step 3.

## Tests

- Payload: `functions/test/push.test.js` (TC-PUSH-01 to 05). The script as pasted, on the Firestore emulator:
  `tool/push-sender.test.mjs` (TC-PUSH-06 to 13).
- Rules: TC-RULES-PUSH-01 to 04. The app: TC-UNIT-063, 116, 119 and TC-WIDGET-114 to 117, 123, 126.
- By hand on 26 Dec 2026, with real FCM messages and local test data: on an Android 13 emulator with the app closed, a
  new order was on the phone within 5 seconds, the script run by hand, and the tap opened it; in Chrome with the tab closed, the
  service worker received it and asked Chrome to show it with the right text. Nothing appeared on the screen, because
  Windows had notifications off for Chrome on that laptop, and the tap there was simulated. Not tested on a real iPhone:
  that needs the Apple account.

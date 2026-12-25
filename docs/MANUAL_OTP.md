# Sign-up codes sent by hand on WhatsApp (temporary, free Spark plan)

Until the WhatsApp Cloud API backend goes live (PRODUCTION.md §9), a new business proves its phone with a 6-digit
code that **staff send by hand** from FeedTech's WhatsApp Business. Everything runs on the free Spark plan: Firestore,
Firebase Auth, Hosting, Firebase Cloud Messaging (free), and a Google Apps Script on the FeedTech Gmail account.
No Cloud Functions, no Blaze, no paid service, no server of our own.

The switch is `OTP_PROVIDER` (lib/core/env/app_env.dart): `manual` (the default) now, `cloudApi` later.

## How it works

1. **The request (app).** The person types the number and taps **اطلب كود التفعيل**. The app signs in
   anonymously and writes `otpRequests/{id}` `{phone, uid, createdAt, status: "pending"}` with the number's counter
   `otpPhones/{phone}`. The screen says the code comes on WhatsApp from FeedTech's number within minutes, good for
   30 minutes, and shows the request's status live. A new request is possible after 2 minutes.
2. **The code (staff only).** `otpSecrets/{id}` `{code, phone, expiresAt, attempts, used}`: no app can ever read it.
   It is made in one of two places, and only once (a transaction reuses a code that is still good):
   - the dashboard, page **طلبات التفعيل** (below), or
   - the Apps Script (`tool/apps-script/otp-mailer.gs`) every minute: the code, the status `emailed`, one push to
     every staff phone and one email (backup), for each new request.
3. **Sending it.** The request's page gets the code as soon as it opens (and a new one if it runs out while open).
   Staff tap **افتح واتساب بالكود**: WhatsApp opens to that number with the message ready,
   "كود تفعيل حسابك في فيد تك هو: 123456. صالح لمدة 30 دقيقة. متشاركهوش مع أي حد.", and the request becomes
   **اتبعت** once the dashboard went out of view, which shows WhatsApp really opened (the app then shows "أرسلنا لك
   الكود على واتساب").
4. **The code in the app.** Each try is saved and counted (`otpAttempts/{id}`). The rules accept it only if it
   matches, is not expired, belongs to the same account and is one of the first 5 tries. Then, in one write:
   `phoneVerifications/{uid}` `{phone, requestId, verifiedAt}`, the request `verified` and the code used up.
5. **After it.** The password is added to the same account (`linkWithCredential`), then the business questions,
   then the activation screen (ADMIN.md, "Account activation"). The profile writes `phoneIndex/{phone}` in the same
   batch. The rules refuse a profile without `phoneVerifications` for the same number, and a request for a number
   listed in `phoneIndex`.

### Limits (firestore.rules, tested in tool/rules.test.mjs)

| | |
|---|---|
| Code | 6 digits, random (`Random.secure`), good 30 minutes, one use, at most 5 tries |
| Requests | one open request per number (a new one replaces the last), 2 minutes apart, at most 5 per number per day (Cairo time) |
| Who | a request only for one's own (anonymous) account; an anonymous account can do nothing else |
| Numbers | Egyptian mobiles only; not one that already has an account |
| App Check | stays on |

Anyone can use up a number's 5 requests of the day (they cannot get its code, which goes only to that WhatsApp).
The owner then waits until tomorrow; staff see it in the history.

## The dashboard page "طلبات التفعيل"

- **بانتظار الكود**: open requests, newest first, live. The menu shows how many wait. Each new one plays a sound,
  shows a message with **افتح**, and, when the tab is not in view, a system notification.
- On each row: **أرسل الكود** (opens its page) and **اتبعت**.
- A request's page (also where a phone notification leads): the number, the time, the status, the code and its time
  left, one big button **افتح واتساب بالكود** (a real link, so phones open WhatsApp from the tap itself), then
  **انسخ الرسالة**, **انسخ الرقم**, **انسخ الكود**, **اتبعت**, and **فتح واتساب يدوياً** if a phone still refuses.
- **السجل**: verified, replaced and ended requests.
- **تنظيف**: deletes ended requests older than a day, with their codes and tries. Accounts are not touched.

The old page with the same name is now **تفعيل الحسابات** (activating accounts after sign-up).

Send the code **only from FeedTech's WhatsApp Business and only to the number on the request.**

## One-time setup

Deploy only in the order of PRODUCTION.md §9 (the rules there must go out together with the apps that use them).

1. **Anonymous sign-in:** Firebase console → feedtech-prod → Authentication → Sign-in method → Add new provider →
   **Anonymous** → Enable → Save.
2. **Existing accounts in `phoneIndex`:** step 4 of `tool/rollout-subscriptions.mjs` (PRODUCTION.md §9, step 4),
   before the rules: `node rollout-subscriptions.mjs`, then `--apply`.
3. **Web push key (VAPID):** Firebase console → Project settings → Cloud Messaging → Web Push certificates →
   **Generate key pair** (skip if one is there). Copy the key; it is public. Build the dashboard with it:
   ```
   flutter build web --release --pwa-strategy=none -t lib/admin/main.dart -o build/admin --dart-define=VAPID_KEY=<key>
   ```
   On the same page, check that **Firebase Cloud Messaging API (V1)** says Enabled.
4. **Rules and both websites:** PRODUCTION.md §9, step 5.
5. **The Apps Script:** below.
6. **Each staff phone:** below.

### The Apps Script (email + push every minute)

1. **A service account just for it.** console.cloud.google.com → project feedtech-prod → IAM & Admin → Service
   accounts → **Create service account**: name `otp-mailer` → Create and continue → roles **Cloud Datastore User**
   and **Firebase Cloud Messaging API Admin** → Done. Open it → Keys → Add key → Create new key → JSON → Create. A
   file downloads: it is a **secret**. Never put it in this folder or send it in chat.
2. **The script.** Sign in to script.google.com as **feedtech2027@gmail.com** → New project → name it
   "FeedTech OTP". Replace everything in `Code.gs` with `tool/apps-script/otp-mailer.gs` → Save. The same script pushes
   the app's notifications: add its two other files too ([NOTIFICATIONS.md](NOTIFICATIONS.md), "The Apps Script").
3. **Settings** (gear icon, Project Settings): Time zone **(GMT+02:00) Cairo**. Under Script properties → Add
   script property:
   - `SERVICE_ACCOUNT`: open the key file in Notepad, copy all of it, paste as the value.
   - optional `NOTIFY_EMAIL` (default: the script's account) and `DASHBOARD_URL` (default
     `https://feedtech-prod-admin.web.app`).
   Save, then **delete the downloaded key file** (a new key can be made any time).
4. **Start it.** Editor → choose `setUp` in the function list → Run. Google asks for permission: Review
   permissions → feedtech2027@gmail.com → "Google hasn't verified this app" is expected for your own script →
   Advanced → Go to FeedTech OTP → Allow. `setUp` makes the every-minute trigger and runs once; the Execution log
   must end without an error.
5. **Check it:** ask for a code from the app with one of your numbers. Within a minute: an email "FeedTech OTP:
   01…" with the code and a wa.me link, a push on each staff phone, and the request shows **الكود جاهز (بالبريد)**.

Free limits of a Gmail account: triggers may run 90 minutes a day (each run takes 1 to 2 seconds, so 25 to 50
minutes a day), 100 emails a day (pushes have no such limit), 20,000 web calls a day.

**Stop it:** Triggers (clock icon) → delete the trigger. **Cut its access:** IAM → Service accounts →
`otp-mailer` → Keys → delete the key.

### Each staff phone (Android, push even when locked)

1. In **Chrome**, open `https://feedtech-prod-admin.web.app` and sign in.
2. Chrome menu (⋮) → **Add to Home screen** → **Install**. Open the dashboard from the new icon from now on; it
   stays signed in there (in a browser tab it still signs out after 30 minutes).
3. **طلبات التفعيل** → **فعّل الإشعارات على الموبايل** → Allow.
4. Phone Settings → Apps → the dashboard (or Chrome) → Notifications → the site's channel: **Pop on screen** on,
   **Sound** on, **Lock screen** show all.
5. Phone Settings → Apps → **Chrome** → Battery → **Unrestricted** (not "Optimized"), so pushes are not delayed.
6. Test: lock the phone, ask for a code from the app on another phone. Within a minute: "طلب تفعيل جديد" with the
   number and time, with sound, staying until tapped. Tapping opens that request; its big button opens WhatsApp.

A phone that is handed on: **أوقفها** on the same page first. A phone that uninstalled the dashboard is removed by the
Apps Script at its next push.

## Forgotten passwords

While codes are sent by hand, "نسيت كلمة السر؟" opens a WhatsApp chat with customer service (the number in the plan,
`config/subscription`). Reset only when the message comes **from the account's own number**:
```
cd tool
node admins.mjs user-password --phone 01XXXXXXXXX
```
(service-account key as at the top of `tool/admins.mjs`). Send the temporary password to that number only. The business
signs in and changes it under الإعدادات ← كلمة السر.

## Sign in with Apple

An Apple account proves its phone with the same codes, so its requests appear on "طلبات التفعيل" like any sign-up.
Send them the same way. Apple sign-in is offered only while codes are sent by hand. See docs/APPLE_SIGN_IN.md.

## Switching to the WhatsApp Cloud API later

1. Finish PRODUCTION.md §9 (backend, Meta templates, test numbers).
2. Build the apps with `--dart-define=OTP_PROVIDER=cloudApi`. Codes, the welcome message, password resets and the
   activation messages then go through the backend; the dashboard hides **طلبات التفعيل**.
3. Delete the Apps Script trigger and the `otp-mailer` key; staff can turn their pushes off.
4. After the old app builds are gone: Anonymous sign-in can be turned off, and the `otp*` rules removed.

The `OtpService` interface (lib/features/auth/domain/otp.dart) has both: `ManualOtpService` and `CloudApiOtpService`.

## Tests

- Rules (emulator): `tool/rules.test.mjs`, "manual WhatsApp codes…": secrets unreadable, a wrong code counted, the
  6th try refused, an expired code, no reuse, another account, proving again after going back, no profile without
  the proof, a registered number, anonymous reaches nothing else, staff devices, cleanup.
- The Apps Script as written, on the emulator: `tool/otp-mailer.test.mjs` (one code, one push per device, one email,
  a second run sends nothing, dead devices removed).
- Screens: TC-WIDGET-060 to 062. The whole sign-up on Android: TC-INT-001.
- Push on a real phone: the "Test" step above (it needs the live project).

## Screenshots

From the Android emulator and the dashboard, on the Firebase emulators (`docs/screenshots/manual-otp/`):

| App | Dashboard |
|---|---|
| `app-1-phone.jpg`: the number | `dashboard-1-requests.jpg`: the list, with the message for a new request |
| `app-2-waiting.jpg`: waiting, with the live status | `dashboard-2-request-new.jpg`: a new request |
| `app-3-code-sent.jpg`: "أرسلنا لك الكود على واتساب" | `dashboard-3-request-sent.jpg`: sent, with the countdown |
| `app-4-wrong-code.jpg`: a wrong code, 4 tries left | `dashboard-4-request-verified.jpg`: "تم التفعيل" |
| `app-5-password.jpg`: the password | |
| `app-6-activation.jpg`: waiting for activation | |
| `app-7-activated.jpg`: activated from "تفعيل الحسابات" | |

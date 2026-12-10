# FeedTech admin dashboard (لوحة تحكم فيد تك)

A separate web app for the business owner and the head manager. It does not live inside the customer app: app
users never see it, and the database refuses its data to them.

| | |
|---|---|
| Dashboard | https://feedtech-prod-admin.web.app |
| Customer app | store apps + https://feedtech-prod.web.app |

Code: `lib/admin/` (entry `lib/admin/main.dart`, pages in `lib/admin/pages/`). Numbers: `lib/admin/stats.dart`,
unit-tested in `test/unit/admin_stats_test.dart`. Rules: `firestore.rules`, `storage.rules`, tested in `tool/rules.test.mjs`.

## Who can do what

| | Owner (صاحب التطبيق) | Head manager (المدير العام) |
|---|---|---|
| Overview, subscribers, accounts, export | ✓ | ✓ |
| Verify, refuse, remove verification | ✓ | ✓ |
| Activate or extend an account (طلبات التفعيل), staff note | ✓ | ✓ |
| Record or cancel a subscription | ✓ | |
| Suspend, refuse or reactivate an account | ✓ | |
| Change the monthly fee (الإعدادات) | ✓ | |
| Activity log (سجل النشاط) | ✓ all | only verification and activation decisions, on a business's page |
| Staff accounts (المشرفون) | ✓ | |

The role is a **custom claim** on the sign-in account (`role: owner` or `role: manager`). Only the server can set it
(`tool/admins.mjs` or the staff Cloud Functions). Firestore and Storage rules check the claim *and* the staff profile
`admins/{uid}`, so a disabled account loses access at once. Every change a staff member makes is written together
with its `activity` entry; the rules refuse the change without it, and nobody can edit or delete the log.

There is no sign-up page. Sessions end when the browser window closes, or after 30 minutes without activity.

## 1. What works on the free (Spark) plan, and what needs Blaze
Works now: the dashboard, sign-in, all numbers, the accounts, giving and removing the "موثّق" badge, suspension, the
activity log.

Built but switched off until **Blaze** (`lib/core/env/feature_flags.dart`; [PRODUCTION.md](PRODUCTION.md), "Running on
Spark", says how to turn them on):
- **Verification papers** (السجل التجاري، البطاقة الضريبية): uploaded to Cloud Storage and reviewed in طلبات التوثيق.
- **Subscriptions**: المشتركون, the monthly fee and the revenue numbers.
- **Staff accounts from the dashboard**: adding or disabling the head manager and temporary passwords are Cloud
  Functions. The script in step 3 does the same without them.

## 2. After upgrading to Blaze
1. Firebase console → **Storage** → Get started → production mode → location `europe-west1` (or the closest).
2. Deploy the Storage rules and the functions:
   ```
   firebase deploy --only storage,functions --project feedtech-prod
   ```
3. Let the dashboard show the photos (CORS). In Google Cloud Shell (console.cloud.google.com, the `>_` icon), upload
   `storage.cors.json` and run:
   ```
   gcloud storage buckets update gs://feedtech-prod.firebasestorage.app --cors-file=storage.cors.json
   ```
   Without it the dashboard still opens each paper with "فتح بالحجم الكامل".

## 3. Create the two staff accounts
The script needs a **service-account key**. It is a password to the whole project: never put it in this folder,
never send it by chat or e-mail, and delete it when you are done.

1. Firebase console → Project settings → **Service accounts** → Generate new private key → save it as
   `C:\keys\feedtech-test-admin.json` (outside the project folder).
2. In PowerShell:
   ```
   $env:GOOGLE_APPLICATION_CREDENTIALS = "C:\keys\feedtech-test-admin.json"
   cd tool
   npm install
   node admins.mjs create --role owner   --email <your e-mail>    --name "<your name>"
   node admins.mjs create --role manager --email <manager e-mail> --name "<manager name>"
   ```
   Each command prints a **temporary password** once. Give the manager theirs yourself (a call or a private
   message).
3. Delete the key file. Then in Google Cloud console → IAM → Service accounts, **click** `firebase-adminsdk…`
   (do not tick or delete the account: Firebase needs it to make keys) → **Keys** tab → delete only the key there.
   Deleted the account by mistake? It can be restored for 30 days: refresh IAM → IAM, copy the number after
   `?uid=` on the `deleted:serviceAccount:firebase-adminsdk…` row, then in Cloud Shell run
   `gcloud iam service-accounts undelete <that number> --project <project id>`, and delete any key on its Keys tab.
4. Open the dashboard and sign in with **exactly** the e-mail from step 2. The first sign-in asks for a new
   password: at least 12 characters with an English letter, a digit and a symbol, not containing the e-mail name.

Later, without the key (Blaze): the owner manages the head manager in **المشرفون** (add, disable, temporary
password). With the key: `node admins.mjs reset|disable|enable --email …` and `node admins.mjs list`.
Accounts made before December 8, 2026 have login names that end in `@phone.feedtech.app`, a domain that is not ours. Deploy
the rules and the app first, then run `node admins.mjs move-logins` once. The
accounts keep their PIN and data, and sign in again.
A forgotten owner password: `node admins.mjs reset --email <owner e-mail>` with a new key.

## 4. Stronger sign-in (recommended)
- **Password policy** (Authentication → Settings → Password policy, needs the free Identity Platform upgrade):
  minimum 12, require upper case, lower case, number and symbol, **Enforce**. The dashboard already asks for this;
  the policy makes the server refuse weaker ones too.
- **Two-step verification**: not built yet. It needs Identity Platform with TOTP (an authenticator app) and an
  enrolment screen in the dashboard; it is on the improvement list.
- **Lock the console**: only the owner should be an Owner/Editor of the Firebase project itself.

## 5. App Check for the dashboard
In the reCAPTCHA v3 key used by the web app, add `feedtech-prod-admin.web.app`
to its domains, then build with `--dart-define=RECAPTCHA_KEY=<site key>` (step 6).

## 6. Build and deploy the dashboard
```
flutter build web --release --pwa-strategy=none -t lib/admin/main.dart -o build/admin
firebase deploy --only hosting:admin,firestore:rules,firestore:indexes --project feedtech-prod
```
The customer app is the `app` target (`firebase deploy --only hosting:app`). Both targets are in `.firebaserc`.
After moving to Blaze, deploy `storage,functions` too and repeat step 2.3 ([PRODUCTION.md](PRODUCTION.md), "Running on Spark").

## How the numbers are counted
- **Active subscribers**: businesses with a subscription running now (not cancelled).
- **New subscribers**: businesses whose *first* subscription falls in the period; renewals are not new.
- **Revenue of a month** = the subscribers covering that month × the monthly fee each one paid. A 3-month payment
  counts in each of its 3 months. Changing the fee affects only subscriptions recorded afterwards.
- A custom day range counts subscriptions and revenue by the whole months it touches.
- Charts show the 12 months ending with the chosen period; "export" saves everything as a CSV that Excel opens.

## Recording a subscription
Activating and renewing (below) record the payment by themselves, at the plan's price. For a payment that came some
other way (cash, several months at once), the owner opens **المشتركون** → تسجيل اشتراك (or the business's page →
الاشتراك), chooses the plan (شهري، 3 أشهر، 6 أشهر، سنوي) and the start (a renewal starts when the running one ends).
The amount is the current price × months. A wrong entry is cancelled, not deleted: it stays visible and stops
counting. Each business's page → الاشتراك lists its payments.

The price is in **الإعدادات** (owner). It is `price` in the Firestore document `config/subscription`, which the app, the
WhatsApp messages and the backend all read, so a new price needs no app update. The rest of the plan (name, features,
InstaPay link and handle, support number, the WhatsApp header image) is edited in the Firebase console, same document.

## Verification
1. In the app (حسابي → التوثيق, or at sign-up) a business uploads both papers as a photo or a PDF (up to 5 MB).
   It sees: لم يتم الرفع / قيد المراجعة / تم التوثيق ✓ / مرفوض (with the reason and a re-upload button).
2. The dashboard's **طلبات التوثيق** lists them oldest first; the sidebar shows how many are waiting.
3. The review page shows both papers large (zoom, rotate, open full size; PDFs in the browser's viewer).
   **توثيق الحساب** adds the badge to the profile, ads and offers; **رفض المستندات** asks for a reason. Either way
   the business gets a notification, and the decision goes into the log. **إزالة التوثيق** (with a reason) is
   available later on the business's page.

Papers are stored at `verification/{uid}/register` and `…/taxCard` in Storage; only that business and staff can
open them, and they are deleted with the account.

Where the status lives: the public profile `users/{uid}` carries only the outcome (`verified`), which
every app user may read. The review itself (`papers`: sent / approved / rejected, when they were sent, the refusal
reason) is in `moderation/{uid}`, which only that business and staff can read. A staff
decision writes both documents and the log entry in one batch, and the rules check that they agree.

## Account activation and the monthly subscription
A business proves its phone with a WhatsApp code, chooses a password, fills in its profile, then waits until it pays
the monthly subscription (1,800 EGP, `config/subscription`) and staff activate it.

1. Right after sign-up the backend sends the WhatsApp welcome: the plan, the price, the InstaPay link and handle
   (texts: `backend/templates.md`). The app shows **فعّل حسابك**. On the web app (feedtech-prod.web.app) it also shows
   the plan, the InstaPay button and **دفعت**; the phone apps only say that the details came on WhatsApp, because
   Google Play and the App Store do not allow pointing to a payment outside them.
2. The business pays by InstaPay and sends the transfer screenshot on WhatsApp (and on the web may press **دفعت**).
3. The dashboard's **طلبات التفعيل** opens on **في انتظار الدفع**: name, business, phone, kinds, sign-up date and the
   **دفعت** flag, those who pressed it first. **تفعيل** makes the account active for one month from now, records a
   payment at the current price, logs it, and tells the business in the app and on WhatsApp ("حسابك اتفعّل، الاشتراك
   سارٍ حتى …"). **رفض** asks for a reason (log only) and sends a polite WhatsApp message with the support number.
4. **تجديد شهر** (an active or ended account): one more month from the current end if it has not passed, otherwise
   from today; a payment record and a WhatsApp confirmation. The filter **ينتهي خلال 7 أيام** shows whom to expect.
5. Every day at 10:00 Cairo the backend's daily job (GitHub Actions → `/cron/daily`) reminds each business on WhatsApp
   and in the app 3 days before its end and on the day (once each), marks ended accounts `expired`, and takes their
   live ads off the market. The rules block an ended account at its end time, job or not; the app shows **جدّد
   اشتراكك** (web) or "انتهت مدة تفعيل حسابك" (phones).
6. Activate, renew and reject: the owner or the head manager, checked by the backend and by the rules. Suspend and
   reactivate a suspended account: the owner, on the account page, as before. If a WhatsApp message fails the
   decision is still saved, and the dashboard says so: tell the business yourself.

`accounts/{uid}`: `accountStatus` (pending | active | expired | suspended | rejected), `activatedAt`, `expiresAt`
(the subscription's end), `activatedBy`, `statusUpdatedAt`, `createdAt`, `adminLog`, `paymentClaimedAt` (دفعت),
`welcomeSentAt`. The note is `accounts/{uid}/staff/note` (`statusNote`), which only staff read.

Going live: `docs/PRODUCTION.md`, "9. WhatsApp codes and the monthly subscription".

## Testing locally (no live data)
Needs JDK 21 (`$env:JAVA_HOME = "C:\Program Files\Java\jdk-21"`). The first command keeps running, so use a second terminal for the rest.
```
firebase emulators:start --only auth,firestore,storage,functions --project feedtech-prod
cd tool
npm install
node seed.mjs --emulator
npm run test:rules
cd ..
flutter build web --release --pwa-strategy=none --dart-define=EMULATOR=true -t lib/admin/main.dart -o build/admin_emu
python -m http.server 8095 --directory build/admin_emu
```
The seed creates `owner@feedtech.test` (سامي فؤاد) and `manager@feedtech.test` (منى رشدي, asked to change the
password at first sign-in) on the emulator only (passwords in `tool/seed.mjs`, `EMU_STAFF`), sample papers
watermarked "نموذج تجريبي", a year of history and subscriptions. The customer app against the same emulators:
`flutter build web --release --pwa-strategy=none --dart-define=EMULATOR=true -o build/web_emu` (test accounts
01000000001 and 01000000002, PIN 123456).

Emulator builds keep no saved sign-in (reloading the page signs you out). On purpose: a saved session is checked
before the emulator is attached, and the page would then talk to the live project. Never deploy `build/admin_emu`
or `build/web_emu`.

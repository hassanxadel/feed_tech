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
| Send sign-up codes by hand (طلبات التفعيل, [MANUAL_OTP.md](MANUAL_OTP.md)) | ✓ | ✓ |
| Activate or extend an account (تفعيل الحسابات), staff note | ✓ | ✓ |
| Record or cancel a subscription | ✓ | |
| Suspend, refuse or reactivate an account | ✓ | |
| Change the monthly fee (الإعدادات) | ✓ | |
| Activity log (سجل النشاط) | ✓ all | only verification and activation decisions, on a business's page |
| Staff accounts (المشرفون) | ✓ | |

The role is a **custom claim** on the sign-in account (`role: owner` or `role: manager`). Only the server can set it
(`tool/admins.mjs` or the staff Cloud Functions). Firestore (and Storage) rules check the claim *and* the staff profile
`admins/{uid}`, so a disabled account loses access at once. Every change a staff member makes is written together
with its `activity` entry; the rules refuse the change without it, and nobody can edit or delete the log.

There is no sign-up page. Sessions end when the browser window closes, or after 30 minutes without activity. The
dashboard installed on a staff phone ("Add to Home screen", for the sign-up code pushes) stays signed in.

## 1. What works on the free (Spark) plan, and what needs Blaze
Works now: the dashboard, sign-in, all numbers, the accounts, verification papers and the "موثّق" badge (the papers
are stored in Firestore, see "Verification" below), suspension, the activity log.

Built but switched off until **Blaze** (`lib/core/env/feature_flags.dart`; [PRODUCTION.md](PRODUCTION.md), "Running on
Spark", says how to turn them on):
- **Subscriptions**: المشتركون, the monthly fee and the revenue numbers.
- **Staff accounts from the dashboard**: adding or disabling the head manager and temporary passwords are Cloud
  Functions. The script in step 3 does the same without them.

## 2. After upgrading to Blaze
1. Only if the papers should move to Cloud Storage (`FeatureFlags.papersInStorage`; nothing needs it): Firebase
   console → **Storage** → Get started → production mode → location `europe-west1` (or the closest).
2. Deploy the functions (and the Storage rules, if step 1 was done):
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
flutter build web --release --pwa-strategy=none -t lib/admin/main.dart -o build/admin --dart-define=VAPID_KEY=<key>
firebase deploy --only hosting:admin,firestore:rules,firestore:indexes --project feedtech-prod
```
`VAPID_KEY`: the public Web Push key (Firebase console → Project settings → Cloud Messaging → Web Push certificates),
for the staff phone pushes of [MANUAL_OTP.md](MANUAL_OTP.md). The admin site serves `web/admin-manifest.json` as its
manifest (a rewrite in `firebase.json`), so it installs as "إدارة فيد تك".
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
1. In the app a business sends its **البطاقة الضريبية** and **السجل التجاري**: a front and, if needed, a back of each
   (camera or gallery), and both numbers. It can do it at sign-up ("وثّق نشاطك", or "تخطي الآن") or later from
   حسابي, which shows لم يتم الرفع / قيد المراجعة / تم التوثيق ✓ / مرفوض (with the reason and a re-upload button).
   The account works the same without them.
2. The dashboard's **طلبات التوثيق** lists the waiting ones oldest first; the sidebar shows how many are waiting.
3. The review page shows the name, the business, its roles, the phone, both numbers and every page side by side
   (zoom, rotate, full screen). The pages load only when a request is opened.
   **توثيق الحساب** gives the badge on the profile, ads, market cards, negotiations, orders and contact cards;
   **رفض المستندات** needs a reason (صورة غير واضحة / المستند منتهي الصلاحية / البيانات غير مطابقة لبيانات الحساب /
   مستند ناقص, or written). Either way the business gets a notification in the app, a WhatsApp message once the
   backend and its templates are live (`feedtech_papers_verified`, `feedtech_papers_rejected` in
   [backend/templates.md](../backend/templates.md)), and the decision goes into the log. **إزالة التوثيق** (with a
   reason) is on the business's page; the business can then send new papers.
4. A verified business cannot send papers again: the badge stays tied to the papers staff checked. To accept new
   ones, remove the verification first.

### How the papers are stored (free Spark plan)
Before anything is sent, the phone turns each photo upright, drops all its metadata (location, camera), lets the
business crop and turn it, refuses it with a clear message when it is narrower than 1000 px or blurry, shrinks it to
at most 1600 px on the long side, stamps "للتوثيق على فيد تك فقط" across it, and saves it as a JPEG of quality 75
(lower steps down to 45 while it is over 700 KB, then smaller, never over 900 KB). Typical result: 150 to 350 KB.

- `verification/{uid}`: the request and its review: `status` (pending, approved, rejected), `taxNumber`,
  `registerNumber`, `pages` (how many of each), `submittedAt`, `decidedAt`, `decidedBy`, `rejectReason`.
- `verification/{uid}/files/{type}_{page}`: one page each, `bytes` (the JPEG), `width`, `height`, `sizeBytes`,
  `uploadedAt`. Sending again replaces all of them in one batch.
- `users/{uid}` (public): only `verified` and `verifiedAt`.

Only the business itself and the owner or head manager can read the papers (not other businesses, not even through
a query); a business can never approve itself, sign a decision or touch the badge. `tool/rules.test.mjs` checks this.
Before 14 Dec 2026 the review was kept in `moderation/{uid}` (`papers`, `papersAt`, `papersReason`); those old fields
are left where they are and no longer read.

**How many businesses fit in Firestore's free 1 GiB** (shared with everything else, product photos included):

| Per business | Pages | Size | Businesses per GiB |
|---|---:|---:|---:|
| Typical: fronts only | 2 | 2 × 250 KB = 0.5 MB | about 2,100 |
| Fronts and one back | 3 | 3 × 250 KB = 0.75 MB | about 1,400 |
| Every page at the 350 KB aim | 4 | 1.4 MB | about 750 |
| Every page at the 900 KB limit (never in practice) | 4 | 3.6 MB | about 290 |

(1 GiB = 1,048,576 KB; Firestore adds a few hundred bytes per document.) Refused and re-sent papers replace the old
pages, so they do not add up. Reading a request costs 1 read per page, against 50,000 free reads a day. If the space
ever runs short: turn on `FeatureFlags.papersInStorage` after moving to Blaze (Storage has its own 5 GB), or delete
the pages of long-verified businesses (the badge and the numbers stay).

## Account activation and the monthly subscription
A business proves its phone with a WhatsApp code, chooses a password, fills in its profile, then waits until it pays
the monthly subscription (1,800 EGP, `config/subscription`) and staff activate it.

**Until the backend is live (codes sent by hand, [MANUAL_OTP.md](MANUAL_OTP.md)):** there is no welcome message and
no WhatsApp from the dashboard. Steps 3 and 4 below save the decision in the app (the business sees it and gets the
in-app notice) and the toast reminds you to tell the business on WhatsApp yourself. Step 5's daily job does not run;
the rules still block an ended account at its end time.

1. Right after sign-up the backend sends the WhatsApp welcome: the plan, the price, the InstaPay link and handle
   (texts: `backend/templates.md`). The app shows **فعّل حسابك**. On the web app (feedtech-prod.web.app) it also shows
   the plan, the InstaPay button and **دفعت**; the phone apps only say that the details came on WhatsApp, because
   Google Play and the App Store do not allow pointing to a payment outside them.
2. The business pays by InstaPay and sends the transfer screenshot on WhatsApp (and on the web may press **دفعت**).
3. The dashboard's **تفعيل الحسابات** opens on **في انتظار الدفع**: name, business, phone, kinds, sign-up date and the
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
watermarked "نموذج تجريبي" (stored as the app stores them), a year of history and subscriptions. The customer app against the same emulators:
`flutter build web --release --pwa-strategy=none --dart-define=EMULATOR=true -o build/web_emu` (test accounts
01000000001 and 01000000002, PIN 123456).

Emulator builds keep no saved sign-in (reloading the page signs you out). On purpose: a saved session is checked
before the emulator is attached, and the page would then talk to the live project. Never deploy `build/admin_emu`
or `build/web_emu`.

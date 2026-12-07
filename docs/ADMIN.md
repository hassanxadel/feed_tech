# FeedTech admin dashboard (لوحة تحكم فيد تك)

A separate web app for the business owner and the head manager. It does not live inside the customer app: app
users never see it, and the database refuses its data to them.

| | Test project | Production |
|---|---|---|
| Dashboard | https://feedtech-admin-test.web.app | `feedtech-admin` site (step 7) |
| Customer app | https://feedtech-fabe2.web.app | store apps + `feedtech-prod` site |

Code: `lib/admin/` (entry `lib/admin/main.dart`, pages in `lib/admin/pages/`). Numbers: `lib/admin/stats.dart`,
unit-tested in `test/unit/admin_stats_test.dart`. Rules: `firestore.rules`, `storage.rules`, tested in `tool/rules.test.mjs`.

## Who can do what

| | Owner (صاحب التطبيق) | Head manager (المدير العام) |
|---|---|---|
| Overview, subscribers, accounts, export | ✓ | ✓ |
| Verify, refuse, remove verification | ✓ | ✓ |
| Record or cancel a subscription | ✓ | |
| Suspend or reactivate a business | ✓ | |
| Change the monthly fee (الإعدادات) | ✓ | |
| Activity log (سجل النشاط) | ✓ all | only verification decisions, on a business's page |
| Staff accounts (المشرفون) | ✓ | |

The role is a **custom claim** on the sign-in account (`role: owner` or `role: manager`). Only the server can set it
(`tool/admins.mjs` or the staff Cloud Functions). Firestore and Storage rules check the claim *and* the staff profile
`admins/{uid}`, so a disabled account loses access at once. Every change a staff member makes is written together
with its `activity` entry; the rules refuse the change without it, and nobody can edit or delete the log.

There is no sign-up page. Sessions end when the browser window closes, or after 30 minutes without activity.

## 1. What works on the free (Spark) plan, and what needs Blaze
Works now: the dashboard, sign-in, all numbers, the verification queue and decisions, subscriptions, suspension,
the fee, the activity log.

Needs the **Blaze** plan (pay as you go; this traffic stays within the free quotas):
- **Cloud Storage**: businesses upload their papers (السجل التجاري، البطاقة الضريبية) there. On Spark, uploading
  fails with a clear message, sign-up still works, and the dashboard shows "تعذّر فتح المستند".
- **Cloud Functions**: adding or disabling the head manager and temporary passwords from the dashboard (the
  script in step 3 does the same without them), and phone push notifications.

## 2. After upgrading to Blaze (once per project)
1. Firebase console → **Storage** → Get started → production mode → location `europe-west1` (or the closest).
2. Deploy the Storage rules and the functions:
   ```
   firebase deploy --only storage,functions --project feedtech-fabe2
   ```
3. Let the dashboard show the photos (CORS). In Google Cloud Shell (console.cloud.google.com, the `>_` icon), upload
   `storage.cors.json` and run:
   ```
   gcloud storage buckets update gs://feedtech-fabe2.firebasestorage.app --cors-file=storage.cors.json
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
A forgotten owner password: `node admins.mjs reset --email <owner e-mail>` with a new key.

## 4. Stronger sign-in (recommended)
- **Password policy** (Authentication → Settings → Password policy, needs the free Identity Platform upgrade):
  minimum 12, require upper case, lower case, number and symbol, **Enforce**. The dashboard already asks for this;
  the policy makes the server refuse weaker ones too.
- **Two-step verification**: not built yet. It needs Identity Platform with TOTP (an authenticator app) and an
  enrolment screen in the dashboard; it is on the improvement list.
- **Lock the console**: only the owner should be an Owner/Editor of the Firebase project itself.

## 5. App Check for the dashboard
In the reCAPTCHA v3 key used by the web app, add `feedtech-admin-test.web.app` (and later `feedtech-admin.web.app`)
to its domains, then build with `--dart-define=RECAPTCHA_KEY=<site key>` (step 6).

## 6. Build and deploy the dashboard
```
flutter build web --release --pwa-strategy=none -t lib/admin/main.dart -o build/admin
firebase deploy --only hosting:admin --project feedtech-fabe2
```
The customer app is the `app` target (`firebase deploy --only hosting:app`). Both targets are in `.firebaserc`.

## 7. Production
```
firebase hosting:sites:create feedtech-admin --project <prod-id>
firebase target:apply hosting app <prod-id> --project <prod-id>
firebase target:apply hosting admin feedtech-admin --project <prod-id>
flutter build web --release --pwa-strategy=none --dart-define=ENV=prod -t lib/admin/main.dart -o build/admin
firebase deploy --only hosting:admin,firestore:rules,firestore:indexes,storage,functions --project <prod-id>
```
Then step 3 with a key of the production project and `node admins.mjs create --prod …`. Add the production
domains to `storage.cors.json` if the site name differs, and repeat step 2.3 for the production bucket.

## How the numbers are counted
- **Active subscribers**: businesses with a subscription running now (not cancelled).
- **New subscribers**: businesses whose *first* subscription falls in the period; renewals are not new.
- **Revenue of a month** = the subscribers covering that month × the monthly fee each one paid. A 3-month payment
  counts in each of its 3 months. Changing the fee affects only subscriptions recorded afterwards.
- A custom day range counts subscriptions and revenue by the whole months it touches.
- Charts show the 12 months ending with the chosen period; "export" saves everything as a CSV that Excel opens.

## Recording a subscription
Payments happen outside the app (cash or transfer). When a business pays, the owner opens **المشتركون** →
تسجيل اشتراك (or the business's page → الاشتراك), chooses the plan (شهري، 3 أشهر، 6 أشهر، سنوي) and the start
(a renewal starts when the running one ends). The amount is the current fee × months. A wrong entry is cancelled,
not deleted: it stays visible and stops counting.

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

Where the status lives: the public profile `users/{uid}` carries only the outcome (`verified`, `suspended`), which
every app user may read. The review itself (`papers`: sent / approved / rejected, when they were sent, the refusal
reason, the suspension reason) is in `moderation/{uid}`, which only that business and staff can read. A staff
decision writes both documents and the log entry in one batch, and the rules check that they agree.

## Testing locally (no live data)
Needs JDK 21 (`$env:JAVA_HOME = "C:\Program Files\Java\jdk-21"`).
```
firebase emulators:start --only auth,firestore,storage,functions --project feedtech-fabe2
cd tool && node seed.mjs --emulator && npm run test:rules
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

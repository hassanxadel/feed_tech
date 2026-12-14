# FeedTech backend

A small HTTP backend for what the app cannot do safely by itself on Firebase's free Spark plan (no Cloud Functions):
WhatsApp codes, creating accounts with a proved phone, resetting passwords, staff decisions on subscriptions, and
the daily reminders. It uses the Firebase Admin SDK on the same project, feedtech-prod.

| Route | Who calls it | What it does |
|---|---|---|
| `POST /otp/send` `{phone, purpose: signup\|reset}` | app | 6-digit code on WhatsApp. 5 min, 3 per phone per hour, 1 per minute, 10 per IP per hour. Sign-up refuses a phone with an account; reset refuses one without |
| `POST /otp/verify` `{phone, code, purpose}` | app | 5 tries per code, single use. Returns a 10-minute token for that phone and purpose |
| `POST /account/create` `{otpToken, password}` | app | The sign-in account (phone → hidden login name), the `phoneVerified` claim, `accounts/{uid}` pending. Returns a custom token |
| `POST /account/reset-password` `{otpToken, password}` | app | New password, signs out every other device |
| `POST /account/welcome` (ID token) | app | The WhatsApp message with the plan and InstaPay, once per account |
| `POST /admin/activate\|renew\|reject` `{uid, reason?}` (ID token) | dashboard | Owner or head manager only. Status, end date, payment record, activity log, in-app notice, WhatsApp |
| `GET /cron/daily` (`x-cron-secret`) | GitHub Actions | Ends what passed its date; reminders 3 days before and on the day, once each |

Codes are stored only as salted hashes in `otpCodes`, and the rules give no client any access to `otpCodes`,
`otpSends`, `otpIps`, `otpTokens` or `reminders`. Logs are JSON lines without codes, passwords or full phone numbers.
WhatsApp goes only through the official **WhatsApp Business Cloud API** (Meta), behind `MessageSender`
(`src/messages.mjs`); the message texts are in [templates.md](templates.md).

## Why Netlify

Netlify's free plan allows commercial projects, includes serverless functions in its monthly free credits, deploys
from the GitHub repository, and keeps secrets in its environment variables. Vercel's free Hobby plan is for
non-commercial use only, and Firebase Cloud Functions need the paid Blaze plan, which this project does not use.
The code does not depend on Netlify: `src/app.mjs` takes a plain request, and `netlify/functions/api.mjs` is a
short adapter, so moving to Cloud Functions after a Blaze upgrade means writing one more adapter. Netlify has no
free scheduler that fits, so GitHub Actions calls `/cron/daily` (`.github/workflows/daily.yml`).

## Cost

WhatsApp is charged **per delivered template message** (since 1 July 2025), by the category of the template and
the recipient's country. Rates for **Egypt**, in USD, before Egypt's 14% VAT:

| Category | Per message | Used for |
|---|---:|---|
| Authentication | about $0.0036 | the sign-up and reset code |
| Utility | about $0.0036 | welcome, activation, renewal, refusal, reminders |
| Marketing | about $0.0644 | none (a welcome that reads as an advert is moved here by Meta) |

These figures are from WhatsApp partners' copies of Meta's rate card (December 2026). Check the current card before
launch: developers.facebook.com/docs/whatsapp/pricing, "Rate cards". Utility templates sent inside a 24-hour
customer-service window (after the customer writes to you) have been charged since 1 October 2026; your normal
replies inside that window (not templates) are free. Meta's test number is free, for up to 5 recipient numbers.

**Per new business:** 1 code + 1 welcome + 1 activation = 3 messages, about **$0.011**, about **0.6 EGP**
with VAT at 50 EGP per USD. Each extra "resend code" adds $0.0036.
**Per subscriber per month:** 2 reminders + 1 renewal confirmation = about **$0.011 (0.6 EGP)**.
On the 1,800 EGP plan, WhatsApp is under 0.1% of the price. Netlify, GitHub Actions and Firebase Spark: **0**.

## Run the tests

From `backend/`, with JDK 21 and the Firebase CLI (the tests run against the local emulators, never feedtech-prod):

```powershell
npm install
firebase emulators:exec --only auth,firestore --project feedtech-prod "npm test"
```

## Set up, step by step

Do these in order. Nothing reaches customers until the last step, because `WHATSAPP_ALLOWED_TO` keeps every message
to your test numbers.

### 1. Meta: the WhatsApp app and the test number

1. Open **business.facebook.com**, sign in, and create a business portfolio named **FeedTech** (skip if you have one).
2. Open **developers.facebook.com** → **My Apps** → **Create app** → use case **Other** → type **Business** →
   name **FeedTech** → choose the FeedTech business portfolio → **Create app**.
3. On the app page, find **WhatsApp** → **Set up**. Meta creates a WhatsApp Business account and a free **test number**.
4. Left menu **WhatsApp** → **API Setup**:
   - copy **Phone number ID** (for `WHATSAPP_PHONE_NUMBER_ID`);
   - under **To**, **Manage phone number list** → **Add phone number** → your own mobile → enter the code that
     arrives on WhatsApp. Repeat for each test number (at most 5).
5. A token that does not expire: **business.facebook.com** → **Settings** (gear) → **Users** → **System users** →
   **Add** → name `feedtech-backend`, role **Admin** → **Add assets** → **Apps** → FeedTech → **Full control** →
   **Save**. Then **Add assets** → **WhatsApp accounts** → yours → **Full control**. Then **Generate token** →
   app FeedTech → expiry **Never** → tick `whatsapp_business_messaging` and `whatsapp_business_management` →
   **Generate** → copy it once (for `WHATSAPP_TOKEN`). Keep it out of chats, e-mails and the repository.

### 2. The templates

1. **business.facebook.com/wa/manage/message-templates** → **Create template**.
2. For each of the seven templates in [templates.md](templates.md): the category it says (Authentication or Utility),
   the exact name, language **Arabic**, the body exactly as written, the samples from its table → **Submit**.
   For `feedtech_welcome`, header **Image**, sample: upload `web/wa/plan.png`.
3. Approval takes from minutes to a day. A template Meta moves to **Marketing** costs 18 times more: edit the text
   (less about features, more about the account) and submit again.

### 3. The sender number (for launch)

The test number can only message your 5 test numbers. Before launch:

1. Pick a number that is **not** on the WhatsApp or WhatsApp Business app (delete that account first, or use a new SIM).
2. **WhatsApp** → **API Setup** → **Add phone number** → display name **FeedTech** (it must match your brand) →
   category → verify with the SMS or voice code.
3. **Business verification** (Settings → Security center → Start verification), with the commercial register.
   Until it is done, Meta limits you to 250 new conversations a day; the display name is reviewed too.
4. **WhatsApp Manager** → **Payment settings** → add the card Meta charges for messages. (Only you can do this.)
5. In Netlify, change `WHATSAPP_PHONE_NUMBER_ID` to the new number's ID.

### 4. Deploy the backend on Netlify

1. **app.netlify.com** → sign up with GitHub → **Add new site** → **Import an existing project** → **GitHub** →
   `hassanxadel/feed_tech`.
2. **Base directory** `backend`, **Build command** empty, **Publish directory** `backend/public` → **Deploy**.
3. **Site configuration** → **Change site name** → `feedtech-api` (the app calls `https://feedtech-api.netlify.app`;
   another name means building the app with `--dart-define=BACKEND_URL=https://<name>.netlify.app`).
4. The Firebase key: **console.firebase.google.com** → feedtech-prod → gear → **Project settings** →
   **Service accounts** → **Generate new private key** (or reuse the key of `tool/admins.mjs`). From that JSON file
   you need `project_id`, `client_email` and `private_key`.
5. **Site configuration** → **Environment variables** → **Add a variable** → one per line of
   [.env.example](.env.example), scope **Functions**, with your real values:
   `FIREBASE_PROJECT_ID`, `FIREBASE_CLIENT_EMAIL`, `FIREBASE_PRIVATE_KEY` (paste the key as it is in the JSON, with
   its `\n`), `OTP_SECRET`, `CRON_SECRET` (two different random values; the command is in `.env.example`),
   `MESSAGE_SENDER=whatsapp`, `WHATSAPP_TOKEN`, `WHATSAPP_PHONE_NUMBER_ID`, `WHATSAPP_ALLOWED_TO` = your test
   numbers, e.g. `+201001234567,+201112345678`.
6. **Deploys** → **Trigger deploy** → **Deploy site**. Then delete the downloaded key file.
7. Check it (a code arrives on your WhatsApp):

```powershell
Invoke-RestMethod -Method Post -Uri https://feedtech-api.netlify.app/otp/send -ContentType 'application/json' -Body '{"phone":"01XXXXXXXXX","purpose":"signup"}'
```

### 5. The daily job (GitHub Actions)

1. GitHub → `hassanxadel/feed_tech` → **Settings** → **Secrets and variables** → **Actions**.
2. **Secrets** → **New repository secret** → `CRON_SECRET` = the same value as in Netlify.
3. **Variables** → **New repository variable** → `BACKEND_URL` = `https://feedtech-api.netlify.app`.
4. **Actions** → **Daily subscription job** → **Run workflow** once, and check that it ends green.
   From then on it runs every day by itself (10:00 Cairo).

### 6. Go live

The rest (the roles migration, the free month for existing businesses, the rules, the app) is in
`docs/PRODUCTION.md`, "WhatsApp codes and the monthly subscription". When it all works with your test numbers,
empty `WHATSAPP_ALLOWED_TO` in Netlify and trigger a deploy.

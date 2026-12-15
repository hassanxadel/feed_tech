# Fixes and decisions: WhatsApp sign-up, passwords, several kinds, the monthly subscription

Each entry: the issue, why it mattered, and what changed. Newest work first.

## Sign-up codes sent by hand on WhatsApp, and staff phone pushes (15 Dec 2026)

docs/MANUAL_OTP.md describes the feature. Related problems found on the way and fixed:

**1. Without the backend, the dashboard could not activate, renew or reject an account.**
Why: these decisions were written only by the backend (Admin SDK), which is not live on Spark. Change: with
`OTP_PROVIDER=manual` the dashboard writes the same records itself (`staffDecide` → `_decideHere` in
`lib/admin/data.dart`, mirroring `backend/src/admin.mjs`), and the rules accept them: a manager may record the payment
of an activation or renewal it logs, and the in-app notice "renewed" (with its end date) like "activated". The toast
reminds staff to tell the business on WhatsApp, since nothing sends it.

**2. A new account had no pending `accounts` record and asked the backend for a welcome message.**
Why: the backend made both when it created the account. Change: in manual mode the profile batch writes the pending
record (the rules require the phone proof) and the welcome call is skipped.

**3. The phone apps promised "أرسلنا لك تفاصيل التفعيل على واتساب".**
Why: the text assumed the backend's welcome message. Change: in manual mode they ask the business to contact FeedTech
on WhatsApp, still without a word about paying (the store rule TC-WIDGET-046 checks).

**4. "نسيت كلمة السر" needed the backend, and the support number could not be read before signing in.**
Why: password resets went through the backend's WhatsApp code, and `config` was readable only when signed in.
Change: in manual mode it opens a WhatsApp chat with customer service, whose number is in the public plan
(`config/subscription` is readable by anyone: it holds only the price and contact details); staff reset with
`node admins.mjs user-password --phone 01…`.

**5. Numbers that already have an account would not be refused.**
Why: `phoneIndex` is new and only new profiles write it. Change: step 4 of `tool/rollout-subscriptions.mjs` lists
every existing phone account (tested in `tool/rollout.test.mjs`).

**6. Two dashboard pages would have had the same name.**
Why: the account activation page was already called "طلبات التفعيل", the name the new code requests page needs.
Change: activation is now "تفعيل الحسابات" in the menu, the page and the docs.

**7. The sign-up screen kept listening to its request after the code was accepted.**
Why: the live status was only stopped when the screen closed, which happens after the profile questions. Change: it
stops as soon as the code is accepted. (The Firestore emulator showed it: deleting the watched request in the test
cleanup failed with an error 500.)

**8. Going back from the password step and asking again could never succeed.**
Why: the rules let `phoneVerifications/{uid}` be created but not replaced, so after a first proof every later right
code was refused, and the app, which cannot read the code, called it wrong. Found on the Android emulator. Change: the
same proof (a saved try with a valid, unused code for that phone) may now replace the record, for the same number or
another; tested in `tool/rules.test.mjs`.

## Verification papers on the free plan (14 Dec 2026)

### Problems found and fixed

**1. Papers could never be sent on the free plan.**
Why: they went to Cloud Storage, which a Spark project cannot use, so `FeatureFlags.papers` stayed off and staff could
only give the badge by hand. Change: each page is shrunk and watermarked on the phone and stored in Firestore
(`verification/{uid}/files`, at most 900 KB); the papers are on for everyone. The Cloud Storage version is kept
behind `FeatureFlags.papersInStorage`.

**2. The demo test failed after the activation rules.**
Why: the rules now require the `phoneVerified` claim and an active `accounts/{uid}`, and the test's demo users had
neither, while production has both since the rollout. Change: the test gives them both, as production does.

**3. "Higher in the market" was promised but not true.**
Why: the market order never looked at the badge. Change: at the same price a verified seller comes first (cheapest
and nearest sorts); the sign-up and papers screens promise exactly that, no more.

**4. A business saw its own new badge only after restarting the app.**
Why: the list of verified businesses is read once per session. Change: your own badge follows your profile live.
Other businesses still see it from their next start (written as a shortcut in `lib/features/profile/domain/me.dart`).

**5. The negotiation and order lists and the contact card had no badge.**
Why: they printed the company name directly instead of the shared badge. Change: they show `VerifiedBadge` like the
other places.

**6. On a long form, "what is missing" appeared out of sight.**
Why: the message was placed under the last field of a scrolling list, so on the papers form (and the papers step
of sign-up) a tap on the button only gave a vibration. Change: the message now shows right above the button, on
every sign-up step and on the papers screen. Found by the phone test.

### Decisions to know about

- **A verified business cannot send new papers.** The badge stays tied to the papers staff checked. To accept new
  ones, staff remove the verification (with a reason); the business then sends again.
- **Removing the badge is a refusal with a reason**, so the business sees why and can send new papers.
- **Nothing is lost once "أرسل للمراجعة" is tapped:** the request and all its pages are one Firestore batch, which the
  phone keeps and finishes after the app is closed or the network returns. Photos chosen but not sent yet are not
  kept; the business picks them again.
- **The old review fields stay:** `moderation/{uid}` still holds `papers`, `papersAt` and `papersReason` from before;
  nothing reads them and nothing deleted them. The demo shows the new queue after `tool/seed-demo-prod.mjs` runs again.

## Problems found and fixed

**1. Old accounts would have been locked out by the new password rule.**
Why: every existing account signs in with a 6-digit PIN, and a sign-in form that demanded 8 characters with letters
would refuse it. Change: the sign-in form accepts whatever was typed (`Validate.signInPassword`); only a *new* password
must be strong (`Validate.strongPassword`). After a sign-in with a weak password the app asks once, per account and
phone, for a stronger one, with "لاحقاً" to skip (`askStrongerPassword`).

**2. The stronger-password prompt could open twice.**
Why: the gate rebuilds several times after sign-in, and each rebuild scheduled the prompt again.
Change: the prompt clears `Me.weakPassword` before it opens and returns at once when it is already cleared.

**3. A head manager could not refuse a waiting account.**
Why: the rules let only the owner set `rejected`, but the spec gives activate, renew and reject to the owner and the
head manager. Change: any admin (owner or manager) may move `pending` or `expired` to `rejected`; refusing an active
account and suspending stay owner-only. The backend checks the same roles before it writes.

**4. A business could have written a profile for a phone it never proved.**
Why: phone + password sign-up without a code would let anyone claim any number. Change: the backend sets the
`phoneVerified` claim only after a WhatsApp code; the rules require it for every profile create and update.
`tool/rollout-subscriptions.mjs` gives the claim to the accounts that existed before, so nobody is locked out.

**5. One business could be only a factory, a trader or a supplier.**
Why: many are two or three at once. Change: the profile holds `kinds` (1 to 3); `kind` (the first, in a fixed order)
and `role` (buy, sell or both, the union) stay, so matching, filters and old app builds keep working.
`tool/migrate-roles.mjs` fills `kinds` for existing profiles; running it twice changes nothing.

**6. The price lived in two places.**
Why: the dashboard's fee was in `settings`, while the app and WhatsApp need the same number. Change: one document,
`config/subscription`, read by the app, the backend and the dashboard; the dashboard's الإعدادات writes it.

**7. Integration tests would all have stopped at the activation screen.**
Why: their test businesses had no `accounts` record and no `phoneVerified` claim. Change: the harness creates each
one active for 30 days, with the claim and a real password; `EmulatorBackend` plays the backend's part on the
emulators (code 123456), so sign-up and reset are tested through the real screens.

**8. A harness method called itself by accident.**
Why: inside `EmulatorBackend`, `signIn(...)` resolved to the harness's top-level `signIn` helper, not the inherited
method (Dart lets a library function shadow an inherited name). Change: `super.signIn(...)`.

**9. A static flag leaked between widget tests.**
Why: `Me.weakPassword` survived from one test to the next and changed what the next one saw. Change: `Me.clear()`
resets it, and no test depends on its earlier value.

**10. Backend tests failed on timing.**
Why: Firebase stores "sessions valid after" in whole seconds, so a sign-in in the same second as a password reset
looked revoked; and the per-IP send limit answered 429 to later tests. Change: the reset test waits just over a
second before it checks the old session, and each test uses its own IP and phone numbers.

**11. The daily job needed an index Spark could not build in time.**
Why: a query on `accountStatus` and `expiresAt` together needs a composite index. Change: the job reads active
accounts and filters the dates in code (`backend/src/cron.mjs`, marked as a shortcut to replace with the index past
a few thousand accounts).

**12. The app crashed when a waiting business signed out.**
Why: the market's live counters (`Activity`) were created on first use, and a pending account never uses them, so
the first use was in `dispose()`, after sign-out, where reading the signed-in user failed. The broken widget tree
then stopped every later screen (found by the emulator tests). Change: `ProfileGate` creates them only in the
market and disposes them only if they exist; TC-INT-001 now signs out from the waiting screen and back in.

## Decisions to know about

- **Payment details only on the web app.** Google Play and the App Store do not allow pointing to a payment outside
  them, so the phone apps show "فعّل حسابك" with no price, link or "دفعت", and say the details came on WhatsApp.
- **Existing businesses get one free month** from the rollout date, then pay like everyone else. Demo accounts keep
  no end date.
- **`OTP_ENABLED=false` is for the emulators only.** Without a code there is no `phoneVerified` claim, and the rules
  refuse the profile.
- **`config/subscription` is written by the owner only**, stricter than "admins": the price is the owner's call.
- **"دفعت" does not push a notification to staff.** It sets `paymentClaimedAt`; the dashboard puts those accounts first
  and counts them. Staff check the transfer on WhatsApp.
- **"Don't appear to others":** a pending, ended or refused business cannot read or write the market, and the daily job
  takes the live ads of ended accounts off the market. Its profile stays readable to members, because the lists that
  show sellers read profiles by id.
- **Reminders:** WhatsApp and in-app, 3 days before the end and on the day, at 10:00 Cairo, once each (recorded in
  `reminders`). The rules block an ended account at its end time whether or not the job has run.
- **The refusal reason is never sent to the business**; it stays in the dashboard's log. The WhatsApp refusal is a
  polite fixed text with the support number.
- **The welcome message may be classed as Marketing** by Meta (18 times the price). The text avoids offers and
  discounts to stay Utility; `backend/templates.md` says what to change if Meta moves it.

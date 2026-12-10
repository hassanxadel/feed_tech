# Fixes and decisions: WhatsApp sign-up, passwords, several kinds, the monthly subscription

Each entry: the issue, why it mattered, and what changed. Newest work first.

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

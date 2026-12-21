# Security test report (21 Dec 2026)

The record of the security tests run on FeedTech on 21 December 2026: scope, method, every attack with its result
before and after the fixes, the other checks, and the read-only checks of production after the deploy. The findings,
accepted risks and your console steps are in [SECURITY.md](SECURITY.md); the full test run is in
[TEST_REPORT.md](TEST_REPORT.md).

## Result

**Eleven attacks on the database rules: all refused after four fixes.** S-06, S-08, S-10 and S-11 succeeded against
the earlier rules; the fixed rules are live since f89bd4f. The web sites now send security headers (checked live).
No secret is in the repository or its history. Production was only read, never written.

## Scope and rules of engagement

- **Target:** the owner's own project: the FeedTech app and dashboard, `firestore.rules`, `storage.rules`, the
  backend in `backend/` (not live), the Apps Script mailer, and the hosting sites of `feedtech-prod`.
- **Authorised by the owner** on 21 Dec 2026.
- **Writes, deletes, floods and brute force:** only on the local Firebase emulators (Auth, Firestore, Storage),
  loaded with the real rules files.
- **Production:** read-only requests with no sign-in, and page loads. No load or flood test, no change to data.
- **Third parties** (Meta/WhatsApp, Apple, Google, InstaPay): not attacked.

## Method

Each attack is a test in `tool/pentest.test.mjs`, run with `@firebase/rules-unit-testing` against the Firestore
emulator and the real `firestore.rules`. The tests sign in the way the app does, with the same claims, as five
actors:

- a victim business;
- an attacker business, active and phone-proved;
- a suspended business;
- a business waiting for activation;
- an anonymous sign-in (the one used to ask for a code).

An attack passes when the rules refuse it. A few tests also check that the honest version of the same action still
works, so a fix cannot simply block everything.

The proof that a fix matters: each fixed attack was run against the rules from before its fix and succeeded there.
For S-11 this was run again on 21 Dec 2026 against the previous rules. The run failed with "Expected request to
fail, but it succeeded", and passes on the fixed rules.

## Attacks

| ID | Attack | Before | After | Fix |
|---|---|---|---|---|
| S-01 | Read another business's phone (`users/{x}/private`), account record, papers, notifications and negotiations; a collection-group query over every `private` document | Refused | Refused | — |
| S-02 | Read OTP codes and requests, the staff list, the activity log, payment records | Refused | Refused | — |
| S-03 | With an anonymous sign-in: read the market | Refused (only "does this phone have an account", on purpose: R-01) | Refused | — |
| S-04 | With an account waiting for activation: read the market | Refused | Refused | — |
| S-05 | Make yourself staff, active or verified; change the subscription price or app config; write the activity log | Refused | Refused | — |
| S-06 | Suspended: delete your account record and make a new pending one, so staff no longer see the suspension | **Succeeded** | Refused | 4378424 |
| S-07 | Edit or delete another business's ad; move your own ad to another's `sellerId` | Refused | Refused | — |
| S-08 | Publish an ad or a request under another company's name or logo | **Succeeded** | Refused; a business that renamed itself can still renew its old ad | 4378424 |
| S-09 | Oversized text, negative or huge numbers, wrong types, extra fields | Refused | Refused | — |
| S-10 | From one sign-in, ask for codes for many numbers in a day, so staff WhatsApp strangers from the business number | **Succeeded** (10 of 10 numbers queued) | 7th refused (6 a day per sign-in) | 4378424 |
| S-11 | Report a business's ad, or the business, naming a third business as the owner, so staff would suspend the wrong one | **Succeeded** | Refused: the owner must be the ad's seller, the request's buyer, or the reported business | 4378424 |

S-11 was found by an automated review of the moderation commit, not by the first attack list; it was added to the
suite with its fix.

## Other checks

| Area | How | Result |
|---|---|---|
| Web security headers (H-01) | The Hosting emulator sends no custom headers, so the policy was tested by adding it to a copy of the production build and loading it, then signed in on the emulator build. After the deploy, the live headers were read | Before: no CSP or anti-framing on the app. After: both sites send them (table below). The first try blocked Firebase's own inline scripts; fixed before the deploy (R-08) |
| Secrets in the code | `git grep` of the working tree and `git log -p` of the whole history, for keys, tokens, passwords, service-account files, `.p8`, `.p12`, keystores | None. Only Firebase API keys (public identifiers) and the placeholder in `backend/.env.example`; `.gitignore` covers the secret file types |
| Dependencies | `npm audit` in `backend/` and `tool/`; `flutter pub outdated` | backend: 8 moderate (`uuid` via `firebase-admin` 13). tool: 5 high, 8 moderate (`@grpc/grpc-js`, `websocket-driver` via `firebase` 11). Flutter: minor updates only. Accepted as R-07: local scripts and a backend that is not live; the fixes are major upgrades |
| Backend (`backend/`) | Code review | ID tokens checked with revocation; the cron secret compared in constant time; CORS per route |
| Apps Script mailer | Code review | No web endpoint; its key in Script Properties |
| Script injection | Code review | Both sites are drawn by Flutter, with no HTML built from data; CSV cells starting with `= + - @` are escaped; Excel cells are text, never formulas |
| Crashes from bad data | Code review | Parsers read optional fields with defaults; the rules type-check every field the app writes |
| Mobile | Info.plist, AndroidManifest | iOS: no App Transport Security exceptions, no tracking. Android: `allowBackup` was on, so a backup could copy the signed-in session (M-01); now off |
| Logs | Code search | No phone number, code or password printed |
| Data loss (D-01, D-02) | TC-BACKUP-001/002 and TC-REVIEW-001 on the emulator | Nightly encrypted backup; restore lists unless `--apply` and never deletes; the demo cleanup lists unless `--apply`, and never touches real accounts or the App Review account |

## Production after the deploy (read only)

Checked after the deploy of 234763e:

| Check | Result |
|---|---|
| Read `users`, `accounts`, `reports`, `otpRequests` without signing in (Firestore REST) | All refused: PERMISSION_DENIED |
| App site headers | CSP with `frame-ancestors 'self'`, X-Frame-Options SAMEORIGIN, nosniff, strict-origin-when-cross-origin, HSTS, Permissions-Policy, COOP |
| Dashboard headers | CSP with `frame-ancestors 'none'`, X-Frame-Options DENY, nosniff, no-referrer, HSTS, Permissions-Policy, COOP, X-Robots-Tag noindex |
| Both sites load under the policy | No console errors |
| The live files are the ones built and tested here | `main.dart.js` hashes match on both sites |

## Not tested

- **App Check enforcement:** it is not on yet (R-06; the step is in SECURITY.md).
- **Firebase's own limits on sign-ins and sign-ups:** testing them needs a flood on production, which is out of
  scope.
- **The backend on Netlify:** it is not live, so only its code was reviewed.
- **Meta, Apple, Google and InstaPay:** out of scope.

## Running the attacks again

With the emulators running, in the `tool` folder:

```powershell
node --test pentest.test.mjs
```

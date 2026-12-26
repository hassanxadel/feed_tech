# Fixes and decisions: WhatsApp sign-up, passwords, several kinds, account activation

Each entry: the issue, why it mattered, and what changed. Newest work first.

## The new home page, red counts and "كمّل بياناتك" (26 Dec 2026)

Home from the top: a bar that never moves (logo, name, bell), the greeting with the company's photo, "اطلب بضاعتك" and
"اعرض بضاعتك" as large cards that shrink into pinned pills, "كمّل بياناتك", the banners, the prices as a grid, the newest
ads, and a short "خدماتنا" that opens the new page "عن فيد تك". What a profile misses is worked out in one place
(`completeness`, lib/features/profile/domain/completeness.dart) for the card, حسابي and the notification.

Found and fixed on the way:

**1. A price row ran out of its box on 360 px phones**, the most common Android width. Why: the price, the sparkline and
the change had fixed widths side by side. Change: the grid's lines shrink to their box (TC-WIDGET-127).

**2. A banner's button and text ran over each other on small phones and with large text.** Why: the banner's height is
fixed, its text was not. Change: both get smaller where there is no room (TC-WIDGET-127).

**3. The bar's buttons broke for a moment while a page opened** ("No Material widget found", in debug builds). Why: on the
iPhone's navigation bar they fly above both pages, outside the page that draws their touch effect. Change: `LabeledIcon`
brings its own, for every screen (TC-WIDGET-118).

**4. Counts were gold, like the cards that only decorate.** Why: one colour had two meanings, so a new notification did not
stand out. Change: `C.alert` (red) for every count, in the app and the dashboard, and for unread notifications.

**5. "كمّل بياناتك" would have rung the phone.** Why: the push sender sends every new notification. Change: it leaves this
type out (TC-PUSH-04). The Apps Script copy needs the new `push-payload.js` pasted once (docs/NOTIFICATIONS.md).

## The keyboard closes everywhere, and notifications reach a closed app (26 Dec 2026)

### The keyboard

One rule for the app and the dashboard, in one place (`KeyboardFrame`, lib/core/widgets/keyboard.dart, around both
apps): every keyboard closes with a tap anywhere outside the field, and with "✓ تم" on the bar above it. The bar also
has arrows to the previous and next field. A new field gets both without asking; TC-UNIT-113 and 114 fail if one is
added outside the rule.

**1. A tap outside did nothing in the phone apps.** Why: Flutter's fields close on an outside tap in browsers, but on
Android and iPhone they ignore a touch. Change: one listener for the whole app hears every touch outside a field.

**2. Numbers, phones and notes had no key to close the keyboard.** Why: the iPhone's number pads have no "done" at all,
and in a note of several lines that key starts a new line. Change: the bar with "✓ تم", the same above every keyboard.
On an iPhone in Safari, Safari's own bar with ✓ is there already, so ours is not drawn twice.

**3. The keyboard covered the main button.** Why: a page's bottom bar stays behind the keyboard in Flutter, and the
report sheet's button did too on a small phone. Change: the bottom bar and the sheets rise above the keyboard and its
bar, and a page whose button scrolls keeps it in sight under the field.

**4. "Next" stopped at the eye button of a password**, which closed the keyboard instead of going to the next field.
Why: Flutter's "next" goes to anything that can have the focus. Change: it goes to the next text field only.

**5. Amounts.** The dashboard's fee refused Arabic digits (its filter allowed 0-9 only), and the app's number dialog
ignored a fraction without a word. Now both read Arabic digits and round a fraction (TC-UNIT-115).

**Every input in lib/.** ✓: tested on the screen itself (TC-WIDGET-104 to 113) with a stand-in keyboard. ✓*: checked in
the code, not by a test of that screen. "no button": the screen has no main button, the results change while typing.

The app:

| Screen | Field | Keyboard | Its own key (textInputAction) | Tap outside closes | "✓ تم" closes | Main button visible |
|---|---|---|---|:-:|:-:|:-:|
| الدخول | رقم الهاتف | phone | next | ✓ | ✓ | ✓ |
| الدخول | كلمة السر | text (password) | done: signs in | ✓ | ✓ | ✓ |
| حساب جديد، نسيت كلمة السر، تأكيد الرقم | رقم الموبايل | phone | done: asks for the code | ✓ | ✓ | ✓ |
| الكود | 6 أرقام | number (one-time code) | done; the 6th digit confirms and closes | ✓ | ✓ | ✓ |
| كلمة سر جديدة | كلمة السر، ومرة أخرى | text (password) | next, done | ✓ | ✓ | ✓ |
| بيانات الشركة بعد التسجيل | الاسم، اسم الشركة | text | done: next step | ✓ | ✓ | ✓ |
| ربط Google أو Apple بحساب موجود | كلمة السر | text (password) | done: confirms | ✓ | ✓ | ✓ |
| طرق الدخول: كلمة السر | الجديدة، ومرة أخرى | text (password) | next, done | ✓ | ✓ | ✓ |
| اختيار المكان (كل النماذج) | بحث | text | search | ✓ | ✓ | ✓ (no button) |
| نافذة الرقم (كل سعر وكمية ومبلغ) | الرقم | decimal | done | ✓ | ✓ | ✓ |
| إعلان جديد أو تعديله | المواصفات، ملاحظات | text, several lines | newline | ✓ | ✓ | ✓ |
| طلب شراء | المواصفات، ملاحظات للبائعين | text, several lines | newline | ✓ | ✓ | ✓ |
| عرض على طلب | ملاحظة | text, several lines | newline | ✓ | ✓ | ✓ |
| السوق | بحث | text | search | ✓ | ✓ | ✓ (no button) |
| كشف حساب عميل: اختيار العميل | بحث | text | search | ✓ | ✓ | ✓ (no button) |
| الطلبية: دفعة أو ملاحظة خاصة | ملاحظة | text, several lines | newline | ✓ | ✓ | ✓ |
| إبلاغ عن إعلان أو نشاط | التفاصيل | text, several lines | newline | ✓ | ✓ | ✓ |
| بيانات الشركة (حسابي) | اسم الشركة، الاسم | text | next | ✓ | ✓ | ✓ |
| بيانات الشركة (حسابي) | نبذة | text, several lines | newline | ✓ | ✓ | ✓ |
| حذف الحساب | كلمة السر | text (password) | done: closes only, never deletes | ✓ | ✓ | ✓ |
| توثيق الحساب | رقم السجل، رقم البطاقة | number | next, done | ✓ | ✓ | ✓ |

The dashboard:

| Screen | Field | Keyboard | Its own key (textInputAction) | Tap outside closes | "✓ تم" closes | Main button visible |
|---|---|---|---|:-:|:-:|:-:|
| الدخول | البريد | email | next | ✓ | ✓ | ✓ |
| الدخول | كلمة المرور | text (password) | done: signs in | ✓ | ✓ | ✓ |
| تغيير كلمة المرور | الحالية، الجديدة، مرة أخرى | text (password) | next, next, done | ✓ | ✓ | ✓ |
| المستخدمون، المشتركون | بحث | text | search | ✓ | ✓ | ✓ (no button) |
| سبب الرفض أو الإيقاف أو الإخفاء (كل القرارات) | السبب | text, several lines | newline | ✓ | ✓ | ✓ |
| تفاصيل الحساب | ملاحظة داخلية | text, several lines | newline | ✓* | ✓* | ✓* |
| الإعدادات | الرسوم الشهرية (switched off on Spark) | decimal | done: saves | ✓* | ✓* | ✓* |
| المشرفون: إضافة مدير (switched off on Spark) | الاسم، البريد | text, email | next, done | ✓* | ✓* | ✓* |
| المشتركون: اختيار حساب (switched off on Spark) | بحث | text | search | ✓* | ✓* | ✓ (no button)* |

Also seen with the real Android keyboard (emulator, Android 13) on sign-in: both ways close it, and "دخول" stays
visible. Once, on the first keyboard after the emulator started, the bar was missing in the first seconds; it was there
in every one of five later tries, also with the keyboard app restarted. Not yet checked on a real iPhone.

### Notifications

Push notifications for the App Store, Google Play and the web: [docs/NOTIFICATIONS.md](docs/NOTIFICATIONS.md).

**6. Nothing reached a closed app.** Why: a push needs a server to send it, and on Spark no Cloud Function runs. The app
showed a local notification only while it still ran in the background. Change: the Apps Script that sends the sign-up
codes now sends the pushes too, every minute, through FCM, with the same payload code as the Cloud Function. One switch
(`config/app.notifications`) says who sends, and each document is marked `pushedAt` before it is sent, so nothing
arrives twice. The local notifications and their package are gone.

**7. The Cloud Function would have deleted every working token.** Why: its web link was "/"; Firebase takes only a full
https link there and refuses the whole message with `invalid-argument`, which the function read as "this device is
gone". Change: a full link, and a token is removed only when Firebase says the device is gone or the token is not one
(TC-PUSH-05, 08).

**8. Android asked for the phone number again each time the app opened.** Why: Android gives a saved sign-in back with
an empty phone number, not a missing one, and the app took "" for the answer instead of looking at the login name. A
tapped notification opened the "أكّد رقم موبايلك" screen. Found by tapping a real notification on the emulator. Change:
`phoneOf` treats empty as missing (TC-UNIT-117).

**9. A tap that started the app could open the activation popup for an active account.** Why: the tap was handled before
the account had loaded, and until then every account counts as not active. Change: it waits for the account.

**10. Signing out could leave the phone's token behind**, so the next person on that phone saw the last one's news. Why:
the token was removed only if notifications had started without an error. Change: it is always removed at sign-out.

**11. A tapped web notification only brought the site forward.** Why: Firebase's own click handler ran, not ours. Change:
ours is registered first, and opens the order itself. A new version of the service worker now takes over at once, on
installed devices too.

**12. The lock screen showed prices and quantities.** Change: what happened, the other company and the product only; any
long number is cut (TC-PUSH-03).

**13. Staff could open the push tokens of any business.** Why: the rule that lets the dashboard look phone numbers up
covered the whole private folder. Change: staff read the phone number document only (TC-RULES-PUSH-03). A list query
still could: rules cannot separate two documents of one query. A token is useless without the service account's key.

## The free part, the market for activated accounts, and no payment words in the app (25 Dec 2026)

Every account whose phone is proved now gets into the app at once: home, البورصة (daily averages, the trend chart and
the change), حسابي, notifications, settings, support, privacy and terms, verification papers and account deletion.
The market and the requests (ads, search, product pages, each factory's prices, other businesses' profiles, buy and
price requests, offers, negotiations, orders, contact cards, the Excel export) open once staff activate the account,
and close the moment its end passes. There is no free trial. The old wall became the popup on locked tabs and
screens, and a card in حسابي. The app names no price, plan or way to pay on any platform: activation is asked for on
WhatsApp (`activationRequestedAt`, "طلب التفعيل" in the dashboard), and its details are sent there.

**1. البورصة showed single sellers' prices and read every live ad.** Why: today's figure was computed in the app
from the live ads, with the lowest and highest ad (one seller's price each) and averages per origin. An account that
is not active may not read ads, and the free part must name no factory's price. Change: البورصة reads only the saved
daily averages (`prices/{id}`): the latest day, its change since the day before and the 30-day chart. An active
account's app saves today's averages from one listener on the live ads (in ProfileGate, not the filtered, paged
market list). An average of one or two sellers would still be one seller's price, or let either work out the
other's, so a day is saved only for a product priced by 3 different sellers, each counted once so one seller's
many ads cannot carry it (`publicAverages`). Today's figure was also rewritten at every change of the ads: anyone
watching it move could work out the price of the seller who just joined. Now it is saved once a day, the first
figure, and the rules refuse a second. Days saved before this change stay as they are: the rules never let a past
day change. Any active app still writes today's figure (only today's, once, in the price range), and phones on an
older build still write it the old way until updated: moving it to a scheduled job needs Cloud Functions, so the
Blaze plan. TC-WIDGET-037, 038, 094, TC-UNIT-112, TC-RULES-ACT-06.

**2. The market and طلباتي tabs were built for every account.** Why: the tabs stay alive in an `IndexedStack`, so the
market listened to the ads as soon as حسابي or home showed, even for an account that would be refused. Change: until
the account is active those tabs are a placeholder with the activation panel, the tab bar shows a small lock and opens
the popup, and every screen of the market (21 of them carry `MembersOnly`) opens the popup instead, whether reached
by a tab, a home shortcut, a notification, a banner or an `?order=` link. An open popup closes by itself when staff
activate the account. TC-WIDGET-094, 095, 100.

**3. An expired account could not send verification papers or its logo.** Why: those writes needed an active
account or a new one still signing up. Change: `freeWriter()` in firestore.rules allows them for pending, active and
expired accounts that proved their phone and are not suspended. TC-RULES-ACT-02.

**4. The demo accounts would have been pending.** Why: the demo seed wrote no `accounts/{uid}` record, and without
one an account is pending (production had a record only for some of them). Change: tool/demo-data.mjs gives every
demo account an active record for a year. The App Store reviewer account was already active until 23 Dec 2027.

**5. Android and the web still showed the price, the plan name and InstaPay.** Why: only the iPhone build had the
"quiet" mode (`AppEnv.quietPayment`, `IOS_EXTERNAL_PAYMENT_UI`); Google Play's payments policy asks the same.
Change: one panel for every platform with no price, plan or payment link, a WhatsApp button with the message filled
in, "تحديث", sign-out and deletion. `PAYMENT_GATE_ENABLED`, `IOS_EXTERNAL_PAYMENT_UI`, `quietPayment` and the "دفعت"
button are gone, and so are the plan's price and InstaPay fields in the app. The renewal reminders now say the account
needs activating again, with no call to pay. TC-WIDGET-096 to 099, 103, TC-UNIT-111 (a scan of lib/ that fails on
any of those words outside the payment tracking between traders).

**6. The support WhatsApp button waited for the number before opening the chat.** Why: on iPhone, Safari and an
installed web app refuse to open another app after a wait, the same problem the dashboard's WhatsApp button had.
Change: `SupportLink` loads the number first and is a real link, followed inside the tap (wa.me on Android and the
web, `whatsapp://` on iPhone). It is the only WhatsApp button for support: the activation button is the same widget
with its own label and message, and without a number in `config/subscription` it says "تواصل معانا من صفحة الدعم".
TC-WIDGET-054, 101.

**7. A narrow phone cut the activation panel's last row.** Why: the theme gives text buttons a wide minimum, so
"تسجيل الخروج" and "حذف الحساب" side by side overflowed a 400-pixel popup. Change: they wrap.

### Decisions to know about

- Refused and suspended accounts keep the full wall: those are staff decisions, not a missing activation.
- An account that is not active still reads its own documents (its ads, requests, price requests, negotiations,
  orders and photos): deleting the account must find them to remove them and its phone number. The screens that show
  them stay locked, and home's "بانتظار ردك" card opens the popup. Other businesses' ads, requests, profiles and price
  history need an active account.
- Home shows the latest ads to active accounts only; the others see a card that opens the popup.
- Staff still see "في انتظار الدفع" in the dashboard: the dashboard is not the app, and the payments history and
  Activate/Renew stay. The WhatsApp messages sent outside the app (the plan card, the activation and reminder
  messages) are unchanged.
- The home banner for accounts that are not active is made in code: tool/banner-ads (HTML and SVG, rendered with
  Edge by `make.py`), hosted in web/banners like the other banners.

## Sign in with Google and Apple, and pull-to-refresh (23 Dec 2026)

docs/APPLE_SIGN_IN.md has how sign-in with Google and Apple works, the switch (`config/auth`), and the steps left
for Apple.

**1. Pull-to-refresh did not reload, and one list never even tried.** Why: the page "refreshed" by giving its
content a new key. The market's ads come from a controller that the key does not touch, so a pull spun for 0.6 s and
changed nothing. The other lists were rebuilt with the same Firestore stream, and a Firestore stream shares one
listener while anyone listens: the new list joined it before the old one left, so no fresh read started, and the
list could sit on its skeleton until something changed. Change: a pull now makes every `Live()` cancel and listen
again, which starts a new listener read from the server, keeping its rows on screen meanwhile (one spinner, the
page's). The market starts again from the first page. The month summary, customers and suppliers, حسابي
(subscription and papers) and the dashboard lists reload too. It ends with "تم التحديث", or with what went wrong (no
internet, or the server's error). TC-WIDGET-087 to 091.

**2. On iPhone, pull-to-refresh never showed on the main screens.** Why: their large title stretched to fill the pull,
so the refresh control below it got no room. Change: a page that can be refreshed no longer stretches its title on
Apple devices; the other platforms get Android's refresh circle. Both are in the app's green. TC-WIDGET-090.

**3. Google could not sign anyone in, on any platform.** Why, one per platform: Android had no SHA-1 registered, so
`google-services.json` had no OAuth client and Google refuses the app; the iPhone app had no URL scheme for Google's
answer, and Google Sign-In stops the app when the button is tapped without it; and the web uses the site's own
domain for sign-in (for Safari, see lib/main.dart), while the web OAuth client allowed only the `firebaseapp.com`
return address, so Google would answer "redirect_uri_mismatch". Change: the debug SHA-1 and SHA-256 added and
`google-services.json` downloaded again, the URL scheme and `GIDClientID` in `ios/Runner/Info.plist`, and
`https://feedtech-prod.web.app` with its `/__/auth/handler` added to the web OAuth client. There is no release
keystore yet: when there is, its SHA-1 must be added too (docs/APPLE_SIGN_IN.md).

**4. Google's account picker would have said "project-46602944359".** Why: that is the public name Firebase gives a
new project. Change: it is "FeedTech" (Authentication → Sign-in method → Google).

**5. Apple needed a new build to switch on.** Why: a build flag hid the button. Change: the button now follows
`config/auth` in Firestore, which the sign-in screen reads before anyone signs in and only the console can change;
the flag now only says whether the iPhone build has the Apple entitlement. The App Store build shows Google only
together with Apple (guideline 4.8).

**6. A web app left open never learned about a new deploy.** Why: the site has no service worker and is served with
no-cache, so a fresh open always gets the new build, but the home-screen app is rarely opened fresh: it stays in
memory for days. Change: the web build carries a build id (`BUILD_ID`) and the deploy writes the same id to
`/build-id.txt`; every 15 minutes, and when the app comes back to the screen, it reads that file and, if the site's
build is newer, shows "نسخة جديدة متاحة" with "تحديث", which reloads the page. TC-WIDGET-092.

**7. On phones, Google could hand back the last account without asking, and a signed-in phone could link another
Google.** Why: Google's plugin returns the account it still holds instead of showing the chooser, and it kept one
after a sign-in that failed (and after sign-out from a non-Google account); so another person on the same phone
could get it, and "confirm with Google" before deleting the account asked nothing. Linking needed no recent sign-in,
so anyone holding an unlocked, signed-in phone could link their own Google and keep access after a password change.
Change: the chooser shows every time, except to link the account just chosen after its password; sign-out always ends
the plugin's sign-in; linking and unlinking in طرق الدخول need a sign-in from the last 5 minutes, as Firebase asks for
a new password, measured with a fresh ID token's own times (auth_time and iat, set by the server): the first version
used the phone's clock, which its holder can turn back. TC-UNIT-110. Found by the automated security review.

**8. On Android, a pull had to cover about half the screen before the list refreshed.** Why: every page used iOS's
bouncing scroll, also on Android. The bounce gives less movement the further it is pulled, and Android's refresh
circle starts only once the movement reaches a quarter of the list's height, so the finger had to travel about twice
that; a short pull showed the circle and then cancelled it. Change: pages keep the bounce on iPhones, iPads and Macs
and use Android's own scrolling elsewhere (the edge stretches, the list does not bounce), so a pull of a quarter of
the screen refreshes. TC-WIDGET-093.

## App Store review and security audit (21 Dec 2026)

docs/APP_STORE.md has the guideline table and the release steps; docs/SECURITY.md has the attacks and their proofs.

**1. [3.1.1, 3.1.3] The iPhone app showed the 1,800 EGP fee, the InstaPay link and "دفعت".** Why: a digital
subscription unlocked inside an iOS app must use In-App Purchase, and an app may not point to another way to pay.
Change: on iOS (unless the build sets `IOS_EXTERNAL_PAYMENT_UI=true`) the waiting and ended screens and the renewal
reminders say only that the FeedTech team will get in touch, with a WhatsApp button to support: no price, link or
payment action (`AppEnv.quietPayment`, `lib/core/env/app_env.dart`). Web and Android are unchanged. TC-WIDGET-076.

**2. [1.2] Businesses could not report or block each other, and nothing filtered abusive text.** Why: apps with
user-generated content must offer all four. Change: a ⋯ menu on every ad, request and business (report with a reason,
report the business, block), a "النشاطات المحظورة" list in the account menu, a word filter in every free-text field
(`lib/core/utils/word_filter.dart`), and a Reports page in the dashboard where staff hide content or (owner) suspend
the account, each logged. The rules keep reports private and block offers and price questions from a blocked
business. TC-WIDGET-077 to 080 and 082; four rules tests.

**3. [1.2] The terms had no zero-tolerance clause and the app showed no contact.** Change: web/terms.html, section 5,
now bans obscene, abusive, sexual, violent and hateful content with removal and suspension without refund, and says how
reports are handled within 24 hours; the account menu has "تواصل معنا" (support@feedtech.app).

**4. [5.1.1(v)] Account deletion left the block list behind, and could erase a suspension.** Change: deletion also
removes `users/{uid}/blocked`, and keeps the `accounts` record of a suspended business (status only). TC-WIDGET-081.

**5. [5.1.1] Camera and photo purpose strings were Arabic only.** Change: Arabic with English after it
(ios/Runner/Info.plist), so a reviewer reads why the app asks.

**6. [5.1.2] No privacy manifest.** Change: ios/Runner/PrivacyInfo.xcprivacy (no tracking, the data types FeedTech
collects, all for app functionality; UserDefaults reason CA92.1), added to the Runner target.

**7. [2.1] Sharing the Excel file or an order PDF would crash on an iPad.** Why: iPadOS shows the share sheet as a
popover and needs a place to point at; without it UIKit throws. Change: both pass the middle of the screen
(`sharePositionOrigin`, `bounds`).

**8. [2.1] No way for App Review to sign in.** Change: `tool/reviewer-account.mjs` makes an active, verified business
with a password, one ad and one request, never tagged as demo data (the demo cleanup leaves it). TC-REVIEW-001.

**9. [Security S-06] A suspended business could delete its account record and make a new pending one.** Change: the
rules refuse that delete while suspended. **[S-08] Anyone could publish under another company's name or logo.**
Change: an ad or request carries the author's own company and logo (`ownBrand` in firestore.rules). **[S-10] One
anonymous sign-in could ask for codes for any number of phones.** Why: staff would message strangers on WhatsApp,
which risks the business number. Change: at most 6 per sign-in a day (`otpAskers`). **[S-11] A report could name
any business as the owner of what it reports**, so staff could suspend an innocent one. Change: the rules check the
owner against the ad's seller, the request's buyer or the reported business. tool/pentest.test.mjs.

**10. [Security] The app's web site sent no security headers.** Change: both sites send a Content-Security-Policy,
X-Frame-Options, nosniff, Referrer-Policy, HSTS and Permissions-Policy (firebase.json); the dashboard may never be
framed. The page's inline script moved to web/boot.js. Tested on a production build and signed in on the emulators.

**11. [Data loss] No backup, and the demo cleanup deleted unless told not to.** Change: a nightly encrypted backup on
GitHub Actions kept 14 days, with a restore that never deletes (docs/BACKUP.md, TC-BACKUP-001/002); the cleanup now
only lists unless given `--apply`.

**12. [Android] `allowBackup` let adb or a cloud restore copy the signed-in session.** Change: `android:allowBackup="false"`.

**13. [Tests] demo.test.mjs had failed since the Apple rules (9d3657f).** Why: a new profile must claim its phone in
the same batch, and the replay did not. Change: the replay writes the phone index as the app does.

**14. [Release] No way to build for iOS on this Windows computer.** Change: codemagic.yaml (TestFlight on a cloud Mac)
and the Mac steps in docs/APP_STORE.md.

**15. [1.2] The dashboard's Reports page named the product by its internal id ("bran" instead of "ردة").** Found while
walking a report from the app to the dashboard (docs/TEST_REPORT.md, manual checks). Why: staff decide fast from this
card. Change: the card uses the catalogue's Arabic name, as the other dashboard pages do.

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

## Excel export, private payment records and the order PDF (19 Dec 2026)

**1. Orders kept no record of payment.**
Why: `Order.payment` holds only the agreed terms (كاش / تحويل / آجل); nobody could note what was actually paid, so
there was nothing to put in a report. Change: each side keeps its own record in `orderPayments/{orderId}_{uid}`
(amounts, days, method, a private note). `firestore.rules` lets only its owner read or write it, for an order of
theirs; the other side and the staff see nothing (tool/rules.test.mjs).

**2. Orders kept no confirmation day.**
Why: confirming only changed `status` and `updatedAt`, and `updatedAt` moves again at delivery. Change: the seller's
phone writes `confirmedAt` once, right after the confirm batch and apart from it, so confirming still works under the
rules deployed today. Older orders, and orders confirmed before the new rules are live, fall back to `updatedAt`
while still "مؤكدة".

**3. A payment dated tomorrow was accepted.**
Why: the check compared "after midnight tomorrow", so midnight itself passed (found by TC-UNIT-100). Change: anything
not before tomorrow is refused.

**4. The order PDF dropped letters and split boxes.**
Why: Cairo has no isolated "ي" (U+FEF1), which the PDF library needs after ر or ا, so "المشتري" and "إنستاباي" lost their
last letter; and a box that did not fit left its title on page 1. Change: Noto Kufi Arabic (every Arabic form plus Latin,
so the order number and dates stay in order without a fallback font) and boxes that move to the next page whole.

**5. The Android build failed with `share_plus` 12.**
Why: 12.0 reads `flutter.compileSdkVersion` in its Gradle file, which Flutter 3.24 does not give plugins; the web build
does not run Gradle, so only an Android build showed it. Change: `share_plus: ^11.1.0` (same API, BSD-3).

**6. Two `toCsv` copies were about to exist.**
Why: the dashboard had its own in `lib/admin/stats.dart`. Change: one `toCsv` in `lib/core/utils/spreadsheet.dart`,
which `stats.dart` re-exports, so the dashboard and the app write the same CSV.

## Decisions to know about (Excel and payments)

- **Our own .xlsx writer instead of the `excel` package.** That package cannot freeze the header or add a filter.
  `spreadsheet.dart` writes the workbook with `archive` and reads it with `xml` (both MIT). New packages:
  `share_plus` (BSD-3), `pdf` and `printing` (Apache-2.0). `pdf` needs `image` below 4.6, so the lock moved `image`
  from 4.13.1 to 4.5.4.
- **Deploy order: rules, then the apps.** Under today's rules the new app still works: payment records read as
  unpaid, `confirmedAt` is skipped, and account deletion skips payment records. The monthly report reminder needs the
  new rules too (`reminderToSelf` accepts type `report`). The new indexes in `firestore.indexes.json` must be built
  before the export's period queries work in production.
- **The export reads only the business's own records**, one period at a time: orders and negotiations by `parties`,
  ads by `sellerId`, requests by `buyerId`, payments by `owner`. Phones come from the order's contact card, readable
  only once the seller confirmed, as on the order screen.
- **The order PDF downloads the Cairo font at first use** (like the app's own `google_fonts`); offline it says so.
- **The dashboard's lists now export real .xlsx** for a chosen period (users, subscribers, verification requests and,
  on the overview, orders). The overview's own report stays CSV.

## The dashboard's "ولّد الكود وافتح واتساب" did nothing on phones and iPads

- **What happened:** on Android and iPad (in the browser and installed to the home screen) the button only showed
  "فُتح واتساب بالرسالة" and marked the request sent; WhatsApp never opened.
- **Why:** the button first waited for Firestore (making or reading the code), then called `window.open`. Phones and
  installed web apps open another app only from inside the tap; after the wait it was blocked without an error, and
  `window.open` with `noopener` returns nothing either way, so the page could not tell. A laptop's Chrome still
  allows it for a few seconds, which is why it worked there. The list's copy and WhatsApp icons had the same wait.
- **Fix:** the request's page gets the code as soon as it opens (one transaction, so never two codes) and again if
  it runs out while open; the button is url_launcher's `Link` (a real `<a href>`), enabled only once the code is
  saved. "اتبعت" is saved only when the page went out of view; otherwise the page says to use "فتح واتساب يدوياً".
  The rows now open the page. `lib/admin/pages/otp_requests.dart`, `lib/admin/data.dart`, `lib/admin/alerts.dart`.

## On a phone, dashboard cards with a button squeezed their title to one word a line

- **What happened:** on the sign-up codes page on a phone, the notifications card showed its title and instructions
  as a narrow column, one word a line, beside the "فعّل الإشعارات على الموبايل" button.
- **Why:** the shared card (`Box`) always put its buttons in the same row as the title, and the title only got the
  width the buttons left. On a laptop that is most of the row; on a phone a wide button leaves a few letters.
- **Fix:** below 520 px the buttons go under the title (and wrap if there are several). `lib/admin/ui.dart`.

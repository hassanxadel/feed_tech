# FeedTech test cases

Every automatic test of the app. Each case has an ID that also starts the name of the test, so a failed test in a log
leads straight to its description here. `test_automation/run_tests` compares this document with the tests and fails
when they differ: **a new, renamed or removed test is changed here too.**

The latest full run and its results: [TEST_REPORT.md](TEST_REPORT.md).

## Summary

| Feature | Unit | Widget | Integration | Total |
|---|---:|---:|---:|---:|
| Input checks | 7 |  |  | 7 |
| Phone and WhatsApp links | 9 |  |  | 9 |
| Arabic text | 5 |  |  | 5 |
| Profile and papers | 8 | 10 | 2 | 20 |
| Home |  | 8 |  | 8 |
| Ad expiry and renewal | 2 |  | 1 | 3 |
| Market prices | 6 |  |  | 6 |
| Smart matching | 8 |  |  | 8 |
| Search, filters and sorting | 9 |  | 1 | 10 |
| Negotiation and orders | 9 |  | 1 | 10 |
| Publishing ads and requests | 5 |  |  | 5 |
| Hidden prices | 1 |  | 1 | 2 |
| Notifications | 7 | 6 | 1 | 14 |
| Photos | 3 |  |  | 3 |
| Admin dashboard | 14 |  |  | 14 |
| Account activation | 7 | 12 |  | 19 |
| Accounts: sign up, sign in, sign out | 2 | 25 | 4 | 31 |
| Request form |  | 7 | 1 | 8 |
| Ad form |  | 6 | 1 | 7 |
| Ad card |  | 3 |  | 3 |
| Filters sheet |  | 5 |  | 5 |
| Empty and error states |  | 4 |  | 4 |
| Today's prices |  | 2 |  | 2 |
| Contact buttons |  | 7 |  | 7 |
| Reports, payments and Excel | 15 | 6 |  | 21 |
| Reporting and blocking (App Store 1.2) |  | 5 |  | 5 |
| Pull-to-refresh |  | 7 |  | 7 |
| New version on the web |  | 1 |  | 1 |
| The keyboard | 3 | 10 |  | 13 |
| **All** | **120** | **124** | **13** | **257** |

- **Unit** tests check one rule or calculation, without a screen.
- **Widget** tests use one real screen with stand-ins for the server and the phone.
- **Integration** tests use the whole app on an Android phone or emulator, as a user would, against the Firebase
  emulators on the computer. They never touch live data.

## How to run the tests

Everything, with one command and no input (see [test_automation/README.md](../test_automation/README.md) for what is needed):

```
powershell -ExecutionPolicy Bypass -File test_automation\run_tests.ps1     # Windows
bash test_automation/run_tests.sh                                          # Linux, macOS
```

One type only: add `-Tests unit` (Windows) or `--tests unit` (Linux, macOS); also `widget` and `integration`. The results
are in `test_results/<date>_<time>/`: start with `summary.log`. The ready-made test package has the scripts in its own
folder, and runs the unit and widget tests on the phone too.

While writing code, the fast ones straight from Flutter:

```
flutter test                                       # all unit and widget tests
flutter test --plain-name TC-WIDGET-016            # one case
node --test test_automation/report.test.mjs        # the report of the test scripts themselves
```

## Shared test data

- **Sample ad:** yellow corn (ذرة صفراء), Argentine, bulk (صب أرضه), 200 tons, smallest order 10 tons, 25,000 EGP per ton,
  delivery in 1 day, cash or bank transfer, السادات (المنوفية), published 3 hours ago by "المتحدة للحبوب".
- **Sample request** (smart matching): yellow corn, 70 tons, bulk, up to 25,000 EGP per ton, needed the next day, bank
  transfer, السادات (المنوفية).
- **"Now"** in unit tests is 27 November 2026, 10:00. Screens and integration tests use the real clock.
- **Integration tests:** the 20 products in `test_automation/seed.json` are loaded into the emulators first. Every test
  makes its own businesses (random phone numbers, password feed1234, active for 30 days) and deletes them and all their data at the end, so the
  tests run in any order and as often as needed.

## Unit tests

No preparation is needed for the unit tests.

### TC-UNIT-001: Egyptian mobile numbers in every common form

- **Type / feature:** Unit / Input checks
- **Preconditions:** None
- **Steps:** Convert each number to the international form; check one empty and one valid number
- **Test data:** 01012345678, +20 10 1234 5678, 201012345678, 00201012345678, ٠١٠١٢٣٤٥٦٧٨; wrong: 0101234567, 01312345678, 0221234567, "abc", empty
- **Expected result:** Every valid form gives +201012345678; every wrong one gives nothing; an empty field gives an error text
- **Test:** `test/unit/validators_test.dart`, "TC-UNIT-001 Egyptian mobile numbers in every common form"

### TC-UNIT-002: a new password: 8+ characters with letters and digits, on any keyboard

- **Type / feature:** Unit / Input checks
- **Preconditions:** None
- **Steps:** Check each new password and a sign-in with an old PIN
- **Test data:** feed1234, فيدتك١٢٣٤, feed123, 12345678, feedtech, empty; 135790 at sign-in
- **Expected result:** A new password needs 8+ characters with letters and digits, in any script; signing in accepts anything typed, so a 6-digit PIN still works but is not strong
- **Test:** `test/unit/validators_test.dart`, "TC-UNIT-002 a new password: 8+ characters with letters and digits, on any keyboard"

### TC-UNIT-003: amounts: positive, sensible, typed with separators

- **Type / feature:** Unit / Input checks
- **Preconditions:** None
- **Steps:** Check each price and quantity
- **Test data:** Prices 24,900, ٢٤٬٩٠٠, 25000, 50, 0, -5, "abc", the limit + 1; tons 1, 0, -1, none, the limit + 1
- **Expected result:** Only sensible positive amounts pass, with any thousands separator; the rest give an error
- **Test:** `test/unit/validators_test.dart`, "TC-UNIT-003 amounts: positive, sensible, typed with separators"

### TC-UNIT-004: dates: not in the past, end not before start

- **Type / feature:** Unit / Input checks
- **Preconditions:** None
- **Steps:** Check delivery days against a fixed "today"; check two date ranges
- **Test data:** Today 27 Nov 2026; days 26 Nov 2026, 27 Nov 2026, 1 Jan 2028, none; ranges 2 → 1 Dec and 1 → 1 Dec
- **Expected result:** Today passes; a past day, a day too far ahead and no day fail; a range may not end before it starts
- **Test:** `test/unit/validators_test.dart`, "TC-UNIT-004 dates: not in the past, end not before start"

### TC-UNIT-005: text is trimmed and limited

- **Type / feature:** Unit / Input checks
- **Preconditions:** None
- **Steps:** Check texts as required, with a minimum length, and optional
- **Test data:** Spaces only, "  مصنع  ", "أ", a note one letter over the limit, none
- **Expected result:** Spaces do not count as an answer; too short and too long fail; an optional text may be missing
- **Test:** `test/unit/validators_test.dart`, "TC-UNIT-005 text is trimmed and limited"

### TC-UNIT-006: files: allowed types and size

- **Type / feature:** Unit / Input checks
- **Preconditions:** None
- **Steps:** Check file sizes and types
- **Test data:** PDF and JPEG of 1,000 bytes, a ZIP, a PDF one byte over the limit
- **Expected result:** PDF and JPEG pass; another type or a bigger file gives an error
- **Test:** `test/unit/validators_test.dart`, "TC-UNIT-006 files: allowed types and size"

### TC-UNIT-007: check() turns a problem into a ValidationError

- **Type / feature:** Unit / Input checks
- **Preconditions:** None
- **Steps:** Call `check` with no problem and with a problem
- **Test data:** none, "خطأ"
- **Expected result:** Nothing happens without a problem; with one, a ValidationError carries the same text
- **Test:** `test/unit/validators_test.dart`, "TC-UNIT-007 check() turns a problem into a ValidationError"

### TC-UNIT-008: Egyptian mobiles in every way people write them

- **Type / feature:** Unit / Phone and WhatsApp links
- **Preconditions:** None
- **Steps:** Convert each way of writing the number
- **Test data:** 11 forms: with +20, 0020, spaces, dashes, brackets, Arabic digits, without the 0
- **Expected result:** All give 201012345678
- **Test:** `test/unit/phone_test.dart`, "TC-UNIT-008 Egyptian mobiles in every way people write them"

### TC-UNIT-009: Egyptian landlines

- **Type / feature:** Unit / Phone and WhatsApp links
- **Preconditions:** None
- **Steps:** Convert two landlines
- **Test data:** 02 2345 6789, 040 1234567
- **Expected result:** 20223456789 and 20401234567
- **Test:** `test/unit/phone_test.dart`, "TC-UNIT-009 Egyptian landlines"

### TC-UNIT-010: a number with another country code keeps it

- **Type / feature:** Unit / Phone and WhatsApp links
- **Preconditions:** None
- **Steps:** Convert two numbers of other countries
- **Test data:** +966 50 123 4567, 00971501234567
- **Expected result:** The country code is kept: 966501234567 and 971501234567
- **Test:** `test/unit/phone_test.dart`, "TC-UNIT-010 a number with another country code keeps it"

### TC-UNIT-011: missing or impossible numbers give null

- **Type / feature:** Unit / Phone and WhatsApp links
- **Preconditions:** None
- **Steps:** Convert missing and impossible numbers
- **Test data:** None, empty, spaces, "لا يوجد", 0123, +20 10 123, 13 digits, 16 digits
- **Expected result:** All give nothing, so no link is made
- **Test:** `test/unit/phone_test.dart`, "TC-UNIT-011 missing or impossible numbers give null"

### TC-UNIT-012: localPhone: 010… in Egypt, +code elsewhere, stored text kept when unreadable

- **Type / feature:** Unit / Phone and WhatsApp links
- **Preconditions:** None
- **Steps:** Show stored numbers the way people write them
- **Test data:** +201012345678, 201012345678, +966501234567, "غير معروف", none
- **Expected result:** 010… for Egypt, +966… for abroad, unreadable text unchanged, nothing for none
- **Test:** `test/unit/phone_test.dart`, "TC-UNIT-012 localPhone: 010… in Egypt, +code elsewhere, stored text kept when unreadable"

### TC-UNIT-013: call dials the full international number

- **Type / feature:** Unit / Phone and WhatsApp links
- **Preconditions:** None
- **Steps:** Build the call link
- **Test data:** 201012345678
- **Expected result:** tel:+201012345678
- **Test:** `test/unit/phone_test.dart`, "TC-UNIT-013 call dials the full international number"

### TC-UNIT-014: wa.me has digits only and the message encoded (spaces as %20, % as %25)

- **Type / feature:** Unit / Phone and WhatsApp links
- **Preconditions:** None
- **Steps:** Build the wa.me link with a message
- **Test data:** 201012345678, a message with spaces and "46%"
- **Expected result:** https://wa.me/201012345678?text=…, spaces as %20 and % as %25, and the message reads back unchanged
- **Test:** `test/unit/phone_test.dart`, "TC-UNIT-014 wa.me has digits only and the message encoded (spaces as %20, % as %25)"

### TC-UNIT-015: the WhatsApp app link carries the same number and message

- **Type / feature:** Unit / Phone and WhatsApp links
- **Preconditions:** None
- **Steps:** Build the WhatsApp app link
- **Test data:** The same number and message
- **Expected result:** whatsapp://send with that number and message
- **Test:** `test/unit/phone_test.dart`, "TC-UNIT-015 the WhatsApp app link carries the same number and message"

### TC-UNIT-016: every message says where it comes from

- **Type / feature:** Unit / Phone and WhatsApp links
- **Preconditions:** None
- **Steps:** Build the ready message
- **Test data:** "طلبية ذرة صفراء - 70 طن"
- **Expected result:** A greeting that names the FeedTech app and the order
- **Test:** `test/unit/phone_test.dart`, "TC-UNIT-016 every message says where it comes from"

### TC-UNIT-017: reads numbers from any keyboard, with thousands separators

- **Type / feature:** Unit / Arabic text
- **Preconditions:** None
- **Steps:** Read amounts and digits
- **Test data:** 24,900, ٢٤٬٩٠٠, ۲۴۹۰۰, " 24 900 ", 24.5, -5, "طن"
- **Expected result:** The first four give 24900; fractions, negatives and words give nothing
- **Test:** `test/unit/arabic_test.dart`, "TC-UNIT-017 reads numbers from any keyboard, with thousands separators"

### TC-UNIT-018: folds the letters people mix up

- **Type / feature:** Unit / Arabic text
- **Preconditions:** None
- **Steps:** Normalize words that people spell differently
- **Test data:** الإسماعيلية / الاسماعيليه, أرجنتيني, آمنة, مصطفى, ذُرَةٌ, ذرـــة, "كسب صويا ٤٦٪", "  Soy   MEAL "
- **Expected result:** Alef, ta marbuta, ya, diacritics, tatweel, digits, capitals and spaces are unified
- **Test:** `test/unit/arabic_test.dart`, "TC-UNIT-018 folds the letters people mix up"

### TC-UNIT-019: every word must appear, in any order and any spelling

- **Type / feature:** Unit / Arabic text
- **Preconditions:** None
- **Steps:** Search an ad's words
- **Test data:** "الذره", "ارجنتيني السادات", "منوفيه ذرة", "برازيلي", spaces
- **Expected result:** Found in any order and spelling, also with "ال"; a missing word is not found; an empty search finds all
- **Test:** `test/unit/arabic_test.dart`, "TC-UNIT-019 every word must appear, in any order and any spelling"

### TC-UNIT-020: Arabic counting agrees with the number

- **Type / feature:** Unit / Arabic text
- **Preconditions:** None
- **Steps:** Count ads in words
- **Test data:** 1, 2, 7, 10, 11, 57, 100, 103, 111
- **Expected result:** The Arabic noun agrees with each number (إعلان واحد, إعلانان, 7 إعلانات, 11 إعلاناً, …)
- **Test:** `test/unit/formatters_test.dart`, "TC-UNIT-020 Arabic counting agrees with the number"

### TC-UNIT-021: places: governorate of a city, and labels for old and new profiles

- **Type / feature:** Unit / Profile and papers
- **Preconditions:** None
- **Steps:** Look up cities and make labels
- **Test data:** العبور, الجيزة, an unknown place, العاشر من رمضان, بنها
- **Expected result:** The right governorate or none; labels read "city، governorate"; there are 27 governorates
- **Test:** `test/unit/formatters_test.dart`, "TC-UNIT-021 places: governorate of a city, and labels for old and new profiles"

### TC-UNIT-022: business types set buy / sell / both, and older profiles map back to a type

- **Type / feature:** Unit / Profile and papers
- **Preconditions:** None
- **Steps:** Read what each business type may do; read profiles saved before types existed
- **Test data:** factory, trader, supplier; a profile with only a role
- **Expected result:** factory buys, supplier sells, trader does both; old profiles map back; a saved type wins
- **Test:** `test/unit/kinds_test.dart`, "TC-UNIT-022 business types set buy / sell / both, and older profiles map back to a type"

### TC-UNIT-023: ads show for 24 hours after they are published or their price is updated

- **Type / feature:** Unit / Ad expiry and renewal
- **Preconditions:** None
- **Steps:** Ask whether ads are live
- **Test data:** Ads 23, 24 and 25 hours old, and one switched off
- **Expected result:** Live until the 24th hour, then not; a switched-off ad is not live
- **Test:** `test/unit/market_rules_test.dart`, "TC-UNIT-023 ads show for 24 hours after they are published or their price is updated"

### TC-UNIT-024: hidden prices are left out of the daily averages

- **Type / feature:** Unit / Market prices
- **Preconditions:** None
- **Steps:** Compute today's figures
- **Test data:** 24,000, 25,000, one hidden price, one ad 2 days old
- **Expected result:** Average 24,500 from 2 ads
- **Test:** `test/unit/market_rules_test.dart`, "TC-UNIT-024 hidden prices are left out of the daily averages"

### TC-UNIT-025: full matches rank cheaper first; "إظهار الكل" accepts every origin

- **Type / feature:** Unit / Smart matching
- **Preconditions:** None
- **Steps:** Match nine ads to a request
- **Test data:** The sample request; ads that fit and ads that are too dear, too late, too small, bagged or expired
- **Expected result:** Only the ads that fit, cheapest first, a hidden price last, with the difference from the budget
- **Test:** `test/unit/market_rules_test.dart`, "TC-UNIT-025 full matches rank cheaper first; "إظهار الكل" accepts every origin"

### TC-UNIT-026: a wanted origin or packaging that differs is a gap, not a match

- **Type / feature:** Unit / Smart matching
- **Preconditions:** None
- **Steps:** Match with a wanted origin and packaging
- **Test data:** Wanted: Argentine, bulk; ads: Brazilian, bagged
- **Expected result:** Both are shown with what differs, not as full matches
- **Test:** `test/unit/market_rules_test.dart`, "TC-UNIT-026 a wanted origin or packaging that differs is a gap, not a match"

### TC-UNIT-027: no full match → closest ads with what is missing

- **Type / feature:** Unit / Smart matching
- **Preconditions:** None
- **Steps:** Match when nothing fits fully
- **Test data:** 40 tons of the wanted 70; an ad of another product
- **Expected result:** The closest ad with "المتاح 40 طن فقط"; the other product is left out
- **Test:** `test/unit/market_rules_test.dart`, "TC-UNIT-027 no full match → closest ads with what is missing"

### TC-UNIT-028: near the budget: up to 10% above it still matches, more is a gap

- **Type / feature:** Unit / Smart matching
- **Preconditions:** None
- **Steps:** Match prices around the budget
- **Test data:** Budget 25,000; ads at 25,000, 27,500 and 27,501
- **Expected result:** Up to 10% above still matches; above that it says the price is too high
- **Test:** `test/unit/market_rules_test.dart`, "TC-UNIT-028 near the budget: up to 10% above it still matches, more is a gap"

### TC-UNIT-029: at the same price the nearer seller comes first: city, then governorate, then the rest

- **Type / feature:** Unit / Smart matching
- **Preconditions:** None
- **Steps:** Match ads of the same price in different places
- **Test data:** Same city, same governorate, another governorate
- **Expected result:** Ordered by distance in that order
- **Test:** `test/unit/market_rules_test.dart`, "TC-UNIT-029 at the same price the nearer seller comes first: city, then governorate, then the rest"

### TC-UNIT-030: quantity, smallest order and delivery day each say what is missing

- **Type / feature:** Unit / Smart matching
- **Preconditions:** None
- **Steps:** Match at the limits of each rule
- **Test data:** 69 and 70 tons, smallest order 70 and 71, delivery in 2 days
- **Expected result:** The exact limit passes; beyond it the ad says what is missing
- **Test:** `test/unit/market_rules_test.dart`, "TC-UNIT-030 quantity, smallest order and delivery day each say what is missing"

### TC-UNIT-031: a seller who does not take the payment method still matches, lower down

- **Type / feature:** Unit / Smart matching
- **Preconditions:** None
- **Steps:** Match ads with different payment methods
- **Test data:** Wanted: bank transfer; one seller takes cash only
- **Expected result:** Both match; the seller who takes transfers comes first
- **Test:** `test/unit/market_rules_test.dart`, "TC-UNIT-031 a seller who does not take the payment method still matches, lower down"

### TC-UNIT-032: without a full match at most the 5 closest ads are suggested

- **Type / feature:** Unit / Smart matching
- **Preconditions:** None
- **Steps:** Match when many ads nearly fit
- **Test data:** 8 ads of 40 tons; no ads
- **Expected result:** 5 suggestions; none without ads
- **Test:** `test/unit/market_rules_test.dart`, "TC-UNIT-032 without a full match at most the 5 closest ads are suggested"

### TC-UNIT-033: stats and calendar days

- **Type / feature:** Unit / Market prices
- **Preconditions:** None
- **Steps:** Compute figures from prices; count days
- **Test data:** 24,000, 25,000, 25,500; none; tomorrow, last week, 5 March
- **Expected result:** Average 24,830, lowest 24,000, highest 25,500; none gives nothing; days never go below 0; dates are saved as 2026-03-05
- **Test:** `test/unit/market_rules_test.dart`, "TC-UNIT-033 stats and calendar days"

### TC-UNIT-034: average, lowest and highest of the day, per product, without hidden or expired prices

- **Type / feature:** Unit / Market prices
- **Preconditions:** None
- **Steps:** Compute the day's figures of two products
- **Test data:** Corn 24,000 / 25,000 / 26,000, a hidden price, an expired and a switched-off ad at 1,000; soybean 30,000
- **Expected result:** Corn: average 25,000, lowest 24,000, highest 26,000, 3 ads; soybean: 30,000, 1 ad
- **Test:** `test/unit/prices_test.dart`, "TC-UNIT-034 average, lowest and highest of the day, per product, without hidden or expired prices"

### TC-UNIT-035: a product whose ads all hide the price has no figures

- **Type / feature:** Unit / Market prices
- **Preconditions:** None
- **Steps:** Compute figures when every price is hidden
- **Test data:** One ad with a hidden price
- **Expected result:** No figures for the product
- **Test:** `test/unit/prices_test.dart`, "TC-UNIT-035 a product whose ads all hide the price has no figures"

### TC-UNIT-036: the change is measured from the last day before today that has an average

- **Type / feature:** Unit / Market prices
- **Preconditions:** None
- **Steps:** Find the average to compare today with
- **Test data:** Saved averages of 20, 24, 26 and 27 Nov (today is 27 Nov)
- **Expected result:** 26 Nov; 24 Nov when 26 Nov is missing; nothing when only today is saved
- **Test:** `test/unit/prices_test.dart`, "TC-UNIT-036 the change is measured from the last day before today that has an average"

### TC-UNIT-037: the chart shows the chosen days, oldest first, with today taken live

- **Type / feature:** Unit / Market prices
- **Preconditions:** None
- **Steps:** Build a 7-day chart
- **Test data:** The same averages and 25,100 live today
- **Expected result:** 24 Nov, 26 Nov, then today's live figure; nothing saved gives an empty chart
- **Test:** `test/unit/prices_test.dart`, "TC-UNIT-037 the chart shows the chosen days, oldest first, with today taken live"

### TC-UNIT-038: default: cheapest first, hidden prices last, expired never

- **Type / feature:** Unit / Search, filters and sorting
- **Preconditions:** None
- **Steps:** Search without filters
- **Test data:** Six ads: cheap, dear, bagged, soybean, hidden price, expired
- **Expected result:** Cheapest first, hidden price last, the expired ad never
- **Test:** `test/unit/ad_search_test.dart`, "TC-UNIT-038 default: cheapest first, hidden prices last, expired never"

### TC-UNIT-039: free text in any spelling, combined with filters

- **Type / feature:** Unit / Search, filters and sorting
- **Preconditions:** None
- **Steps:** Search by text, and combine filters
- **Test data:** "الذره برازيلي", "صويا ٤٦", "الشرقيه"; product + packaging + visible price
- **Expected result:** Exactly the ads that fit
- **Test:** `test/unit/ad_search_test.dart`, "TC-UNIT-039 free text in any spelling, combined with filters"

### TC-UNIT-040: ranges: a price range drops hidden prices; quantity checks stock and minimum order

- **Type / feature:** Unit / Search, filters and sorting
- **Preconditions:** None
- **Steps:** Filter by ranges
- **Test data:** 24,500–26,000 EGP; at least 100 tons; at most 20 tons
- **Expected result:** A price range leaves out hidden prices; quantity looks at the stock and at the smallest order
- **Test:** `test/unit/ad_search_test.dart`, "TC-UNIT-040 ranges: a price range drops hidden prices; quantity checks stock and minimum order"

### TC-UNIT-041: place, verified sellers and delivery day

- **Type / feature:** Unit / Search, filters and sorting
- **Preconditions:** None
- **Steps:** Filter by place, verified sellers and delivery day
- **Test data:** الشرقية; السادات; verified only; by 29 Nov 2026
- **Expected result:** Exactly the ads that fit; a chosen city wins over the governorate
- **Test:** `test/unit/ad_search_test.dart`, "TC-UNIT-041 place, verified sellers and delivery day"

### TC-UNIT-042: nearest: my city, then my governorate, then the rest, each cheapest first

- **Type / feature:** Unit / Search, filters and sorting
- **Preconditions:** None
- **Steps:** Sort by nearest
- **Test data:** Buyer in السادات, المنوفية; five ads in three places
- **Expected result:** City, then governorate, then the rest, each cheapest first with hidden prices last
- **Test:** `test/unit/ad_search_test.dart`, "TC-UNIT-042 nearest: my city, then my governorate, then the rest, each cheapest first"

### TC-UNIT-043: sorts: nearest, then newest

- **Type / feature:** Unit / Search, filters and sorting
- **Preconditions:** None
- **Steps:** Sort by nearest, then by newest
- **Test data:** The six ads above
- **Expected result:** The nearest ad first; then the newest first
- **Test:** `test/unit/ad_search_test.dart`, "TC-UNIT-043 sorts: nearest, then newest"

### TC-UNIT-044: filter count, paging and clearing

- **Type / feature:** Unit / Search, filters and sorting
- **Preconditions:** None
- **Steps:** Count, clear and change filters
- **Test data:** Product, text, price range, verified only
- **Expected result:** 3 filters (the product and sort do not count, a range counts once); clearing keeps the product
- **Test:** `test/unit/ad_search_test.dart`, "TC-UNIT-044 filter count, paging and clearing"

### TC-UNIT-045: saved as JSON and read back; a past delivery day is dropped

- **Type / feature:** Unit / Search, filters and sorting
- **Preconditions:** None
- **Steps:** Save filters and read them back
- **Test data:** Text, origin, highest price, a delivery day in 2000, nearest first
- **Expected result:** The same filters without the past day; an unknown sort becomes "cheapest"
- **Test:** `test/unit/ad_search_test.dart`, "TC-UNIT-045 saved as JSON and read back; a past delivery day is dropped"

### TC-UNIT-046: nobody accepts, declines or answers their own price

- **Type / feature:** Unit / Negotiation and orders
- **Preconditions:** None
- **Steps:** Try to accept, decline or answer one's own price
- **Test data:** An open negotiation whose last price is mine
- **Expected result:** Nothing is allowed
- **Test:** `test/unit/deal_rules_test.dart`, "TC-UNIT-046 nobody accepts, declines or answers their own price"

### TC-UNIT-047: the other side can accept, decline or send another price

- **Type / feature:** Unit / Negotiation and orders
- **Preconditions:** None
- **Steps:** Accept, decline or answer the other side's price
- **Test data:** An open negotiation whose last price is theirs
- **Expected result:** Agreed, declined, or still negotiating
- **Test:** `test/unit/deal_rules_test.dart`, "TC-UNIT-047 the other side can accept, decline or send another price"

### TC-UNIT-048: either side may walk away while the talk is open

- **Type / feature:** Unit / Negotiation and orders
- **Preconditions:** None
- **Steps:** Walk away from either side
- **Test data:** An open negotiation
- **Expected result:** Cancelled in both cases
- **Test:** `test/unit/deal_rules_test.dart`, "TC-UNIT-048 either side may walk away while the talk is open"

### TC-UNIT-049: agreed, declined and cancelled are final

- **Type / feature:** Unit / Negotiation and orders
- **Preconditions:** None
- **Steps:** Try every action on a closed negotiation
- **Test data:** Agreed, declined, cancelled × every action × both sides
- **Expected result:** Nothing is allowed
- **Test:** `test/unit/deal_rules_test.dart`, "TC-UNIT-049 agreed, declined and cancelled are final"

### TC-UNIT-050: order steps: only the seller confirms, both can mark delivery or cancel, then it is closed

- **Type / feature:** Unit / Negotiation and orders
- **Preconditions:** None
- **Steps:** List the next steps of an order
- **Test data:** new, confirmed, delivered, cancelled, for the seller and the buyer
- **Expected result:** Only the seller confirms; both can mark delivery or cancel; delivered and cancelled are final
- **Test:** `test/unit/deal_rules_test.dart`, "TC-UNIT-050 order steps: only the seller confirms, both can mark delivery or cancel, then it is closed"

### TC-UNIT-051: saves a valid ad, also with a hidden price

- **Type / feature:** Unit / Publishing ads and requests
- **Preconditions:** None
- **Steps:** Publish an ad, and save an edited ad with a hidden price
- **Test data:** 100 tons at 25,000; no price
- **Expected result:** Both are saved; the edited ad keeps its id
- **Test:** `test/unit/use_cases_test.dart`, "TC-UNIT-051 saves a valid ad, also with a hidden price"

### TC-UNIT-052: blocks bad input before anything is saved

- **Type / feature:** Unit / Publishing ads and requests
- **Preconditions:** None
- **Steps:** Publish ads with one mistake each
- **Test data:** 0 tons, smallest order above the stock, price 5, no payment method, one photo too many
- **Expected result:** Each is refused with its reason and nothing is saved
- **Test:** `test/unit/use_cases_test.dart`, "TC-UNIT-052 blocks bad input before anything is saved"

### TC-UNIT-053: RenewAd checks a new price or quantity only when given

- **Type / feature:** Unit / Ad expiry and renewal
- **Preconditions:** None
- **Steps:** Renew an ad without changes, with a new price and quantity, and with a bad price
- **Test data:** 24,000 EGP and 50 tons; price 0
- **Expected result:** The first two are saved; the bad price is refused
- **Test:** `test/unit/use_cases_test.dart`, "TC-UNIT-053 RenewAd checks a new price or quantity only when given"

### TC-UNIT-054: AnswerPrice answers a price request once

- **Type / feature:** Unit / Hidden prices
- **Preconditions:** None
- **Steps:** Answer a price request, answer it again, and answer with a bad price
- **Test data:** 25,000; 10
- **Expected result:** The first is saved; the second says it was already answered; the third is refused
- **Test:** `test/unit/use_cases_test.dart`, "TC-UNIT-054 AnswerPrice answers a price request once"

### TC-UNIT-055: returns the id and how many sellers were told

- **Type / feature:** Unit / Publishing ads and requests
- **Preconditions:** None
- **Steps:** Publish a request
- **Test data:** 70 tons, 25,000 EGP, in 3 days
- **Expected result:** The request's id and the 3 sellers who were told
- **Test:** `test/unit/use_cases_test.dart`, "TC-UNIT-055 returns the id and how many sellers were told"

### TC-UNIT-056: still succeeds when counting sellers fails

- **Type / feature:** Unit / Publishing ads and requests
- **Preconditions:** None
- **Steps:** Publish when the sellers cannot be counted
- **Test data:** The count fails
- **Expected result:** The request is still published, with 0 sellers
- **Test:** `test/unit/use_cases_test.dart`, "TC-UNIT-056 still succeeds when counting sellers fails"

### TC-UNIT-057: a delivery day in the past is refused

- **Type / feature:** Unit / Publishing ads and requests
- **Preconditions:** None
- **Steps:** Publish with a past delivery day
- **Test data:** 1 Jan 2020
- **Expected result:** Refused, nothing is saved
- **Test:** `test/unit/use_cases_test.dart`, "TC-UNIT-057 a delivery day in the past is refused"

### TC-UNIT-058: StartDeal refuses a deal with yourself

- **Type / feature:** Unit / Negotiation and orders
- **Preconditions:** None
- **Steps:** Start a negotiation, then one with oneself
- **Test data:** Buyer and seller; the same business twice
- **Expected result:** The first is saved; the second is refused with its reason
- **Test:** `test/unit/use_cases_test.dart`, "TC-UNIT-058 StartDeal refuses a deal with yourself"

### TC-UNIT-059: only the side that received the last price may answer it

- **Type / feature:** Unit / Negotiation and orders
- **Preconditions:** None
- **Steps:** Answer offers as each side
- **Test data:** Last price by the seller; an agreed negotiation; an answer of 1 EGP
- **Expected result:** The buyer accepts; the seller cannot accept their own price but may walk away; closed negotiations and bad prices are refused
- **Test:** `test/unit/use_cases_test.dart`, "TC-UNIT-059 only the side that received the last price may answer it"

### TC-UNIT-060: PlaceOrder: the buyer of an agreed deal, once

- **Type / feature:** Unit / Negotiation and orders
- **Preconditions:** None
- **Steps:** Place an order
- **Test data:** An agreed negotiation; the seller; an order already made; an empty place
- **Expected result:** Only the buyer, once, with a place
- **Test:** `test/unit/use_cases_test.dart`, "TC-UNIT-060 PlaceOrder: the buyer of an agreed deal, once"

### TC-UNIT-061: MoveOrder follows the order steps

- **Type / feature:** Unit / Negotiation and orders
- **Preconditions:** None
- **Steps:** Move an order
- **Test data:** new → confirmed by the seller and by the buyer; delivered → cancelled
- **Expected result:** Only the seller's confirmation is saved
- **Test:** `test/unit/use_cases_test.dart`, "TC-UNIT-061 MoveOrder follows the order steps"

### TC-UNIT-062: every type another phone sends has words, with its figures

- **Type / feature:** Unit / Notifications
- **Preconditions:** None
- **Steps:** Write the text of every type
- **Test data:** 11 types, with a company, product, price and quantity
- **Expected result:** Every type has a title and text with its figures; an order shows its total of 1,200,000
- **Test:** `test/unit/notifications_test.dart`, "TC-UNIT-062 every type another phone sends has words, with its figures"

### TC-UNIT-063: the phone shows the same titles as the app

- **Type / feature:** Unit / Notifications
- **Preconditions:** None
- **Steps:** Compare the push titles (functions/push-payload.js) with the titles in the app, for every type
- **Test data:** Every type of the app
- **Expected result:** The same words in both, so the lock screen and the list never disagree
- **Test:** `test/unit/notifications_test.dart`, "TC-UNIT-063 the phone shows the same titles as the app"

### TC-UNIT-064: requests: only open ones, from others, for what I sell

- **Type / feature:** Unit / Notifications
- **Preconditions:** None
- **Steps:** Choose requests to be told about
- **Test data:** Requests: from others, my own, another product, closed, with a very long name
- **Expected result:** Only open requests from others for what I sell; the text fits the limit in the rules
- **Test:** `test/unit/notifications_test.dart`, "TC-UNIT-064 requests: only open ones, from others, for what I sell"

### TC-UNIT-065: saved searches: ads published after the search was saved, not my own

- **Type / feature:** Unit / Notifications
- **Preconditions:** None
- **Steps:** Choose ads for a saved search
- **Test data:** Saved 3 hours ago, corn up to 25,000; ads before and after it, too dear, my own
- **Expected result:** Only the new ad that fits
- **Test:** `test/unit/notifications_test.dart`, "TC-UNIT-065 saved searches: ads published after the search was saved, not my own"

### TC-UNIT-066: expiry: the last 4 hours only, and again after a renewal

- **Type / feature:** Unit / Notifications
- **Preconditions:** None
- **Steps:** Choose ads that are about to end
- **Test data:** Ads 10, 20.5, 21 and 25 hours old
- **Expected result:** Only in the last 4 hours; once per end, and again after a renewal
- **Test:** `test/unit/notifications_test.dart`, "TC-UNIT-066 expiry: the last 4 hours only, and again after a renewal"

### TC-UNIT-067: a photo takes the first place nothing uses

- **Type / feature:** Unit / Photos
- **Preconditions:** None
- **Steps:** Find a free place for a photo
- **Test data:** None, two, a saved draft, other people's and all places used
- **Expected result:** The first free place, or none when all are used
- **Test:** `test/unit/photos_test.dart`, "TC-UNIT-067 a photo takes the first place nothing uses"

### TC-UNIT-068: the largest photo still fits what firestore.rules accept

- **Type / feature:** Unit / Photos
- **Preconditions:** None
- **Steps:** Encode the largest allowed photo
- **Test data:** A photo of the largest size
- **Expected result:** At most 300,000 characters, the limit in the rules
- **Test:** `test/unit/photos_test.dart`, "TC-UNIT-068 the largest photo still fits what firestore.rules accept"

### TC-UNIT-069: a photo too big is made smaller, one that is not a picture is refused

- **Type / feature:** Unit / Photos
- **Preconditions:** None
- **Steps:** Shrink a photo that is too big, and a file that is no picture
- **Test data:** A 900×700 picture of random dots; "not a picture"
- **Expected result:** A smaller picture of the same shape; nothing for the other
- **Test:** `test/unit/photos_test.dart`, "TC-UNIT-069 a photo too big is made smaller, one that is not a picture is refused"

### TC-UNIT-070: plusMonths keeps the day inside the target month

- **Type / feature:** Unit / Admin dashboard
- **Preconditions:** None
- **Steps:** Add months to dates
- **Test data:** 31 Jan + 1 (2026 and 2028), 15 Nov + 3
- **Expected result:** 28 Feb, 29 Feb, 15 Feb
- **Test:** `test/unit/admin_stats_test.dart`, "TC-UNIT-070 plusMonths keeps the day inside the target month"

### TC-UNIT-071: periods and the period before them

- **Type / feature:** Unit / Admin dashboard
- **Preconditions:** None
- **Steps:** Build periods and the ones before them
- **Test data:** Today 2 Dec 2026; this month, last month, 3 months, 10 chosen days
- **Expected result:** The right months and days, each with an equally long period before it
- **Test:** `test/unit/admin_stats_test.dart`, "TC-UNIT-071 periods and the period before them"

### TC-UNIT-072: revenue = subscribers x the fee they paid, per billing month

- **Type / feature:** Unit / Admin dashboard
- **Preconditions:** None
- **Steps:** Compute revenue
- **Test data:** Six subscriptions from October to January, one cancelled, one at 2,000 EGP
- **Expected result:** October 1,800, November 3,600, December 5,600; the cancelled one does not count
- **Test:** `test/unit/admin_stats_test.dart`, "TC-UNIT-072 revenue = subscribers x the fee they paid, per billing month"

### TC-UNIT-073: new subscribers are first subscriptions only, not renewals

- **Type / feature:** Unit / Admin dashboard
- **Preconditions:** None
- **Steps:** Count new subscribers
- **Test data:** The same subscriptions
- **Expected result:** 1, 1 and 2; renewals do not count
- **Test:** `test/unit/admin_stats_test.dart`, "TC-UNIT-073 new subscribers are first subscriptions only, not renewals"

### TC-UNIT-074: active now, and each business's current subscription

- **Type / feature:** Unit / Admin dashboard
- **Preconditions:** None
- **Steps:** Count active subscribers and find each one's latest subscription
- **Test data:** 2 and 6 Dec 2026
- **Expected result:** 4, then 3; the latest subscription and its status are right
- **Test:** `test/unit/admin_stats_test.dart`, "TC-UNIT-074 active now, and each business's current subscription"

### TC-UNIT-075: a renewal starts when the running subscription ends

- **Type / feature:** Unit / Admin dashboard
- **Preconditions:** None
- **Steps:** Find the start of a renewal
- **Test data:** A running and an ended subscription
- **Expected result:** The end of the running one; now for the ended one
- **Test:** `test/unit/admin_stats_test.dart`, "TC-UNIT-075 a renewal starts when the running subscription ends"

### TC-UNIT-076: counts per period and per month

- **Type / feature:** Unit / Admin dashboard
- **Preconditions:** None
- **Steps:** Count dates per period and per month
- **Test data:** Four dates, one missing
- **Expected result:** 1 this month; 1 in November and 1 in December
- **Test:** `test/unit/admin_stats_test.dart`, "TC-UNIT-076 counts per period and per month"

### TC-UNIT-077: tally sorts by count, then name

- **Type / feature:** Unit / Admin dashboard
- **Preconditions:** None
- **Steps:** Count names
- **Test data:** ب, أ, ب, none, empty
- **Expected result:** ب 2, then أ 1
- **Test:** `test/unit/admin_stats_test.dart`, "TC-UNIT-077 tally sorts by count, then name"

### TC-UNIT-078: change in percent

- **Type / feature:** Unit / Admin dashboard
- **Preconditions:** None
- **Steps:** Compute the change in percent
- **Test data:** 150 after 100; 5 after 0
- **Expected result:** 50%; nothing to compare with 0
- **Test:** `test/unit/admin_stats_test.dart`, "TC-UNIT-078 change in percent"

### TC-UNIT-079: CSV for Excel: BOM, quoting, and no formulas from user text

- **Type / feature:** Unit / Admin dashboard
- **Preconditions:** None
- **Steps:** Export a table for Excel
- **Test data:** A name with a comma; a text that starts with "="
- **Expected result:** Opens in Arabic, commas are quoted and no text runs as a formula
- **Test:** `test/unit/admin_stats_test.dart`, "TC-UNIT-079 CSV for Excel: BOM, quoting, and no formulas from user text"

### TC-UNIT-080: staff passwords: 12+ characters with a letter, a digit and a symbol

- **Type / feature:** Unit / Admin dashboard
- **Preconditions:** None
- **Steps:** Check staff passwords
- **Test data:** Too short, without a digit, without a symbol, with the e-mail's name, the same as before, a good one
- **Expected result:** Only the good one passes
- **Test:** `test/unit/admin_stats_test.dart`, "TC-UNIT-080 staff passwords: 12+ characters with a letter, a digit and a symbol"

### TC-UNIT-081: only an active account, with no end or one still ahead, opens the market

- **Type / feature:** Unit / Account activation
- **Preconditions:** None
- **Steps:** Decide the screen for each account record
- **Test data:** No record, pending, refused, active without an end, active ending in a minute
- **Expected result:** Pending for no record and pending, the refused screen for refused, the market for both active ones
- **Test:** `test/unit/account_test.dart`, "TC-UNIT-081 only an active account, with no end or one still ahead, opens the market"

### TC-UNIT-082: an account past its end or expired is asked to renew; a suspended one is not active

- **Type / feature:** Unit / Account activation
- **Preconditions:** None
- **Steps:** Decide the screen for each account record
- **Test data:** Active ending now, active that ended yesterday, expired, suspended
- **Expected result:** The renewal screen for the first three, the "not active" screen for suspended
- **Test:** `test/unit/account_test.dart`, "TC-UNIT-082 an account past its end or expired is asked to renew; a suspended one is not active"

### TC-UNIT-083: an unknown or missing status opens nothing

- **Type / feature:** Unit / Account activation
- **Preconditions:** None
- **Steps:** Read the status of a record
- **Test data:** paid, nothing, suspended
- **Expected result:** pending, pending, suspended
- **Test:** `test/unit/account_test.dart`, "TC-UNIT-083 an unknown or missing status opens nothing"

### TC-UNIT-084: days left count calendar days, so an end later today is 0

- **Type / feature:** Unit / Account activation
- **Preconditions:** None
- **Steps:** Count the days left to several ends
- **Test data:** Later today, tomorrow 01:00, in 3 days, in a month
- **Expected result:** 0, 1, 3 and 31: calendar days, so an end later today is 0
- **Test:** `test/unit/account_test.dart`, "TC-UNIT-084 days left count calendar days, so an end later today is 0"

### TC-UNIT-085: the app reads only customer service's contacts from config/subscription

- **Type / feature:** Unit / Account activation
- **Preconditions:** None
- **Steps:** Read config/subscription with a price, plan name, InstaPay link and contacts; then an empty document
- **Test data:** A full document; then nothing
- **Expected result:** Only the support phone and email are kept; empty when missing. The app has no price or payment field to show
- **Test:** `test/unit/account_test.dart`, "TC-UNIT-085 the app reads only customer service's contacts from config/subscription"

### TC-UNIT-086: sharp papers pass the blur check, out-of-focus ones do not

- **Type / feature:** Unit / Profile and papers
- **Preconditions:** None
- **Steps:** Measure the sharpness of a sharp and an out-of-focus page, and of the sample papers
- **Test data:** Generated pages 1400×1980, one blurred by 6 px; tool/samples/register.jpg and tax-card.jpg (on the computer)
- **Expected result:** Sharp pages and the samples pass with room to spare; the blurred page is refused as blurry
- **Test:** `test/unit/paper_image_test.dart`, "TC-UNIT-086 sharp papers pass the blur check, out-of-focus ones do not"

### TC-UNIT-087: a photo narrower than 1000 px, or cropped below it, is refused as too small

- **Type / feature:** Unit / Profile and papers
- **Preconditions:** None
- **Steps:** Prepare a narrow photo, and a wide one cropped to a narrow part
- **Test data:** 900 px wide; 1400 px cropped to its left half
- **Expected result:** Both are refused as too small, with the Arabic message
- **Test:** `test/unit/paper_image_test.dart`, "TC-UNIT-087 a photo narrower than 1000 px, or cropped below it, is refused as too small"

### TC-UNIT-088: a 12 MP photo comes out at most 1600 px, upright, without metadata, and under 900 KB

- **Type / feature:** Unit / Profile and papers
- **Preconditions:** None
- **Steps:** Prepare a phone photo lying on its side, with location data
- **Test data:** 4000×3000, EXIF orientation 6 and GPS
- **Expected result:** At most 1600 px on the long side, upright, no EXIF left, under 900 KB (about 220 KB)
- **Test:** `test/unit/paper_image_test.dart`, "TC-UNIT-088 a 12 MP photo comes out at most 1600 px, upright, without metadata, and under 900 KB"

### TC-UNIT-089: quarter turns and the crop are applied in that order

- **Type / feature:** Unit / Profile and papers
- **Preconditions:** None
- **Steps:** Turn a photo a quarter and crop it
- **Test data:** A photo with a marked corner; 1 turn, crop to the right half
- **Expected result:** The crop is taken from the turned photo
- **Test:** `test/unit/paper_image_test.dart`, "TC-UNIT-089 quarter turns and the crop are applied in that order"

### TC-UNIT-090: pure noise that cannot be made small enough is shrunk until it fits the hard cap

- **Type / feature:** Unit / Profile and papers
- **Preconditions:** None
- **Steps:** Prepare a page that JPEG cannot compress
- **Test data:** Random noise 1600×1600
- **Expected result:** The quality steps down, then the page shrinks until it is within 900 KB
- **Test:** `test/unit/paper_image_test.dart`, "TC-UNIT-090 pure noise that cannot be made small enough is shrunk until it fits the hard cap"

### TC-UNIT-091: at the same price a verified seller comes first, in the price and the near sort

- **Type / feature:** Unit / Search, filters and sorting
- **Preconditions:** None
- **Steps:** Sort three ads by price, by nearest and by newest
- **Test data:** Two ads at 25,000 (one verified seller, older), one at 24,000
- **Expected result:** Cheapest first; at the same price the verified seller first; newest ignores the badge
- **Test:** `test/unit/ad_search_test.dart`, "TC-UNIT-091 at the same price a verified seller comes first, in the price and the near sort"

### TC-UNIT-092: an xlsx sheet reads right to left, with a frozen bold header, a filter, real numbers and dates

- **Type / feature:** Unit / Reports, payments and Excel
- **Preconditions:** None
- **Steps:** Write a sheet with the app's own writer, look inside the file, then read it back
- **Test data:** Two companies, amounts in pounds, two days of November 2026, tons, and a totals row with SUM formulas
- **Expected result:** The sheet is right to left with row 1 frozen and bold, an auto-filter, pound, ton and day/month/year formats; amounts are numbers, days are Excel dates (3 Nov 2026 = 46329), the SUM formulas keep their values; Arabic and quotes come back as written
- **Test:** `test/unit/spreadsheet_test.dart`, "TC-UNIT-092 an xlsx sheet reads right to left, with a frozen bold header, a filter, real numbers and dates"

### TC-UNIT-093: CSV keeps Arabic, dates as day/month/year, links as their address, and never runs a formula

- **Type / feature:** Unit / Reports, payments and Excel
- **Preconditions:** None
- **Steps:** Turn a sheet into CSV
- **Test data:** A company name that starts with "=", a name with a comma, a day with a time, a negative amount, an order link
- **Expected result:** UTF-8 with a BOM; the "=" name is prefixed with ' and quoted; days as 03/11/2026 (14:05 when there is a time); the link as its address
- **Test:** `test/unit/spreadsheet_test.dart`, "TC-UNIT-093 CSV keeps Arabic, dates as day/month/year, links as their address, and never runs a formula"

### TC-UNIT-094: a file that is not a workbook is refused; sheet and column names follow Excel

- **Type / feature:** Unit / Reports, payments and Excel
- **Preconditions:** None
- **Steps:** Read a text file as a workbook; name columns and sheets; write two sheets with the same name
- **Test data:** "not a workbook"; columns 0, 25, 26, 27, 52; a name with "/" and one of 40 letters
- **Expected result:** A format error; A, Z, AA, AB, BA; "/" becomes a space and names stop at 31 letters; the second "ملخص" becomes "ملخص 2"
- **Test:** `test/unit/spreadsheet_test.dart`, "TC-UNIT-094 a file that is not a workbook is refused; sheet and column names follow Excel"

### TC-UNIT-095: periods: this and last month across the new year, a chosen range, the reminder key and file names

- **Type / feature:** Unit / Reports, payments and Excel
- **Preconditions:** None
- **Steps:** Make periods from 5 January 2027, a range, a month key; name files
- **Test data:** 3 Nov – 2 Dec 2026; "2026-11", "2026-13", "report"; " مصنع الأمل: للأعلاف "
- **Expected result:** Last month is December 2026 (key 2026-12); the range holds 2 Dec and not 3 Dec, with both months in its key; a bad key gives nothing; FeedTech_مصنع_الأمل_للأعلاف_2026-11.xlsx, and the dashboard's feedtech-orders-2026-11.xlsx and feedtech-accounts-all.xlsx
- **Test:** `test/unit/report_test.dart`, "TC-UNIT-095 periods: this and last month across the new year, a chosen range, the reminder key and file names"

### TC-UNIT-096: the summary: bought, sold, net and tons without cancelled orders; status, payments, tops and days

- **Type / feature:** Unit / Reports, payments and Excel
- **Preconditions:** None
- **Steps:** Work out the summary of November, as of 20 November
- **Test data:** Two purchases (250,000 paid 100,000; 100,000 paid in full), a new sale of 520,000 and a cancelled sale of 42,000
- **Expected result:** Bought 2 / 350,000 / 15 t, sold 1 / 520,000 / 20 t, net 170,000; done 1, open 2, cancelled 42,000; paid 200,000, I owe 150,000, owed to me 520,000; top products and companies by value; 20 days, 3 Nov with one purchase of 250,000
- **Test:** `test/unit/report_test.dart`, "TC-UNIT-096 the summary: bought, sold, net and tons without cancelled orders; status, payments, tops and days"

### TC-UNIT-097: the workbook: five sheets, phones only where given, and SUM rows that match the summary

- **Type / feature:** Unit / Reports, payments and Excel
- **Preconditions:** None
- **Steps:** Build the workbook of November and work out each totals formula on the sheet's own rows
- **Test data:** As TC-UNIT-096; only the confirmed purchase has the seller's phone
- **Expected result:** ملخص, المشتريات, المبيعات, التفاوضات, إعلاناتي وطلباتي; the phone only on that row; the confirmation day from the order; "مدفوع جزئياً" with paid and left; a link to the order; tons and totals as SUM minus SUMIF of "ملغاة", paid and left as SUM, each equal to the summary and outside the filter
- **Test:** `test/unit/report_test.dart`, "TC-UNIT-097 the workbook: five sheets, phones only where given, and SUM rows that match the summary"

### TC-UNIT-098: customers and suppliers: totals both ways, what is still open, newest first

- **Type / feature:** Unit / Reports, payments and Excel
- **Preconditions:** None
- **Steps:** Group November's orders by the other company
- **Test data:** As TC-UNIT-096 (شركة النور sold to me and bought a cancelled order)
- **Expected result:** شركة النور first (its order of 15 Nov), bought from it 250,000 with 150,000 still to pay and nothing for the cancelled sale; مزرعة السلام owes 520,000; the Excel row has the same figures
- **Test:** `test/unit/report_test.dart`, "TC-UNIT-098 customers and suppliers: totals both ways, what is still open, newest first"

### TC-UNIT-099: a payment record: unpaid, partly paid and paid against the total; a cancelled order owes nothing

- **Type / feature:** Unit / Reports, payments and Excel
- **Preconditions:** None
- **Steps:** Add payments to an order of 250,000
- **Test data:** Nothing; 100,000 + 50,000; then 100,000 more; the same record on a cancelled order
- **Expected result:** Unpaid with 250,000 left; partly paid with 100,000 left and the last day 9 Nov; paid with nothing left; a cancelled order has nothing left; in the export an order without a record is all still to pay
- **Test:** `test/unit/payment_test.dart`, "TC-UNIT-099 a payment record: unpaid, partly paid and paid against the total; a cancelled order owes nothing"

### TC-UNIT-100: "سجّل دفعة" refuses an empty amount, more than is left, a paid order, a day after today, and the 51st

- **Type / feature:** Unit / Reports, payments and Excel
- **Preconditions:** None
- **Steps:** Check payments against what is left, on 20 November
- **Test data:** 5,000 left; 0, 6,000, 5,000; 21 Nov, 20 Nov 23:59; the 51st payment
- **Expected result:** Each refused with its own reason ("المبلغ أكبر من المتبقي (5,000 جنيه)", "…بعد اليوم", "وصلت للحد: 50…"); the whole amount and today pass
- **Test:** `test/unit/payment_test.dart`, "TC-UNIT-100 "سجّل دفعة" refuses an empty amount, more than is left, a paid order, a day after today, and the 51st"

### TC-UNIT-101: a file is refused whole when empty, not the template, without ads, or over 100 rows

- **Type / feature:** Unit / Reports, payments and Excel
- **Preconditions:** None
- **Steps:** Check whole files before their rows
- **Test data:** Empty; other headers; headers and empty rows; 101 ads; 100 ads
- **Expected result:** Each says what is wrong ("الملف فيه 101 صفاً، والحد 100 إعلان…"); 100 ads pass
- **Test:** `test/unit/ad_import_test.dart`, "TC-UNIT-101 a file is refused whole when empty, not the template, without ads, or over 100 rows"

### TC-UNIT-102: every row is checked like the ad form, and each wrong row says all that is wrong with it

- **Type / feature:** Unit / Reports, payments and Excel
- **Preconditions:** None
- **Steps:** Check the rows of a filled template
- **Test data:** A good row; an empty row; an unknown product; a row with a wrong type, packaging, quantity and payment; a minimum order above the quantity in Arabic digits; a price typed as "24,500"
- **Expected result:** The good row becomes an ad with the seller's place; rows are numbered as in Excel and the empty one is skipped; each wrong row lists every problem with the accepted values; the ad form's check catches the minimum; "24,500" is 24500
- **Test:** `test/unit/ad_import_test.dart`, "TC-UNIT-102 every row is checked like the ad form, and each wrong row says all that is wrong with it"

### TC-UNIT-103: the template has the columns the check reads, and a sheet of accepted values

- **Type / feature:** Unit / Reports, payments and Excel
- **Preconditions:** None
- **Steps:** Write the template and read it back
- **Test data:** The test catalogue
- **Expected result:** The ads sheet has the expected headers and no rows; the second sheet lists products, their types, packagings and payments
- **Test:** `test/unit/ad_import_test.dart`, "TC-UNIT-103 the template has the columns the check reads, and a sheet of accepted values"

### TC-UNIT-104: the monthly report reminder is about the month before, one a month, and opens that month

- **Type / feature:** Unit / Reports, payments and Excel
- **Preconditions:** None
- **Steps:** Make the reminder on 1 January 2027, 19 December, 1 and 31 December 2026
- **Test data:** —
- **Expected result:** "تقرير شهر ديسمبر 2026 جاهز للتحميل" with key and target 2026-12; any day of December gives the same key (one a month); the target opens December
- **Test:** `test/unit/notifications_test.dart`, "TC-UNIT-104 the monthly report reminder is about the month before, one a month, and opens that month"

### TC-UNIT-105: ads from Excel are published all together, only when every one passes the ad form checks

- **Type / feature:** Unit / Reports, payments and Excel
- **Preconditions:** Stand-ins for the server
- **Steps:** Publish none; a good and a bad ad; two good ads
- **Test data:** The test ad, one with 0 tons, one with a hidden price
- **Expected result:** None and the bad batch are refused and nothing is saved; the two good ones are saved together
- **Test:** `test/unit/use_cases_test.dart`, "TC-UNIT-105 ads from Excel are published all together, only when every one passes the ad form checks"

### TC-UNIT-106: the order PDF: the app logo as vectors, and an A4 document from either side

- **Type / feature:** Unit / Reports, payments and Excel
- **Preconditions:** An Arabic font on the computer (skipped without one)
- **Steps:** Draw the logo; make the confirmation from the buyer's side with a payment, and from the seller's without
- **Test data:** An order of 250,000, a cheque of 100,000
- **Expected result:** The logo is the green square with seven grains; the file is FeedTech_طلبية_O1.pdf; both are real PDF files
- **Test:** `test/unit/order_pdf_test.dart`, "TC-UNIT-106 the order PDF: the app logo as vectors, and an A4 document from either side"

### TC-UNIT-107: the WhatsApp link: wa.me, the number as 20 and digits only, the message with the code

- **Type / feature:** Unit / Admin dashboard
- **Preconditions:** None
- **Steps:** Make the link of a sign-up request's "افتح واتساب بالكود"
- **Test data:** The number +201012345678, the code 482913
- **Expected result:** https://wa.me/201012345678 (no +, no leading 0, no spaces); the text is the code message, encoded
- **Test:** `test/unit/otp_whatsapp_test.dart`, "TC-UNIT-107 the WhatsApp link: wa.me, the number as 20 and digits only, the message with the code"

### TC-UNIT-108: the page gets the code before any tap: none held, run out, or replaced by a newer one

- **Type / feature:** Unit / Admin dashboard
- **Preconditions:** None
- **Steps:** Ask whether the request's page must get (make or read) the code
- **Test data:** A new request; one the Apps Script coded; a code held and current; a newer one from another staff member; sent, verified and replaced requests; a code that ran out before the page opened
- **Expected result:** Yes for a new request, a coded one not yet read and a newer code; no for a current, sent, ended or run-out one
- **Test:** `test/unit/otp_whatsapp_test.dart`, "TC-UNIT-108 the page gets the code before any tap: none held, run out, or replaced by a newer one"

### TC-UNIT-109: a code that runs out while its page is open is made again, but not for a request a day old

- **Type / feature:** Unit / Admin dashboard
- **Preconditions:** The request's page saw the request open
- **Steps:** Let the code run out while the page is open
- **Test data:** Coded and sent requests a few minutes old; one two days old; a verified one
- **Expected result:** A new code for the recent ones; none for the old or verified one
- **Test:** `test/unit/otp_whatsapp_test.dart`, "TC-UNIT-109 a code that runs out while its page is open is made again, but not for a request a day old"

### TC-UNIT-110: linking or unlinking a way in needs a sign-in from the last 5 minutes

- **Type / feature:** Unit / Accounts: sign up, sign in, sign out
- **Preconditions:** None
- **Steps:** Ask whether a sign-in 4 min 59 s, 5 min and 3 days ago is recent; with no sign-in time, no token time, and times out of order
- **Test data:** The token's issue time 10 Dec 2026 12:00 (the server's times, never the phone's clock)
- **Expected result:** Only 4 min 59 s ago is recent. Otherwise طرق الدخول says "اخرج وادخل مرة أخرى"
- **Test:** `test/unit/account_test.dart`, "TC-UNIT-110 linking or unlinking a way in needs a sign-in from the last 5 minutes"


### TC-UNIT-111: the app names no price, plan or way to pay for FeedTech

- **Type / feature:** Unit / Account activation
- **Preconditions:** Run from the project folder
- **Steps:** Scan the text in quotes of every file in lib/ (the dashboard and the payment tracking between traders left out), and web/terms.html and web/privacy.html
- **Test data:** 1800, 1,800, ١٨٠٠, ج.م, إنستاباي, InstaPay, ipn.eg, اشتراك, اشترك, ادفع, دفعت; in the activation screens and the banner also تجديد, الدفع, دفع, جنيه, شهر
- **Expected result:** No hit. The scan itself finds each word in a sample, and skips comments
- **Test:** `test/unit/no_payment_words_test.dart`, "TC-UNIT-111 the app names no price, plan or way to pay for FeedTech"; "TC-UNIT-111 the scan itself finds a price, InstaPay and "اشترك""

### TC-UNIT-112: a daily average is saved only when 3 different sellers price the product, each counted once

- **Type / feature:** Unit / Account activation
- **Preconditions:** None
- **Steps:** Work out the averages to save from live ads: one seller with three ads, two sellers, three sellers (and a fourth whose price is hidden)
- **Test data:** yellow_corn 24,000, 25,000 and 26,000 from seller a; soy_46 30,000 (a) and 31,000 (b); soy_44 ten ads at 40,000 from a, 28,000 from b and from c, hidden from d
- **Expected result:** Only soy_44 is saved, at 32,000 from 3 sellers (per ad it would be 38,000, seller a's figure): البورصة, open to every account, never shows one seller's price, and no seller can work out another's
- **Test:** `test/unit/prices_test.dart`, "TC-UNIT-112 a daily average is saved only when 3 different sellers price the product, each counted once"

### TC-UNIT-113: every text field in lib/ names its keyboard action

- **Type / feature:** Unit / The keyboard
- **Preconditions:** None
- **Steps:** Read every text field in lib/, the dashboard too
- **Test data:** The source files
- **Expected result:** Each names its textInputAction; a new field without one fails here
- **Test:** `test/unit/fields_test.dart`, "TC-UNIT-113 every text field in lib/ names its keyboard action"

### TC-UNIT-114: both apps are inside the keyboard frame

- **Type / feature:** Unit / The keyboard
- **Preconditions:** None
- **Steps:** Read lib/main.dart and lib/admin/main.dart
- **Test data:** The source files
- **Expected result:** Both put KeyboardFrame around every screen, so each keyboard has "✓ تم" and closes with a tap outside
- **Test:** `test/unit/fields_test.dart`, "TC-UNIT-114 both apps are inside the keyboard frame"

### TC-UNIT-115: an amount from a decimal keyboard: a fraction is rounded, never read as more digits

- **Type / feature:** Unit / The keyboard
- **Preconditions:** None
- **Steps:** Read amounts as typed on a decimal keyboard
- **Test data:** Arabic and English digits, with and without a fraction
- **Expected result:** A fraction is rounded; 24,500.5 never becomes 245005
- **Test:** `test/unit/arabic_test.dart`, "TC-UNIT-115 an amount from a decimal keyboard: a fraction is rounded, never read as more digits"

### TC-UNIT-116: the iPhone, Android and web apps are built with push notifications

- **Type / feature:** Unit / Notifications
- **Preconditions:** None
- **Steps:** Read Info.plist, the entitlements, the Android manifest, codemagic.yaml and the service worker
- **Test data:** The source files
- **Expected result:** The background mode and the push entitlement are there and the TestFlight workflow keeps them; Android has the channel, icon and color; the worker takes over at once
- **Test:** `test/unit/notifications_test.dart`, "TC-UNIT-116 the iPhone, Android and web apps are built with push notifications"

### TC-UNIT-117: a saved sign-in keeps its phone: the login name counts when Android gives an empty number

- **Type / feature:** Unit / Accounts: sign up, sign in, sign out
- **Preconditions:** None
- **Steps:** Read the phone of a sign-in
- **Test data:** An empty, a missing and a real number; a phone login name and a Gmail address
- **Expected result:** The login name's phone, unless there is a real number; nothing for a Gmail address, which proves a phone first
- **Test:** `test/unit/phone_test.dart`, "TC-UNIT-117 a saved sign-in keeps its phone: the login name counts when Android gives an empty number"

### TC-UNIT-118: what a profile still misses

- **Type / feature:** Unit / Profile and papers
- **Preconditions:** None
- **Steps:** Work out what is missing from a new profile, a full one, and one whose papers were sent
- **Test data:** Only the sign-up answers; everything filled in; papers under review, approved and refused; a description of spaces
- **Expected result:** The photo first, then products, years, description, papers and product photos; a full profile is 100%; papers under review count as sent, refused ones are asked for again
- **Test:** `test/unit/completeness_test.dart`, "TC-UNIT-118 a new business misses what sign-up does not ask for, the photo first; a full one misses nothing"; "TC-UNIT-118 papers under review count as sent; refused ones are asked for again"

### TC-UNIT-119: the "كمّل بياناتك" notification says what is missing and opens the first

- **Type / feature:** Unit / Notifications
- **Preconditions:** Run from the project folder
- **Steps:** Make the notification for missing items, for none and for all; read firestore.rules
- **Test data:** Years and description; nothing; every item
- **Expected result:** It names each item and opens the first; none when nothing is missing; it fits the limit in the rules, and the rules list every item
- **Test:** `test/unit/completeness_test.dart`, "TC-UNIT-119 the notification says what is missing and opens the first; the rules know every item"

### TC-UNIT-120: the first name and the initials

- **Type / feature:** Unit / Arabic text
- **Preconditions:** None
- **Steps:** Take the first name and the initials
- **Test data:** محمود عبد الله, عبد الله محمود, الحاج أحمد علي; مصنع النور للأعلاف, Delta Feed; empty names
- **Expected result:** محمود, عبد الله, الحاج أحمد; م ن, D F; nothing for an empty name
- **Test:** `test/unit/completeness_test.dart`, "TC-UNIT-120 the greeting uses the first name, with its title; the avatar uses the initials"

## Widget tests

Before each widget test the saved drafts are empty and the server is a stand-in that records what it is asked to save.

### TC-WIDGET-001: empty fields: errors under each field, no sign-in

- **Type / feature:** Widget / Accounts: sign up, sign in, sign out
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier
- **Steps:** Tap "دخول" with both fields empty; type in the phone field
- **Test data:** Empty; then 0101
- **Expected result:** An error under each field and no sign-in; typing clears that field's error only
- **Test:** `test/widget/login_and_forms_test.dart`, "TC-WIDGET-001 empty fields: errors under each field, no sign-in"

### TC-WIDGET-002: Arabic digits and spaces are accepted; an old 6-digit PIN still signs in

- **Type / feature:** Widget / Accounts: sign up, sign in, sign out
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier
- **Steps:** Type the phone and an old 6-digit PIN in Arabic digits; tap "دخول"
- **Test data:** ٠١٠ ١٢٣٤ ٥٦٧٨, ١٢٣٤٥٦
- **Expected result:** Signs in with +201012345678 and 123456, and the app will offer a stronger password once
- **Test:** `test/widget/login_and_forms_test.dart`, "TC-WIDGET-002 Arabic digits and spaces are accepted; an old 6-digit PIN still signs in"

### TC-WIDGET-003: a wrong password says so in plain words

- **Type / feature:** Widget / Accounts: sign up, sign in, sign out
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier
- **Steps:** Type a wrong password; tap "دخول"
- **Test data:** 01012345678, wrong1234; the server refuses
- **Expected result:** "رقم الهاتف أو كلمة السر غير صحيحة" and no sign-in
- **Test:** `test/widget/login_and_forms_test.dart`, "TC-WIDGET-003 a wrong password says so in plain words"

### TC-WIDGET-004: buy request: the first step asks for a product before moving on

- **Type / feature:** Widget / Request form
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier
- **Steps:** Open the form; tap "التالي" without a product
- **Test data:** Nothing chosen
- **Expected result:** "اختر المنتج أولاً"; nothing is published
- **Test:** `test/widget/login_and_forms_test.dart`, "TC-WIDGET-004 buy request: the first step asks for a product before moving on"

### TC-WIDGET-005: product ad: the first step asks for a product before moving on

- **Type / feature:** Widget / Ad form
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier
- **Steps:** Open the form; tap "التالي" without a product
- **Test data:** Nothing chosen
- **Expected result:** "اختر المنتج أولاً"; nothing is published
- **Test:** `test/widget/login_and_forms_test.dart`, "TC-WIDGET-005 product ad: the first step asks for a product before moving on"

### TC-WIDGET-006: sign-up through the backend: phone, the WhatsApp code, then a checked password

- **Type / feature:** Widget / Accounts: sign up, sign in, sign out
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier
- **Steps:** Ask for a code with a short number, then a number in Arabic digits; paste a message with the code; choose a weak password, then two different ones, then the same twice
- **Test data:** 0101; ٠١٠١٢٣٤٥٦٧٨; "الكود ١٢٣٤٥٦ صالح"; feedtech; feed1234 / feed1235; feed1234 twice
- **Expected result:** No code for the short number. The code goes to +201012345678, resend waits 60 seconds, the pasted code is confirmed by itself at the 6th digit, each password mistake is explained, then one account is made
- **Test:** `test/widget/sign_up_test.dart`, "TC-WIDGET-006 sign-up through the backend: phone, the WhatsApp code, then a checked password"

### TC-WIDGET-007: a number that already has an account says so

- **Type / feature:** Widget / Accounts: sign up, sign in, sign out
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier
- **Steps:** Ask for a sign-up code for a used number
- **Test data:** The backend says the number has an account
- **Expected result:** "هذا الرقم لديه حساب بالفعل" and no code is sent
- **Test:** `test/widget/sign_up_test.dart`, "TC-WIDGET-007 a number that already has an account says so"

### TC-WIDGET-008: every required question is asked before the profile is created

- **Type / feature:** Widget / Accounts: sign up, sign in, sign out
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier
- **Steps:** Tap "التالي" on every step before and after answering
- **Test data:** محمود, factory, " مصنع النور ", السادات, no photo
- **Expected result:** Name, type, company and place are asked for; the photo is optional; the profile is saved with trimmed text and the draft is gone
- **Test:** `test/widget/sign_up_test.dart`, "TC-WIDGET-008 every required question is asked before the profile is created"

### TC-WIDGET-009: going back keeps the answers

- **Type / feature:** Widget / Accounts: sign up, sign in, sign out
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier
- **Steps:** Type the name; go on; go back
- **Test data:** محمود
- **Expected result:** The name is still there and in the saved draft
- **Test:** `test/widget/sign_up_test.dart`, "TC-WIDGET-009 going back keeps the answers"

### TC-WIDGET-049: a wrong code says how many tries are left; the timer allows a new code after 60 s

- **Type / feature:** Widget / Accounts: sign up, sign in, sign out
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier
- **Steps:** Type a wrong code, then an expired one; wait 61 seconds and resend
- **Test data:** Wrong with 2 tries left; expired
- **Expected result:** "الكود غير صحيح. باقية لك محاولتان."; then the expired message; after 60 seconds "أعد إرسال الكود" sends a new one
- **Test:** `test/widget/sign_up_test.dart`, "TC-WIDGET-049 a wrong code says how many tries are left; the timer allows a new code after 60 s"

### TC-WIDGET-050: forgot password through the backend: the code, a new password, then signed in

- **Type / feature:** Widget / Accounts: sign up, sign in, sign out
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier
- **Steps:** From "نسيت كلمة السر": the number, the code, a new password twice
- **Test data:** 01012345678, 123456, new12345
- **Expected result:** The code is asked for a reset, the password is changed with the confirmation token, and the business is signed in with it
- **Test:** `test/widget/sign_up_test.dart`, "TC-WIDGET-050 forgot password through the backend: the code, a new password, then signed in"

### TC-WIDGET-051: a factory owner who also trades picks both and can buy and sell

- **Type / feature:** Widget / Accounts: sign up, sign in, sign out
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier
- **Steps:** Choose trader, factory owner and supplier, then remove supplier; finish sign-up
- **Test data:** محمود, مصنع النور, السادات
- **Expected result:** The profile has kinds factory and trader (in that order), kind factory, and can buy and sell
- **Test:** `test/widget/sign_up_test.dart`, "TC-WIDGET-051 a factory owner who also trades picks both and can buy and sell"

### TC-WIDGET-010: off: sign-up ends at the photo and creates the account

- **Type / feature:** Widget / Profile and papers
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier
- **Steps:** Finish a sign-up without a photo
- **Test data:** Papers off (as in the released app); a sign-up left at the photo step
- **Expected result:** Step 5 of 5; the account is created and nothing is uploaded
- **Test:** `test/widget/papers_flag_test.dart`, "TC-WIDGET-010 off: sign-up ends at the photo and creates the account"

### TC-WIDGET-011: on: the papers step follows

- **Type / feature:** Widget / Profile and papers
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier
- **Steps:** Skip the photo
- **Test data:** Papers on; the same sign-up
- **Expected result:** Step 6 of 6 asks for the papers; the account is not created yet
- **Test:** `test/widget/papers_flag_test.dart`, "TC-WIDGET-011 on: the papers step follows"

### TC-WIDGET-012: off: the profile says it comes later

- **Type / feature:** Widget / Profile and papers
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier
- **Steps:** Open the verification card of a profile
- **Test data:** Papers off
- **Expected result:** "قريباً" and no upload button
- **Test:** `test/widget/papers_flag_test.dart`, "TC-WIDGET-012 off: the profile says it comes later"

### TC-WIDGET-013: on: the profile offers the upload

- **Type / feature:** Widget / Profile and papers
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier
- **Steps:** Open the verification card of a profile
- **Test data:** Papers on
- **Expected result:** The upload button
- **Test:** `test/widget/papers_flag_test.dart`, "TC-WIDGET-013 on: the profile offers the upload"

### TC-WIDGET-014: every step, then the request is published with the answers

- **Type / feature:** Widget / Request form
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier
- **Steps:** Answer all 10 steps; check the review; publish
- **Test data:** Yellow corn, any origin, ١٢٠ tons, "رطوبة 14%", bulk, today's average + 500, in 7 days, السادات, bank transfer; two ads at 24,000 and 25,000
- **Expected result:** Steps that need an answer ask for it; the average shows 24,500; the review shows every answer; the request is saved with them and the draft is gone
- **Test:** `test/widget/request_form_test.dart`, "TC-WIDGET-014 every step, then the request is published with the answers"

### TC-WIDGET-015: a product with one origin does not ask for it

- **Type / feature:** Widget / Request form
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier
- **Steps:** Choose a product with one origin; tap "التالي"
- **Test data:** كسب صويا 46%
- **Expected result:** 9 steps instead of 10; the next one asks for the quantity
- **Test:** `test/widget/request_form_test.dart`, "TC-WIDGET-015 a product with one origin does not ask for it"

### TC-WIDGET-016: two quick taps on "التالي" move one step, not two

- **Type / feature:** Widget / Request form
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier
- **Steps:** Tap "التالي" twice quickly on the first step
- **Test data:** The market average answers after 0.3 seconds
- **Expected result:** Step 2, not step 3
- **Test:** `test/widget/request_form_test.dart`, "TC-WIDGET-016 two quick taps on "التالي" move one step, not two"

### TC-WIDGET-017: when the market average cannot be read, the form still goes on

- **Type / feature:** Widget / Request form
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier
- **Steps:** Tap "التالي" on the first step
- **Test data:** The market average cannot be read
- **Expected result:** Step 2
- **Test:** `test/widget/request_form_test.dart`, "TC-WIDGET-017 when the market average cannot be read, the form still goes on"

### TC-WIDGET-018: a form left days ago at the origin goes on: later answers are checked at their own step

- **Type / feature:** Widget / Request form
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier
- **Steps:** Open the form; tap "التالي"
- **Test data:** A draft left 3 days ago at the origin step, with a delivery day now past
- **Expected result:** Step 3: the delivery day is checked at its own step
- **Test:** `test/widget/request_form_test.dart`, "TC-WIDGET-018 a form left days ago at the origin goes on: later answers are checked at their own step"

### TC-WIDGET-019: a form left days ago comes back; its past delivery day is refused and can be changed

- **Type / feature:** Widget / Request form
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier
- **Steps:** Open the form; tap "التالي"; open the date wheel; confirm; tap "التالي"
- **Test data:** A draft left 3 days ago at the delivery step
- **Expected result:** The draft is back; the past day is refused; the wheel opens on a day that can be chosen; step 8
- **Test:** `test/widget/request_form_test.dart`, "TC-WIDGET-019 a form left days ago comes back; its past delivery day is refused and can be changed"

### TC-WIDGET-020: every step, then the ad is published with the answers

- **Type / feature:** Widget / Ad form
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier
- **Steps:** Answer all 9 steps; publish
- **Test data:** Yellow corn, Brazilian, "رطوبة 13%", 5 tons, smallest order 10 then 2, 24,750 EGP, delivered in 3 days, transfer and deferred, السادات
- **Expected result:** Origin, payment and place are asked for; a smallest order above the stock is refused; the ad is saved with every answer
- **Test:** `test/widget/ad_form_test.dart`, "TC-WIDGET-020 every step, then the ad is published with the answers"

### TC-WIDGET-021: hiding the price: asked first, shown as "السعر عند الطلب", saved without a price

- **Type / feature:** Widget / Ad form
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier
- **Steps:** At the price, tap "إخفاء السعر" and change your mind; tap again and confirm; publish
- **Test data:** The same product
- **Expected result:** The first time nothing changes; then the price disappears, the review says "السعر عند الطلب" and the ad is saved without a price
- **Test:** `test/widget/ad_form_test.dart`, "TC-WIDGET-021 hiding the price: asked first, shown as "السعر عند الطلب", saved without a price"

### TC-WIDGET-022: a hidden price can be shown again

- **Type / feature:** Widget / Ad form
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier
- **Steps:** Hide the price, then show it again
- **Test data:** The same product
- **Expected result:** The price step is back with its value
- **Test:** `test/widget/ad_form_test.dart`, "TC-WIDGET-022 a hidden price can be shown again"

### TC-WIDGET-023: two quick taps on "التالي" do not skip the origin

- **Type / feature:** Widget / Ad form
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier
- **Steps:** Tap "التالي" twice quickly on the first step
- **Test data:** The market average answers after 0.3 seconds
- **Expected result:** Step 2 (origin) is not skipped
- **Test:** `test/widget/ad_form_test.dart`, "TC-WIDGET-023 two quick taps on "التالي" do not skip the origin"

### TC-WIDGET-024: editing starts from the saved ad and keeps its id

- **Type / feature:** Widget / Ad form
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier
- **Steps:** Open a saved ad for editing; go through the steps; save
- **Test data:** 150 tons at 23,000
- **Expected result:** "احفظ التعديلات"; the saved values are kept
- **Test:** `test/widget/ad_form_test.dart`, "TC-WIDGET-024 editing starts from the saved ad and keeps its id"

### TC-WIDGET-025: shows the product, price, origin, packaging, seller, place, quantity and time

- **Type / feature:** Widget / Ad card
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier
- **Steps:** Show a card
- **Test data:** The sample ad, 3 hours old
- **Expected result:** Product, 25,000 EGP per ton, origin, packaging, seller, place, quantity and "نُشر منذ 3 ساعات"; no badge
- **Test:** `test/widget/market_test.dart`, "TC-WIDGET-025 shows the product, price, origin, packaging, seller, place, quantity and time"

### TC-WIDGET-026: a hidden price says "السعر عند الطلب"; a verified seller has the badge

- **Type / feature:** Widget / Ad card
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier
- **Steps:** Show a card
- **Test data:** A hidden price and a verified seller
- **Expected result:** "السعر عند الطلب" and the badge
- **Test:** `test/widget/market_test.dart`, "TC-WIDGET-026 a hidden price says "السعر عند الطلب"; a verified seller has the badge"

### TC-WIDGET-027: its owner sees how long it stays, and when it has ended

- **Type / feature:** Widget / Ad card
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier
- **Steps:** Show the seller their own card
- **Test data:** Ads 21.5 and 25 hours old
- **Expected result:** "نشط · باقي ساعتين"; "منتهي · لا يظهر في السوق"
- **Test:** `test/widget/market_test.dart`, "TC-WIDGET-027 its owner sees how long it stays, and when it has ended"

### TC-WIDGET-028: "تطبيق" returns what was chosen

- **Type / feature:** Widget / Filters sheet
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier
- **Steps:** Choose a governorate, both switches, a highest price, an origin and a packaging; tap "تطبيق"
- **Test data:** Corn; الشرقية, 22,000, Brazilian, bulk
- **Expected result:** Exactly these filters are returned
- **Test:** `test/widget/market_test.dart`, "TC-WIDGET-028 "تطبيق" returns what was chosen"

### TC-WIDGET-029: "مسح الكل" keeps only the product; closing changes nothing

- **Type / feature:** Widget / Filters sheet
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier
- **Steps:** Tap "مسح الكل"; open again and close
- **Test data:** Corn, Brazilian, verified only
- **Expected result:** Only the product stays; closing changes nothing
- **Test:** `test/widget/market_test.dart`, "TC-WIDGET-029 "مسح الكل" keeps only the product; closing changes nothing"

### TC-WIDGET-030: closing the governorate list without choosing keeps the place

- **Type / feature:** Widget / Filters sheet
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier
- **Steps:** Open the governorate list and close it; tap "تطبيق"
- **Test data:** الشرقية, العاشر من رمضان
- **Expected result:** The place is kept
- **Test:** `test/widget/market_test.dart`, "TC-WIDGET-030 closing the governorate list without choosing keeps the place"

### TC-WIDGET-031: "كل المحافظات" clears the place

- **Type / feature:** Widget / Filters sheet
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier
- **Steps:** Open the governorate list; choose "كل المحافظات"; tap "تطبيق"
- **Test data:** The same place
- **Expected result:** No place
- **Test:** `test/widget/market_test.dart`, "TC-WIDGET-031 "كل المحافظات" clears the place"

### TC-WIDGET-032: a range that ends below its start is explained and not applied until it is corrected

- **Type / feature:** Widget / Filters sheet
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier
- **Steps:** Tap "تطبيق" with a wrong range; correct it; tap again
- **Test data:** From 25,000 to 20,000
- **Expected result:** "الحد الأدنى أكبر من الحد الأعلى" and the sheet stays open; then the corrected range is returned
- **Test:** `test/widget/market_test.dart`, "TC-WIDGET-032 a range that ends below its start is explained and not applied until it is corrected"

### TC-WIDGET-033: a market without ads suggests posting a request

- **Type / feature:** Widget / Empty and error states
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier
- **Steps:** Open the market
- **Test data:** No ads
- **Expected result:** "لا توجد عروض بهذه الشروط" and the button "اطلب بضاعة"
- **Test:** `test/widget/market_test.dart`, "TC-WIDGET-033 a market without ads suggests posting a request"

### TC-WIDGET-034: filters that hide every ad can be removed from the same place

- **Type / feature:** Widget / Empty and error states
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier
- **Steps:** Open the market with filters that hide the only ad; tap "إزالة الفلاتر"
- **Test data:** An Argentine ad, filter Brazilian
- **Expected result:** The ad appears
- **Test:** `test/widget/market_test.dart`, "TC-WIDGET-034 filters that hide every ad can be removed from the same place"

### TC-WIDGET-035: no connection: says so, and "حاول مرة أخرى" loads the ads

- **Type / feature:** Widget / Empty and error states
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier
- **Steps:** Open the market without a connection; connect; tap "حاول مرة أخرى"
- **Test data:** Reading the ads fails, then works
- **Expected result:** "تعذّر تحميل البيانات"; then the ad appears
- **Test:** `test/widget/market_test.dart`, "TC-WIDGET-035 no connection: says so, and "حاول مرة أخرى" loads the ads"

### TC-WIDGET-036: one item: a skeleton while loading, a message when it no longer exists or fails

- **Type / feature:** Widget / Empty and error states
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier
- **Steps:** Show one item that is loading, then deleted, then failing
- **Test data:** An answer that never comes, nothing, an error
- **Expected result:** A skeleton; "هذا العنصر لم يعد موجوداً"; "تعذّر تحميل البيانات"
- **Test:** `test/widget/market_test.dart`, "TC-WIDGET-036 one item: a skeleton while loading, a message when it no longer exists or fails"

### TC-WIDGET-037: the latest saved average and its change: no seller's price, and no ad is read

- **Type / feature:** Widget / Today's prices
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier
- **Steps:** Show today's prices
- **Test data:** Saved averages 24,000 yesterday and 25,000 today; live ads at 21,000 and 29,000
- **Expected result:** 25,000 with "1,000 (4.2%)" and "متوسط اليوم"; neither ad's price; no ad is read (البورصة reads only prices/{id})
- **Test:** `test/widget/market_test.dart`, "TC-WIDGET-037 the latest saved average and its change: no seller's price, and no ad is read"

### TC-WIDGET-038: no saved average yet

- **Type / feature:** Widget / Today's prices
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier
- **Steps:** Show today's prices
- **Test data:** No saved average
- **Expected result:** "لا توجد أسعار مسجلة بعد"
- **Test:** `test/widget/market_test.dart`, "TC-WIDGET-038 no saved average yet"

### TC-WIDGET-039: shows the number the Egyptian way, with call and WhatsApp side by side

- **Type / feature:** Widget / Contact buttons
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier
- **Steps:** Show the contact card
- **Test data:** +201012345678
- **Expected result:** 01012345678 with two equal buttons, "اتصال" and "واتساب", at least 48 high
- **Test:** `test/widget/contact_card_test.dart`, "TC-WIDGET-039 shows the number the Egyptian way, with call and WhatsApp side by side"

### TC-WIDGET-040: call dials the full number

- **Type / feature:** Widget / Contact buttons
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier
- **Steps:** Tap "اتصال"
- **Test data:** The same number
- **Expected result:** Opens tel:+201012345678
- **Test:** `test/widget/contact_card_test.dart`, "TC-WIDGET-040 call dials the full number"

### TC-WIDGET-041: WhatsApp opens the app straight to the chat when it is installed

- **Type / feature:** Widget / Contact buttons
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier
- **Steps:** Tap "واتساب"
- **Test data:** WhatsApp is installed
- **Expected result:** Opens the chat in the app with the message
- **Test:** `test/widget/contact_card_test.dart`, "TC-WIDGET-041 WhatsApp opens the app straight to the chat when it is installed"

### TC-WIDGET-042: without the WhatsApp app it opens wa.me in the browser

- **Type / feature:** Widget / Contact buttons
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier
- **Steps:** Tap "واتساب"
- **Test data:** WhatsApp is not installed
- **Expected result:** Opens https://wa.me/201012345678 in the browser
- **Test:** `test/widget/contact_card_test.dart`, "TC-WIDGET-042 without the WhatsApp app it opens wa.me in the browser"

### TC-WIDGET-043: when WhatsApp cannot open at all, it says so in Arabic

- **Type / feature:** Widget / Contact buttons
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier
- **Steps:** Tap "واتساب"
- **Test data:** Nothing can open it
- **Expected result:** "تطبيق واتساب غير مثبت على هاتفك"
- **Test:** `test/widget/contact_card_test.dart`, "TC-WIDGET-043 when WhatsApp cannot open at all, it says so in Arabic"

### TC-WIDGET-044: a device that cannot call shows the number to dial from a phone

- **Type / feature:** Widget / Contact buttons
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier
- **Steps:** Tap "اتصال"
- **Test data:** A device that cannot call
- **Expected result:** The number to dial from a phone is shown
- **Test:** `test/widget/contact_card_test.dart`, "TC-WIDGET-044 a device that cannot call shows the number to dial from a phone"

### TC-WIDGET-045: without a usable number both buttons are off and the card says why

- **Type / feature:** Widget / Contact buttons
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier
- **Steps:** Show the card without a usable number; tap "واتساب"
- **Test data:** None, empty, 0123
- **Expected result:** Both buttons are off, the card says why, and nothing opens
- **Test:** `test/widget/contact_card_test.dart`, "TC-WIDGET-045 without a usable number both buttons are off and the card says why"

### TC-WIDGET-046: retired 25 Dec 2026 (on the phone apps: why activation is needed, details on WhatsApp, nothing about paying)

The app no longer shows a price, a plan or a way to pay on any platform: see TC-WIDGET-096 to 099 and 102.

### TC-WIDGET-047: refused and not-active accounts keep their exact words

- **Type / feature:** Widget / Account activation
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier
- **Steps:** Show the not-active and refused screens
- **Test data:** None
- **Expected result:** Each shows its exact title and text
- **Test:** `test/widget/account_gate_test.dart`, "TC-WIDGET-047 refused and not-active accounts keep their exact words"

### TC-WIDGET-048: the password hides behind dots until the eye is tapped

- **Type / feature:** Widget / Accounts: sign up, sign in, sign out
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier
- **Steps:** Type a password; tap the eye
- **Test data:** feed1234
- **Expected result:** The password shows as dots until the eye is tapped; "نسيت كلمة السر؟" is offered
- **Test:** `test/widget/login_and_forms_test.dart`, "TC-WIDGET-048 the password hides behind dots until the eye is tapped"

### TC-WIDGET-052: retired 25 Dec 2026 (on the web app: the plan, its price and features, InstaPay, and "دفعت")

The app no longer shows a price, a plan or a way to pay on any platform: see TC-WIDGET-096 to 099 and 102.

### TC-WIDGET-053: retired 25 Dec 2026 (an ended subscription on the web asks to renew; a claimed payment shows as received)

The app no longer shows a price, a plan or a way to pay on any platform: see TC-WIDGET-096 to 099 and 102.

### TC-WIDGET-054: the support button opens a WhatsApp chat with the number from config

- **Type / feature:** Widget / Account activation
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier
- **Steps:** Show the refused screen
- **Test data:** Support number +201000000777 in config/subscription
- **Expected result:** A "تواصل معنا على واتساب" link to https://wa.me/201000000777 with a message
- **Test:** `test/widget/account_gate_test.dart`, "TC-WIDGET-054 the support button opens a WhatsApp chat with the number from config"

### TC-WIDGET-055: the draft asks for each front page and both numbers, and sends western digits

- **Type / feature:** Widget / Profile and papers
- **Preconditions:** Stand-ins for the server
- **Steps:** Fill the papers draft step by step and send it
- **Test data:** Pages for both fronts and a tax card back; numbers ١٢٣-٤٥٦-٧٨٩ and " 40213 "
- **Expected result:** Says what is missing in order (front page, then the number); sends 123-456-789 and 40213 with the three pages
- **Test:** `test/widget/verification_test.dart`, "TC-WIDGET-055 the draft asks for each front page and both numbers, and sends western digits"

### TC-WIDGET-056: the profile shows each status: not sent, under review, refused with the reason, verified

- **Type / feature:** Widget / Profile and papers
- **Preconditions:** Stand-ins for the server
- **Steps:** Show the verification card for each review status
- **Test data:** none; pending; rejected with "صورة غير واضحة"; approved
- **Expected result:** لم يتم الرفع / قيد المراجعة / مرفوض with "السبب: …" / تم التوثيق ✓; an upload or re-upload button except when verified
- **Test:** `test/widget/verification_test.dart`, "TC-WIDGET-056 the profile shows each status: not sent, under review, refused with the reason, verified"

### TC-WIDGET-057: framing: corners crop, the turn buttons turn, and the frame comes back

- **Type / feature:** Widget / Profile and papers
- **Preconditions:** None
- **Steps:** Open the framing screen, drag a corner, turn right, drag the opposite corner, use the photo
- **Test data:** A 400×300 photo
- **Expected result:** One quarter turn; turning resets the crop; the crop follows the last drag
- **Test:** `test/widget/verification_test.dart`, "TC-WIDGET-057 framing: corners crop, the turn buttons turn, and the frame comes back"

### TC-WIDGET-058: the badge: your own follows your profile at once, others on the contact card

- **Type / feature:** Widget / Profile and papers
- **Preconditions:** Signed in as a verified business
- **Steps:** Check your own badge, then show a contact card of a verified business
- **Test data:** Own profile verified; the other business in the verified list
- **Expected result:** Your own badge shows without a restart; the contact card shows the "موثّق" badge beside "رقم …"
- **Test:** `test/widget/verification_test.dart`, "TC-WIDGET-058 the badge: your own follows your profile at once, others on the contact card"

### TC-WIDGET-059: what is missing shows above the send button and goes once the form changes

- **Type / feature:** Widget / Profile and papers
- **Preconditions:** Stand-ins for the server
- **Steps:** Open the papers screen, tap "أرسل للمراجعة" with nothing added, then type in the tax number
- **Test data:** The number 1
- **Expected result:** "أضف صورة البطاقة الضريبية" shows beside the button (in sight however far the form is
  scrolled) and disappears as soon as the form changes; nothing is sent
- **Test:** `test/widget/verification_test.dart`, "TC-WIDGET-059 what is missing shows above the send button and goes once the form changes"

### TC-WIDGET-063: a wrong number says what is wrong with it, under its own box

- **Type / feature:** Widget / Profile and papers
- **Preconditions:** Stand-ins for the server
- **Steps:** Try each kind of wrong number; then on the papers screen tap "أرسل للمراجعة" and type a short tax number
- **Test data:** empty, 12a-456, 123.456.789, 1234567, a 14-digit national ID, 1-234-567-890, ١٢٣ ٤٥٦ ٧٨٩; a
  register number equal to the tax number, then 124578965214785
- **Expected result:** Each gets its own reason: empty (where to find it), letters, other symbols, too few digits (how
  many), a national ID, too many (maybe the file number), and a register number equal to the tax number; the 9 digits
  in Arabic numerals and a long register number pass. The box shows "9 أرقام، مثل 123-456-789" before anything is
  wrong, nothing red before the first try, then the reason under the box itself, changing as it is typed
- **Test:** `test/widget/verification_test.dart`, "TC-WIDGET-063 a wrong number says what is wrong with it, under its own box"

### TC-WIDGET-060: sign-up with a code sent by hand: asked, its live status, a wrong try, then the password

- **Type / feature:** Widget / Accounts: sign up, sign in, sign out
- **Preconditions:** Codes sent by hand (docs/MANUAL_OTP.md); stand-ins for the server
- **Steps:** Type the number and tap "اطلب كود التفعيل"; staff mark the code sent; type a wrong code, then the right one;
  the password twice
- **Test data:** 01012345678, 111111, 482913, feed1234
- **Expected result:** The button says "اطلب كود التفعيل"; the hint says the code comes on WhatsApp from FeedTech's
  number within minutes and is good for 30 minutes; a new request waits 2 minutes; the status changes by itself from
  "وصل طلبك إلى فريق فيد تك…" to "أرسلنا لك الكود على واتساب. اكتبه هنا."; the wrong code leaves 4 tries; the
  password is added to the request's account
- **Test:** `test/widget/sign_up_test.dart`, "TC-WIDGET-060 sign-up with a code sent by hand: asked, its live status, a wrong try, then the password"

### TC-WIDGET-061: a request too soon or past the day's 5, or a code not sent yet, says so

- **Type / feature:** Widget / Accounts: sign up, sign in, sign out
- **Preconditions:** Codes sent by hand; stand-ins for the server
- **Steps:** Ask while the 2 minutes run, then once more after the day's 5 requests
- **Test data:** 01012345678; wait 90 s; 60 minutes until tomorrow
- **Expected result:** "انتظر 90 ثانية ثم اطلب الكود مرة أخرى."; "طلبت الكود مرات كثيرة. حاول مرة أخرى بعد 60 دقيقة."; no
  request is made. A try before staff made the code says "لم يُرسل الكود بعد…"
- **Test:** `test/widget/sign_up_test.dart`, "TC-WIDGET-061 a request too soon or past the day's 5, or a code not sent yet, says so"

### TC-WIDGET-062: forgot password with codes sent by hand: WhatsApp to customer service

- **Type / feature:** Widget / Accounts: sign up, sign in, sign out
- **Preconditions:** Codes sent by hand; the plan has a customer-service number
- **Steps:** Type the phone number on the sign-in screen and tap "نسيت كلمة السر؟"
- **Test data:** 01012345678; customer service 01099998888
- **Expected result:** WhatsApp opens to 201099998888 with "نسيت كلمة السر لحسابي في فيد تك برقم 01012345678"; no code
  is asked (staff reset it: `node admins.mjs user-password`)
- **Test:** `test/widget/sign_up_test.dart`, "TC-WIDGET-062 forgot password with codes sent by hand: WhatsApp to customer service"

### TC-WIDGET-064: export: this month by default, a clear message when the period has nothing, last month on tap

- **Type / feature:** Widget / Reports, payments and Excel
- **Preconditions:** Stand-ins for the server; the business مصنع الأمل
- **Steps:** Open "تقاريري وصادراتي"; tap "تحميل ملف إكسل"; choose "الشهر الماضي" and tap it again
- **Test data:** A month with no records
- **Expected result:** This month is chosen and the file name shown; the button reads this month, says "لا توجد بيانات في هذه الفترة" and saves nothing; then it reads last month
- **Test:** `test/widget/reports_test.dart`, "TC-WIDGET-064 export: this month by default, a clear message when the period has nothing, last month on tap"

### TC-WIDGET-065: export: the Excel file and a CSV of one sheet, read once; the reminder opens last month

- **Type / feature:** Widget / Reports, payments and Excel
- **Preconditions:** Stand-ins for the server
- **Steps:** Tap "تحميل ملف إكسل", then "تحميل CSV" on المشتريات; open the screen as the reminder does
- **Test data:** November's orders (TC-UNIT-096)
- **Expected result:** An .xlsx named for the business and month, whose المشتريات sheet has the seller; then a CSV of that sheet, without reading again; opened for last month, it reads last month
- **Test:** `test/widget/reports_test.dart`, "TC-WIDGET-065 export: the Excel file and a CSV of one sheet, read once; the reminder opens last month"

### TC-WIDGET-066: payments: record one, see what is left, delete it, add a private note

- **Type / feature:** Widget / Reports, payments and Excel
- **Preconditions:** Stand-ins for the server; I am the buyer
- **Steps:** Tap "سجّل دفعة", type 100,000, choose InstaPay, save; delete it; add a note
- **Test data:** An order of 250,000 from شركة النور
- **Expected result:** Unpaid with 250,000 left and "لا يراه شركة النور"; after saving, partly paid with 150,000 left; after deleting, unpaid again; the note is saved and shown
- **Test:** `test/widget/reports_test.dart`, "TC-WIDGET-066 payments: record one, see what is left, delete it, add a private note"

### TC-WIDGET-067: month summary: bought, sold, net, paid and what is left, the chart, and other months

- **Type / feature:** Widget / Reports, payments and Excel
- **Preconditions:** Stand-ins for the server
- **Steps:** Open "ملخص الشهر"; go to the month before; tap "تحميل ملف إكسل"
- **Test data:** An empty month, then November's orders
- **Expected result:** An empty month says so; then 350,000 bought, 520,000 sold, 170,000 net, 200,000 paid, 150,000 I owe, 520,000 owed to me, the daily chart, and an .xlsx
- **Test:** `test/widget/reports_test.dart`, "TC-WIDGET-067 month summary: bought, sold, net, paid and what is left, the chart, and other months"

### TC-WIDGET-068: customers and suppliers: each with totals and balance, searchable, to Excel

- **Type / feature:** Widget / Reports, payments and Excel
- **Preconditions:** Stand-ins for the server
- **Steps:** Open "عملائي ومورديني"; search "النور"; tap "إكسل"
- **Test data:** November's orders
- **Expected result:** Three companies with what is owed either way; the search leaves شركة النور; the Excel file has that one company
- **Test:** `test/widget/reports_test.dart`, "TC-WIDGET-068 customers and suppliers: each with totals and balance, searchable, to Excel"

### TC-WIDGET-069: import ads: the template, each row checked with its errors, then the valid ones in one go

- **Type / feature:** Widget / Reports, payments and Excel
- **Preconditions:** Stand-ins for the server and the file picker
- **Steps:** Download the template; choose a file; tap "انشر الصالح فقط (1)" and confirm
- **Test data:** A good corn row and a wheat row (not in the catalogue)
- **Expected result:** The template is saved; row 2 is ready, row 3 says the product is unknown; only the good ad is published, with the seller's place
- **Test:** `test/widget/reports_test.dart`, "TC-WIDGET-069 import ads: the template, each row checked with its errors, then the valid ones in one go"

### TC-WIDGET-070: the Apple button: only once switched on, black, as tall as the main button, on both screens

- **Type / feature:** Widget / Accounts: sign up, sign in, sign out
- **Preconditions:** Codes sent by hand; the web on a computer
- **Steps:** Open the sign-in screen with Apple off, then switched on in config/auth; tap the Apple button; open the new-account screen; show the button on a dark screen; switch to the backend's codes
- **Test data:** None
- **Expected result:** No button while off. Switched on: "أو", then a black "المتابعة باستخدام Apple" as tall as "دخول"; the tap starts the Apple sign-in; the button on the new-account screen too; white on a dark screen; no button with the backend's codes
- **Test:** `test/widget/apple_sign_in_test.dart`, "TC-WIDGET-070 the Apple button: only once switched on, black, as tall as the main button, on both screens"

### TC-WIDGET-071: an Apple account proves its phone first; the password is optional

- **Type / feature:** Widget / Accounts: sign up, sign in, sign out
- **Preconditions:** Signed in with Apple, no proved phone
- **Steps:** Tap back on the first screen; ask for a code; type it; tap "تخطي الآن". Again, this time with a password
- **Test data:** 01012345678, code 482913, password feed1234
- **Expected result:** "أكّد رقم موبايلك"; back signs out; skipping adds no password and opens the app; with a password the phone's login is added to the same account
- **Test:** `test/widget/apple_sign_in_test.dart`, "TC-WIDGET-071 an Apple account proves its phone first; the password is optional"

### TC-WIDGET-072: a phone that already has an account: Apple joins it, no second account

- **Type / feature:** Widget / Accounts: sign up, sign in, sign out
- **Preconditions:** Signed in with Apple; the number already has an account
- **Steps:** Ask for a code; type a wrong password, then the right one; tap "ادخل واربط Apple"
- **Test data:** 01012345678, wrong123, then feed1234
- **Expected result:** "الرقم ده عليه حساب بالفعل" with the number; no code is asked for; a wrong password says so; the right one links Apple to that account
- **Test:** `test/widget/apple_sign_in_test.dart`, "TC-WIDGET-072 a phone that already has an account: Apple joins it, no second account"

### TC-WIDGET-073: closed half-way, an Apple account opens at its phone step again

- **Type / feature:** Widget / Accounts: sign up, sign in, sign out
- **Preconditions:** Signed in with Apple, no proved phone (the app was closed before the code)
- **Steps:** Open the app
- **Test data:** None
- **Expected result:** "أكّد رقم موبايلك", nothing else
- **Test:** `test/widget/apple_sign_in_test.dart`, "TC-WIDGET-073 closed half-way, an Apple account opens at its phone step again"

### TC-WIDGET-074: the profile starts with the name Apple gave

- **Type / feature:** Widget / Accounts: sign up, sign in, sign out
- **Preconditions:** Apple gave the name سارة أحمد
- **Steps:** Open the profile step of sign-up
- **Test data:** سارة أحمد
- **Expected result:** The name field already says سارة أحمد
- **Test:** `test/widget/apple_sign_in_test.dart`, "TC-WIDGET-074 the profile starts with the name Apple gave"

### TC-WIDGET-075: طرق الدخول: add a password, link or unlink Apple, never the last way in

- **Type / feature:** Widget / Accounts: sign up, sign in, sign out
- **Preconditions:** An account with Apple only
- **Steps:** Add a password; unlink Apple; link it again
- **Test data:** Password feed1234
- **Expected result:** Apple cannot be removed while it is the only way in; the password is added; after unlinking Apple the password cannot be removed; Apple links again
- **Test:** `test/widget/apple_sign_in_test.dart`, "TC-WIDGET-075 طرق الدخول: add a password, link or unlink Apple, never the last way in"

### TC-WIDGET-076: retired 25 Dec 2026 (on iPhone: no price, no way to pay, no call to pay or renew; the team gets in touch)

The app no longer shows a price, a plan or a way to pay on any platform: see TC-WIDGET-096 to 099 and 102.

### TC-WIDGET-077: report an ad: a reason is required, it goes to FeedTech once, the seller is not told

- **Type / feature:** Widget / Reporting and blocking (App Store 1.2)
- **Preconditions:** Signed in; someone else's live ad
- **Steps:** Open the ad → ⋯ → بلّغ عن الإعلان; send with no reason; pick "احتيال", add a note, send; report it again
- **Test data:** Reason fraud, note "سعر وهمي"
- **Expected result:** Without a reason the form says to pick one; then one report reaches FeedTech with the reason and note, and "وصل بلاغك… خلال 24 ساعة" shows; the second time says it was already reported; the seller gets nothing
- **Test:** `test/widget/moderation_test.dart`, "TC-WIDGET-077 report an ad: a reason is required, it goes to FeedTech once, the seller is not told"

### TC-WIDGET-078: block a business: asked first, its ad disappears at once, and unblocking brings it back

- **Type / feature:** Widget / Reporting and blocking (App Store 1.2)
- **Preconditions:** Signed in; another business's ad on screen
- **Steps:** ⋯ → احظر …; cancel; again and confirm; then الإعدادات → النشاطات المحظورة → unblock
- **Test data:** One ad of another business
- **Expected result:** Nothing happens on cancel; after confirming, the ad shows "حظرت …" and leaves the lists; unblocking brings it back
- **Test:** `test/widget/moderation_test.dart`, "TC-WIDGET-078 block a business: asked first, its ad disappears at once, and unblocking brings it back"

### TC-WIDGET-079: hidden content: others see "not available", the owner sees why; no menu on your own ad

- **Type / feature:** Widget / Reporting and blocking (App Store 1.2)
- **Preconditions:** An ad staff hid after a report
- **Steps:** Open it as another business, then as its owner
- **Test data:** One hidden ad
- **Expected result:** Others see "هذا المحتوى غير متاح"; the owner sees "أخفى فريق فيد تك هذا الإعلان"; your own ad has no report menu
- **Test:** `test/widget/moderation_test.dart`, "TC-WIDGET-079 hidden content: others see "not available", the owner sees why; no menu on your own ad"

### TC-WIDGET-080: words FeedTech does not publish are refused in every free-text field, whatever their spelling

- **Type / feature:** Widget / Reporting and blocking (App Store 1.2)
- **Preconditions:** None
- **Steps:** Check text with listed words written plainly, with diacritics, stretched letters, other alef forms and capitals; and inside longer words
- **Test data:** Arabic and English words from `lib/core/utils/word_filter.dart`
- **Expected result:** Every spelling is refused with "احذف الألفاظ غير اللائقة"; ordinary words that only contain one are accepted
- **Test:** `test/widget/moderation_test.dart`, "TC-WIDGET-080 words FeedTech does not publish are refused in every free-text field, whatever their spelling"

### TC-WIDGET-081: account deletion: asked twice, a password account confirms with its password; an iPhone account with Apple goes to Apple instead

- **Type / feature:** Widget / Accounts: sign up, sign in, sign out
- **Preconditions:** Signed in with a password; then an iPhone account signed in with Apple
- **Steps:** حسابي → حذف الحساب; confirm; type the password
- **Test data:** Password feed1234
- **Expected result:** The data and the login are deleted only after both confirmations and the password; with Apple on an iPhone, Apple's own sign-in confirms and the Apple link is revoked (App Store 5.1.1(v))
- **Test:** `test/widget/moderation_test.dart`, "TC-WIDGET-081 account deletion: asked twice, a password account confirms with its password; an iPhone account with Apple goes to Apple instead"

### TC-WIDGET-082: lists leave out hidden content and blocked businesses, and change when someone is blocked

- **Type / feature:** Widget / Reporting and blocking (App Store 1.2)
- **Preconditions:** A stream of ads from two businesses, one ad hidden
- **Steps:** Listen; block one business; unblock it; stop listening
- **Test data:** Three ads
- **Expected result:** The hidden ad never shows; blocking removes that business's ads at once, unblocking brings them back; nothing more arrives after cancelling
- **Test:** `test/widget/moderation_test.dart`, "TC-WIDGET-082 lists leave out hidden content and blocked businesses, and change when someone is blocked"

### TC-WIDGET-083: the buttons on each platform: Android Google only, Apple first on Apple devices

- **Type / feature:** Widget / Accounts: sign up, sign in, sign out
- **Preconditions:** Google and Apple switched on in config/auth, codes sent by hand
- **Steps:** Ask which buttons show on: the Android app; the App Store iPhone build (with the Apple entitlement), with and without Apple switched on; the Sideloadly iPhone build; a browser on an iPhone, an iPad/Mac, and a computer; with both switched off; with the backend's codes
- **Test data:** None
- **Expected result:** Android: Google. App Store build: Apple then Google, and nothing when Apple is off (guideline 4.8). Sideloadly: Google. iPhone/iPad/Mac browser: Apple then Google (Google alone while Apple is off). Computer: Google then Apple. Nothing when both are off or with the backend's codes
- **Test:** `test/widget/google_sign_in_test.dart`, "TC-WIDGET-083 the buttons on each platform: Android Google only, Apple first on Apple devices"

### TC-WIDGET-084: the Google button: white with the four-colour G, as tall as the main button, on both screens

- **Type / feature:** Widget / Accounts: sign up, sign in, sign out
- **Preconditions:** The Android app, Google switched on
- **Steps:** Open the sign-in screen; tap the Google button; open the new-account screen; show the button on a dark screen; close Google's sheet; let Google refuse
- **Test data:** None
- **Expected result:** "أو", then a white "المتابعة باستخدام Google" with a #747775 border and the G, as tall as "دخول", and no Apple button; the tap starts the Google sign-in; the button on the new-account screen too; #131314 on a dark screen; closing the sheet says nothing; a refusal says "تعذّر الدخول بـ Google"
- **Test:** `test/widget/google_sign_in_test.dart`, "TC-WIDGET-084 the Google button: white with the four-colour G, as tall as the main button, on both screens"

### TC-WIDGET-085: a new Google account proves its phone; a number that has an account gets Google linked

- **Type / feature:** Widget / Accounts: sign up, sign in, sign out
- **Preconditions:** Signed in with Google, no proved phone
- **Steps:** Enter 01012345678, ask for the code, type it, skip the password; then, as a second Google sign-in, enter the same number, which now has an account, and type its password
- **Test data:** 01012345678, code 482913, password feed1234
- **Expected result:** "أكّد رقم موبايلك"; the code is asked for +201012345678 and the step ends. The second time: no code, "ربط Google" and its text, and the password moves Google to that account (google.com, +201012345678, feed1234)
- **Test:** `test/widget/google_sign_in_test.dart`, "TC-WIDGET-085 a new Google account proves its phone; a number that has an account gets Google linked"

### TC-WIDGET-086: طرق الدخول: link or unlink Google, never the last way in; Apple not offered on Android

- **Type / feature:** Widget / Accounts: sign up, sign in, sign out
- **Preconditions:** The Android app; an account with Google only; Google and Apple switched on
- **Steps:** Open طرق الدخول; add a password; unlink Google; link it again
- **Test data:** Password feed1234
- **Expected result:** "Google مربوط بحسابك", no unlink while Google is the only way in, no Apple on Android; the password is added; after unlinking Google the password cannot be removed; Google links again and the password can be removed
- **Test:** `test/widget/google_sign_in_test.dart`, "TC-WIDGET-086 طرق الدخول: link or unlink Google, never the last way in; Apple not offered on Android"

### TC-WIDGET-087: the market: a pull reads the first page again, keeps the ads meanwhile, says تم التحديث

- **Type / feature:** Widget / Pull-to-refresh
- **Preconditions:** The market with one ad
- **Steps:** A second ad is published; pull the market down; then pull while the server fails; then open it while the server fails and pull until it answers
- **Test data:** Two ads
- **Expected result:** While it reloads the first ad stays and no skeleton shows; the ads are read again with the first page's size, the new ad shows, and "تم التحديث"; a failing server says "تعذّر التحديث"; the error screen can be pulled and then shows the ads
- **Test:** `test/widget/refresh_test.dart`, "TC-WIDGET-087 the market: a pull reads the first page again, keeps the ads meanwhile, says تم التحديث"

### TC-WIDGET-088: my orders: a pull reads the deals again, from the server

- **Type / feature:** Widget / Pull-to-refresh
- **Preconditions:** طلباتي with no deals
- **Steps:** A negotiation starts elsewhere; pull the page down
- **Test data:** One deal
- **Expected result:** "لا توجد مفاوضات جارية" first; after the pull the deals are read a second time (a new listener), the negotiation is counted, and "تم التحديث"
- **Test:** `test/widget/refresh_test.dart`, "TC-WIDGET-088 my orders: a pull reads the deals again, from the server"

### TC-WIDGET-089: notifications: pulled when empty, it shows the new one; without internet it says so

- **Type / feature:** Widget / Pull-to-refresh
- **Preconditions:** No notifications
- **Steps:** A notification arrives; pull the empty list; then lose the internet and pull again
- **Test data:** One notification
- **Expected result:** The empty list can be pulled; the notifications are read again and the new one shows, with "تم التحديث"; without internet nothing is read and "لا يوجد اتصال بالإنترنت" shows
- **Test:** `test/widget/refresh_test.dart`, "TC-WIDGET-089 notifications: pulled when empty, it shows the new one; without internet it says so"

### TC-WIDGET-090: the iOS control on iPhones, iPads and Macs; the Android circle elsewhere; both green

- **Type / feature:** Widget / Pull-to-refresh
- **Preconditions:** A page with data that changes
- **Steps:** Show it on Android; show it on an iPhone and pull its large title down; show a page without changing data
- **Test data:** None
- **Expected result:** Android: the Material circle in #1B7A43. iPhone: the iOS control, whose spinner shows in #1B7A43 under the large title (it no longer stretches into the pull), then "تم التحديث". No control on a page without changing data
- **Test:** `test/widget/refresh_test.dart`, "TC-WIDGET-090 the iOS control on iPhones, iPads and Macs; the Android circle elsewhere; both green"

### TC-WIDGET-091: the dashboard: a pull starts the list stream again, says تم التحديث or the error

- **Type / feature:** Widget / Pull-to-refresh
- **Preconditions:** A dashboard page with a live list showing 1
- **Steps:** Pull it down and let the new stream answer 2; pull again and let it fail
- **Test data:** None
- **Expected result:** The pull starts a new listener while 1 stays on screen; 2 shows with "تم التحديث"; a failure says "تعذّر التحديث"
- **Test:** `test/widget/refresh_test.dart`, "TC-WIDGET-091 the dashboard: a pull starts the list stream again, says تم التحديث or the error"

### TC-WIDGET-092: a newer deploy shows "نسخة جديدة متاحة" and a tap reloads; the same or an older one does not

- **Type / feature:** Widget / New version on the web
- **Preconditions:** A web build with a build id
- **Steps:** Open the app while the site serves the same build, an older one, none it can read, and a newer one; tap "تحديث"; open a build without a build id
- **Test data:** Build ids 20261224T0100-abc1234 (this app), 20261223T2300-0ffee11 (older), 20261224T0230-beef123 (newer)
- **Expected result:** The strip shows only for the newer build, above the app; the tap reloads the page; a build without an id never asks
- **Test:** `test/widget/new_version_test.dart`, "TC-WIDGET-092 a newer deploy shows "نسخة جديدة متاحة" and a tap reloads; the same or an older one does not"

### TC-WIDGET-093: on Android a slow pull of under a third of the screen refreshes; iPhones keep the bounce

- **Type / feature:** Widget / Pull-to-refresh
- **Preconditions:** A page with data that changes, on Android, 1000 px tall
- **Steps:** Drag it down slowly by 300 px (no fling) and let go
- **Test data:** None
- **Expected result:** The list refreshes and "تم التحديث" shows. Pages use Android's own scrolling on Android and the bounce on iPhones (under the bounce the same pull did not refresh)
- **Test:** `test/widget/refresh_test.dart`, "TC-WIDGET-093 on Android a slow pull of under a third of the screen refreshes; iPhones keep the bounce"


### TC-WIDGET-094: a pending account: home, البورصة and حسابي; the popup on السوق and طلباتي

- **Type / feature:** Widget / Account activation
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier; a pending account
- **Steps:** Show the tabs; tap "اعرض بضاعتك", السوق and طلباتي, then "بعدين"; open the market and an order the way a notification or link does; open حسابي
- **Test data:** Saved averages for one product
- **Expected result:** Home shows "أسعار اليوم" and the locked-ads card, and no ad is read. السوق and طلباتي carry a lock; each locked tab, shortcut and screen opens "السوق متاح للحسابات المفعّلة" and stays on home. البورصة and the own profile are not locked, another business's profile is. حسابي shows "حسابك لسه مش مفعّل"
- **Test:** `test/widget/account_gate_test.dart`, "TC-WIDGET-094 a pending account has home and البورصة, reads no ads, and gets the popup on السوق and طلباتي"; "TC-WIDGET-094 a pending account حسابي shows the activation card"

### TC-WIDGET-095: an active account opens the market normally

- **Type / feature:** Widget / Account activation
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier; an active account
- **Steps:** Show the tabs; tap السوق; open حسابي
- **Test data:** One live ad
- **Expected result:** No lock and no popup; the market opens; no activation card in حسابي
- **Test:** `test/widget/account_gate_test.dart`, "TC-WIDGET-095 an active account opens the market normally, with no lock or popup"

### TC-WIDGET-096: Android and web: the activation card, no payment words, WhatsApp with the message

- **Type / feature:** Widget / Account activation
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier; not an iPhone (Android and the web share this panel)
- **Steps:** Show حسابي's activation card; tap "اطلب التفعيل على واتساب"
- **Test data:** Support +201000000777; أحمد علي, مصنع الأمل, 01012345678
- **Expected result:** "حسابك لسه مش مفعّل", the neutral line and the six features; no price, plan, InstaPay or payment word; the WhatsApp link is https://wa.me/201000000777 with "أهلاً فيد تك، عايز أفعّل حسابي وأعرف التفاصيل." and the name, business, type and phone; "تحديث", "تسجيل الخروج" and "حذف الحساب". The tap stamps activationRequestedAt once
- **Test:** `test/widget/account_gate_test.dart`, "TC-WIDGET-096 Android and web: no price or payment words; WhatsApp with the support number and the filled-in message, تحديث, sign-out and deletion"

### TC-WIDGET-097: iPhone: the same popup, the WhatsApp app link

- **Type / feature:** Widget / Account activation
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier; an iPhone (`AppEnv.ios`)
- **Steps:** Open the activation popup
- **Test data:** Support +201000000777
- **Expected result:** The same words, features and buttons as on Android, with "بعدين"; the link is whatsapp://send with the same number and message; no payment word
- **Test:** `test/widget/account_gate_test.dart`, "TC-WIDGET-097 iPhone: the same panel and popup, the WhatsApp app link, no payment words"

### TC-WIDGET-098: an expired account is asked to have it activated again

- **Type / feature:** Widget / Account activation
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier; an expired account
- **Steps:** Show حسابي's activation card
- **Test data:** Expired
- **Expected result:** "حسابك محتاج إعادة تفعيل", "اطلب إعادة التفعيل على واتساب" and the matching message; no payment word
- **Test:** `test/widget/account_gate_test.dart`, "TC-WIDGET-098 an expired account is asked to have it activated again"

### TC-WIDGET-099: تحديث reads the server and unlocks at once

- **Type / feature:** Widget / Account activation
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier; a pending account
- **Steps:** Open the popup from السوق; tap "تحديث"; staff activate the account; tap "تحديث" again
- **Test data:** Pending, then active for 30 days
- **Expected result:** First "حسابك لسه مش مفعّل. سيصلك إشعار فور تفعيله." with the popup still open; then the popup closes, "تم تفعيل حسابك", no lock, and السوق opens
- **Test:** `test/widget/account_gate_test.dart`, "TC-WIDGET-099 تحديث reads the server: still pending says so; activated closes the popup and opens the market"

### TC-WIDGET-100: activation while the app is open unlocks the market live

- **Type / feature:** Widget / Account activation
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier; signed in as a pending business (ProfileGate)
- **Steps:** Staff activate the account (a new answer on accounts/{uid}); tap السوق; then the account expires
- **Test data:** Pending, active for 30 days, expired
- **Expected result:** Locked and no ad read, the popup open; once active, the popup closes by itself, no lock, the activation banner leaves and the market opens with no restart; once expired, back to home with the lock
- **Test:** `test/widget/account_gate_test.dart`, "TC-WIDGET-100 staff activate the account while the app is open: the market opens live, no restart"

### TC-WIDGET-101: no support number: the support page instead of a dead button

- **Type / feature:** Widget / Account activation
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier
- **Steps:** Show حسابي's activation card
- **Test data:** config/subscription without supportPhone
- **Expected result:** No WhatsApp button; "تواصل معانا من صفحة الدعم"
- **Test:** `test/widget/account_gate_test.dart`, "TC-WIDGET-101 no support number in config: no WhatsApp button, the support page instead"

### TC-WIDGET-102: the activation banner: first, no payment words, opens the popup, gone once active

- **Type / feature:** Widget / Account activation
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier; a pending account
- **Steps:** Show the banners; tap the activation banner; activate the account
- **Test data:** No other banner
- **Expected result:** The banner (activate@2x.webp, @3x on 3x screens) shows, with no button, link, price or payment word in its text; a tap opens the popup and launches nothing; once active it is gone
- **Test:** `test/widget/account_gate_test.dart`, "TC-WIDGET-102 the activation banner: first for an account that is not active, no price or payment words, opens the popup (no link), gone once active"

### TC-WIDGET-103: the reminders before the end name no payment

- **Type / feature:** Widget / Account activation
- **Preconditions:** None
- **Steps:** Read the texts of renew-soon, renew-today and renewed
- **Test data:** Ends 10 Jan 2027
- **Expected result:** "حسابك هيحتاج إعادة تفعيل بعد 3 أيام" with "كلّمنا على واتساب"; no payment word in any of them
- **Test:** `test/widget/account_gate_test.dart`, "TC-WIDGET-103 the reminders before the end name no payment: reactivation on WhatsApp"

### TC-WIDGET-104: sign-in: phone, then "next" to the password, then "done" signs in

- **Type / feature:** Widget / The keyboard
- **Preconditions:** The screen runs with stand-ins for the server and the keyboard, as an Android phone and as an iPhone, 375x667
- **Steps:** Type the phone, next, the password, done
- **Test data:** 01000000001
- **Expected result:** Next goes to the password, not the eye button; done signs in; both close as everywhere; "دخول" stays visible
- **Test:** `test/widget/keyboard_test.dart`, "TC-WIDGET-104 sign-in: phone, then "next" to the password, then "done" signs in"

### TC-WIDGET-105: a new account: the phone, the code (its 6th digit confirms and closes the keyboard) and the two passwords

- **Type / feature:** Widget / The keyboard
- **Preconditions:** The screen runs with stand-ins for the server and the keyboard, as an Android phone and as an iPhone, 375x667
- **Steps:** Go through a new account up to the password
- **Test data:** A 6-digit code
- **Expected result:** Each field closes both ways; the 6th digit confirms and closes the keyboard
- **Test:** `test/widget/keyboard_test.dart`, "TC-WIDGET-105 a new account: the phone, the code (its 6th digit confirms and closes the keyboard) and the two passwords"

### TC-WIDGET-106: the company details after sign-up: name and company

- **Type / feature:** Widget / The keyboard
- **Preconditions:** The screen runs with stand-ins for the server and the keyboard, as an Android phone and as an iPhone, 375x667
- **Steps:** Open and close the keyboard of each field
- **Test data:** Name, company
- **Expected result:** The keyboard closes with a tap outside and with "✓ تم"; the field and the main button stay above it
- **Test:** `test/widget/keyboard_test.dart`, "TC-WIDGET-106 the company details after sign-up: name and company"

### TC-WIDGET-107: posting an ad: specifications, a number and the notes

- **Type / feature:** Widget / The keyboard
- **Preconditions:** The screen runs with stand-ins for the server and the keyboard, as an Android phone and as an iPhone, 375x667
- **Steps:** Open and close the keyboard of each field, and of the number dialog
- **Test data:** Specifications, a quantity, notes
- **Expected result:** The keyboard closes with a tap outside and with "✓ تم"; the field and the main button stay above it
- **Test:** `test/widget/keyboard_test.dart`, "TC-WIDGET-107 posting an ad: specifications, a number and the notes"

### TC-WIDGET-108: the place search, the market search and the clients search

- **Type / feature:** Widget / The keyboard
- **Preconditions:** The screen runs with stand-ins for the server and the keyboard, as an Android phone and as an iPhone, 375x667
- **Steps:** Open and close the keyboard of each search
- **Test data:** Three search boxes
- **Expected result:** The keyboard closes with a tap outside and with "✓ تم"; the field and the main button stay above it
- **Test:** `test/widget/keyboard_test.dart`, "TC-WIDGET-108 the place search, the market search and the clients search"

### TC-WIDGET-109: requests and offers: specifications, notes to the sellers, a note on the offer

- **Type / feature:** Widget / The keyboard
- **Preconditions:** The screen runs with stand-ins for the server and the keyboard, as an Android phone and as an iPhone, 375x667
- **Steps:** Open and close the keyboard of each field
- **Test data:** Specifications, notes, the note of an offer
- **Expected result:** The keyboard closes with a tap outside and with "✓ تم"; the field and the main button stay above it
- **Test:** `test/widget/keyboard_test.dart`, "TC-WIDGET-109 requests and offers: specifications, notes to the sellers, a note on the offer"

### TC-WIDGET-110: company details, papers and a new password

- **Type / feature:** Widget / The keyboard
- **Preconditions:** The screen runs with stand-ins for the server and the keyboard, as an Android phone and as an iPhone, 375x667
- **Steps:** Open and close the keyboard of each field
- **Test data:** Company, name, about; the two paper numbers; the new password twice
- **Expected result:** The keyboard closes with a tap outside and with "✓ تم"; the field and the main button stay above it
- **Test:** `test/widget/keyboard_test.dart`, "TC-WIDGET-110 company details, papers and a new password"

### TC-WIDGET-111: sheets stand above the keyboard: a report, a private note, deleting the account

- **Type / feature:** Widget / The keyboard
- **Preconditions:** The screen runs with stand-ins for the server and the keyboard, as an Android phone and as an iPhone, 375x667
- **Steps:** Open and close the keyboard of each sheet
- **Test data:** A report, a private note, the password for deletion
- **Expected result:** The sheet and its button stand above the keyboard; "done" on the deletion password only closes the keyboard
- **Test:** `test/widget/keyboard_test.dart`, "TC-WIDGET-111 sheets stand above the keyboard: a report, a private note, deleting the account"

### TC-WIDGET-112: the dashboard: the search box and the reason of a decision

- **Type / feature:** Widget / The keyboard
- **Preconditions:** The screen runs with stand-ins for the server and the keyboard, as an Android phone and as an iPhone, 375x667
- **Steps:** Open and close the keyboard of each field
- **Test data:** A search, a reason
- **Expected result:** The keyboard closes with a tap outside and with "✓ تم"; the field and the main button stay above it
- **Test:** `test/widget/keyboard_test.dart`, "TC-WIDGET-112 the dashboard: the search box and the reason of a decision"

### TC-WIDGET-113: the dashboard: sign-in and the new password

- **Type / feature:** Widget / The keyboard
- **Preconditions:** The screen runs with stand-ins for the server and the keyboard, as an Android phone and as an iPhone, 375x667
- **Steps:** Open and close the keyboard of each field
- **Test data:** E-mail and password; the three passwords
- **Expected result:** The keyboard closes with a tap outside and with "✓ تم"; the field and the main button stay above it
- **Test:** `test/widget/keyboard_test.dart`, "TC-WIDGET-113 the dashboard: sign-in and the new password"

### TC-WIDGET-114: the settings say how notifications really are on this phone, and what to do

- **Type / feature:** Widget / Notifications
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier
- **Steps:** Open the settings in each state
- **Test data:** On, off, blocked, iPhone Safari not on the home screen, not supported
- **Expected result:** Each says how it is and what to do; the button shows only when pressing it can help
- **Test:** `test/widget/push_test.dart`, "TC-WIDGET-114 the settings say how notifications really are on this phone, and what to do"

### TC-WIDGET-115: "فعّل التنبيهات": allowed, refused, and no answer from Firebase; read again after the phone settings

- **Type / feature:** Widget / Notifications
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier
- **Steps:** Press "فعّل التنبيهات"; come back from the phone settings
- **Test data:** Allowed, refused, an error
- **Expected result:** On after allowing; what to do after refusing; a message, never silence, after an error; the state is read again
- **Test:** `test/widget/push_test.dart`, "TC-WIDGET-115 "فعّل التنبيهات": allowed, refused, and no answer from Firebase; read again after the phone settings"

### TC-WIDGET-116: "جرّب التنبيه" writes one test notification to my own account

- **Type / feature:** Widget / Notifications
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier
- **Steps:** Press "جرّب التنبيه"
- **Test data:** A device with notifications on
- **Expected result:** One test notification, to this account only, and a message saying to leave the app
- **Test:** `test/widget/push_test.dart`, "TC-WIDGET-116 "جرّب التنبيه" writes one test notification to my own account"

### TC-WIDGET-117: a switch for each kind; the list offers to turn notifications on only while they are off

- **Type / feature:** Widget / Notifications
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier
- **Steps:** Switch a kind off and on; open the list with notifications on and off
- **Test data:** Prices switched off
- **Expected result:** Each switch is saved; the list offers "فعّل التنبيهات" only while they are off
- **Test:** `test/widget/push_test.dart`, "TC-WIDGET-117 a switch for each kind; the list offers to turn notifications on only while they are off"

### TC-WIDGET-118: the bar with the logo, the name and the bell never moves

- **Type / feature:** Widget / Home
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier
- **Steps:** Open home; scroll down; tap the bell
- **Test data:** An iPhone 15 with its notch
- **Expected result:** The bar is under the notch, the name on the right and the bell on the left on one level; both stay in place while scrolling, and the bell opens the notifications
- **Test:** `test/widget/home_test.dart`, "TC-WIDGET-118 the logo, the name and the bell stay in the bar while the page scrolls"

### TC-WIDGET-119: "اطلب بضاعتك" and "اعرض بضاعتك" shrink into pinned pills and grow back

- **Type / feature:** Widget / Home
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier
- **Steps:** Tap a card; scroll part of the way, then down; tap a pill; scroll to the top
- **Test data:** An active account
- **Expected result:** Two equal cards with their descriptions at the top; in between part of the way; 48 px pills under the bar when scrolled; both open the same screens as before; the full cards again at the top
- **Test:** `test/widget/home_test.dart`, "TC-WIDGET-119 the two actions shrink into pinned pills, grow back at the top, and open in both states"

### TC-WIDGET-120: the two actions of an account that is not active

- **Type / feature:** Widget / Home
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier
- **Steps:** Tap each action
- **Test data:** A pending account
- **Expected result:** The activation popup, as before
- **Test:** `test/widget/home_test.dart`, "TC-WIDGET-120 an account that is not active gets the activation popup from both, as before"

### TC-WIDGET-121: the price grid

- **Type / feature:** Widget / Home
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier
- **Steps:** Open home with five products, then with four, then on a tablet; tap a box and "عرض كل الأسعار"
- **Test data:** Five products with 28 days of averages
- **Expected result:** Two equal boxes a row, the sixth "عرض كل الأسعار"; each has the icon, name, price, day, sparkline and the change in green or red; a box opens its product, the last one opens all. Four products: the last box takes the whole row. A tablet: three a row
- **Test:** `test/widget/home_test.dart`, "TC-WIDGET-121 the price grid two equal boxes a row with everything the row showed; the sixth opens all prices"; "TC-WIDGET-121 the price grid four products: the last box takes the whole row; three columns on a tablet"

### TC-WIDGET-122: "كمّل بياناتك" on home

- **Type / feature:** Widget / Home
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier
- **Steps:** Open home; tap "كمّل دلوقتي"; tap ✕; open the app again
- **Test data:** A new business; one that misses only the photo; a complete one
- **Expected result:** The first two missing things and the percentage; the button opens the first; ✕ hides the card and the phone remembers it; no card for a complete profile
- **Test:** `test/widget/home_test.dart`, "TC-WIDGET-122 "كمّل بياناتك" on home names the first two missing things and opens the first; ✕ hides it for a day, not for good"; "TC-WIDGET-122 "كمّل بياناتك" on home only the photo is missing: only the photo is asked for"; "TC-WIDGET-122 "كمّل بياناتك" on home nothing is missing: no card"

### TC-WIDGET-123: counts and unread notifications are red

- **Type / feature:** Widget / Notifications
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier
- **Steps:** Look at the bell and the home tab; open the notifications
- **Test data:** Three unread notifications and a read one
- **Expected result:** `C.alert` with a white number on both; a red side and a red dot on the unread ones only, said to screen readers as "غير مقروء"
- **Test:** `test/widget/home_test.dart`, "TC-WIDGET-123 counts are red with a white number; an unread notification has a red side and dot"

### TC-WIDGET-124: the photo is the company's photo or logo

- **Type / feature:** Widget / Home
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier
- **Steps:** Tap the avatar beside the greeting
- **Test data:** A business without a photo
- **Expected result:** Its initials in the avatar; the edit screen asks "أضف صورة أو لوجو شركتك" with "استخدم لوجو شركتك أو صورة تعبر عن نشاطك"; "مصنعك" is nowhere
- **Test:** `test/widget/home_test.dart`, "TC-WIDGET-124 the photo is asked for as the company's photo or logo; the avatar opens it"

### TC-WIDGET-125: "عن فيد تك"

- **Type / feature:** Widget / Home
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier
- **Steps:** Open it from the services strip, then from حسابي
- **Test data:** None
- **Expected result:** Who it is for, how it works, verification, the price index, WhatsApp support, privacy and terms; حسابي also has the completeness card, without the ✕
- **Test:** `test/widget/home_test.dart`, "TC-WIDGET-125 "عن فيد تك" opens from home and from حسابي, with support and the legal pages"

### TC-WIDGET-126: one "كمّل بياناتك" notification for each business

- **Type / feature:** Widget / Notifications
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier
- **Steps:** Send the profile again and again as it fills up
- **Test data:** New, the same again, with a photo, complete
- **Expected result:** Written once, changed when the missing things change, removed when nothing is missing
- **Test:** `test/widget/home_test.dart`, "TC-WIDGET-126 one "كمّل بياناتك" notification: written once, changed with what is missing, then removed"

### TC-WIDGET-127: home fits every screen

- **Type / feature:** Widget / Home
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier
- **Steps:** Scroll home from top to bottom
- **Test data:** iPhone SE, iPhone 15, Android 360, 320 px, iPad; the phone's largest text on the two smallest
- **Expected result:** Nothing runs out of its place, the end can be reached, and the main targets are at least 44 px tall
- **Test:** `test/widget/home_test.dart`, "TC-WIDGET-127 home fits, down to the bottom iPhone SE"; "TC-WIDGET-127 home fits, down to the bottom iPhone 15"; "TC-WIDGET-127 home fits, down to the bottom Android"; "TC-WIDGET-127 home fits, down to the bottom the narrowest phone"; "TC-WIDGET-127 home fits, down to the bottom iPad"; "TC-WIDGET-127 home fits, down to the bottom iPhone SE with large text"; "TC-WIDGET-127 home fits, down to the bottom the narrowest phone with large text"

### TC-WIDGET-128: pull-to-refresh on home

- **Type / feature:** Widget / Pull-to-refresh
- **Preconditions:** The screen runs with stand-ins for the server and the phone; nothing is saved from earlier
- **Steps:** Pull home down
- **Test data:** None
- **Expected result:** "تم التحديث", and the prices are still there
- **Test:** `test/widget/home_test.dart`, "TC-WIDGET-128 pulling home down still refreshes it"

## Integration tests

Before each integration test nobody is signed in and the app has no drafts; the photo picker returns a generated picture.

### TC-INT-001: a new business: phone, a code sent by hand on WhatsApp, password, several kinds, waits for activation, signs in again

- **Type / feature:** Integration / Accounts: sign up, sign in, sign out
- **Preconditions:** Signed out; the phone number has no account. Codes are sent by hand (docs/MANUAL_OTP.md); staff's
  part ("افتح واتساب بالكود", then "اتبعت") is played by `staffSendsCode` (integration_test/support/harness.dart),
  which writes the code 123456 as the dashboard does
- **Steps:**
  1. Open the app and tap "أنشئ حساباً جديداً"
  2. Type a phone number and tap "اطلب كود التفعيل"; staff send the code; type a wrong code, then the right one, then
     the password twice
  3. Answer: name, factory owner and trader, company, city, photo from the gallery
  4. Finish without papers
  5. On the waiting screen, tap "تسجيل الخروج", then sign in again
  6. Staff activate the account
  7. Sign out and sign in again with the same phone and password
- **Test data:** A random Egyptian mobile number, wrong code 000000, code 123456, password feed1234, السادات (المنوفية), a generated photo
- **Expected result:** The request is made while signed in anonymously and its status changes by itself to "أرسلنا لك الكود على واتساب. اكتبه هنا." once staff send it. The wrong code leaves 4 tries. The password goes on the same account, which then has phoneVerifications and phoneIndex for its number, and the code is used up. Before activation only "فعّل حسابك" shows, also after signing out and in again, and the account is pending. The database holds the profile with every answer (kinds factory and trader, role both), the photo and the phone number (in the private part). After activation the home screen opens by itself. Signing in opens the same account.
- **Test:** `integration_test/flows/auth_flows.dart`, "TC-INT-001 a new business: phone, a code sent by hand on WhatsApp, password, several kinds, waits for activation, signs in again"

### TC-INT-002: a buyer posts a request through every step and matching sellers are told

- **Type / feature:** Integration / Request form
- **Preconditions:** A factory and a supplier who sells yellow corn
- **Steps:**
  1. Sign in as the factory and tap "اطلب بضاعة"
  2. Answer all steps and publish
  3. Open the request from the last screen
- **Test data:** Yellow corn, any origin, 120 tons, "رطوبة أقل من 14%", bulk, 21,000 EGP, in 7 days, the factory's own city, bank transfer
- **Expected result:** One request with exactly these answers is saved, and the supplier gets a notification about it.
- **Test:** `integration_test/flows/buyer_flows.dart`, "TC-INT-002 a buyer posts a request through every step and matching sellers are told"

### TC-INT-003: a seller posts an ad through every step, with a photo

- **Type / feature:** Integration / Ad form
- **Preconditions:** A supplier
- **Steps:**
  1. Sign in and tap "اعرض بضاعتك"
  2. Answer all steps and add a photo from the gallery
  3. Publish and open the ad
- **Test data:** Yellow corn, Brazilian, "بروتين 8%، رطوبة 13%", 300 tons, smallest order 20, 19,750 EGP, delivered within 3 days
- **Expected result:** One ad with these answers and the photo is saved; it lasts 24 hours and its price is in the price history.
- **Test:** `integration_test/flows/seller_flows.dart`, "TC-INT-003 a seller posts an ad through every step, with a photo"

### TC-INT-004: a seller updates an ad price (which renews it) and renews an expired ad

- **Type / feature:** Integration / Ad expiry and renewal
- **Preconditions:** A supplier with an ad 5 hours old (20,000 EGP) and one 30 hours old (18,000 EGP)
- **Steps:**
  1. Open "إعلاناتي"
  2. Update the first ad's price by +500
  3. Tap "تجديد" on the expired ad
- **Test data:** 20,000 → 20,500 EGP
- **Expected result:** The new price is saved, kept in the price history and shows the ad for another 24 hours. The expired ad offers only "تجديد"; renewed, it is live again at the same price.
- **Test:** `integration_test/flows/seller_flows.dart`, "TC-INT-004 a seller updates an ad price (which renews it) and renews an expired ad"

### TC-INT-005: a buyer searches the market, hides "price on request" ads, and sorts by price and by nearest

- **Type / feature:** Integration / Search, filters and sorting
- **Preconditions:** A factory in السادات; three suppliers: Cairo 19,000, المنوفية 21,000, hidden price
- **Steps:**
  1. Open the market and search for the test's own word
  2. Turn on "visible prices only" in the filters
  3. Sort by nearest, then by price
- **Test data:** A word only this test uses, in the suppliers' names
- **Expected result:** Cheapest first and the hidden price last; the filter removes the hidden price; "nearest" puts the seller in the buyer's city first; "price" puts the cheaper one first again.
- **Test:** `integration_test/flows/buyer_flows.dart`, "TC-INT-005 a buyer searches the market, hides "price on request" ads, and sorts by price and by nearest"

### TC-INT-006: offer, counter-offer, accept: the buyer completes the order and the seller confirms it

- **Type / feature:** Integration / Negotiation and orders
- **Preconditions:** A factory and a supplier with an ad at 20,000 EGP
- **Steps:**
  1. Factory: make an offer on the ad
  2. Supplier: answer with another price
  3. Factory: accept and send the order
  4. Supplier: confirm the order
- **Test data:** Offer 19,500 EGP for 50 tons in 2 days; counter-offer 19,800 EGP
- **Expected result:** Each step is saved with the right price, quantity and side; the negotiation becomes agreed and is linked to one order, which goes from new to confirmed.
- **Test:** `integration_test/flows/deal_flows.dart`, "TC-INT-006 offer, counter-offer, accept: the buyer completes the order and the seller confirms it"

### TC-INT-007: a buyer asks for a hidden price; only that buyer gets the seller's answer

- **Type / feature:** Integration / Hidden prices
- **Preconditions:** A factory and a supplier with an ad without a visible price
- **Steps:**
  1. Factory: ask for the price
  2. Supplier: answer it from "إعلاناتي"
  3. Factory: make an offer at that price
- **Test data:** Answer 18,350 EGP
- **Expected result:** Only the request between the two holds the price; the public ad stays without one. The offer starts at 18,350 EGP.
- **Test:** `integration_test/flows/deal_flows.dart`, "TC-INT-007 a buyer asks for a hidden price; only that buyer gets the seller's answer"

### TC-INT-008: new offers and price requests show in the notifications list and open what they are about

- **Type / feature:** Integration / Notifications
- **Preconditions:** A supplier with two ads; another business has made an offer on one and asked for the price of the other; one read notification saved by an older version, without a title
- **Steps:**
  1. Sign in as the supplier and open the notifications
  2. Tap the offer's notification
- **Test data:** An offer of 19,000 EGP for 40 tons
- **Expected result:** Both notifications are listed, and the old one shows its own words; the tapped one opens the negotiation, ready to answer, and becomes read; the other stays unread.
- **Test:** `integration_test/flows/account_flows.dart`, "TC-INT-008 new offers and price requests show in the notifications list and open what they are about"

### TC-INT-009: a business edits its profile and sends its papers for verification

- **Type / feature:** Integration / Profile and papers
- **Preconditions:** A trader
- **Steps:**
  1. Edit the company name and the description and save
  2. Open the verification, add both papers from the gallery (framed as they are), type both numbers, send
- **Test data:** A new name and description; two generated pages; numbers ١٢٣-٤٥٦-٧٨٩ and 40213
- **Expected result:** The profile is saved; the request waits for review with the numbers in western digits, and one
  page of each paper is stored under the trader's own verification record.
- **Test:** `integration_test/flows/account_flows.dart`, "TC-INT-009 a business edits its profile and sends its papers for verification"

### TC-INT-010: sign out asks first, returns to the sign-in screen and forgets unfinished forms

- **Type / feature:** Integration / Accounts: sign up, sign in, sign out
- **Preconditions:** A trader with an unfinished request form
- **Steps:**
  1. Open the account page and tap sign out, then "no"
  2. Tap sign out again, then "yes"
- **Test data:** A saved draft of the request form
- **Expected result:** "No" stays signed in. "Yes" returns to the sign-in screen and removes the draft from the phone.
- **Test:** `integration_test/flows/auth_flows.dart`, "TC-INT-010 sign out asks first, returns to the sign-in screen and forgets unfinished forms"

### TC-INT-011: an account from before passwords signs in with its PIN and is offered a stronger password once

- **Type / feature:** Integration / Accounts: sign up, sign in, sign out
- **Preconditions:** An active trader whose account still has the 6-digit PIN 135790
- **Steps:**
  1. Sign in with the phone and the PIN
  2. Choose a new password twice and save it
  3. Sign out and sign in with the new password
- **Test data:** PIN 135790, password feed1234
- **Expected result:** After the PIN sign-in the app asks once for a stronger password; the new one opens the account, without asking again.
- **Test:** `integration_test/flows/auth_flows.dart`, "TC-INT-011 an account from before passwords signs in with its PIN and is offered a stronger password once"

### TC-INT-012: a forgotten password through the backend: the WhatsApp code, a new password, and straight in

- **Type / feature:** Integration / Accounts: sign up, sign in, sign out
- **Preconditions:** An active supplier; signed out; codes through the backend (`OTP_PROVIDER=cloudApi`; with codes
  sent by hand, customer service resets passwords: TC-WIDGET-062)
- **Steps:**
  1. Tap "نسيت كلمة السر؟"
  2. Type the phone number, then the code, then a new password twice
- **Test data:** Code 123456, password new12345
- **Expected result:** The home screen opens on the same account.
- **Test:** `integration_test/flows/auth_flows.dart`, "TC-INT-012 a forgotten password through the backend: the WhatsApp code, a new password, and straight in"

### TC-INT-013: papers with a large photo: under review, refused with a reason, sent again, approved, and the badge everywhere

- **Type / feature:** Integration / Profile and papers
- **Preconditions:** An active supplier with an ad, and a factory with an agreed negotiation and a confirmed order with it
- **Steps:**
  1. حسابي shows "لم يتم الرفع"; open it and send with nothing: the form says what is missing
  2. Add the tax card front (a 3200×2400 photo) and back, the register front, and both numbers; send
  3. Staff refuse with "صورة غير واضحة" (written as the dashboard writes it)
  4. Send again without the back; staff approve
  5. Sign in as the factory: the market card, the ad, the negotiation, the order and its contact card
- **Test data:** Generated pages; numbers ٢٢٠-٤١٥-٩٠٣ and 18452
- **Expected result:** "قيد المراجعة" with three stored pages (the large one 1600×1200); then "مرفوض" with the reason;
  after sending again only the two new pages are stored and the old reason is gone; then "تم التوثيق ✓" and the
  badge in every place listed. The stored sizes are printed (FEEDTECH_SIZE).
- **Test:** `integration_test/flows/account_flows.dart`, "TC-INT-013 papers with a large photo: under review, refused with a reason, sent again, approved, and the badge everywhere"

## Security rules, attacks and tool scripts

Node tests on the Firebase emulators with the real `firestore.rules` (`firebase emulators:start --only auth,firestore`,
then in `tool`: `node --test rules.test.mjs`, `pentest.test.mjs`, `google-flow.test.mjs`, `backup.test.mjs`,
`demo.test.mjs`, `otp-mailer.test.mjs`, `push-sender.test.mjs`; and `npm test` in `functions`). They are not
counted in the summary above. The attacks and what each proves are in [SECURITY.md](SECURITY.md).

| Test | File | Proves |
|---|---|---|
| TC-RULES-ACT-01 pending and expired: the price index, catalogue, banners and own records; permission-denied on the market (get and list) | `tool/rules.test.mjs` | the free part reads only averages; ads, requests, price requests, price history and other businesses need an active account |
| TC-RULES-ACT-02 pending and expired cannot post, offer, ask a price or save today's average; an active account can | `tool/rules.test.mjs` | writes need an active account; papers and the own logo stay allowed |
| TC-RULES-ACT-03 the moment the end passes, the market closes, with the status still "active" | `tool/rules.test.mjs` | `expiresAt` is checked against the request time |
| TC-RULES-ACT-04 "اطلب التفعيل على واتساب" stamps only activationRequestedAt, on its own record, never its status | `tool/rules.test.mjs` | the only field a user writes on accounts/{uid}; the old "دفعت" field is refused |
| TC-RULES-ACT-05 staff still read everything | `tool/rules.test.mjs` | the dashboard is unchanged |
| TC-RULES-ACT-06 one figure a day: once today's average is saved, another is refused | `tool/rules.test.mjs` | a moving figure would give away the price of the seller who just joined |
| TC-RULES-PUSH-01 "جرّب التنبيه": to myself only, before activation too, with a proved phone | `tool/rules.test.mjs` | nobody rings another business's phone with a test |
| TC-RULES-PUSH-02 only the server says a notification was pushed | `tool/rules.test.mjs` | a client cannot stop a push or have it sent again |
| TC-RULES-PUSH-03 push tokens: a business writes and reads its own; nobody else, staff neither, reads or writes them | `tool/rules.test.mjs` | tokens stay private; the dashboard still reads phone numbers |
| TC-RULES-PUSH-04 "كمّل بياناتك": one, my own, about my own profile, and only its words change | `tool/rules.test.mjs` | the reminder cannot be used to write anything else, or to anyone else |
| TC-PUSH-01 the iPhone, Android and web fields of a message | `functions/test/push.test.js` | what the App Store, Google Play and web builds need from the sender |
| TC-PUSH-02 Arabic title and body: what happened, with whom, about which product | `functions/test/push.test.js` | the words, and the same text from both senders |
| TC-PUSH-03 nothing private on the lock screen: no price, quantity, reason or phone number | `functions/test/push.test.js` | the lock screen stays private |
| TC-PUSH-04 each type follows its switch; the test notification follows none | `functions/test/push.test.js` | the switches in the settings are obeyed |
| TC-PUSH-05 only a device that is really gone is forgotten | `functions/test/push.test.js` | an error of ours never removes a working device |
| TC-PUSH-06 every device of the reader gets it once; what was read, muted or has no device is left | `tool/push-sender.test.mjs` | several devices, once each |
| TC-PUSH-07 two senders on the same notification: only one sends it | `tool/push-sender.test.mjs` | never twice, even with two runs at once |
| TC-PUSH-08 a device that is gone is forgotten; one whose message was refused is kept | `tool/push-sender.test.mjs` | token cleanup |
| TC-PUSH-09 Firebase busy: the next run tries again, then not any more | `tool/push-sender.test.mjs` | a short outage loses nothing, a long one does not ring late |
| TC-PUSH-10 config/app says who sends | `tool/push-sender.test.mjs` | one switch, one sender |
| TC-PUSH-11 the first run starts from now; after a long stop only the last hour is sent | `tool/push-sender.test.mjs` | no flood of old news |
| TC-PUSH-12 a busy minute: every page is read, and one person gets at most 5 of a page | `tool/push-sender.test.mjs` | nothing is skipped when it is busy |
| TC-PUSH-13 a daily budget: past it nothing is pushed, so the sign-up codes keep their web calls | `tool/push-sender.test.mjs` | nobody can use up the calls the codes need |
| a member reports once per thing under its own name; only the reporter and staff read it | `tool/rules.test.mjs` | App Store 1.2: reports |
| staff hide a reported ad and close the report only with a log entry against its owner | `tool/rules.test.mjs` | 1.2: staff action |
| a business blocks another: private to it, and the blocked one sends it no offers or price questions | `tool/rules.test.mjs` | 1.2: blocking |
| a hidden request takes no offers; only the owner suspends an account from a report | `tool/rules.test.mjs` | 1.2: hide, suspend |
| Sign in with Google, and with Apple (each test runs for both): without a phone no profile, account, phone, papers or market, even if staff activate it; it proves its phone like any sign-up, then signs up with that phone only; a password for another phone proves nothing; it cannot claim a phone that already has an account | `tool/rules.test.mjs` | a Google or Apple account proves a phone before anything else |
| config/auth: the sign-in screen reads which buttons show before anyone signs in; only the console changes it | `tool/rules.test.mjs` | the switch for Google and Apple |
| a new Google account: nothing before its phone, then the code, the profile with Google's name, pending | `tool/google-flow.test.mjs` | real sign-ins on the Auth emulator |
| a number that already has an account: Google joins that account, never a second one | `tool/google-flow.test.mjs` | linking, not a duplicate |
| closed half-way: Google opens the same account at the phone step, still blocked, and finishes | `tool/google-flow.test.mjs` | resuming at the phone step |
| S-01 … S-11 | `tool/pentest.test.mjs` | the eleven attacks of SECURITY.md, each refused |
| TC-BACKUP-001 backup and restore: every document and value type comes back; encrypted; dry run by default | `tool/backup.test.mjs` | [BACKUP.md](BACKUP.md) |
| TC-BACKUP-002 backup refuses a passphrase shorter than 16 characters, and stops before a copy uses too many free reads | `tool/backup.test.mjs` | the free daily reads stay for the app |
| TC-REVIEW-001 App Store reviewer account: a dry run writes nothing; then active for a year, verified, phone proved | `tool/demo.test.mjs` | `tool/reviewer-account.mjs`; the demo cleanup leaves it (the seed-and-cleanup test counts it as a real user) |

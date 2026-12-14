# WhatsApp message templates

Every message the backend sends starts a conversation, so each one must be an **approved template** in
WhatsApp Manager. The names must match `TEMPLATES` in `src/messages.mjs`; the variables are filled in the order
shown. Language: **Arabic (`ar`)** for all seven.

Meta's rules these texts follow:

- a body may not start or end with a variable (so each one ends with "فريق فيد تك");
- no promotions, discounts or "offers" in a UTILITY template, or Meta moves it to MARKETING, which costs
  about 18 times more in Egypt (see README.md, "Cost");
- each variable needs a sample value when you submit (given below).

---

## 1. `feedtech_otp` (AUTHENTICATION)

Authentication templates have a fixed text written by Meta; you only pick the options.

- Code delivery: **Copy code**, button text: **انسخ الكود**
- Add security recommendation: **on** ("لا تشارك هذا الرمز مع أي شخص")
- Add expiry time: **on, 5 minutes**

What the user sees (Meta's Arabic wording, filled in):

> **123456** هو رمز التحقق الخاص بك. لأمانك، لا تشارك هذا الرمز.
> تنتهي صلاحية هذا الرمز خلال 5 دقائق.
> [ انسخ الكود ]

Variables: `{{1}}` = the code (sample `123456`). The button repeats the code.

---

## 2. `feedtech_welcome` (UTILITY): right after sign-up

- Header: **Image** (sample: upload `web/wa/plan.png`; the backend sends the hosted copy,
  `https://feedtech-prod.web.app/wa/plan.png`, from `config/subscription.headerImage`)
- Body:

```
أهلاً {{1}}، شكراً لتسجيلك في فيد تك: سوق الأعلاف والخامات لتجار ومصانع وموردين مصر.

علشان نحافظ على سوق موثوق، كل الحسابات بتتفعّل بعد الاشتراك.

الاشتراك الشهري: {{2}} جنيه / شهر، ويشمل: نشر إعلانات بلا حدود، طلبات الشراء والأسعار، المطابقة الذكية، التفاوض والطلبات، تحليل الأسعار، والتنبيهات.

ادفع عبر إنستاباي: {{3}} (أو حوّل إلى {{4}}).

بعد الدفع ابعت صورة التحويل على الشات ده، وحسابك هيتفعّل خلال 24 ساعة.

الاشتراك بيتجدد كل شهر، وهنفكرك قبل انتهائه.

للاستفسار: {{5}}
فريق فيد تك
```

| Variable | Filled with | Sample |
|---|---|---|
| `{{1}}` | the owner's name (users/{uid}.name) | `محمد` |
| `{{2}}` | price, from config/subscription | `1,800` |
| `{{3}}` | InstaPay link | `https://ipn.eg/S/hassanxadel48/instapay/7omJnS` |
| `{{4}}` | InstaPay handle | `hassanxadel48@instapay` |
| `{{5}}` | support number, or "الرد على الرسالة دي" | `01000000000` |

If Meta refuses the link inside the body, remove `ادفع عبر إنستاباي: {{3}} ` from the text, add a
**URL button** "ادفع الآن" with the static link `https://ipn.eg/S/hassanxadel48/instapay/7omJnS`, and in
`src/messages.mjs` drop `plan.instapayUrl` from the `welcome` body (the handle becomes `{{3}}`, support `{{4}}`).

---

## 3. `feedtech_account_active` (UTILITY): activation and every renewal

```
أهلاً {{1}}، حسابك في فيد تك اتفعّل، والاشتراك سارٍ حتى {{2}}.
تقدر دلوقتي تنشر إعلاناتك وطلباتك وتتفاوض مع المصانع والتجار والموردين.
للاستفسار: {{3}}
فريق فيد تك
```

| Variable | Sample |
|---|---|
| `{{1}}` name | `محمد` |
| `{{2}}` end date, Cairo time | `الأحد، 10 يناير 2027` |
| `{{3}}` support | `01000000000` |

---

## 4. `feedtech_account_rejected` (UTILITY)

```
أهلاً {{1}}، شكراً لاهتمامك بفيد تك.
للأسف مقدرناش نفعّل حسابك دلوقتي. لو عندك أي استفسار أو حابب تراجع طلبك، كلمنا على {{2}} وهنساعدك.
فريق فيد تك
```

| Variable | Sample |
|---|---|
| `{{1}}` name | `محمد` |
| `{{2}}` support | `01000000000` |

The refusal reason stays in the dashboard's log; it is never sent.

---

## 5. `feedtech_renew_reminder` (UTILITY): 3 days before the end, and on the day

```
أهلاً {{1}}، تذكير من فيد تك: اشتراكك الشهري بينتهي يوم {{2}}.
علشان حسابك يفضل شغال، جدّد الاشتراك ({{3}} جنيه / شهر) عبر إنستاباي: {{4}} (أو حوّل إلى {{5}}).
بعد الدفع ابعت صورة التحويل على الشات ده.
فريق فيد تك
```

| Variable | Sample |
|---|---|
| `{{1}}` name | `محمد` |
| `{{2}}` end date | `الأحد، 10 يناير 2027` |
| `{{3}}` price | `1,800` |
| `{{4}}` InstaPay link | `https://ipn.eg/S/hassanxadel48/instapay/7omJnS` |
| `{{5}}` InstaPay handle | `hassanxadel48@instapay` |

---

## 6. `feedtech_papers_verified` (UTILITY): staff approved the verification papers

```
أهلاً {{1}}، راجعنا البطاقة الضريبية والسجل التجاري وتم توثيق حسابك على فيد تك.
علامة "موثّق" بقت ظاهرة جنب اسمك وعلى إعلاناتك وعروضك.
لو عندك أي استفسار كلمنا على {{2}}.
فريق فيد تك
```

| Variable | Sample |
|---|---|
| `{{1}}` name | `محمد` |
| `{{2}}` support | `01000000000` |

---

## 7. `feedtech_papers_rejected` (UTILITY): papers refused, or the badge removed

```
أهلاً {{1}}، بخصوص توثيق حسابك على فيد تك: محتاجين منك مستندات جديدة.
السبب: {{2}}
ارفع البطاقة الضريبية والسجل التجاري من التطبيق (حسابي ← توثيق النشاط). لو محتاج مساعدة كلمنا على {{3}}.
فريق فيد تك
```

| Variable | Sample |
|---|---|
| `{{1}}` name | `محمد` |
| `{{2}}` reason | `صورة غير واضحة` |
| `{{3}}` support | `01000000000` |

The dashboard sends both through `POST /admin/papers-notice` after the decision is saved (once per decision; a failed
message never undoes the decision).


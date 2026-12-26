# FeedTech design system

Most users are factory owners and purchasing managers, many of them older and new to smartphones.
Every rule below serves one goal: a screen they can read at arm's length and use without help.
The tokens live in `lib/core/theme/app_theme.dart`; the shared components in `lib/core/widgets/`.

## Colours (`class C`)
| Name | Hex | Used for | On white |
|------|-----|----------|----------|
| `green` | #1B7A43 | main buttons, active tab, selected options, rising prices | 5.4:1 |
| `greenBg` | #E8F5EC | selected options, icon circles, your own messages | – |
| `gold` | #C9A227 | fills only: "اعرض بضاعتك" button, borders of cards that need a reply | 2.4:1, never text |
| `alert` | #D32F2F | every count (white number), and the side and dot of an unread notification (tint `alertBg` #FFF5F5) | 5.0:1 |
| `goldBg` | #FBF4DC | verification card, "needs your reply" cards, warnings such as "سعر قديم" | – |
| `goldInk` | #7A5C00 | gold-family text and icons ("موثّق", warnings) | 6.0:1 |
| `ink` | #1F2933 | all main text; text on gold | 14:1 |
| `muted` | #5F6B7A | secondary text | 5.4:1 |
| `line` | #E4E7EB | card edges, dividers | – |
| `edge` | #8A94A3 | input and chip borders (WCAG 1.4.11 asks 3:1 for controls) | 3.1:1 |
| `surface` | #F7F8FA | photo placeholders, neutral pills | – |
| `red` | #B91C1C | errors and falling prices only | 6.5:1 |
| product families | #8A5A00 / #B4470A / #6B5B16 on their tints | icon circles for corn, oils, wheat-flour-bran (others use green) | ≥ 4.7:1 |

Every page background is white. Text on a tint (`greenBg`, `goldBg`, `surface`) stays above 4.5:1.

## Type: Cairo
| Style | Size / weight | Used for |
|-------|---------------|----------|
| displaySmall | 34 / 800 | the number in − / + steppers |
| headlineMedium / Small | 28 / 800, 24 / 800 | screen titles, step questions, big prices |
| titleLarge / Medium / Small | 22 / 700, 20 / 700, 18 / 700 | section titles, card titles |
| bodyLarge / Medium | 20 / 400, 18 / 400 | body text: never below 18px |
| bodySmall | 16 / 500, muted | secondary lines under a title |
| labelLarge / Medium / Small | 20, 18, 15 / 700 | buttons, chips, pills, bottom bar labels |

## Spacing, shape, touch
- Spacing steps: 4 · 8 · 12 · 16 · 20 · 24. Page padding 16, step forms 20.
- Radius: cards 18, buttons and inputs 16, chips 14, home action tiles 20, bottom sheets 24 (top).
- Shadows: cards get elevation 1.5 with a soft ink shadow plus a 1.2px `line` border.
- Touch targets: buttons 60px tall, option tiles 68px, list rows 76px, bottom bar 76px, − / + 84px.

## Components and their states
| Component | Where | States |
|-----------|-------|--------|
| FilledButton / OutlinedButton / TextButton | theme | pressed: ripple · disabled: grey · busy: spinner replaces the label |
| Text input | theme | default 1.5px `edge` · focused 2.5px green · error 2px red + message in words under it |
| OptionTile, Options | pickers.dart | default · selected: green tint, 3px green border, check icon |
| ChipPick, ChoiceChip | pickers.dart | default · selected: green tint + check |
| NumberStepper | pickers.dart | − / + (disabled at the limits); tap the number to type it |
| IosPage | ios.dart | large title that shrinks into the bar on scroll, pull-to-refresh, swipe-back (Cupertino routes) |
| Section, IosTile, SwitchTile | ios.dart | inset grouped list: rounded group, hairline separators, icon square, value, chevron; selected = green tint |
| BottomActions | ios.dart | the screen's one main button (plus at most two quieter ones), pinned above the home indicator |
| Card, price tile | info_widgets.dart, home | default · pressed ripple · "محتاج ردك (n)" |
| Pill, VerifiedBadge, CompanyName | info_widgets.dart | green, gold, red and neutral variants |
| HomeActions | home/home_actions.dart | "اطلب بضاعتك" (green) and "اعرض بضاعتك" (gold): large cards at the top that shrink with the scroll into 48px pills pinned under the bar |
| CompletenessCard | profile/completeness_card.dart | ring + "بياناتك مكتملة N%", the first two missing things, "كمّل دلوقتي"; on home ✕ hides it for a day |
| Top bar | IosPage | white with hairline; "رجوع" with chevron on the leading side; actions are labelled |
| Tab bar | main_shell.dart | iOS tab bar: 4 tabs, icon + word, selected = green; red counts |
| Segments | ios.dart | iOS segmented control (e.g. الطلبات / إعلاناتي); the two sort buttons in the market stay big |
| ProductCard / ProductGrid | pickers.dart | 2 per row, 92px tall, family-coloured icon; selected: green tint, 3px border, check |
| Place picker | pickers.dart | full screen, searchable: governorate → city; industrial areas tagged; typing a city finds it in any governorate |
| PriceChart, Sparkline, ChangeText | charts.dart | 30-day line with soft fill (time left → right), min/max marked; ▲ green / ▼ red with EGP and % |
| Banner carousel | home/banners.dart | photo + deep-green panel + gold button; dots; moves every 7 s; managed in `banners` |
| AdCard, AdTime | market_screens.dart, info_widgets.dart | price or "السعر عند الطلب" (gold ink); "نُشر منذ…"; for the owner: نشط · باقي X / منتهي |
| Avatar | photos.dart | round profile photo or logo; placeholder = business-type icon on green tint, or the initials beside the greeting |
| Bottom sheet | showSheet (ios.dart) | drag handle, title + "إغلاق"; the main button is pinned under the content so large text never hides it |
| Action sheet | actionSheet (ios.dart) | short list of choices + "إلغاء" (e.g. show or hide the price) |
| Alert | confirm(), iosConfirm | iOS alert: plain question, "نعم، …" / "لا، رجوع"; destructive choices in red |
| Icons | material_symbols_icons | Material Symbols Rounded: SF Symbols-like rounded outlines, one weight everywhere |
| StepFlow, Ask | step_flow.dart | "خطوة 2 من 9" + progress bar, one question, draft saved on every tap; steps with one option are skipped |
| LoadingView, MessageView, errorView | feedback.dart | loading, empty, and error with "حاول مرة أخرى" |

## iOS look, same identity
The app follows Apple's Human Interface Guidelines on both platforms (`ThemeData(platform: TargetPlatform.iOS)`,
Cupertino page transitions and controls, light haptics on main actions) while keeping the white / green /
gold palette and Cairo. Text follows the phone's text-size setting up to 1.5× (`MediaQuery.withClampedTextScaling`
in main.dart); every screen was checked at 1.5× on 360, 390 and 412px-wide phones.

## Why it looks like this (design note)
- **One main action per screen.** Forms ask one question per step with a progress bar and a big "التالي";
  home leads with just two big cards, side by side above the fold on a 640px phone, and they stay as pills while
  the page scrolls.
- **Nothing to guess.** Every icon has a word under or beside it, including the four bottom tabs.
- **Simple standard Arabic.** Short, plain Modern Standard Arabic ("أريد", "الآن", "طلباتي"), never heavy or
  formal; trade terms stay as traders write them (صب أرضه، معبأ واصل). Counts agree with the number
  ("7 إعلانات", "57 عرضاً"), using `count()` in formatters.dart.
- **Large and calm.** 18px body, 24px titles, 60px buttons, generous spacing and soft 16–20px corners. White
  pages and one accent colour per meaning keep each screen quiet.
- **Colour has one meaning each.** Green = act / go up; red = something new to see, a problem, or a price down; gold = needs
  your attention, a hidden price, or trust (the "موثّق" badge). Gold is never used for small text, since it fails
  contrast on white.
- **Prices read like a stock screen.** One big chart you can switch, then a grid of boxes (two a row, three on tablets): name,
  sparkline, the latest average, the change in EGP and %, and its day. A box opens the full analysis.
- **Nothing jumps.** The price section keeps its height while loading, so buttons never move under a finger.
- **Trust you can see.** Businesses that send their tax card and commercial register get the "موثّق" badge
  next to their name everywhere, after a person checks the papers.
- **Mistakes are cheap.** Drafts are saved on every tap, every step has "رجوع", and messages say what
  happened and what to do in plain Egyptian Arabic.

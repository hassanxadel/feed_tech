# FeedTech design system

Most users are factory owners and purchasing managers, many of them older and new to smartphones.
Every rule below serves one goal: a screen they can read at arm's length and use without help.
The tokens live in `lib/shared/constants/app_theme.dart`; the shared components in `lib/presentation/widgets/`.

## Colours (`class C`)
| Name | Hex | Used for | On white |
|------|-----|----------|----------|
| `green` | #1B7A43 | main buttons, active tab, selected options, rising prices | 5.4:1 |
| `greenBg` | #E8F5EC | selected options, icon circles, your own messages | – |
| `gold` | #C9A227 | fills only: "اعرض بضاعتك" button, badges, borders of cards that need a reply | 2.4:1, never text |
| `goldBg` | #FBF4DC | verification card, "needs your reply" cards, warnings such as "سعر قديم" | – |
| `goldInk` | #7A5C00 | gold-family text and icons ("موثّق", warnings) | 6.0:1 |
| `ink` | #1F2933 | all main text; text on gold | 14:1 |
| `muted` | #5F6B7A | secondary text | 5.4:1 |
| `line` | #E4E7EB | card edges, dividers | – |
| `edge` | #8A94A3 | input and chip borders (WCAG 1.4.11 asks 3:1 for controls) | 3.1:1 |
| `surface` | #F7F8FA | photo placeholders, neutral pills | – |
| `red` | #B91C1C | errors and falling prices only | 6.5:1 |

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
| Card, ActionRow, price tile | info_widgets.dart, home | default · pressed ripple · "محتاج ردك (n)" gold badge |
| Pill, VerifiedBadge, CompanyName | info_widgets.dart | green, gold, red and neutral variants |
| BigButton | info_widgets.dart | green (اطلب بضاعة) and gold (اعرض بضاعتك) |
| Top bar | theme + screens | white, bottom hairline, 30px icons, labelled icons |
| Bottom bar | main_shell.dart | 4 tabs, labels always shown, selected = green pill, badge on شغلي |
| Bottom sheet | pickOption, quick price update | drag handle, 24px top corners |
| Dialog | confirm() | plain question, "أيوه" / "لأ، رجوع" |
| StepFlow, Ask | step_flow.dart | "خطوة 2 من 5" + progress bar, one question, draft saved on every tap |
| LoadingView, MessageView, errorView | feedback.dart | loading, empty, and error with "جرّب تاني" |

## Why it looks like this (design note)
- **One main action per screen.** Forms ask one question per step with a progress bar and a big "التالي";
  home leads with just two big buttons, placed side by side so they sit above the fold on a 640px phone.
- **Nothing to guess.** Every icon has a word under or beside it, including the four bottom tabs. Tabs and
  buttons use the words traders already say: السوق، شغلي، اطلب بضاعة، رد على العرض.
- **Large and calm.** 18px body, 24px titles, 60px buttons, generous spacing and soft 16–20px corners. White
  pages and one accent colour per meaning keep each screen quiet.
- **Colour has one meaning each.** Green = act / go up; red = problem / price down; gold = needs your
  attention, or trust (the "موثّق" badge). Gold is never used for small text, since it fails contrast on white.
- **Nothing jumps.** Price tiles keep their size while loading, so buttons never move under a finger.
- **Trust you can see.** Businesses that send their tax card and commercial register get the "موثّق" badge
  next to their name everywhere, after a person checks the papers.
- **Mistakes are cheap.** Drafts are saved on every tap, every step has "رجوع", and messages say what
  happened and what to do in plain Egyptian Arabic.

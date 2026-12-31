# Audit of the app as it stands, 2026-12-31

Branch `night/optimize`, read at `ca3af48`. Pictures are in `docs/overnight/shots/before/`; line numbers are of that commit.

## 0. What became of the ten problems

| No. | Now |
| --- | --- |
| 1 | Fixed, `c22fc33` |
| 2 | Proposal `night/cut-foundation-step` |
| 3 | Fixed, `3936a20` |
| 4 | Partly: `≈` before the total; the figure is not rounded |
| 5 | Fixed, `de98547` and `8bc067a` |
| 6 | Fixed, `de6a347` |
| 7 | Fixed, `0d21983` |
| 8 | Fixed, `eb75d69` and `a24144a`. In large text the names in one bar can still differ in size |
| 9 | Fixed, `9362d2e` |
| 10 | Proposal `night/add-payments-row` |

Not touched: publishing fills in Almaty, shows the cost by default and does not say the design becomes public.

## 1. How it was done, and what was not checked

A temporary widget test walked the real app over the repo's mock backend and in-memory storage, with the real fonts. House: the app's own "Kazakh village house" template, 10 × 13 m.

| Run | Screen | Text | Language | Look |
| --- | --- | --- | --- | --- |
| Main | 390×844 | 100% | Russian | light |
| Dark | 390×844 | 100% | Chinese | dark |
| Small | 360×640 | 100% | Kazakh | light |
| Large text | 360×640 | 160% | Russian | light |
| Tiny | 320×568 | 130% | Russian | light |
| Tiny, home only | 320×568 | 100% Russian, 115% Kazakh | | light |

Not checked:

- **Any device or simulator.** The tests under `integration_test/` install an app and can remove it afterwards (see LESSONS, 2026-12-31), and the simulator may hold the owner's data. Speed, haptics, the keyboard and the system share sheet were not seen.
- **What the files contain.** The PDF, Excel, PNG and builder's web page were not opened.
- **Real people and real numbers.** No analytics were available. "Evidence" below means code, tests and docs.
- **Screens not photographed:** sign-in, backup, trash, compare, admin, appeals, an open notice, voice in use, tablet and landscape. The notices list was seen empty only.
- **Kyrgyz, Uzbek and English** were read in code only.
- Solid boxes in the Chinese pictures are missing glyphs in the Mac font the test used, not an app fault.
- The black rectangle in the walk-through was not investigated.

Guidelines are cited from `.claude/skills/apple-design/references/hig/`.

## 2. Screens and features

Taps are counted from the app's home page with one house, unless said. "Event" means an Analytics event exists in `lib/service/funnel.dart`; no counts were seen.

| Screen or feature | Core-job step | Evidence of value | Taps | Main problems | Verdict |
| --- | --- | --- | --- | --- | --- |
| Welcome (7 pages) | before drawing | Events for page, skip and view; `intro_test` | 0; skip is 1 | Example price far under the app's own (no. 5). A chapter promises trusted builders, which the app does not have (`intro/copy.dart:127-137`) | simplify |
| Home | all | `next_step_test`, golden `page_my_home` | 0 | Breaks on tiny phones (no. 6). Foundation step (no. 2). Tab says "My home", title says "My houses" | keep |
| New house: questions | draw | Event `designCreated(wizard)`; `house_wish_test` | 4 from first launch to a plan: skip, start, "Raise", pick a layout | Button says "Raise" (`house_wish.dart:311`) but opens a list of layouts. Layouts are offered with "5 to fix" and "3 to fix" (shot `03`) | keep |
| New house: other ways | draw | Events for template, blank, sketch, import | 2 | Five ways plus templates on one sheet; template names cut | simplify |
| Plan: walls, doors, rooms | draw | Largest part of the tests | 1 | A tap in a bedroom picks the rug (no. 7). Tiny labels (no. 8). Close and delete are 40×40 | keep |
| 3D | draw | Event `view_3d_opened` | 1 (the picture) | Floor name and "Saved" cut in Russian and Kazakh | keep |
| Walk inside | draw | Counted in the same event as 3D | 2 | Not studied | keep |
| Issue list | draw | `layout_checks_test` | 1 | False warning (no. 3). `㎡` in every language (`other.dart:1241`). The orange button is "Add issue", not "fix" | simplify |
| Cost overview | trust the cost | Event `cost_opened`; `test/cost/` | 1 | Total to the last tenge (no. 4). Headline opens a sheet but has no sign of it (no. 10) | simplify |
| Cost of one stage | trust, build | `test/cost/stages_test.dart` | 2 | The voice button covers figures at rest. "≈ is an estimate" is explained where no ≈ stands beside the total | keep |
| Shopping list | hand over, build | `test/cost/pages_test.dart` | 2 | A stage's sum under a whole-house title (no. 9); title shown twice | simplify |
| Money and deliveries | build | `site_records_test`; no event | 3 | Hard to find (no. 10) | keep, move up |
| Professional pages (openings, schedule, construction, heating) | build | Tests; no event | 3 | Off by default, yet the home page sends beginners to one. Labels break inside words | simplify |
| Send out (PDF, Excel, PNG, list, file) | hand over | `drawing_export_test`, `cost/export_test`; **no event** | 1, then 1 per file | Seven choices by file type rather than by who gets it | keep |
| Ask a builder for prices | hand over | `builder_link_test`; **no event** | 2, then sign-in if needed | `m` and `m²` in Latin letters in a Russian or Kazakh link (`builder_link.dart:119`) | keep |
| Publish ("Ask for opinions") | outside it, except feedback | Event `post_published` | 1, then publish | District preset to Almaty (`publish_post.dart:40`), cost shown by default (`:46`), nothing says everyone can see it | simplify |
| Discover | start from another house | Event `designCreated(reuse)`; golden `page_discover` | 1 | Plan pictures stay white in dark mode | keep |
| House page and comments | feedback | Event `comment_posted` | 2 | "Floors" and "Estimated cost" labels cut in Russian | keep |
| Messages (notices) | feedback | `notices_probe_test` and others | 2 | One "mark all read" icon without words. No conversations: these are notices | keep |
| Profile sheet | none | golden `page_me` | 1 | Theme and language are here and again in Settings (shot `23`) | simplify |
| Settings | none | `test/platform/` | 2 | Duplicates above | merge the duplicates |
| "What we'll build next" | none yet | Votes are stored; counts not seen | 2 | Working mock-ups of features that do not exist; `120 m²` in Latin letters | simplify |
| Backup, trash | keeps the drawing safe | `auto_backup_test`, `house_safety_test` | 2 | Not photographed | keep |
| Voice | helps drawing | Event for each command; `test/voice/` | 1 | Its button covers content on long pages | keep |

## 3. The ten worst problems, by harm to the core job

### 1. The floors sheet always says the foundation is "Strip"

- **Where:** `lib/features/editor/widgets/dialogs.dart:716` holds the word itself, not the house's foundation.
- **Seen:** changed to a slab, the price moved from 26.7 to 26.4 M and the sheet still read "Strip". Shots `11`, `12`.
- **Harm:** the owner may tell a crew the wrong foundation.
- **Fix:** use `foundationTypeName(history.present.extras.foundation.type)`, already in `planning_names.dart:719`. The present test (`phone_editor_test.dart:212`) checks only the order of rows; add one for slab and pile.
- **Risk:** very low. **Goldens:** none.

### 2. "Set the foundation" cannot be finished by someone who agrees with it

- **Where:** `lib/features/editor/util/next_step.dart:98-112` and `_foundationUnset` at `:140`.
- **Seen:** home says the foundation is not set, the sheet says "Strip", and the issue list judges its depth. "Start" opens an engineer's table whose labels break inside words ("Шир / ина"). Shots `06`, `10`, `13`.
- **Harm:** this is the first advice a new owner gets. "Unset" means "equal to the default", so a strip foundation of the usual size never counts as set. "Later" brings it back after 7 days.
- **Fix:** take this step out of `nextStep`, so "Choose where you'll build" comes first. A proper choice of three foundations can follow. Separately, give the name column a least width in `PlainTable` (`editor_kit.dart:736`).
- **Risk:** low; `next_step_test` may expect the old order. The table is shared by other pages. **Goldens:** `page_my_home` if its house shows this step (not confirmed).

### 3. The app's own house is marked "narrow room", wrongly

- **Where:** `lib/features/editor/engine/core/geometry/floor_base.dart:679-701`, used at `check_engine.dart:87`.
- **Seen:** "Living room: 1.40 m at its narrowest, at least 3.30 m advised". The living room is a plain rectangle 5.2 m wide. Shot `13`.
- **Cause, from reading and arithmetic:** the strip inside the open doorway to the corridor counts as part of the room. The corridor is 5900 − 4200 − 200 − 100 = 1400 mm wide, which is the figure shown.
- **Harm:** a beginner is told to fix something that is right, and learns to ignore the list.
- **Fix:** leave cells that lie in a wall's thickness out of the span, not out of the area. Start with a failing test on the template.
- **Risk:** medium: shared geometry, also sent to the voice assistant (`voice/actions/engine.dart:180`). **Goldens:** `page_my_home` only if its count changes (a guess: it does not).

### 4. A rough price is shown as an exact one

- **Where:** `lib/features/editor/cost/price_home.dart:164` and `:174`; money formats at `cost_panel.dart:265-270`, `my_home.dart:577`, `house_wish.dart:450`.
- **Seen:** the cost page says `₸ 26 682 467`. Its own range is 19.6–33.8 M (about 27% either way), and 55 materials are at example prices, which only the sheet behind the headline says. Shots `15`, `16`.
- **Also:** the same sum is `≈ 26,7 млн ₸` on home, `≈ ₸ 26,7 млн` in the editor and `₸ 26 682 467` on the cost page.
- **Harm:** a family can take it for a quote.
- **Fix:** put `≈` before the headline and round it to three figures while any price is an example; name the range "roughly". Then one place for the currency sign.
- **Risk:** low for the headline; tests compare exact text, and stages must still add up. **Goldens:** none for the headline.

### 5. The welcome shows a house at little more than half the app's own price

- **Where:** `lib/features/me/pages/intro/house.dart:45-46`.
- **Seen:** "Example estimate 5 644 000 ₸" for an 8 × 6 m house: 117 600 ₸ a square metre. The cost page works out 205 000 ₸ for the template. Shots `01`, `16`.
- **Harm:** the first price anyone sees sets what they expect. A small house normally costs more per square metre, not less.
- **Fix:** set the two constants from `houseEstimate` of an 8 × 6 m house, with a test that keeps them within 10%.
- **Risk:** low; check that longer figures fit at 160% text, where the pill already touches both edges. **Goldens:** none; `intro_test` may hold the figures.

### 6. On a tiny phone the house disappears from its own home page

- **Where:** `lib/features/shell/widgets/my_home.dart:178-191`: everything under the picture has a fixed height and the picture takes what is left.
- **Seen at 320×568:** a thin strip at 100% text; no picture at 115% in Kazakh; at 130% the main button and Share run 9 px past the bottom, under the bar. At 360×640 with 160% the picture is a strip. Shots `04`, `05`, `06`.
- **Guideline:** Layout › Adaptability, "Be prepared for text-size changes"; Typography › Supporting Dynamic Type.
- **Fix:** give the picture a least height (about 160) and let the page scroll when it does not fit.
- **Risk:** medium: a sideways pager inside a scrolling page. **Goldens:** `page_my_home` should not move at 390×844; check.

### 7. A tap in a bedroom picks the rug

- **Where:** `lib/features/editor/tools/picking.dart:80-106` and `furniture.dart:175`; the template's rugs are at `kz_template.dart:181-194`.
- **Seen:** a tap in Bedroom 2 opened "Rug 2800 × 3300 × 15 mm". The rug covers most of the room and lies under its name. Shot `09`.
- **Harm:** changing a room's size is the main thing to do on the plan, and most of the floor does not answer for the room.
- **Fix:** let a tap on a flat piece (`isFlatFurniture`) pick the room first, and the rug on a second tap.
- **Risk:** medium: the owner chose "first tap picks the piece" for sofas (LESSONS, 2026-12-25). Keep that for everything that stands. **Goldens:** none.

### 8. Words on the tools shrink or are cut until they cannot be read

- **Where:** `lib/features/editor/widgets/phone_layout.dart:734` shrinks a label to fit, with no floor; the drawing hint is in `tabs/plan.dart`.
- **Seen:** "Двери и окна" is about 7–8 pt at 390 wide (estimated from the picture) and smaller at 320. With large text the wall tool's instruction is cut to "Заж м…", and to "За" on a tiny phone. Shots `07`, `08`, `25`.
- **Guideline:** Accessibility › Vision, 11 pt minimum; Typography › Supporting Dynamic Type, "Keep text truncation to a minimum".
- **Fix:** shorter labels ("Проёмы"; for Kazakh, a native speaker's choice), a floor of 11 pt with two lines, and the hint on a line of its own.
- **Risk:** low; the dock may grow a little. **Goldens:** none.

### 9. "Shopping list ₸ 3.7 M" is only the foundation

- **Where:** `lib/features/editor/cost/cost_pages.dart:69-75` opens it at the next stage; the heading is at `cost_market.dart:281-306`.
- **Seen:** a large "Shopping list", a sum and "13 to buy". Only a pill says "Foundation", and "All" is off the right edge. The bar above repeats the title. Shot `17`.
- **Harm:** the sum sits beside a 26.7 M total and can be read as all the materials. The same place shows the whole house's sum once "All" is chosen.
- **Fix:** make the large title the chosen stage's name ("Foundation: ₸ 3.7 M"), and put "All" first.
- **Risk:** low. **Goldens:** none.

### 10. The place to record payments and deliveries is behind an unmarked headline

- **Where:** on phones the row is at `lib/features/editor/cost/cost_scope.dart:109`, inside the sheet opened by tapping the total (`price_home.dart:167`).
- **Seen:** cost, headline, last row of a long sheet: 3 taps, and nothing shows that the headline can be tapped. Shots `16`, `19`.
- **Harm:** this is the "build it stage by stage" part. Stage pages have their own "Payment and work" row, but the total paid is only here.
- **Fix:** a "Purchases and payments" row under the seven stages on the cost page, and a small chevron by the headline.
- **Risk:** low; the page is fitted to one screen (`_HomeFit`), so check 360×640. **Goldens:** none.

**Close behind:** publishing presets Almaty and does not say it is public (shots `21`, `22`); an untranslated Chinese tooltip, `输入墙长`, on the wall tool (`tabs/plan.dart:642`); Latin `m` and `m²` in `start_sheet.dart:367-369` and `publish_post.dart:124`; rows of 40 pt in the editor's ⋯ sheet (`phone_layout.dart:938`), under the 44 pt default in Accessibility › Mobility.

## 4. What to delete or merge, and what is missing

### Delete or merge

1. **"Set the foundation" as a next step: delete.** See no. 2.
2. **Theme and language: keep in one place.** They are on the profile sheet (`me/page.dart:144-145`) and in Settings under "Language and theme" (`me/pages/settings.dart:116`), and language is also in the editor's menu.
3. **Mock-ups in "What we'll build next": reduce to the list and the vote.** `vision/pages/preview.dart` is 846 lines of imitation screens. The page's first line says none of it exists. The owner asked for demos with real interaction, so this is the owner's call.
4. **The welcome's "Builders and community" chapter: delete until it is true.** The same app lists finding a builder under "not built".
5. **Issue filters with nothing in them: hide.** "Critical 0" takes a place in a row that wraps to three lines.

### Proven gaps in the core job

1. **Nobody can tell whether houses reach a crew.** `funnel.dart` has no event for a file sent, a builder's link made, an answer received, or a payment recorded.
2. **The app checks a foundation the owner was never asked about.** The only editor is a professional table (no. 2). There is no plain question with three choices.
3. **No clear start for building.** Schedule is off by default (`page.dart:747`) and records are 3 taps deep. That families want this earlier is a guess.

## 5. Docs that disagree with the code

| Doc | Says | Code |
| --- | --- | --- |
| `PRODUCT_REPOSITION.md` §1.1, §5 | Four tabs: Home, Projects, Messages, Me | Two: My home, Discover. Me is a sheet and notices are inside it (`shell/page.dart`) |
| same, §3 | Fonts Onest and Lora, walnut brown as the main colour | Inter and Inter Display; orange main buttons |
| same, §1, §4, §5 | Hiring from a house, a hall of jobs, builder cards, private messages | Offered only as ideas in `features/vision` |
| `docs/README.md` | Product docs v2 and v4 are "current" | Both describe hiring, quotes and acceptance that are not built; v5 (share for feedback) is closer and is not in the index |
| `interaction-principles.md`, group 10 | Pages are tested at larger type | Home overflows at 320×568 and 130% |
| `integration_test/screens_tour_test.dart` | Taps a third tab, `tab(2)` | There are two, so on a phone it should fail (read, not run) |

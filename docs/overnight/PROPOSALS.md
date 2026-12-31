# Proposals, each on its own branch

All three start from `night/optimize`. None is merged.

## Cut 1: `night/cut-foundation-step`

Removes "Fill in the foundation" from the next steps on My home. "Choose where you'll build" comes first.

1. **Step and user:** draw → trust the cost, for a family on its first house.
2. **True:** the house already has a foundation, a strip of the usual size, and its price is in the total.
3. **Only habit:** treating "equal to the default" as "not set".
4. **Simplest:** ask nothing. A foundation that is too shallow is still reported by the checks.
5. **Proof:** more new owners set their region in the first session.

- **Evidence:** the step never clears for an owner who agrees with the default, and it opens an engineer's table (shots `06`, `10`).
- **Cost:** 30 lines fewer. **Risk:** an owner who needs piles is no longer led to them.
- **Wrong if:** fewer houses have a foundation other than a strip, where people do build on piles or slabs.
- **Recommendation: merge.**

## Cut 2: `night/cut-second-look-page`

Removes the page "Language and theme" in Settings. Both are on the profile sheet, one tap earlier. Haptics, the third thing on that page, becomes a switch in Settings.

1. **Step and user:** none of the core job; everyone, once.
2. **True:** a setting needs one place.
3. **Only habit:** settings "belong" in Settings.
4. **Simplest:** keep the nearer one.
5. **Proof:** nobody asks where the language went.

- **Evidence:** the same two controls on both pages (`me/page.dart`, `settings.dart`).
- **Cost:** one page fewer. **Risk:** someone looks for the language in Settings and does not find it.
- **Wrong if:** support questions about the language rise.
- **Recommendation: merge, low priority.**

## Add: `night/add-payments-row`

One row under the seven stages of the price: "Buying and paying", with what is paid once something is. It opens the page that already exists. Shot: `shots/after/proposal-payments-row-ru.png`.

1. **Step and user:** build it stage by stage, for the family paying the crew.
2. **True:** once building starts, "how much have I paid" is asked again and again.
3. **Only habit:** hiding it in the sheet behind the total because it was made later.
4. **Simplest:** one row, no new page.
5. **Proof:** the share of houses with a payment written down. **No analytics event exists for it yet.**

- **Evidence:** 3 taps, behind a headline that does not look like a button (audit no. 10). That families want it sooner is a guess.
- **Cost:** 30 lines, one test. **Risk:** 48 pt more on a page made to fit one screen; phones under about 700 pt already scroll.
- **Wrong if:** after a month payments are written down no more often than before.
- **Recommendation: merge, with an event to measure it.**

## Considered and not built

- A second feature. No other gap in the core job had more than a guess behind it.
- Dropping the welcome's chapter "Builders and community", which promises something the app does not have. It is your story to tell; I would change its words to what works today.
- An analytics event when a drawing, list or builder's link is sent. Without it nobody can tell whether houses reach a crew. Small, and worth doing next.

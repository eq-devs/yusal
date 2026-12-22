# Lessons

One line per bug: date, what went wrong, what now catches it. Newest first.
The exams and the loops that use this file: yusal-api `exams/README.md`.

- 2026-12-22 Walking inside the house, the phone's back left the whole design instead of going back out to 3D, and the way out sat in the picture's very corner. → `test/redesign_test.dart` walks in and goes back.
- 2026-12-22 Tapping the house in 3D often did nothing: after a rebuild that drew nothing new, the tap was asked of a painter that had never painted. → `test/scene_dock_test.dart` 'a finger on the house finds the part, tap after tap'.
- 2026-12-22 On a phone the cost page was one long scroll, so a pull could take the house and the total off the screen, and the materials were a table whose Kazakh words ran into each other. → `test/cost_prices_test.dart` 'the house and its total stay however far the page is pulled' and 'the shopping list is rows, narrowed by stage'.
- 2026-12-22 On My home a card at the side showed the plan and the one in the middle the live 3D, so every swipe swapped one drawing for another. One house is one picture now (`HouseStill`). → `test/platform/my_home_test.dart` 'every house on My home is the same picture, at the side too'.
- 2026-12-22 In a dark app the 3D view was night at every hour and in the white model day at every hour: the theme and the drawing style decided, not the time chosen. → `test/sun_day_test.dart`, `test/scene_dock_test.dart` 'the night comes with the hour'.
- 2026-12-22 At night the status bar and the round buttons on a house's page could not be read over its light drawing until the page was scrolled; the page's theme was used on a sheet that is always light. → `test/platform/house_cover_test.dart` 'at night the bar is dark on the light drawing'.
- 2026-12-22 The 3D of a published house painted its ground over the bar above it and started again when the roof was switched. → `test/platform/house_cover_test.dart` 'the cover shows the house standing and opens it so'.
- 2026-12-22 Going back from a house, the voice button hung over both sliding pages: it is drawn above the navigator. The page's slot now holds it while pages move. → `test/voice/slot_test.dart` 'while a page slides away the orb stays in its own bar'.
- 2026-12-22 Comparing two of my houses marked the one priced in yuan cheaper than the one in tenge by the bare number. → `test/platform/my_home_test.dart` 'costs in two currencies are not called cheaper'.
- 2026-12-21 After publishing a house, My home still offered "Ask others" instead of its reviews until the app restarted: it read my posts once and never again. → `test/platform/my_home_test.dart` 'what others said opens on a page of its own, back to design'.
- 2026-12-21 With the app set to night, opening it flashed a white launch screen: the native splash was hard-coded white (iOS) or followed only the phone's setting (Android). → `test/launch_screen_theme_test.dart` checks the app's theme choice reaches the platform at start and on every change.
- 2026-12-21 Pull to refresh on Home made the house cards jump up and down: `Flip` measured each card where the accordion's open folds drew it, so the reload's rebuild looked like a move. → `test/platform/accordion_test.dart` 'a rebuild while the folds are open moves no row'.
- 2026-12-17 The plan goldens are drawn on macOS and differ on Linux, so they could not guard every machine. → `test/goldens/pages_goldens_test.dart` draws the main pages with the test font, the same on both.

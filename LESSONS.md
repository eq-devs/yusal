# Lessons

One line per bug: date, what went wrong, what now catches it. Newest first.
The exams and the loops that use this file: yusal-api `exams/README.md`.

- 2026-12-22 Comparing two of my houses marked the one priced in yuan cheaper than the one in tenge by the bare number. → `test/platform/my_home_test.dart` 'costs in two currencies are not called cheaper'.
- 2026-12-21 After publishing a house, My home still offered "Ask others" instead of its reviews until the app restarted: it read my posts once and never again. → `test/platform/my_home_test.dart` 'what others said opens on a page of its own, back to design'.
- 2026-12-21 With the app set to night, opening it flashed a white launch screen: the native splash was hard-coded white (iOS) or followed only the phone's setting (Android). → `test/launch_screen_theme_test.dart` checks the app's theme choice reaches the platform at start and on every change.
- 2026-12-21 Pull to refresh on Home made the house cards jump up and down: `Flip` measured each card where the accordion's open folds drew it, so the reload's rebuild looked like a move. → `test/platform/accordion_test.dart` 'a rebuild while the folds are open moves no row'.
- 2026-12-17 The plan goldens are drawn on macOS and differ on Linux, so they could not guard every machine. → `test/goldens/pages_goldens_test.dart` draws the main pages with the test font, the same on both.

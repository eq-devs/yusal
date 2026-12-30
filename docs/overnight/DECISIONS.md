# Decision log, night of 2026-12-31

Branch `night/optimize`, from `dev` at `00171e0`. Newest last. Each line: what was decided, why, and what shows it.

| # | Decision | Why | Evidence |
| --- | --- | --- | --- |
| 1 | The run goes on without `poteto-mode` and `show-me-your-work` | Both skills refuse to be started by the assistant; only the owner typing the command starts them. Their workflow was not copied by other means. This log is a plain file kept because the task asks for one | Skill tool: "disable-model-invocation" |
| 2 | `scripts/perf.sh` is not run as it is on the Pixel 8 Pro | `flutter drive` uninstalls the app it ran when it stops. The phone has the real `com.yusal.app` (0.4.0+18), and designs are kept on the phone | `flutter_tools/lib/src/drive/drive_service.dart`, `stop()` calls `uninstallApp` |
| 3 | `check.sh` is recorded as failing on `dev` before any change | `dart format` stops at `lib/features/editor/engine/render3d/scene_layers.dart`, so the tests and the analyzer never run. They were run apart for the baseline | `build/check-baseline.log` |
| 4 | **Mistake, mine: the real app was removed from the Pixel 8 Pro at 01:12:14, with its data on the phone** | The build had its own id (`com.yusal.app.perf`), and I took that for enough. `flutter drive` chooses the app to uninstall before it builds; with no profile APK in the worktree it fell back to the manifest, which gave `com.yusal.app`. Commit 0099ab5 says this was safe. It was not | `adb logcat`: "Package no longer installed: com.yusal.app"; `application_package.dart`, `fromAndroidProject` |
| 5 | The app is not reinstalled and no restore is started | A reinstall that comes up empty can be backed up over a good cloud copy. The owner decides. Known: saves made signed in go to the account by themselves (`auto_backup.dart`; photos traced under a plan do not); Android's last backup pass began 2026-12-30 21:50 and lists the app as backed up before. Not known: what that copy holds, and whether the phone was signed in | `adb shell dumpsys backup` |
| 6 | `perf.sh` builds first, checks the id of the APK (`perf_id.sh`) and hands that file to `flutter drive` | The app it uninstalls is then the one in the file. The guard was tried on the real app's APK, on a missing file (both refused) and on a benchmark APK (taken) | `scripts/perf_id.sh` |

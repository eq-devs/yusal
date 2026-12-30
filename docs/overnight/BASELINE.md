# Baseline: `dev` at `00171e0`, before any change

Measured on 2026-12-31. "Mac" is the owner's Apple silicon Mac and is **not a phone**. "Phone" is a Pixel 8 Pro, Android 16, profile mode, with screen mirroring (`scrcpy`) running, which adds load.

## Checks

| Check | Result |
| --- | --- |
| `scripts/check.sh` | **Fails on `dev`** at its first step: `scene_layers.dart` is not formatted, so tests and analyzer never ran |
| `flutter test` run apart | 2385 passed, 22 skipped, 0 failed, 2 min 44 s |
| `flutter analyze --fatal-infos` run apart | **Fails**: 3 infos |

The formatting and the 3 infos were fixed first (`675c11a`), so the gate can run.

## App size

Release APK for arm64: **53,418,175 bytes**. The build of 2026-12-22 was 50,091,075.

| Part | MB in the APK | Share |
| --- | --- | --- |
| `libonnxruntime.so`, on-device speech | 18.21 | 34% |
| `libapp.so`, our Dart code | 17.89 | 33% |
| `libflutter.so` | 11.75 | 22% |
| `classes.dex` | 1.52 | 3% |
| `libqazvoice.so` | 1.09 | 2% |
| Fonts | 0.96 | 2% |
| Pictures of goods | 0.81 | 2% |
| Everything else | 1.19 | 2% |

Native libraries lie in the APK uncompressed, as Android asks; Play compresses the download.

## Files over 1500 lines: 7

`scene_view` 2810, `floor_plan_painter` 2150, `tabs/other` 1811, `cost_panel` 1806, `voice_overlay` 1739, `editor/page` 1688, `intro/scenes` 1575. The test allowed 8.

## Engine, Mac, compiled

Median of 5 runs (lowest to highest), ms per call.

| Work | 16 rooms | 72 rooms |
| --- | --- | --- |
| `estimateCost` | 0.657 (0.653–0.694) | 2.160 (2.097–2.185) |
| `loadHouse` | 0.531 (0.512–0.544) | 1.614 (1.579–1.678) |
| `deriveHouse`, cold | 0.219 (0.214–0.225) | 0.639 (0.631–0.662) |
| Drag: move a wall | 1.073 (1.065–1.105) | 1.153 (1.118–1.225) |
| Drag: carve a room | 0.368 (0.361–0.394) | 2.131 (2.092–2.615) |
| Drag: split a room | 0.395 (0.383–0.414) | 2.033 (2.005–2.096) |

`estimateCost` here prices the same house again and again, so what is remembered per house is free. After a wall moves, the 72-room house really took **5.0 ms**, and 1.7 ms with 16 rooms (`build/bench/parts.dart`, 60 moves).

## Frames, phone

3 runs, each value run by run, ms. "Late" is frames whose build or raster took over 16.7 ms.

| Scene | UI p50 | UI p90 | UI worst | Raster p90 | Late |
| --- | --- | --- | --- | --- | --- |
| Whole editor rebuilt | 3.8 / 4.0 / 4.1 | 5.3 / 4.9 / 5.1 | 18.5 / 10.7 / 19.8 | 5.4 / 5.4 / 6.2 | 1, 0, 1 of 121 |
| Pinch zoom | 3.3 / 3.0 / 3.7 | 4.3 / 4.4 / 5.0 | 16.0 / 12.4 / 19.1 | 5.7 / 6.2 / 6.6 | 0, 0, 1 of 121 |
| Pan | 1.5 / 1.6 / 1.5 | 1.9 / 2.0 / 2.0 | 9.7 / 9.3 / 10.4 | 6.5 / 6.5 / 6.8 | 0, 0, 0 of 121 |
| Cost list, scrolling | 1.1 / 1.4 / 1.4 | 8.1 / 8.5 / 8.3 | 16.0 / 17.4 / 15.0 | 3.3 / 3.7 / 3.6 | 0, 1, 0 of 241 |
| 3D turning | 1.4 / 1.7 / 1.3 | 6.9 / 6.4 / 6.4 | 18.6 / 14.4 / 20.2 | 2.7 / 2.8 / 2.5 | 2, 0, 1 of 241 |
| **72 rooms, dragging a wall** | 5.2 / 5.4 / 5.1 | **21.0 / 21.3 / 20.7** | 59 / 62 / 64 | 9.7 / 9.4 / 11.8 | **19, 20, 24 of 121** |
| 72 rooms, 3D turning | 0.7 / 1.2 / 1.4 | 7.3 / 6.8 / 7.2 | 21.3 / 21.1 / 19.4 | 2.7 / 2.7 / 2.9 | 1, 1, 1 of 241 |

`estimateCost` on the phone: 1.4 ms with 16 rooms, 4.6 ms with 72.

The two 72-room scenes and the "late" count were added to the benchmark tonight, before anything in `lib/` was made faster.

## Cold start and memory, phone

Release build of the test app `com.yusal.app.perf` with its network blocked, so nothing reached the production server or Firebase. Made after the estimate work, which start-up does not use: read it as the baseline.

- 10 cold starts, `am start -W`: median **256 ms** (246–293). The very first after the install: 882 ms.
- Our own start-up steps run side by side. The last two, the session and Firebase, both end at 73 ms after `main()`; the first frame is at 91 ms.
- Memory with the welcome page open: **205 MB** (PSS), of which graphics 86, code 49, native 24.

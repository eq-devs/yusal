# Measuring the design engine

The engine reports what its own work costs, under fixed names. The numbers
are the baseline every later change to the engine is compared with.

## What is measured

| Name | What it is |
| --- | --- |
| `command.<Kind>` | one `executeCommand` call of that kind |
| `derive.floorBase` | the plan geometry of one floor, when it is not cached |
| `derive.house` | floor geometry, openings and stairs on a cache miss |
| `derive.scene3d` | first access to the mesh or vertex-based height of a derived house |
| `scene3d.build` | turning the derived house into the faces of the 3D scene |
| `scene3d.clean` | the part of `scene3d.build` that drops hidden faces and joins the ones that lie flush |
| `scene3d.mesh` | laying those faces out for the GPU, once for each look of a house |
| `scene3d.bsp` | ordering those faces for drawing |
| `paint.plan2d` | one paint of the 2D plan |
| `paint.scene3d` | one paint of the 3D view |
| `scene3d.faces`, `.vertices`, `.bspFragments`, `.drawn`, `.culled` | the size of the scene, and how much of it the last frame drew |

The code is `lib/features/editor/engine/core/perf/engine_perf.dart`. In an
ordinary build measuring is off and `timed(name, work)` only calls `work`.

## On a device

```bash
flutter run --profile --dart-define=YUSAL_PERF=true
```

The editor then shows a meter in the bottom left corner. Each row is the
mean and the longest time in milliseconds and how many times it ran; the
first row is the frame's build and raster time over the last 120 frames,
and how many of them took longer than 16.7 ms. A tap copies the full report
as JSON; a long press starts the numbers again. The same names appear on
the DevTools timeline.

To record a baseline: open a project, long press the meter, drag a wall
for a few seconds, turn the 3D view, then tap the meter and keep the JSON
with the device's name and the date.

Or run every benchmark by itself and keep the numbers, with the device and
the date, in `docs/perf/`:

```bash
scripts/perf.sh <device id>
```

The iOS Simulator has no profile mode. Its files are named `simulator` and
hold debug figures from the computer's processor: they show that the
benchmark works and whether a change made something slower on the same
simulator, not what a phone does.

## On a computer

```bash
# The engine alone, compiled: closest to a release build.
dart compile exe test/perf/engine_bench.dart -o build/engine_bench
build/engine_bench build/engine.json

# The same plans with the 2D plan and the 3D scene added (unoptimised code).
YUSAL_BENCH_RUNS=100 YUSAL_BENCH_OUT=build/baseline.json \
  flutter test test/perf/baseline_test.dart
```

Both measure a typical plan (12 × 10 m, two floors, 16 rooms) and a large
one (30 × 24 m, two floors, 72 rooms). Read the two runs against earlier
runs on the same machine, not against a phone.

## Engine comparison against 9398936

macOS arm64, Dart 3.13.3 AOT. Median of three process means in ms,
each with 20 warm-ups and 100 iterations. The base runner also reads
`scene3d` in the full-scene row. Drag measurements include the command
and derivation only. They exclude painting, GPU work and input latency.

| Operation | 16 rooms before → after | 72 rooms before → after |
| --- | --- | --- |
| Cold 2D derivation | 0.624 → 0.326 | 1.659 → 0.965 |
| Cold derivation including mesh | 0.617 → 0.442 | 1.649 → 1.268 |
| Resize opening | 0.442 → 0.125 | 1.035 → 0.319 |
| Add opening | 0.441 → 0.128 | 1.057 → 0.322 |
| Move axis | 0.783 → 0.496 | 1.504 → 0.778 |
| Move drawn wall | 1.706 → 1.427 | 2.423 → 1.631 |
| Carve room | 0.787 → 0.478 | 3.915 → 3.199 |
| Split space | 0.735 → 0.434 | 3.725 → 2.914 |
| Encode local save | 0.387 → 0.224 | 0.902 → 0.538 |

Local document JSON shrank from 20,638 to 9,831 bytes and from 78,326 to
37,475 bytes. Existing files change on their next save. Exports retain
indentation. These sizes exclude previews, attachments and the app binary.

### Memory stress probe

```bash
dart compile exe test/perf/retained_plans.dart -o build/retained_plans
build/retained_plans
build/retained_plans --scene
```

Keep 100 derived large plans alive in a fresh process per mode. Median peak
RSS over three runs fell from 76.3 to 25.4 MiB for floor plans and from
76.8 to 64.4 MiB with meshes. The probe exaggerates retention to expose
allocation differences. The editor caches only four derived houses.
Measure phone memory separately.

## The 3D view on the GPU

The 3D view draws its faces with Flutter GPU (a depth buffer, 4x
anti-aliasing where the device offers it) when the device can, and with the
canvas painter otherwise. Nothing has to be chosen: `SceneGpu.prepare()`
looks once at start-up, and the view paints on the canvas until it answers
and for good where there is no renderer.

Where the canvas painter still draws:

- the web, and any phone without Impeller (Android 9 and older);
- walking through the house, and the foundation view;
- labels, in every view, and the drafting grid under the cost view taken
  apart;
- the rest of the run after the GPU fails once while drawing.

### What stays on the GPU

The faces, the edges and the solids are sent once and kept (`GpuMesh`, one
for each look of a house, the last four looks of it). A frame sends the
camera and, when their order has changed, the see-through faces. What
depends on the eye is worked out in `shaders/gpu/scene.vert` and
`edge.vert`: which faces look away, the lift of finishes, haze, and the
strips the edges are drawn as. `scene3d.mesh` times making a mesh.

With the roof on, faces inside the shell are drawn after it, so what it
hides is never shaded. The sky is what the picture is cleared to, and the
ground is drawn last at the far end of the depth, so only where nothing of
the house stands. A turning view is drawn in full: every pixel of the
screen, every sample, every shadow.

Sorting the outer faces near to far was tried and made no difference
beyond the noise.

Median ms of Dart work per frame of a turning view, `flutter test` on a
cloud machine without a graphics card (read as ratios):

| House | Before | After |
| --- | --- | --- |
| Kazakh template, 809 faces | 2.4 | 0.9 |
| 16 rooms, 1061 faces | 5.9 to 8.0 | 0.8 |
| 72 rooms, 1863 faces | failed, fell back to the canvas | 0.5 |

### Shadows and corners

On the GPU the house also casts its shadow on itself, and corners and the
undersides of eaves are darker (ambient occlusion). The solids are drawn
twice more: once from the sun, onto a 2048 pixel square that is redrawn
only when the house, what is shown of it or the hour changes, and once
from the eye at half size every frame. Each pixel of the house then reads
the first nine times and the second twelve times, which is the cost to
watch on a slow phone. The ground reads the first where the house's shadow
can fall.

### What it costs a phone's GPU

```sh
scripts/gpu_perf.sh <device id> [part of a scenario's name]
```

It turns houses in an app of its own (`com.yusal.app.bench`, removed
after) and reads from the system trace how long the GPU worked for it and
at what clock. The raster time Flutter reports is processor time and says
nothing of this. Compare cycles, not milliseconds: the phone slows its GPU
down when there is little to do. Two runs differ by up to a tenth.

Pixel 8 Pro, 2027-01-02, the 72-room house at full quality, in millions of
GPU cycles a frame. At 120 frames a second a frame has 8.3 ms.

| View | Before | After |
| --- | --- | --- |
| The screen's set 1008 × 2244 | 1.9 | 1.2 |
| The same, close up | 3.6 | 1.7 |
| The panel's full 1344 × 2992 | 2.4 | 1.4 |
| The same, close up | 5.5 | 2.4 |
| Next to nothing on screen | 0.3 | 0.3 |

Before that, 17 of 20 launches had not used the GPU at all: see
`LESSONS.md`, 2027-01-02.

The renderer tries a shadow on a small scene when it starts
(`SceneGpu.shades`) and draws without both where that fails. They can also
be switched off: `SceneGpu.effects = false`, or for a whole build

```sh
flutter run --dart-define=YUSAL_GPU_EFFECTS=false
```

A line drawing has neither; at night there are corners and no sun.

### Still pictures

`ScenePainter.still(size, longSide: 2400)` gives the view as a picture
for saving: every face in full, on the GPU at twice the size and brought
down. The camera button on the 3D view shares it.

The switches that turn Flutter GPU on are in `AndroidManifest.xml`
(`io.flutter.embedding.android.EnableFlutterGPU`) and both `Info.plist`
files (`FLTEnableFlutterGPU`). The shaders in `shaders/gpu` are compiled by
`hook/build.dart` during the build.

```sh
# The GPU tests need both flags; without them they check the canvas path.
flutter test test/gpu --enable-impeller --enable-flutter-gpu

# Pictures of each view from both painters, to look at side by side, and
# larger ones of the shadows.
YUSAL_GPU_SHOTS=/tmp/shots flutter test test/gpu --enable-impeller --enable-flutter-gpu

# A build that never uses the GPU, to compare on the same phone.
flutter run --dart-define=YUSAL_GPU=false
```

Flutter GPU is a preview API: it can change between Flutter releases, so
run the GPU tests after every Flutter upgrade.

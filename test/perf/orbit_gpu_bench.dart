// What turning a house costs the phone's GPU. An app of its own, run by
//
//   scripts/gpu_perf.sh <device id>
//
// which reads the GPU's own clock while this turns each house, and not
// what the raster thread spends, which says nothing of the GPU. Each
// scenario's start and end go to the log for the script to match up.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/render3d/scene_gpu.dart';
import 'package:yusal/features/editor/engine/render3d/scene_gpu_frame.dart';
import 'package:yusal/features/editor/engine/render3d/scene_model.dart';
import 'package:yusal/features/editor/engine/render3d/scene_view.dart';

import 'engine_bench.dart' show benchMeta, largePlan, typicalPlan;

/// Which scenarios to run, by a part of their name; all when empty.
const _only = String.fromEnvironment('BENCH_ONLY');
const _seconds = int.fromEnvironment('BENCH_SECONDS', defaultValue: 3);

/// The phone's own sharpness when 0.
class _Case {
  const _Case(this.name, this.house,
      {this.fast = true,
      this.ratio = 0,
      this.sun = true,
      this.corners = true,
      this.close = 1,
      this.blank = false,
      this.roof = true});
  final String name;
  final String house;
  final bool fast;
  final double ratio;
  final bool sun;
  final bool corners;

  /// Without the house: what the sky, the ground and the rest cost.
  final bool blank;

  /// How far the eye stands, as a share of where the house just fits.
  final double close;
  final bool roof;
}

final _cases = [
  const _Case('empty', ''),
  for (final h in ['kz', '16', '72']) ...[
    _Case('$h turning', h),
    _Case('$h full', h, fast: false),
  ],
  const _Case('72 full, no house', '72', fast: false, blank: true),
  const _Case('72 full, no sun', '72', fast: false, sun: false),
  const _Case('72 full, no corners', '72', fast: false, corners: false),
  const _Case('72 full, neither', '72',
      fast: false, sun: false, corners: false),
  const _Case('72 full, close', '72', fast: false, close: 0.45),
  const _Case('72 full, open', '72', fast: false, roof: false),
  const _Case('72 full, native', '72', fast: false, ratio: 3),
  const _Case('72 full, native close', '72',
      fast: false, ratio: 3, close: 0.45),
  const _Case('72 turning, native', '72', ratio: 3),
  const _Case('72 turning, native close', '72', ratio: 3, close: 0.45),
];

/// The renderer with parts of its work left out.
class _Without extends SceneGpu {
  _Without(this.inner, this.sun, this.corners, this.blank);
  final SceneGpu inner;
  final bool blank;
  final bool sun;
  final bool corners;

  @override
  bool get shades => inner.shades && (sun || corners);

  @override
  ui.Image draw(GpuFrame f, int width, int height) {
    if (blank) {
      return inner.draw(GpuFrame(f.mvp, f.info, const [], const []), 1, 1);
    }
    final e = f.effects;
    if (e == null || sun && corners) return inner.draw(f, width, height);
    return inner.draw(
        GpuFrame(f.mvp, f.info, f.opaque, f.translucent,
            mesh: f.mesh,
            caps: f.caps,
            edges: f.edges,
            ghosts: f.ghosts,
            ground: f.ground,
            eye: f.eye,
            effects: GpuEffects(
                e.solids,
                e.count,
                e.light,
                e.lightKey,
                sun ? e.sun : 0,
                corners ? e.corners : 0,
                e.bias,
                e.camera,
                e.cameraRow,
                e.far,
                e.forward,
                e.right,
                e.up,
                e.sx,
                e.sy)),
        width,
        height);
  }
}

SceneModel _model(HouseDocument doc) =>
    buildScene(doc, deriveHouse(doc), const SceneOptions(), (r) => r.name);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  runApp(const MaterialApp(home: _Bench()));
}

class _Bench extends StatefulWidget {
  const _Bench();
  @override
  State<_Bench> createState() => _BenchState();
}

class _BenchState extends State<_Bench> with SingleTickerProviderStateMixin {
  late final Map<String, SceneModel> houses;
  late final Ticker ticker;
  final at = ValueNotifier<double>(0);
  _Case? now;
  SceneGpu? gpu;
  final timings = <ui.FrameTiming>[];

  @override
  void initState() {
    super.initState();
    var n = 0;
    houses = {
      'kz':
          _model(createKazakhTemplate('2026-10-14T00:00:00Z', () => 'p${n++}')),
      '16': _model(composeDocument(benchMeta, typicalPlan())),
      '72': _model(composeDocument(benchMeta, largePlan())),
    };
    ticker = createTicker((t) => at.value = t.inMicroseconds / 1e6);
    SchedulerBinding.instance.addTimingsCallback(timings.addAll);
    WidgetsBinding.instance.addPostFrameCallback((_) => run());
  }

  Future<void> run() async {
    // As the 3D view does it: once there is a first frame.
    await SceneGpu.prepare();
    if (!mounted) return;
    final view = View.of(context);
    debugPrint('BENCH screen ${view.physicalSize.width.round()}x'
        '${view.physicalSize.height.round()} ratio ${view.devicePixelRatio} '
        'gpu ${SceneGpu.instance != null} '
        'shades ${SceneGpu.instance?.shades} why ${SceneGpu.reason}');
    await Future<void>.delayed(const Duration(seconds: 1));
    for (final c in _cases) {
      if (_only.isNotEmpty && !c.name.contains(_only)) continue;
      setState(() {
        now = c;
        final renderer = SceneGpu.instance;
        gpu = renderer == null
            ? null
            : _Without(renderer, c.sun, c.corners, c.blank);
      });
      ticker.start();
      // The first second sends the house and wakes the clocks.
      await Future<void>.delayed(const Duration(milliseconds: 1000));
      timings.clear();
      debugPrint('BENCH begin ${c.name}');
      await Future<void>.delayed(const Duration(seconds: _seconds));
      debugPrint('BENCH end ${c.name}');
      ticker.stop();
      await Future<void>.delayed(const Duration(milliseconds: 700));
      double p(List<double> l, double q) =>
          (l..sort())[(l.length * q).floor().clamp(0, l.length - 1)];
      if (timings.isNotEmpty) {
        final ui_ = [
          for (final t in timings) t.buildDuration.inMicroseconds / 1000
        ];
        final raster = [
          for (final t in timings) t.rasterDuration.inMicroseconds / 1000
        ];
        debugPrint('BENCH cpu ${c.name}: frames ${timings.length} '
            'ui ${p(ui_, .5).toStringAsFixed(2)}/${p(ui_, .9).toStringAsFixed(2)} '
            'raster ${p(raster, .5).toStringAsFixed(2)}/'
            '${p(raster, .9).toStringAsFixed(2)}');
      }
    }
    debugPrint('BENCH done ${SceneGpu.reason}');
  }

  @override
  void dispose() {
    ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = now;
    final ratio = MediaQuery.devicePixelRatioOf(context);
    return Scaffold(
        body: Column(children: [
      Expanded(
          child: ValueListenableBuilder(
              valueListenable: at,
              builder: (context, t, _) => c == null || c.house.isEmpty
                  ? CustomPaint(painter: _Empty(t), size: Size.infinite)
                  : LayoutBuilder(
                      builder: (context, box) => CustomPaint(
                          size: Size.infinite,
                          painter: painter(c, t, box.biggest, ratio))))),
      const SizedBox(height: 80),
    ]));
  }

  ScenePainter painter(_Case c, double t, Size size, double ratio) {
    final model = houses[c.house]!;
    final yaw = 0.6 + t * 0.9;
    const pitch = 0.5;
    final hi = Vec3(model.width, model.height, model.depth);
    const lo = Vec3(0, 0, 0);
    final target = hi * 0.5;
    final distance =
        fitDistance(lo, hi, yaw, pitch, aspect: size.aspectRatio) * c.close;
    return ScenePainter(
        model: model,
        camera: orbitCamera(target, yaw, pitch, math.max(distance, 4)),
        settings: SceneSettings(roof: c.roof),
        northAngleDeg: 0,
        walk: false,
        labels: true,
        fast: c.fast,
        gpu: gpu,
        pixelRatio: c.ratio == 0 ? ratio : c.ratio);
  }
}

/// A frame with next to nothing in it: what the rest of the screen costs.
class _Empty extends CustomPainter {
  _Empty(this.t);
  final double t;
  @override
  void paint(Canvas canvas, Size size) => canvas.drawRect(Offset.zero & size,
      Paint()..color = Color.from(alpha: 1, red: 0, green: 0, blue: t % 1));
  @override
  bool shouldRepaint(_Empty old) => old.t != t;
}

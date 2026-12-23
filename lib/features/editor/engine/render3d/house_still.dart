import 'dart:async';
import 'dart:collection';
import 'dart:isolate';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/render2d/furniture_names.dart';
import 'package:yusal/features/editor/engine/render3d/scene_edges.dart';
import 'package:yusal/features/editor/engine/render3d/scene_gpu.dart';
import 'package:yusal/features/editor/engine/render3d/scene_model.dart';
import 'package:yusal/features/editor/engine/render3d/scene_view.dart';

/// A house standing, as a picture. The same house is the same picture
/// wherever it is shown and however often its card comes and goes: it is
/// worked out once per design and drawn once per size and theme.
///
/// The house is worked out away from the screen's thread, so a card coming
/// into view during a swipe never holds a frame up; until its picture is
/// ready the card shows the last one it had, or nothing.
class HouseStill extends StatefulWidget {
  const HouseStill({
    super.key,
    required this.doc,
    this.settings = const SceneSettings(),
    this.empty = const SizedBox.shrink(),
  });
  final HouseDocument doc;
  final SceneSettings settings;

  /// Shown for a design the engine cannot work out.
  final Widget empty;

  /// Whether the house is worked out on an isolate of its own. Off on the
  /// web, which has none, and in widget tests, whose clock does not wait
  /// for one.
  static bool apart = !kIsWeb;

  @override
  State<HouseStill> createState() => _HouseStillState();
}

/// What is kept of one design while something still holds its document.
class _Kept {
  /// Whether the house has been worked out (to a model, or to none).
  bool ready = false;
  SceneModel? model;

  /// The model's edges, when they were worked out with it on another
  /// isolate; handed to the first painter of it.
  (String, List<SceneEdge>)? edges;
  Future<void>? working;
  (Size, SceneSettings)? key;
  ui.Image? image;
}

class _HouseStillState extends State<HouseStill> {
  static final _kept = Expando<_Kept>('house still');

  _Kept get _mine => _kept[widget.doc] ??= _Kept();

  static SceneModel? _model(HouseDocument doc, String Function(Room) name) {
    try {
      return buildScene(doc, deriveHouse(doc), const SceneOptions(), name);
    } on Object catch (e) {
      // The house still opens from its name; only its picture is missing.
      debugPrint('no picture of ${doc.meta.name}: $e');
      return null;
    }
  }

  /// The painter of [model] as a card shows it.
  static ScenePainter _painter(HouseDocument doc, SceneModel model, Size size,
      SceneSettings settings, double ratio) {
    final pose = viewPose(model, 'iso', aspect: size.aspectRatio);
    return ScenePainter(
      model: model,
      camera: orbitCamera(pose.target, pose.yaw, pose.pitch, pose.distance),
      settings: settings,
      northAngleDeg: doc.footprint.northAngleDeg,
      walk: false,
      labels: true,
      gpu: SceneGpu.instance,
      pixelRatio: ratio,
    );
  }

  /// The model and, worked out with it, its edges: the longest part of
  /// drawing it the first time. Day or night, they are the same edges.
  static (SceneModel?, (String, List<SceneEdge>)?) _modelAndEdges(
      HouseDocument doc, String Function(Room) name) {
    final model = _model(doc, name);
    if (model == null) return (null, null);
    final painter = ScenePainter(
      model: model,
      camera: orbitCamera(model.center, 0, 0.5, 20),
      settings: const SceneSettings(),
      northAngleDeg: doc.footprint.northAngleDeg,
      walk: false,
      labels: true,
    );
    return (model, painter.workEdges(0));
  }

  /// Works [doc]'s house out, on its own isolate where there is one. The
  /// rooms are named here first: the names follow the app's language,
  /// which another isolate does not know.
  static Future<void> _work(HouseDocument doc, _Kept kept) async {
    final names = {
      for (final f in doc.floors)
        for (final r in f.rooms) r.id: roomLabel(r)
    };
    SceneModel? model;
    (String, List<SceneEdge>)? edges;
    try {
      (model, edges) = await _apart(doc, names);
    } on Object catch (e) {
      // An isolate refused (a platform without them): work it out here.
      debugPrint('house picture worked out in place: $e');
      model = _model(doc, (r) => names[r.id] ?? r.name);
    }
    kept
      ..model = model
      ..edges = edges
      ..ready = true;
  }

  /// Not async and apart from [_work], so the closure sent to the isolate
  /// holds only the document and the names, nothing of the screen's.
  static Future<(SceneModel?, (String, List<SceneEdge>)?)> _apart(
          HouseDocument doc, Map<String, String> names) =>
      Isolate.run(() => _modelAndEdges(doc, (r) => names[r.id] ?? r.name));

  /// Pictures are drawn one at a time, a frame apart: each is frames' worth
  /// of work, and the cards of every house asking at once (the theme just
  /// changed) held one frame up for all of them.
  static bool _drawing = false;
  static final _waiting = Queue<Completer<void>>();

  /// Waits for this picture's turn ([_drawing] is then true).
  static Future<void> _turn() async {
    if (!_drawing) {
      _drawing = true;
      return;
    }
    final mine = Completer<void>();
    _waiting.add(mine);
    await mine.future;
  }

  /// Hands the turn to the next picture waiting, if any.
  static void _done() {
    if (_waiting.isEmpty) {
      _drawing = false;
    } else {
      _waiting.removeFirst().complete();
    }
  }

  /// Draws the picture for [size], once the card has come to rest at it.
  Future<void> _take(SceneModel model, Size size, double ratio) async {
    final kept = _mine;
    final key = (size, widget.settings);
    if (kept.key == key) return;
    kept.key = key;
    // While its card changes size the last picture stretches; the new one
    // is taken once, at the size the card comes to rest at.
    await SchedulerBinding.instance.endOfFrame;
    await SchedulerBinding.instance.endOfFrame;
    // Nor while the cards are moving: drawing it takes frames' worth of
    // work, which mid-swipe is a visible stutter. The card coming in shows
    // its picture once the swipe has come to rest.
    if (mounted) await _still();
    await _turn();
    try {
      await SchedulerBinding.instance.endOfFrame;
      if (kept.key != key) return;
      if (!mounted) {
        // Left for the next card of this house to take.
        kept.key = null;
        return;
      }
      final painter = _painter(widget.doc, model, size, widget.settings, ratio);
      if (kept.edges case final edges?) painter.keepEdges(edges);
      // Shown at the screen's own pixels: drawing it finer first would cost
      // four times the GPU's work for nothing anyone could see on a card.
      final image = await painter.still(
        size,
        longSide: (size.longestSide * ratio).round(),
        sharpen: 1,
      );
      if (kept.key != key) return image.dispose();
      // The one before goes with its last listener.
      kept.image = image;
      if (mounted) setState(() {});
    } finally {
      _done();
    }
  }

  /// Completes once the list this card is in has stopped moving, or after
  /// two seconds whatever it does.
  Future<void> _still() async {
    final moving = Scrollable.maybeOf(context)?.position.isScrollingNotifier;
    if (moving == null || !moving.value) return;
    final done = Completer<void>();
    void check() {
      if (!moving.value && !done.isCompleted) done.complete();
    }

    moving.addListener(check);
    try {
      await done.future.timeout(const Duration(seconds: 2), onTimeout: () {});
    } finally {
      moving.removeListener(check);
    }
  }

  @override
  Widget build(BuildContext context) {
    final kept = _mine;
    if (!kept.ready) {
      if (HouseStill.apart) {
        final doc = widget.doc;
        kept.working ??= _work(doc, kept).then((_) {
          if (mounted && identical(widget.doc, doc)) setState(() {});
        });
        return const SizedBox.shrink();
      }
      kept
        ..model = _model(widget.doc, roomLabel)
        ..ready = true;
    }
    final model = kept.model;
    if (model == null) return widget.empty;
    final ratio = MediaQuery.devicePixelRatioOf(context);
    return LayoutBuilder(
      builder: (context, c) {
        final size = c.biggest;
        if (size.isEmpty) return const SizedBox.shrink();
        final image = kept.image;
        if (kept.key != (size, widget.settings) || image == null) {
          _take(model, size, ratio);
        }
        return image == null
            ? const SizedBox.shrink()
            : RawImage(image: image, fit: BoxFit.fill);
      },
    );
  }
}

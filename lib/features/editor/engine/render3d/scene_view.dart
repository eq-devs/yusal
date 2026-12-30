import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:yusal/features/editor/engine/core/axis/axis_resolver.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/render3d/scene_gpu.dart';
import 'package:yusal/features/editor/engine/render3d/scene_cost.dart';
import 'package:yusal/features/editor/engine/render3d/scene_model.dart';
import 'package:yusal/features/editor/engine/render3d/scene_marks.dart';
import 'package:yusal/features/editor/engine/render3d/scene_tags.dart';
import 'package:yusal/features/editor/engine/render3d/scene_callouts.dart';
import 'package:yusal/features/editor/engine/render3d/scene_camera.dart';
import 'package:yusal/features/editor/engine/render3d/scene_painter.dart';
import 'package:yusal/features/editor/engine/render3d/scene_settings.dart';

export 'package:yusal/features/editor/engine/render3d/scene_camera.dart';
export 'package:yusal/features/editor/engine/render3d/scene_painter.dart';
export 'package:yusal/features/editor/engine/render3d/scene_settings.dart';

/// A handle on a [SceneView] for taking a still picture of what it shows.
class SceneStill {
  Future<Uint8List?> Function(int longSide)? _take;

  /// The view as a PNG, [longSide] pixels along its longer side; null
  /// when no view is showing.
  Future<Uint8List?> png({int longSide = 2400}) async =>
      await _take?.call(longSide);
}

/// Orbit and walk-through views of the house.
class SceneView extends StatefulWidget {
  const SceneView(
      {super.key,
      required this.doc,
      required this.derived,
      required this.roomName,
      required this.settings,
      required this.walk,
      this.view = 'iso',
      this.viewToken = 0,
      this.walkStart,
      this.walkFloor = 0,
      this.onPick,
      this.selected,
      this.outsideLabel = 'outside',
      this.inWallLabel = 'wall',
      this.areaUnit = 'm²',
      this.adjusting = false,
      this.still,
      this.cost,
      this.tags = const [],
      this.tagStyle,
      this.tagObstacles = const [],
      this.tagCorner = Size.zero,
      this.tagLeast = 0,
      this.marks = const [],
      this.study,
      this.snug = false,
      this.sidePad = 0,
      this.overlay,
      this.homeButton});

  /// Sizes standing on the house, in the colours of [tagStyle].
  final List<SceneMark> marks;

  /// A place looked at closely; the camera goes there and comes back.
  final SceneStudy? study;

  /// The house fills the view, for a small one with nothing else in it.
  final bool snug;

  /// So much of either side of the view the house keeps clear of: what
  /// stands there is the page's, and the house can still be turned into it.
  final double sidePad;

  /// What the page draws over the house, told where things are in it.
  final Widget Function(BuildContext context, SceneShot shot)? overlay;

  /// The button that puts the view back, shown once a finger has turned it.
  final Widget Function(VoidCallback home)? homeButton;

  /// So many labels stand however small the house is in the view; the rest
  /// come as it is brought nearer.
  final int tagLeast;

  /// Labels to stand by parts of the house, dearest first, in the
  /// colours of [tagStyle]; the view's top right corner of [tagCorner]
  /// is kept free of them, for a button the page puts there.
  final List<SceneTag> tags;
  final SceneTagStyle? tagStyle;
  final Size tagCorner;
  final List<Rect> tagObstacles;

  /// The cost view's look: the house coloured by part, or taken apart.
  final CostLook? cost;

  /// Whether the page is moving a setting continuously, such as the
  /// section height; frames are drawn as while orbiting.
  final bool adjusting;

  /// Takes pictures of this view for whoever holds it.
  final SceneStill? still;
  final HouseDocument doc;
  final DerivedHouse derived;
  final String Function(Room) roomName;
  final SceneSettings settings;
  final bool walk;

  /// Camera preset (iso, front, back, side, top); a new token re-applies it.
  final String view;
  final int viewToken;

  /// Plan point (mm) and floor to stand at; a new token moves there.
  final ({
    int floorIndex,
    double x,
    double y,
    double yaw,
    int token
  })? walkStart;
  final int walkFloor;
  final ValueChanged<SourceRef?>? onPick;
  final SourceRef? selected;
  final String outsideLabel;
  final String inWallLabel;
  final String areaUnit;
  @override
  State<SceneView> createState() => SceneViewState();
}

/// Where the things of the house are in the frame just drawn.
class SceneShot {
  const SceneShot(
      this.size, this.pointOf, this.partBox, this.eye, this.studyOpen);
  final Size size;

  /// Where a place in the house, in metres, is in the view; null when it is
  /// behind the eye.
  final Offset? Function(Vec3 p) pointOf;

  /// The box a part of the house stands in now, taken apart or not; or the
  /// one [source] of it alone, with the way it looks out of the house.
  final ({Vec3 low, Vec3 high, Vec3? out})? Function(String part,
      {SourceRef? source}) partBox;
  final Vec3 eye;

  /// How far what a close-up adds has come out of the house, 0 to 1.
  final double studyOpen;
}

class SceneViewState extends State<SceneView> with TickerProviderStateMixin {
  late SceneModel model;

  /// The house as built, before the cost view colours it.
  late SceneModel baseModel;
  CostLook? costKey;
  Object? modelKey;
  double yaw = 0;
  double pitch = 0;
  double distance = 20;
  Vec3 target = const Vec3(0, 0, 0);
  double startDistance = 20;

  /// Size of the view at the last layout, for finger-exact pan and zoom.
  Size viewSize = const Size(400, 400);
  double startRotation = 0;

  /// Orbit speed (radians per second) left by a flick, decaying to rest.
  double spinYaw = 0;
  double spinPitch = 0;
  late final Ticker spin = createTicker(coast);

  /// Fingers or buttons down on the view.
  int touching = 0;

  /// A finger is on the view, it is still spinning, or the page around it
  /// is changing what it shows (the section slider): frames are drawn fast.
  bool get interacting =>
      touching > 0 || spin.isActive || motion.isActive || widget.adjusting;
  Duration spinLast = Duration.zero;

  // Walk state: world position, look angles.
  double wx = 0;
  double wz = 0;
  double wYaw = 0;
  double wPitch = 0;
  int floor = 0;
  Offset joy = Offset.zero;
  int? joyPointer;
  final keys = <LogicalKeyboardKey>{};
  late final Ticker ticker;
  Duration last = Duration.zero;
  ScenePainter? painter;
  final focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    ticker = createTicker(tick);
    // The canvas paints until the GPU renderer is ready, and for good on
    // a device that has none.
    if (SceneGpu.instance == null) {
      SceneGpu.prepare().then((_) {
        if (mounted && SceneGpu.instance != null) setState(() {});
      });
    }
    rebuild();
    applyView(widget.view);
    placeWalker();
    // A page that begins at a close-up opens it as it comes.
    if (widget.study != null) startMotion();
    if (widget.walk) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) focusNode.requestFocus();
      });
    }
  }

  @override
  void dispose() {
    ticker.dispose();
    spin.dispose();
    motion.dispose();
    focusNode.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant SceneView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final old = oldWidget;
    final study = widget.study;
    if (study?.id != old.study?.id) {
      // Nothing carries over to another place; what is left closes at once,
      // for the camera is on its way from it.
      studyOpen = 0;
      if (old.study == null) {
        beforeStudy = turned
            ? (
                pose: (
                  target: target,
                  distance: distance,
                  yaw: yaw,
                  pitch: pitch
                ),
                lift: old.cost?.lift
              )
            : null;
      }
      rebuild();
      recolour();
      final hand = study == null ? beforeStudy : null;
      if (study != null) {
        goHome();
      } else if (hand != null && hand.lift == widget.cost?.lift) {
        flyToPose(hand.pose);
        turned = true;
        framed = false;
        focusFramed = false;
      } else if (costKey?.focus != null) {
        lookAtFocus(costKey?.focus);
      } else {
        goHome();
      }
    } else {
      rebuild();
      if (!identical(study, old.study)) recolour();
    }
    if (widget.snug && old.viewToken == widget.viewToken) {
      // Seen from elsewhere, the house is gone round to, not jumped to.
      if (old.view != widget.view && framed) flyToPose(homePose());
    } else if (old.viewToken != widget.viewToken || old.view != widget.view) {
      applyView(widget.view);
    }
    if (old.walkStart?.token != widget.walkStart?.token ||
        old.walkFloor != widget.walkFloor) {
      placeWalker();
    }
    if (!widget.walk && ticker.isActive) ticker.stop();
  }

  void rebuild() {
    final key = (
      widget.doc,
      widget.settings.furniture,
      widget.settings.foundation,
      widget.settings.roof,
      widget.settings.site,
      widget.walk,
      widget.areaUnit,
      widget.outsideLabel
    );
    final cost = widget.walk ? null : widget.cost;
    if (key == modelKey && cost == costKey) return;
    final lookOnly = key == modelKey;
    final old = costKey;
    costKey = cost;
    if (!lookOnly) {
      modelKey = key;
      baseModel = buildScene(
          widget.doc,
          widget.derived,
          SceneOptions(
              roof: widget.settings.roof,
              furniture: widget.settings.furniture,
              foundation: widget.settings.foundation,
              site: widget.settings.site,
              walk: widget.walk),
          widget.roomName,
          areaUnit: widget.areaUnit);
    }
    // The house opens and closes over a moment; a view that starts taken
    // apart starts that way.
    if (cost == null || old == null || !mounted || widget.adjusting) {
      shownLift = cost?.lift ?? 0;
    }
    recolour();
    if (!mounted) return;
    final moves = cost != null && cost.lift != shownLift;
    // Taken apart and put together again, the house is seen from where it
    // was seen before. One that stands taken apart to begin with goes by
    // whether a finger has turned it, below.
    if (!widget.snug && moves && cost.lift > 0 && old?.focus == null) {
      beforeLift ??= (
        pose: (target: target, distance: distance, yaw: yaw, pitch: pitch),
        framed: framed
      );
    }
    settled =
        moves ? costScene(baseModel, widget.doc, widget.derived, cost) : model;
    if (moves) startMotion();
    // At a close-up the camera answers to that alone.
    if (widget.study != null) return;
    // Under the finger the house opens and is framed at once.
    if (widget.snug && widget.adjusting) {
      if (framed) applyView(widget.view);
      return;
    }
    if ((cost?.natural != true || cost!.ghosts) &&
        (cost?.focus != old?.focus || cost?.source != old?.source)) {
      lookAtFocus(cost?.focus);
      if (cost?.focus == null && cost?.lift == 0) beforeLift = null;
    } else if (moves && cost.lift == 0 && beforeLift != null) {
      flyToPose(beforeLift!.framed ? framePose() : beforeLift!.pose);
      framed = beforeLift!.framed;
      beforeLift = null;
    } else if (moves && framed) {
      // The house grows as it opens: an untouched view keeps all of it.
      flyToPose(framePose());
    } else if (!lookOnly && framed && !widget.walk) {
      // A house that grew or shrank (a floor added, walls moved) is framed
      // again while the view is still the untouched preset.
      widget.snug ? flyToPose(framePose()) : applyView(widget.view);
    } else if (widget.snug && old != null && old != cost && framed) {
      flyToPose(framePose());
    }
    // Turned by hand, it is still seen from that side: from where it was
    // before when it goes back, from farther off when it has outgrown the
    // view.
    if (widget.snug && moves && !framed && !focusFramed) {
      final now = (target: target, distance: distance, yaw: yaw, pitch: pitch);
      if (old != null) handPoses[old.lift] = now;
      final whole = frameFrom(yaw, pitch);
      final pose =
          handPoses[cost.lift] ?? (whole.distance > distance ? whole : null);
      if (pose != null) flyToPose(pose);
    }
  }

  /// Where a view turned by hand stood, by how far the house was apart.
  final handPoses =
      <double, ({Vec3 target, double distance, double yaw, double pitch})>{};

  /// Where a finger had turned the house to before a close-up, and how far
  /// apart it stood: the way back leads there.
  ({
    ({Vec3 target, double distance, double yaw, double pitch}) pose,
    double? lift
  })? beforeStudy;

  /// Where the house was looked at from before it was taken apart.
  ({
    ({Vec3 target, double distance, double yaw, double pitch}) pose,
    bool framed
  })? beforeLift;

  /// The house as it will stand once it has opened or closed: what the
  /// camera goes to, so it arrives with the house and not a step after.
  late SceneModel settled;

  double get aspect => viewSize.isEmpty
      ? 1.5
      : math.max(40, viewSize.width - 2 * widget.sidePad) / viewSize.height;

  /// The corners of what is looked at: what is only a faint shell round it
  /// does not count.
  SceneModel? _cornersOf;
  List<Vec3> _corners = const [];
  List<Vec3> get corners {
    if (identical(_cornersOf, settled)) return _corners;
    final seen = <(double, double, double), Vec3>{};
    void add(Iterable<Face3> faces) {
      for (final f in faces) {
        for (final p in f.points) {
          seen[(p.x, p.y, p.z)] = p;
        }
      }
    }

    add(settled.faces.where((f) => f.ghost || f.alpha >= 0.3));
    if (seen.isEmpty) add(settled.faces);
    _cornersOf = settled;
    return _corners = seen.values.toList();
  }

  /// Where the untouched view stands to have the whole house in it.
  ({Vec3 target, double distance, double yaw, double pitch}) framePose() {
    final p = viewPose(settled, widget.view, aspect: aspect);
    return widget.snug ? frameFrom(p.yaw, p.pitch) : p;
  }

  /// The whole house, filling the view, from the side of [yaw] and [pitch].
  ({Vec3 target, double distance, double yaw, double pitch}) frameFrom(
      double yaw, double pitch) {
    final fit = snugFit(corners, yaw, pitch, aspect: aspect);
    return (target: fit.target, distance: fit.distance, yaw: yaw, pitch: pitch);
  }

  /// How far the house is taken apart right now, on its way to the look
  /// asked for.
  double shownLift = 0;

  void recolour() {
    final cost = costKey;
    model = cost == null
        ? baseModel
        : costScene(
            baseModel, widget.doc, widget.derived, cost.withLift(shownLift));
    final extra = widget.study?.faces?.call(studyShown) ?? const <Face3>[];
    if (extra.isEmpty) return;
    final m = model;
    model = SceneModel([...m.faces, ...extra], m.lines, m.labels, m.colliders,
        m.elevations, m.width, m.depth, m.height, m.groundLevel, m.frontZ)
      ..portals.addAll(m.portals)
      ..sections.addAll(m.sections);
  }

  /// How far what a close-up adds has come out of the house, 0 to 1.
  double studyOpen = 0;
  double get studyShown => Curves.easeInOutCubic.transform(studyOpen);

  /// A finger has turned the view away from where the page put it.
  bool turned = false;

  /// Where the page wants the camera: at the close-up, or at the house.
  ({Vec3 target, double distance, double yaw, double pitch}) homePose() {
    final s = widget.study;
    if (s == null) return framePose();
    final fit = snugFit([
      for (final x in [s.low.x, s.high.x])
        for (final y in [s.low.y, s.high.y])
          for (final z in [s.low.z, s.high.z]) Vec3(x, y, z)
    ], s.yaw, s.pitch, aspect: aspect);
    return (
      target: fit.target,
      distance: fit.distance,
      yaw: s.yaw,
      pitch: s.pitch
    );
  }

  void goHome() {
    handPoses.clear();
    turned = false;
    framed = true;
    focusFramed = false;
    flyToPose(homePose());
  }

  /// The view is the finger's from here on.
  void takeOver() {
    handPoses.clear();
    framed = false;
    focusFramed = false;
    flyAt = 1;
    turned = true;
  }

  /// The camera's way from one pose to another, and how far along it is.
  ({Vec3 target, double distance, double yaw, double pitch})? flyFrom;
  ({Vec3 target, double distance, double yaw, double pitch})? flyTo;
  double flyAt = 1;

  /// How long the way takes: a long one, round the house or from the whole
  /// of it to one wall, is given longer, so that nothing rushes past.
  double flyTime = 0.42;

  /// The camera was turned to a part by [lookAtFocus], not by hand.
  bool focusFramed = false;
  late final Ticker motion = createTicker(animate);
  Duration motionLast = Duration.zero;

  void startMotion() {
    if (motion.isActive) return;
    motionLast = Duration.zero;
    motion.start();
  }

  void flyToPose(
      ({Vec3 target, double distance, double yaw, double pitch}) pose) {
    if (spin.isActive) stopSpin();
    flyFrom = (target: target, distance: distance, yaw: yaw, pitch: pitch);
    // The short way round.
    var dy = (pose.yaw - yaw) % (2 * math.pi);
    if (dy > math.pi) dy -= 2 * math.pi;
    flyTo = (
      target: pose.target,
      distance: pose.distance,
      yaw: yaw + dy,
      pitch: pose.pitch
    );
    flyAt = 0;
    flyTime = (0.42 +
            0.1 * dy.abs() +
            0.2 * math.log(pose.distance / math.max(distance, 0.1)).abs())
        .clamp(0.42, 0.8);
    startMotion();
  }

  /// Turns the camera to [part], or back to the whole house.
  void lookAtFocus(String? part) {
    final house = framePose();
    final box = part == null
        ? null
        : partBounds(baseModel, widget.doc, widget.derived, part,
            source: costKey?.source, look: costKey ?? const CostLook());
    if (box == null) {
      if (part == null && (focusFramed || framed)) {
        focusFramed = false;
        framed = true;
        flyToPose(house);
      }
      return;
    }
    final (:low, :high, floor: _) = box;
    final (lo, hi) = (low, high);
    final (hlo, hhi) = settled.bounds;
    // A part as big as the house (the outside walls) is shown by showing
    // the house.
    if ((hi - lo).length > 0.8 * (hhi - hlo).length) {
      if (focusFramed) {
        focusFramed = false;
        framed = true;
        flyToPose(house);
      }
      return;
    }
    // From where the camera is, a little from above for what lies flat.
    final flat = (hi.y - lo.y) < 0.35 * math.max(hi.x - lo.x, hi.z - lo.z);
    final p = flat ? math.max(pitch, 0.6) : pitch.clamp(0.2, 1.1);
    final fit = fitDistance(lo, hi, yaw, p, aspect: aspect) * 1.35;
    framed = false;
    focusFramed = true;
    flyToPose((
      target: Vec3((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, (lo.z + hi.z) / 2),
      distance: math.min(fit, house.distance),
      yaw: yaw,
      pitch: p
    ));
  }

  void animate(Duration now) {
    // Where motion is not wanted everything is where it goes at once.
    final dt = MediaQuery.maybeDisableAnimationsOf(context) ?? false
        ? 10.0
        : motionLast == Duration.zero
            ? 1 / 60
            : math.min(0.05, (now - motionLast).inMicroseconds / 1e6);
    motionLast = now;
    final want = costKey?.lift ?? 0;
    var busy = false;
    setState(() {
      if (shownLift != want) {
        final step = dt / 0.45;
        shownLift = shownLift < want
            ? math.min(want, shownLift + step)
            : math.max(want, shownLift - step);
        recolour();
        busy = shownLift != want;
      }
      if (widget.study != null && studyOpen < 1) {
        studyOpen = math.min(1, studyOpen + dt / 0.6);
        if (widget.study?.faces != null) recolour();
        busy = busy || studyOpen < 1;
      }
      final from = flyFrom;
      final to = flyTo;
      if (flyAt < 1 && from != null && to != null) {
        flyAt = math.min(1, flyAt + dt / flyTime);
        final t = Curves.easeInOutSine.transform(flyAt);
        target = from.target + (to.target - from.target) * t;
        // By the same part each step: things grow at an even pace.
        distance =
            from.distance * math.pow(to.distance / from.distance, t).toDouble();
        yaw = from.yaw + (to.yaw - from.yaw) * t;
        pitch = from.pitch + (to.pitch - from.pitch) * t;
        busy = busy || flyAt < 1;
      }
    });
    if (!busy) motion.stop();
  }

  /// Closest the orbit camera may come to its target along the current
  /// direction: the eye stays outside the house (above the cut when the
  /// house is cut open), so zooming or panning never puts it inside a
  /// wall, where the exterior view shows only wall faces from up close.
  double get minDistance {
    if (widget.study != null ||
        // On its way back out from a close-up.
        flyAt < 1 && flyFrom != null && turned == false && framed ||
        costKey?.source != null ||
        costKey?.render == CostRender.xray) {
      return 0.8;
    }
    var (lo, hi) = model.bounds;
    final s = widget.settings;
    if (s.cut) hi = Vec3(hi.x, math.min(hi.y, s.cutHeight), hi.z);
    const margin = 1.5;
    lo = lo - const Vec3(margin, margin, margin);
    hi = hi + const Vec3(margin, margin, margin);
    final d = Vec3(math.cos(pitch) * math.sin(yaw), math.sin(pitch),
        math.cos(pitch) * math.cos(yaw));
    // Where the ray from the target toward the eye leaves the box.
    var tNear = -double.infinity;
    var tFar = double.infinity;
    for (final (o, v, a, b) in [
      (target.x, d.x, lo.x, hi.x),
      (target.y, d.y, lo.y, hi.y),
      (target.z, d.z, lo.z, hi.z),
    ]) {
      if (v.abs() < 1e-9) {
        if (o < a || o > b) return 3;
        continue;
      }
      var t0 = (a - o) / v;
      var t1 = (b - o) / v;
      if (t0 > t1) (t0, t1) = (t1, t0);
      tNear = math.max(tNear, t0);
      tFar = math.min(tFar, t1);
    }
    if (tFar < math.max(tNear, 0)) return 3;
    return math.max(3, tFar);
  }

  /// The camera still shows a preset view as framed, untouched: when the
  /// view changes size (rotating the phone, opening a panel) it is framed
  /// again for the new shape.
  bool framed = false;

  void applyView(String view) {
    framed = true;
    turned = false;
    if (spin.isActive) stopSpin();
    final pose =
        widget.snug ? framePose() : viewPose(model, view, aspect: aspect);
    target = pose.target;
    distance = pose.distance;
    yaw = pose.yaw;
    pitch = pose.pitch;
  }

  void placeWalker() {
    final start = widget.walkStart;
    if (start != null) {
      floor = start.floorIndex.clamp(0, model.elevations.length - 1);
      wx = start.x / 1000;
      wz = model.depth - start.y / 1000;
      wYaw = start.yaw;
      wPitch = 0;
      return;
    }
    floor = widget.walkFloor.clamp(0, model.elevations.length - 1);
    // Outside the front, far enough back to see the whole front (at 4 m
    // the wall filled the view and gave no sense of where one stood).
    final back = math.max(8.0, model.width * 0.75);
    wx = model.width / 2;
    wz = model.frontZ > 0 ? model.depth + back : -back;
    wYaw = model.frontZ > 0 ? 0 : math.pi;
    wPitch = 0;
  }

  /// Stand at a plan point (mm) facing [yaw].
  @visibleForTesting
  void standAt(double x, double y, double yawValue, int floorIndex) =>
      setState(() {
        floor = floorIndex;
        wx = x / 1000;
        wz = model.depth - y / 1000;
        wYaw = yawValue;
        wPitch = 0;
      });

  bool blocked(double x, double z) {
    const r = 0.22;
    for (final c in model.colliders) {
      if (c.floorIndex != floor) continue;
      final cx = x.clamp(c.x0, c.x1);
      final cz = z.clamp(c.z0, c.z1);
      if ((x - cx) * (x - cx) + (z - cz) * (z - cz) < r * r) return true;
    }
    return false;
  }

  /// Run the movement loop while a key or the joystick is held.
  void move() {
    if (!widget.walk || ticker.isActive) return;
    last = Duration.zero;
    ticker.start();
  }

  void tick(Duration now) {
    final dt = math.min(0.05, (now - last).inMicroseconds / 1e6);
    last = now;
    var forward = -joy.dy;
    var strafe = joy.dx;
    bool k(LogicalKeyboardKey key) => keys.contains(key);
    if (k(LogicalKeyboardKey.keyW) || k(LogicalKeyboardKey.arrowUp)) {
      forward += 1;
    }
    if (k(LogicalKeyboardKey.keyS) || k(LogicalKeyboardKey.arrowDown)) {
      forward -= 1;
    }
    if (k(LogicalKeyboardKey.keyA)) strafe -= 1;
    if (k(LogicalKeyboardKey.keyD)) strafe += 1;
    var turn = 0.0;
    if (k(LogicalKeyboardKey.arrowLeft)) turn += 1.8 * dt;
    if (k(LogicalKeyboardKey.arrowRight)) turn -= 1.8 * dt;
    if (forward == 0 && strafe == 0 && turn == 0) {
      // Idle: stop asking for frames until the next input.
      if (joyPointer == null && keys.isEmpty) ticker.stop();
      return;
    }
    final sp = 1.7 * dt;
    final sy = math.sin(wYaw);
    final cy = math.cos(wYaw);
    final dx = (-sy * forward + cy * strafe) * sp;
    final dz = (-cy * forward - sy * strafe) * sp;
    setState(() {
      wYaw += turn;
      if (!blocked(wx + dx, wz)) wx += dx;
      if (!blocked(wx, wz + dz)) wz += dz;
    });
  }

  /// Pixels to world metres at the orbit target's depth.
  double get metresPerPixel {
    final focal = viewSize.height / 2 / math.tan(42 * math.pi / 180 / 2);
    return distance / focal;
  }

  /// Move the target so the content under the fingers follows them
  /// exactly, as in map and CAD viewers.
  void panBy(Offset delta) {
    final cam = orbitCamera(target, yaw, pitch, distance);
    final k = metresPerPixel;
    target = target - cam.right * (delta.dx * k) + cam.up * (delta.dy * k);
  }

  /// Zoom to [next] keeping the point under [focal] (view-local) still.
  void zoomAt(Offset focal, double wanted) {
    final double next = wanted.clamp(math.min(minDistance, 90.0), 90.0);
    final cam = orbitCamera(target, yaw, pitch, distance);
    final f = viewSize.height / 2 / math.tan(cam.fov / 2);
    final dx = focal.dx - viewSize.width / 2;
    final dy = focal.dy - viewSize.height / 2;
    target = target + (cam.right * dx - cam.up * dy) * ((distance - next) / f);
    distance = next;
  }

  void stopSpin() {
    spinYaw = 0;
    spinPitch = 0;
    if (spin.isActive) {
      spin.stop();
      // Back to full quality once the coasting ends.
      if (mounted && touching == 0) setState(() {});
    }
  }

  void release() {
    touching = math.max(0, touching - 1);
    // Redraw in full now; a flick that starts coasting right after redraws
    // plainly again from its own frames.
    if (mounted && !interacting) setState(() {});
  }

  /// Let a flick keep turning the house for a moment (inertia).
  void coast(Duration now) {
    final dt = spinLast == Duration.zero
        ? 1 / 60
        : math.min(0.05, (now - spinLast).inMicroseconds / 1e6);
    spinLast = now;
    final decay = math.exp(-5 * dt);
    spinYaw *= decay;
    spinPitch *= decay;
    if (spinYaw.abs() < 0.02 && spinPitch.abs() < 0.02) {
      stopSpin();
      return;
    }
    setState(() {
      yaw += spinYaw * dt;
      pitch = (pitch + spinPitch * dt)
          .clamp(5 * math.pi / 180, 89.5 * math.pi / 180);
    });
  }

  Camera get camera {
    if (widget.walk) {
      final eyeY =
          (floor < model.elevations.length ? model.elevations[floor] : 0) + 1.6;
      final f = Vec3(-math.sin(wYaw) * math.cos(wPitch), math.sin(wPitch),
          -math.cos(wYaw) * math.cos(wPitch));
      return Camera(Vec3(wx, eyeY, wz), f, 72 * math.pi / 180);
    }
    return orbitCamera(target, yaw, pitch, distance);
  }

  bool get walkerOutside =>
      wx <= 0 || wx >= model.width || wz <= 0 || wz >= model.depth;

  /// Room name (or outside / in a wall) under the walker.
  String get whereAmI {
    final px = wx * 1000;
    final py = (model.depth - wz) * 1000;
    if (px < 0 || py < 0 || wx > model.width || wz > model.depth || wz < 0) {
      return widget.outsideLabel;
    }
    final g = widget.derived.floors[floor].base;
    final i = g.axes.v.indexWhere((a) => a.pos > px) - 1;
    final j = g.axes.h.indexWhere((a) => a.pos > py) - 1;
    final id = g.owners[Cell(i, j)];
    final room =
        widget.doc.floors[floor].rooms.where((r) => r.id == id).firstOrNull;
    return room == null ? widget.inWallLabel : widget.roomName(room);
  }

  void turnStart(ScaleStartDetails _) {
    stopSpin();
    startDistance = distance;
    startRotation = 0;
  }

  void turn(ScaleUpdateDetails d) => setState(() {
        if (widget.walk) {
          wYaw -= d.focalPointDelta.dx * 0.006;
          wPitch = (wPitch - d.focalPointDelta.dy * 0.005).clamp(-1.2, 1.2);
          return;
        }
        takeOver();
        if (d.pointerCount == 1) {
          yaw -= d.focalPointDelta.dx * 0.008;
          pitch = (pitch + d.focalPointDelta.dy * 0.006)
              .clamp(5 * math.pi / 180, 89.5 * math.pi / 180);
        } else {
          // Two fingers: pan with the fingers, pinch about the
          // point between them, twist to turn the house.
          panBy(d.focalPointDelta);
          zoomAt(d.localFocalPoint, startDistance / d.scale);
          yaw += d.rotation - startRotation;
          startRotation = d.rotation;
        }
      });

  void turnEnd(ScaleEndDetails d) {
    if (widget.walk || d.pointerCount > 0) return;
    final v = d.velocity.pixelsPerSecond;
    if (v.distance < 250) return;
    spinYaw = -v.dx * 0.008;
    spinPitch = v.dy * 0.006;
    spinLast = Duration.zero;
    if (!spin.isActive) spin.start();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.walk) distance = distance.clamp(minDistance, 90.0);
    painter = ScenePainter(
        model: model,
        camera: camera,
        settings: widget.settings.copyWith(
            // Walking through the house and looking under it are shown
            // in colour, whatever the style of the outside view.
            style: widget.walk ||
                    (widget.settings.foundation && widget.cost == null)
                ? SceneStyle.plain
                : null,
            // Inside, the floors above are hidden (the ceiling closes
            // the view); from outside the whole house shows.
            maxFloor: widget.walk
                ? (walkerOutside ? 999 : floor)
                : widget.settings.maxFloor),
        northAngleDeg: widget.doc.footprint.northAngleDeg,
        walk: widget.walk,
        labels: true,
        selected: widget.selected,
        fast:
            !widget.walk && (interacting || shownLift != (costKey?.lift ?? 0)),
        gpu: SceneGpu.instance,
        pixelRatio: MediaQuery.devicePixelRatioOf(context));
    widget.still?._take = (longSide) async {
      final size = context.size;
      if (!mounted || size == null || size.isEmpty) return null;
      final shown = painter;
      if (shown == null) return null;
      final image = await shown.still(size, longSide: longSide);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      return data?.buffer.asUint8List();
    };
    final view = Listener(
        // Keys (W A S D, arrows) go to the view the user last touched.
        onPointerDown: (_) {
          touching++;
          stopSpin();
          if (widget.walk && !focusNode.hasFocus) focusNode.requestFocus();
        },
        onPointerUp: (_) => release(),
        onPointerCancel: (_) => release(),
        onPointerSignal: (e) {
          if (e is PointerScrollEvent && !widget.walk) {
            takeOver();
            stopSpin();
            setState(() => zoomAt(e.localPosition,
                distance * (e.scrollDelta.dy > 0 ? 1.12 : 1 / 1.12)));
          }
        },
        child: GestureDetector(
            onTapUp: (d) => widget.onPick?.call(painter?.pick(d.localPosition)),
            onScaleStart: turnStart,
            onScaleUpdate: turn,
            onScaleEnd: turnEnd,
            // What the page draws over the house is under the same finger: a
            // drag that sets down on a price turns the house.
            child: Stack(fit: StackFit.expand, children: [
              LayoutBuilder(builder: (context, c) {
                if (c.biggest != viewSize) {
                  viewSize = c.biggest;
                  if (framed && !widget.walk && widget.study != null) {
                    final p = homePose();
                    if (flyAt < 1) {
                      flyTo = p;
                    } else {
                      target = p.target;
                      distance = p.distance;
                    }
                    painter = painter!.withCamera(camera);
                  } else if (framed && !widget.walk) {
                    // On its way there already: it goes to where the house
                    // fits now, from where it is.
                    if (flyAt < 1) {
                      flyTo = framePose();
                    } else {
                      applyView(widget.view);
                    }
                    painter = painter!.withCamera(camera);
                  }
                }
                return RepaintBoundary(
                    child: CustomPaint(painter: painter, size: Size.infinite));
              }),
              if (widget.overlay case final overlay? when !widget.walk)
                LayoutBuilder(
                    builder: (context, c) =>
                        overlay(context, shotOf(c.biggest))),
            ])));
    return KeyboardListener(
        focusNode: focusNode,
        autofocus: widget.walk,
        onKeyEvent: (e) {
          if (e is KeyDownEvent) {
            keys.add(e.logicalKey);
            move();
          }
          if (e is KeyUpEvent) keys.remove(e.logicalKey);
        },
        child: Stack(children: [
          Positioned.fill(child: view),
          // Laid out after the view, so the labels stand by the house as
          // this frame draws it, in the room it has now.
          if (!widget.walk && widget.tags.isNotEmpty)
            Positioned.fill(
                child: LayoutBuilder(
                    builder: (context, c) =>
                        Stack(children: tagWidgets(context, c.biggest)))),
          if (!widget.walk &&
              (widget.marks.isNotEmpty || widget.study?.strokes != null))
            Positioned.fill(
                child: LayoutBuilder(
                    builder: (context, c) =>
                        Stack(children: markWidgets(context, c.biggest)))),
          if (!widget.walk && turned && widget.homeButton != null)
            PositionedDirectional(
                start: 12 + widget.sidePad,
                bottom: 10,
                child: widget.homeButton!(() => setState(goHome))),
          if (widget.walk) ...[
            // Where the walker stands, in the top left.
            Positioned(
                left: 10,
                top: 10,
                child: IgnorePointer(
                    child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 9, vertical: 5),
                        decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.85),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: const Color(0xffC8D0D2))),
                        child: Text(whereAmI,
                            style: const TextStyle(
                                fontFamily: 'JetBrainsMono',
                                fontSize: 12,
                                color: Color(0xff1C2326)))))),
            Positioned(left: 18, bottom: 18, child: joystick()),
          ],
        ]));
  }

  /// Whether the labels are there: they come when the house is near
  /// enough and go when it is small again.
  bool tagsShown = false;
  SceneModel? tagModel;
  final tagBounds = <String, PartBox?>{};
  final tagSizes = <String, Size>{};

  /// How many labels stand in a view at once: more hide the house, and
  /// a low view has room for fewer.
  /// None in a view so low that they would stand on the house itself:
  /// then the sheet under it is what is being read.
  static int tagLimit(Size view) => view.height < 190
      ? 0
      : view.height < 260
          ? 2
          : view.height < 360
              ? 3
              : 4;

  PartBox? tagBoundsOf(String part, [SourceRef? source]) {
    if (!identical(tagModel, baseModel)) {
      tagModel = baseModel;
      tagBounds.clear();
    }
    return tagBounds.putIfAbsent(
        source == null ? part : '$part ${source.hashCode}',
        () => partBounds(baseModel, widget.doc, widget.derived, part,
            source: source));
  }

  SceneShot shotOf(Size size) {
    final cam = camera;
    final focal = size.height / 2 / math.tan(cam.fov / 2);
    final shown = painter!;
    final look = (costKey ?? const CostLook()).withLift(shownLift);
    return SceneShot(size, (p) => shown.project(cam.toCamera(p), size, focal),
        (part, {source}) {
      final box = tagBoundsOf(part, source);
      if (box == null) return null;
      final out =
          source == null ? null : houseOut(widget.doc, widget.derived)[source];
      final by =
          liftOf(look, part, box.floor, baseModel.elevations.length, out);
      return (low: box.low + by, high: box.high + by, out: out);
    }, cam.eye, studyShown);
  }

  /// The point of a part its label is tied to: the top of what is on
  /// top, and for the rest the middle of the side nearest the eye.
  Vec3 tagAnchor(String part, Vec3 lo, Vec3 hi, Vec3 eye) {
    final cx = (lo.x + hi.x) / 2;
    final cz = (lo.z + hi.z) / 2;
    final lift = liftOf((costKey ?? const CostLook()).withLift(shownLift), part,
        0, baseModel.elevations.length, null);
    if (part == 'roof' || part == 'attic' || part == 'chimney') {
      return Vec3(cx, hi.y, cz) + lift;
    }
    final y = part == 'foundation' ? hi.y : (lo.y + hi.y) / 2;
    var best = Vec3(cx, y, lo.z);
    for (final p in [Vec3(cx, y, hi.z), Vec3(lo.x, y, cz), Vec3(hi.x, y, cz)]) {
      if ((p - eye).length < (best - eye).length) best = p;
    }
    return best + lift;
  }

  List<Widget> tagWidgets(BuildContext context, Size size) {
    final style = widget.tagStyle;
    final shown = painter;
    if (style == null ||
        shown == null ||
        widget.tags.isEmpty ||
        size.isEmpty ||
        tagLimit(size) == 0) {
      return const [];
    }
    final cam = camera;
    final focal = size.height / 2 / math.tan(cam.fov / 2);
    final (lo, hi) = baseModel.bounds;
    final radius =
        math.max(hi.x - lo.x, math.max(hi.y - lo.y, hi.z - lo.z)) / 2;
    final coverage = radius * focal / distance / size.shortestSide;
    tagsShown = widget.tagLeast > 0 || tagsFit(coverage, tagsShown);
    final limit = widget.tagLeast > 0
        ? (coverage < 0.9 ? widget.tagLeast : widget.tags.length)
        : coverage < 0.38
            ? 1
            : coverage < 0.55
                ? math.min(2, tagLimit(size))
                : tagLimit(size);
    if (!tagsShown) return const [];
    final detailed = coverage >= 0.7;
    final base = DefaultTextStyle.of(context).style;
    final titleStyle = base.copyWith(
        fontSize: 11, height: 1.2, color: style.muted, letterSpacing: 0);
    final amountStyle = base.copyWith(
        fontSize: 13,
        height: 1.2,
        color: style.ink,
        fontWeight: FontWeight.w700,
        letterSpacing: 0,
        fontFeatures: const [FontFeature.tabularFigures()]);
    final scaler = MediaQuery.textScalerOf(context);
    Size measure(SceneTag t) =>
        tagSizes.putIfAbsent('${t.label(detailed)}\n${t.amount}\n$scaler', () {
          Size of(String text, TextStyle s) {
            final p = TextPainter(
                text: TextSpan(text: text, style: s),
                textDirection: TextDirection.ltr,
                textScaler: scaler,
                maxLines: 1)
              ..layout();
            final size = p.size;
            p.dispose();
            return size;
          }

          final a = of(t.label(detailed), titleStyle);
          final b = of(t.amount, amountStyle);
          return Size(math.max(a.width, b.width).ceilToDouble() + 32,
              (a.height + b.height).ceilToDouble() + 10);
        });
    if (tagSizes.length > 64) tagSizes.clear();
    final tags = <SceneTag>[];
    final anchors = <Offset>[];
    for (final t in widget.tags) {
      if (tags.length == limit) break;
      final b = tagBoundsOf(t.part);
      if (b == null) continue;
      final at = shown.project(
          cam.toCamera(tagAnchor(t.part, b.low, b.high, cam.eye)), size, focal);
      if (at == null || !(Offset.zero & size).contains(at)) continue;
      tags.add(t);
      anchors.add(at);
    }
    final corner = widget.tagCorner;
    final boxes = placeTags(anchors, [for (final t in tags) measure(t)], size,
        avoid: [
          ...widget.tagObstacles,
          if (!corner.isEmpty)
            Rect.fromLTWH(
                size.width - corner.width, 0, corner.width, corner.height)
        ]);
    final leaders = <(Offset, Offset, Color)>[];
    final out = <Widget>[];
    for (var i = 0; i < tags.length; i++) {
      final box = boxes[i];
      if (box == null) continue;
      final t = tags[i];
      final a = anchors[i];
      leaders.add((
        a,
        Offset(
            a.dx.clamp(box.left, box.right), a.dy.clamp(box.top, box.bottom)),
        t.color
      ));
      out.add(Positioned.fromRect(
          rect: box,
          child: Semantics(
              button: true,
              label: '${t.label(detailed)} ${t.amount}',
              excludeSemantics: true,
              child: GestureDetector(
                  key: ValueKey('scene-tag-${t.part}'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () => widget.onPick?.call(PartSource(t.part)),
                  child: DecoratedBox(
                      decoration: BoxDecoration(
                          color: style.panel.withValues(alpha: 0.94),
                          border: Border.all(color: style.line),
                          borderRadius: BorderRadius.circular(9)),
                      child: Padding(
                          padding: const EdgeInsets.fromLTRB(8, 5, 8, 5),
                          child: Row(children: [
                            // Only a colour the part has on the house.
                            if (t.color != style.muted)
                              Container(
                                  width: 8,
                                  height: 8,
                                  decoration: BoxDecoration(
                                      color: t.color,
                                      borderRadius: BorderRadius.circular(2))),
                            if (t.color != style.muted)
                              const SizedBox(width: 6),
                            Expanded(
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                  Text(t.label(detailed),
                                      maxLines: 1,
                                      softWrap: false,
                                      overflow: TextOverflow.clip,
                                      style: titleStyle),
                                  Text(t.amount,
                                      maxLines: 1,
                                      softWrap: false,
                                      overflow: TextOverflow.clip,
                                      style: amountStyle),
                                ])),
                          ])))))));
    }
    return [
      Positioned.fill(
          child: IgnorePointer(
              child: CustomPaint(
                  painter: TagLeaderPainter(leaders, style.panel)))),
      ...out,
    ];
  }

  /// The sizes and the lines of a close-up, where this frame has them. They
  /// are only read, and let the finger through to the house.
  List<Widget> markWidgets(BuildContext context, Size size) {
    final style = widget.tagStyle;
    final shown = painter;
    if (style == null || shown == null || size.isEmpty) return const [];
    final cam = camera;
    final focal = size.height / 2 / math.tan(cam.fov / 2);
    Offset? project(Vec3 p) => shown.project(cam.toCamera(p), size, focal);
    final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.5);
    final words = DefaultTextStyle.of(context).style.copyWith(
        fontSize: 13,
        height: 1.2,
        letterSpacing: 0,
        color: style.ink,
        fontWeight: FontWeight.w600,
        fontFeatures: const [FontFeature.tabularFigures()]);
    final marks = <SceneMark>[];
    final anchors = <Offset>[];
    final sizes = <Size>[];
    for (final m in widget.marks) {
      final p = project(m.at);
      if (p == null || !(Offset.zero & size).contains(p)) continue;
      final text = tagSizes.putIfAbsent('mark ${m.text} $scaler', () {
        final p = TextPainter(
            text: TextSpan(text: m.text, style: words),
            textDirection: TextDirection.ltr,
            textScaler: scaler,
            maxLines: 1)
          ..layout();
        final s = p.size;
        p.dispose();
        return s;
      });
      marks.add(m);
      anchors.add(p);
      sizes.add(Size(
          (text.width + 16).ceilToDouble(), math.max(26.0, text.height + 8)));
    }
    final boxes = placeMarks(anchors, sizes, size);
    return [
      if (widget.study?.strokes?.call(studyShown) case final strokes?)
        Positioned.fill(
            child: IgnorePointer(
                child: CustomPaint(
                    painter: StudyStrokePainter([
          for (final s in strokes)
            if ((project(s.a), project(s.b)) case (final a?, final b?))
              (s.kind, a, b)
        ], style.ink)))),
      for (final (i, m) in marks.indexed)
        if (boxes[i] case final box?)
          Positioned.fromRect(
              key: ValueKey('scene-mark-${m.id}'),
              rect: box,
              child: IgnorePointer(
                  child: DecoratedBox(
                      decoration: BoxDecoration(
                          color: style.panel.withValues(alpha: 0.94),
                          borderRadius: BorderRadius.circular(6)),
                      child: Center(
                          child: Text(m.text,
                              maxLines: 1,
                              softWrap: false,
                              textScaler: scaler,
                              style: words))))),
    ];
  }

  Widget joystick() {
    const size = 116.0;
    const reach = 44.0;
    void set(Offset local) {
      var d = local - const Offset(size / 2, size / 2);
      if (d.distance > reach) d = d / d.distance * reach;
      setState(() => joy = d / reach);
    }

    return Listener(
        onPointerDown: (e) {
          joyPointer = e.pointer;
          set(e.localPosition);
          move();
        },
        onPointerMove: (e) {
          if (e.pointer == joyPointer) set(e.localPosition);
        },
        onPointerUp: (e) {
          if (e.pointer != joyPointer) return;
          joyPointer = null;
          setState(() => joy = Offset.zero);
        },
        onPointerCancel: (e) {
          joyPointer = null;
          setState(() => joy = Offset.zero);
        },
        child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.5),
                border: Border.all(color: const Color(0xffC8D0D2))),
            child: Center(
                child: Transform.translate(
                    offset: joy * reach,
                    child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: const Color(0xffC2771A)
                                .withValues(alpha: 0.9)))))));
  }
}

import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/cost/stage_hero.dart';
import 'package:yusal/features/editor/cost/stage_kit.dart';
import 'package:yusal/features/editor/editor_parts.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_choices.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_quote.dart';
import 'package:yusal/features/editor/engine/core/analysis/house_analysis.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/render3d/scene_cost.dart';
import 'package:yusal/features/editor/engine/render3d/scene_layers.dart';
import 'package:yusal/features/editor/engine/render3d/scene_marks.dart';
import 'package:yusal/features/editor/engine/render3d/scene_model.dart';
import 'package:yusal/features/editor/engine/render3d/scene_spread.dart';
import 'package:yusal/features/editor/engine/render3d/scene_tags.dart';
import 'package:yusal/features/editor/engine/render3d/scene_view.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/service/haptics/haptic.dart';
import 'package:yusal/service/settings/settings.dart';

/// The person's own house on the price pages: taken apart on the first one,
/// and at each stage only what is built in it.
extension PriceHousePart on HouseEditorState {
  static final _studies = Expando<Map<String, SceneStudy?>>();

  static final _derived = Expando<DerivedHouse>();
  static final _roofs = Expando<List<HouseLayer>>();

  /// The house the price pages draw: with what is tried on it.
  HouseDocument get priceDoc => draftSumNow?.doc ?? history.present;

  DerivedHouse derivedOf(HouseDocument doc) => identical(doc, history.present)
      ? derived
      : _derived[doc] ??= deriveHouse(doc);

  List<HouseLayer> get roofLayersNow =>
      _roofs[derived] ??= roofBuildUp(history.present, derived);

  /// The parts that stand in the model. The finishing is on its floors.
  static const seenParts = {
    'foundation',
    'outerWalls',
    'innerWalls',
    'floors',
    'roof',
    'attic',
    'openings',
    'balcony',
    'chimney',
  };

  Widget _view(BuildContext context,
      {required Size size,
      required CostLook cost,
      required SceneSettings settings,
      SceneStudy? study,
      double sidePad = 0,
      required Widget Function(BuildContext context, SceneShot shot) overlay,
      required ValueChanged<SourceRef?> onPick}) {
    final k = StageLook.of(context);
    final doc = houseShown;
    return Semantics(
        image: true,
        label: tr3('房子的 3D 画面', 'Үйдің 3D көрінісі', '3D-вид дома',
            '3D view of the house',
            ky: 'Үйдүн 3D көрүнүшү', uz: 'Uyning 3D koʻrinishi'),
        child: SceneView(
            key: const Key('cost-model'),
            doc: doc,
            derived: derivedOf(doc),
            roomName: displayRoomName,
            settings: settings,
            viewToken: sceneViewToken,
            walk: false,
            still: sceneStill,
            snug: true,
            sidePad: sidePad,
            selected: quoteHome ? scenePicked : null,
            cost: cost,
            study: study,
            overlay: overlay,
            tagStyle:
                SceneTagStyle(panel: k.bg, ink: k.ink, muted: k.soft, line: k.line),
            homeButton: (home) => IconButton(
                key: const Key('quote-view-home'),
                tooltip: tr3('恢复视角', 'Үйді бастапқы қалпына қайтару',
                    'Вернуть вид', 'Reset the view',
                    ky: 'Көрүнүштү калыбына келтирүү',
                    uz: 'Koʻrinishni tiklash'),
                constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                onPressed: home,
                icon: Icon(YIcons.rotate, size: 20, color: k.ink)),
            onPick: onPick));
  }

  /// The whole house taken apart, with the number of each stage on it.
  Widget priceHomeHouse(BuildContext context, Size size,
      {double lift = 1, bool glass = false}) {
    final now = priceDoc;
    final held = costHeld.value;
    final j = journeyFor(held ?? 0);
    final built = held != null
        ? (j.done ? null : j.standing)
        // What this state of the house leaves for later is not built.
        : now.extras.cost.details.scope == CostScope.simple
            ? null
            : j.stops.lastOrNull?.step.parts;
    return _view(context,
        size: size,
        sidePad: 14,
        settings: SceneSettings(
            hour: 11,
            site: false,
            furniture: false,
            foundation: true,
            backdrop: StageLook.of(context).bg),
        cost: CostLook(
            render: CostRender.exploded,
            lift: lift,
            spread: spreadToFill(now, homeView.yaw, homeView.pitch,
                math.max(1, size.width - 28) / math.max(1, size.height)),
            natural: true,
            opaque: !glass,
            ghosts: built != null,
            built: built),
        onPick: pickOnHouse,
        overlay: (context, shot) => workPickNow != null
            ? pickMark(shot)
            : StagePoints(
            size: shot.size,
            stops: [
              for (final s in j.stops)
                (
                  id: s.stage,
                  number: stageNumber(s.stage),
                  name: costStageName(s.stage)
                )
            ],
            points: [for (final s in j.stops) _pointOf(s.stage, shot)],
            onTap: openStop));
  }

  Offset? _pointOf(String stage, SceneShot s) => switch (stage) {
        'found' => placeOf('foundation', along: 0.45)(s),
        // The ground under it, and what runs inside it.
        'prep' => switch (s.partBox('foundation')) {
            null => null,
            final box => s.pointOf(Vec3((box.low.x + box.high.x) / 2,
                box.low.y - 0.2, homeFront ? box.high.z : box.low.z)),
          },
        'walls' => placeOf('outerWalls', sources: sourcesOf('outerWalls'))(s),
        'roof' => placeOf('roof', along: 0.6)(s),
        'openings' => placeOf('openings', sources: sourcesOf('openings'))(s),
        'mep' => placeOf('innerWalls', along: 0.5)(s),
        'finish' => placeOf('floors', along: 0.8)(s),
        _ => null,
      };

  /// The entrance looks at the person.
  bool get homeFront => homeView.yaw.abs() < math.pi / 2;

  /// What [stage] builds, with [notes] beside it. The page scrolls under a
  /// finger moved up or down it; moved sideways it turns the house.
  Widget stageHero(String stage, List<HeroNote> notes, {double height = 400}) {
    // On the one page of the price the house is above the stage already.
    if (priceWorkOn && phone) return const SizedBox.shrink();
    return LayoutBuilder(builder: (context, box) {
      final scale = MediaQuery.textScalerOf(context)
          .clamp(maxScaleFactor: 1.4)
          .scale(1);
      final over = 44.0 * scale;
      final inner = height - 2 * over;
      return SizedBox(
          key: const Key('stage-hero'),
          height: height + 12,
          child: Padding(
              padding: EdgeInsets.only(top: 6 + over, bottom: 6 + over),
              child: stageScene(context, stage, Size(box.maxWidth, inner),
                  notes: notes, over: over)));
    });
  }

  /// The house as [stage] leaves it, [size] large.
  Widget stageScene(BuildContext context, String stage, Size size,
      {List<HeroNote> notes = const [], double over = 0, bool glass = false}) {
    final k = StageLook.of(context);
    final step = journeyFor(0).of(stage)?.step;
    final stands = switch (stage) {
      'prep' || 'found' => const {'foundation'},
      _ => {...?step?.parts, 'foundation'},
    };
    // What is picked for it is seen on the house as it stands, not on its
    // layers.
    final picking = workPickNow != null;
    final storey = stage == 'walls' ? workFloorNow : null;
    final study = picking ? null : stageStudy(stage, storey);
    final evening = stage == 'openings' && !picking;
    return _view(context,
                  size: size,
                  sidePad: 10,
                  settings: SceneSettings(
                      hour: evening ? 21 : 11,
                      site: stage == 'site',
                      furniture: false,
                      foundation: stage != 'openings' && stage != 'site',
                      backdrop: k.bg),
                  study: study,
                  cost: CostLook(
                      natural: true,
                      opaque: !glass,
                      ghosts: stage == 'prep',
                      built: stage == 'site' ? null : stands,
                      only: storey == null || picking
                          ? null
                          : storeySources(storey),
                      gone: stage == 'prep' || stage == 'site'
                          ? const {}
                          : {
                              ...seenParts.difference(stands),
                              // Its layers stand in place of it.
                              if (stage == 'roof' && study != null) ...{
                                'roof',
                                'attic'
                              },
                            }),
                  onPick: (at) => pickOnStage(stage, at),
                  overlay: (context, shot) => picking
                      ? pickMark(shot)
                      : HeroNotes(
                      notes: notes,
                      over: over,
                      points: [for (final n in notes) n.place?.call(shot)]));
  }

  /// A tap on the house of the first page opens the stage of what is
  /// tapped.
  void pickOnHouse(SourceRef? source) {
    final part = _partAt(source);
    if (part != null && pickPart(part, source)) return;
    final to = part == null ? null : quotePlace('part:$part');
    if (to == null || to == costOpen) return;
    Haptic.tick();
    openCostPage(to);
  }

  String? _partAt(SourceRef? s) => s == null
      ? null
      : s is RoomSource || s is StairSource
          ? 'floors'
          : partOfSource(s);

  /// A tap on the house of a stage opens what is tapped, where it is the
  /// stage's own: a wall, a window.
  void pickOnStage(String stage, SourceRef? source) {
    // On the one page the footing and the roof answer a tap too: with
    // what they could be instead.
    if (priceWorkOn && phone && source != null) {
      final part = _partAt(source);
      if (stage == 'found' && part == 'foundation') {
        Haptic.tick();
        openCostPage('beside:footing');
        return;
      }
      // Its stage has the finish of the walls, not the walls.
      if (stage == 'openings' && part == 'outerWalls') {
        Haptic.tick();
        openPick('facade');
        return;
      }
      if (part != null && stage != 'openings' && pickPart(part, source)) {
        return;
      }
    }
    if (stage == 'walls' && source is WallSource) {
      Haptic.tick();
      openWall(source.wall);
      return;
    }
    if (stage == 'openings' && source is OpeningSource) {
      final o = [
        for (final f in history.present.floors)
          for (final o in f.openings)
            if (o.id == source.openingId) o
      ].firstOrNull;
      final g = o == null
          ? null
          : quoteGoods(estimate, stage)
              .where((g) => g.detail.startsWith('${o.width}×${o.height}'))
              .firstOrNull;
      if (g == null) return;
      Haptic.tick();
      openGood(stage, g.id);
    }
  }

  /// A layer of the roof, pointed at where it is drawn: [along] its front
  /// from the left.
  Offset? Function(SceneShot) layerPlace(String line,
          {double along = 0.5}) =>
      (s) {
        final l = roofLayersNow.where((l) => l.line == line).firstOrNull;
        if (l == null) return null;
        final (lo, hi) = l.box(s.studyOpen);
        final (far, near) = homeFront ? (lo.z, hi.z) : (hi.z, lo.z);
        // The rafters are seen where they end, beside the covering.
        if (line == 'roofFrame') {
          final side = s.eye.x > (lo.x + hi.x) / 2 ? hi.x : lo.x;
          return switch (history.present.roof.ridgeDir) {
            AxisDir.V => s.pointOf(
                Vec3((lo.x + hi.x * 3) / 4, (lo.y + hi.y) / 2, near)),
            AxisDir.H => s.pointOf(
                Vec3(side, (lo.y + hi.y) / 2, (far + near * 3) / 4)),
            null => s.pointOf(Vec3(side, lo.y, (far + near) / 2)),
          };
        }
        final x = lo.x + (hi.x - lo.x) * (homeFront ? along : 1 - along);
        return s.pointOf(Vec3(x, (lo.y + hi.y) / 2, near));
      };

  /// What the model does not draw of itself: the bars in the foundation, the
  /// lintels over the openings, the roof in its layers.
  SceneStudy? stageStudy(String stage, [int? storey]) =>
      (_studies[derived] ??= {}).putIfAbsent('$stage ${storey ?? ''}', () {
        final yaw = homeView.yaw;
        SceneStudy framed(Iterable<Vec3> points,
                {double pitch = 0.5,
                List<Face3> Function(double open)? faces,
                List<SceneStroke> Function(double open)? strokes}) =>
            SceneStudy(
                id: 'stage $stage ${storey ?? ''}',
                low: Vec3(
                    points.map((p) => p.x).reduce(math.min),
                    points.map((p) => p.y).reduce(math.min),
                    points.map((p) => p.z).reduce(math.min)),
                high: Vec3(
                    points.map((p) => p.x).reduce(math.max),
                    points.map((p) => p.y).reduce(math.max),
                    points.map((p) => p.z).reduce(math.max)),
                yaw: yaw,
                pitch: pitch,
                faces: faces,
                strokes: strokes);
        switch (stage) {
          case 'found':
            final bars = [
              for (final g in quoteGoods(estimate, 'found'))
                if (g.key == 'rebar')
                  for (final dia in sizesOf(g.detail).take(1))
                    ...barLines(history.present, derived, 'found', dia)
            ];
            if (bars.isEmpty) return null;
            return framed([
              for (final (a, b) in bars) ...[a, b]
            ],
                pitch: 0.62,
                strokes: (_) => [
                      for (final (a, b) in bars)
                        (kind: StudyLine.bar, a: a, b: b)
                    ]);
          case 'walls':
            final faces = [
              ...lintelFaces(storey),
              for (final kind in MemberKind.values)
                ...?memberLayer(history.present, derived, kind)?.at(0),
            ];
            final high = history.present.floors
                .fold(0.0, (s, f) => s + f.height / 1000);
            return framed([
              const Vec3(0, -0.4, 0),
              Vec3(derived.width / 1000, high, derived.depth / 1000)
            ], faces: (_) => faces);
          case 'roof':
            final layers = roofLayersNow;
            if (layers.isEmpty) return null;
            return framed([
              // Down to the ground, so that a tall house is whole too.
              const Vec3(0, -0.6, 0),
              Vec3(derived.width / 1000, 0, derived.depth / 1000),
              for (final l in layers)
                for (final open in [0.0, 1.0]) ...[
                  l.box(open).$1,
                  l.box(open).$2
                ]
            ],
                pitch: 0.42,
                faces: (open) => [for (final l in layers) ...l.at(open)]);
        }
        return null;
      });

  /// The bars of the foundation at their end toward the [left] or the right.
  Offset? Function(SceneShot) barsAt({required bool left}) => (s) {
        Offset? best;
        for (final l in stageStudy('found')?.strokes?.call(1) ??
            const <SceneStroke>[]) {
          final p = s.pointOf(_middle(l.a, l.b));
          if (p == null) continue;
          if (best == null || (left ? p.dx < best.dx : p.dx > best.dx)) {
            best = p;
          }
        }
        return best;
      };

  /// The lintels where the take-off counts them, a little proud of the wall
  /// so that they are seen.
  List<Face3> lintelFaces([int? storey]) {
    final by = structureTakeoff(history.present, derived).lintelByOpening;
    final deep = derived.depth / 1000;
    const proud = 0.02;
    var ground = 0.0;
    final out = <Face3>[];
    for (final (n, f) in derived.floors.indexed) {
      for (final o in f.openings) {
        final long = by[o.opening.id];
        final i = o.host == null
            ? -1
            : f.base.wallSegments.indexWhere((w) => w.ref == o.host!.ref);
        if (long == null || i < 0 || storey != null && n != storey) continue;
        final r = f.base.wallRects[i];
        final (from, to) = (
          (o.start + o.end - long) / 2000,
          (o.start + o.end + long) / 2000
        );
        final y0 = ground + (o.opening.sill + o.opening.height) / 1000;
        final y1 = y0 + lintelHeight / 1000;
        final flat = o.axis.dir == AxisDir.H;
        out.addAll(boxFaces(
            flat ? from : r.left / 1000 - proud,
            y0,
            flat ? deep - r.top / 1000 - proud : deep - to,
            flat ? to : r.right / 1000 + proud,
            y1,
            flat ? deep - r.bottom / 1000 + proud : deep - from,
            const Color(0xffd9581c)));
      }
      ground += history.present.floors[n].height / 1000;
    }
    return out;
  }

  // ------------------------------------------------------- places on it

  static Vec3 _middle(Vec3 a, Vec3 b) => (a + b) * 0.5;

  /// The upright edge of a box that is nearest the column, a little inside
  /// it; [along] goes from there toward the edge nearest the eye.
  static Offset? _edge(SceneShot s, Vec3 lo, Vec3 hi, double along) {
    final y = (lo.y + hi.y) / 2;
    final corners = [
      for (final x in [lo.x, hi.x])
        for (final z in [lo.z, hi.z]) Vec3(x, y, z)
    ];
    final seen = [
      for (final c in corners)
        if (s.pointOf(c) case final p?) (c, p)
    ];
    if (seen.isEmpty) return null;
    final right = seen.reduce((a, b) => b.$2.dx > a.$2.dx ? b : a).$1;
    final near = seen
        .map((c) => c.$1)
        .reduce((a, b) => (b - s.eye).length < (a - s.eye).length ? b : a);
    final from = Vec3.lerp(right, _middle(lo, hi), 0.06);
    return s.pointOf(
        Vec3.lerp(Vec3(from.x, y, from.z), Vec3(near.x, y, near.z), along));
  }

  /// Where [part] is pointed at; the ones of [sources] that look at the eye
  /// when it is walls or windows.
  /// The one farthest to the right, or with [left] to the left; with [top]
  /// it is its upper edge, all that is seen of a wall inside the house.
  Offset? Function(SceneShot) placeOf(String part,
          {Iterable<SourceRef> sources = const [],
          double along = 0,
          bool left = false,
          bool top = false}) =>
      (s) {
        Offset? best;
        for (final r in sources) {
          final box = s.partBox(part, source: r);
          if (box == null) continue;
          final c = _middle(box.low, box.high);
          if (box.out case final out? when out.dot(s.eye - c) <= 0) continue;
          final p = s.pointOf(top ? Vec3(c.x, box.high.y, c.z) : c);
          if (p == null) continue;
          if (best == null || (left ? p.dx < best.dx : p.dx > best.dx)) {
            best = p;
          }
        }
        if (best != null) return best;
        final box = s.partBox(part);
        return box == null ? null : _edge(s, box.low, box.high, along);
      };

  Iterable<SourceRef> sourcesOf(String part) => switch (part) {
        'outerWalls' => [
            for (final f in derived.floors)
              for (final w in f.base.wallSegments)
                if (w.kind == 'exterior') WallSource(w.ref)
          ],
        'openings' => [
            for (final f in derived.floors)
              for (final o in f.openings) OpeningSource(o.opening.id)
          ],
        // Those of the top storey, which nothing stands over.
        'innerWalls' => [
            for (final w in derived.floors.last.base.wallSegments)
              if (w.kind != 'exterior') WallSource(w.ref)
          ],
        _ => const [],
      };

  // ------------------------------------------------------- after a change

  /// What of [doc] is not so in [other]: the strips it is wider or deeper
  /// by, and the walls and openings that are not where they were. A house
  /// made wider to the left has everything moved along; that is no change
  /// of theirs.
  ({Set<SourceRef> refs, List<GrownBox> grown}) _changedIn(
      HouseDocument doc, HouseDocument other) {
    final (w, d) = (
      (doc.footprint.width - other.footprint.width).toDouble(),
      (doc.footprint.depth - other.footprint.depth).toDouble()
    );
    Map<SourceRef, Object> of(HouseDocument h, double dx, double dy) => {
          for (final f in derivedOf(h).floors) ...{
            for (final (i, s) in f.base.wallSegments.indexed)
              if (f.base.wallRects[i] case final r)
                WallSource(s.ref): (
                  r.left + dx,
                  r.bottom + dy,
                  r.right + dx,
                  r.top + dy
                ),
            for (final o in f.openings)
              if (o.axis.dir == AxisDir.H ? dx : dy case final along)
                OpeningSource(o.opening.id): (
                  o.start + along,
                  o.end + along,
                  o.opening.sill,
                  o.opening.height
                ),
          }
        };
    final now = of(doc, 0, 0);
    ({Set<SourceRef> refs, double dx, double dy})? least;
    for (final dx in {0.0, w}) {
      for (final dy in {0.0, d}) {
        final then = of(other, dx, dy);
        final refs = {
          for (final e in now.entries)
            if (then[e.key] != e.value) e.key
        };
        if (least == null || refs.length < least.refs.length) {
          least = (refs: refs, dx: dx, dy: dy);
        }
      }
    }
    final (:refs, :dx, :dy) = least!;
    if (w <= 0 && d <= 0) return (refs: refs, grown: const []);
    final outer = {
      for (final f in derivedOf(doc).floors)
        for (final s in f.base.wallSegments)
          if (s.kind == 'exterior') WallSource(s.ref)
    };
    final high = [for (final f in doc.floors) f.height / 1000]
        .fold(0.0, (a, b) => a + b);
    final (wide, deep) = (doc.footprint.width / 1000, doc.footprint.depth / 1000);
    const out = 0.05;
    return (
      // The strips say what became of the outside walls.
      refs: refs.difference(outer),
      grown: [
        if (w > 0)
          (
            x0: dx > 0 ? -out : wide - w / 1000,
            x1: dx > 0 ? w / 1000 : wide + out,
            z0: -out,
            z1: deep + out,
            high: high + out
          ),
        if (d > 0)
          (
            x0: -out,
            x1: wide + out,
            z0: dy > 0 ? deep - d / 1000 : -out,
            z1: dy > 0 ? deep + out : d / 1000,
            high: high + out
          ),
      ]
    );
  }

  /// Which way the untouched view looks.
  ({double yaw, double pitch}) get homeView {
    // The entrance at the top of the plan turns the house round.
    final back = derived.floors.first.openings.any((o) =>
        o.opening.id == history.present.mainEntranceOpeningId &&
        o.axis.id == '@top');
    final front = back ? -1.0 : 1.0;
    final dir = Vec3(15, 12, 19 * front).unit;
    return (yaw: math.atan2(dir.x, dir.z), pitch: math.asin(dir.y));
  }

  /// The house as another way would build it, or as a change has left it,
  /// with what is new in it pointed out.
  Widget changeHouse(BuildContext context) {
    final t = Tokens.of(context);
    final now = history.present;
    final trial = quoteTrial;
    var doc = now;
    var lit = const <String>{};
    var changed = const <SourceRef>{};
    var grown = const <GrownBox>[];
    if (trial != null) {
      if (!quoteBefore) doc = withChoice(now, trial.group, trial.value);
      lit = {trial.part};
    } else if (quoteWas case final was?) {
      if (quoteBefore) doc = was.doc;
      (refs: changed, :grown) = _changedIn(doc, quoteBefore ? now : was.doc);
    }
    return Semantics(
        image: true,
        label: tr3('房子的 3D 画面', 'Үйдің 3D көрінісі', '3D-вид дома',
            '3D view of the house',
            ky: 'Үйдүн 3D көрүнүшү', uz: 'Uyning 3D koʻrinishi'),
        child: SceneView(
            key: const Key('cost-model'),
            doc: doc,
            derived: derivedOf(doc),
            roomName: displayRoomName,
            settings: SceneSettings(
                hour: 11,
                site: false,
                furniture: false,
                foundation: true,
                backdrop: t.bg),
            walk: false,
            still: sceneStill,
            snug: true,
            cost: CostLook(
                natural: true, lit: lit, changed: changed, grown: grown),
            onPick: (_) {}));
  }
}

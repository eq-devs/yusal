import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/cost/quote_column.dart';
import 'package:yusal/features/editor/editor_parts.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_breakdown.dart';
import 'package:yusal/features/editor/engine/core/analysis/block_layout.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_choices.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_quote.dart';
import 'package:yusal/features/editor/engine/core/analysis/house_walls.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/render3d/scene_cost.dart';
import 'package:yusal/features/editor/engine/render3d/scene_marks.dart';
import 'package:yusal/features/editor/engine/render3d/scene_model.dart';
import 'package:yusal/features/editor/engine/render3d/scene_spread.dart';
import 'package:yusal/features/editor/engine/render3d/scene_tags.dart';
import 'package:yusal/features/editor/engine/render3d/scene_view.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/service/settings/settings.dart';

/// The parts that stand in the model. The finishing is on its floors.
const _seen = {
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

/// The layers of an outside wall that stand on its outer face.
const _facades = {
  'render',
  'facadeTile',
  'facadeStone',
  'woodCladding',
  'siding'
};

String? wallLayerOf(String good) => good == 'insulation'
    ? 'insulation'
    : _facades.contains(good)
        ? 'facade'
        : null;

/// The house over the page: it shows what the page is about.
extension CostQuoteHousePart on HouseEditorState {
  static final _studies = Expando<Map<String, SceneStudy>>();
  static final _derived = Expando<DerivedHouse>();

  DerivedHouse derivedOf(HouseDocument doc) => identical(doc, history.present)
      ? derived
      : _derived[doc] ??= deriveHouse(doc);

  String? shownAs(String part) => part == 'finish'
      ? 'floors'
      : _seen.contains(part)
          ? part
          : null;

  /// Where [g] goes, as far as the model shows it.
  Set<String> placesOf(QuoteGood g) => {
        for (final p in g.parts)
          if (shownAs(p) case final s?) s
      };

  /// The doors and windows [g] is, by their size.
  Set<SourceRef> openingsOf(QuoteGood g) => {
        if (g.parts.length == 1 && g.parts.single == 'openings')
          for (final f in history.present.floors)
            for (final o in f.openings)
              if (g.detail.startsWith('${o.width}×${o.height}'))
                OpeningSource(o.id)
      };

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
    final (wide, deep) =
        (doc.footprint.width / 1000, doc.footprint.depth / 1000);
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

  /// The house in [size], with [labels], its prices, in a column [column] wide at the
  /// end of it, taken [open] far apart.
  Widget quoteHouse(
      Size size, double column, double open, List<HouseLabel> labels) {
    final t = Tokens.of(context);
    // By day the house stands in daylight, taken apart too; in a dark app
    // all of it is light on a dark table.
    final night = t.dark;
    final now = history.present;
    final stop = quoteStage == null ? null : journeyFor(0).of(quoteStage!);
    final walls = quoteWalls;
    final wall = quoteWall;
    final pick = quoteGood;
    final line = quoteLine;
    final trial = quoteTrial;
    final changing = quoteChanging;
    final home = quoteHome;
    final held = home ? costHeld.value : null;

    var doc = now;
    var roof = true;
    var lift = 0.0;
    Set<String>? built;
    Set<String>? marked;
    Set<SourceRef>? only;
    var lit = const <String>{};
    var changed = const <SourceRef>{};
    var grown = const <GrownBox>[];
    var study = insideStudy(night);
    var gone = const <String>{};
    final marks = <SceneMark>[];

    if (stop != null) {
      built = stop.step.parts;
      lit = {
        for (final p in stop.fresh)
          if (shownAs(p) case final s?) s
      };
      // What is done inside is seen with the roof off.
      roof = stop.stage != 'mep' && stop.stage != 'finish';
      // Doors and windows are out of their walls, the far ones too.
      if (stop.stage == 'openings') lift = 1;
      // Its layers stand in place of it.
      if (stop.stage == 'roof' && study != null) gone = const {'roof', 'attic'};
    } else if (line != null) {
      final step = journeyFor(0).of(line.stage)?.step;
      built = step?.parts;
      roof = line.stage != 'mep' && line.stage != 'finish';
      lit = {
        if (shownAs(partOfLine(line.line, attic: now.roof.attic)) case final p?)
          p
      };
      if (line.line.key == 'rebar' && study != null) {
        only = const {};
        built = null;
      }
      if (line.stage == 'roof' && study != null) gone = const {'roof', 'attic'};
      if (line.line.key == 'groundFloor' && study != null) {
        gone = const {'foundation', 'floors'};
      }
    } else if (walls != null) {
      built = {
        'foundation',
        'outerWalls',
        'innerWalls',
        if (walls == 'outerWalls') 'floors',
      };
      lit = {walls};
      roof = walls == 'outerWalls';
    } else if (wall != null) {
      only = {
        for (final r in wall.refs) WallSource(r),
        for (final h in wall.holes) OpeningSource(h.id),
      };
      study = _studyOf(wall, night);
      marks.addAll(_sizesOf(wall));
    } else if (pick != null) {
      final (:good, :stage) = pick;
      final here = stage == null ? good : good.at(stage)!;
      only = openingsOf(good);
      if (only.isEmpty) {
        // Bars are inside: what they are in is only a shell round them.
        only = study == null ? null : const {};
        marked = placesOf(good);
        if (marked.isEmpty) marked = null;
        lit = marked == null ? const {} : placesOf(here);
        lift = marked == null || study != null ? 0 : 1;
      }
    } else if (trial != null) {
      if (!quoteBefore) doc = withChoice(now, trial.group, trial.value);
      lit = {trial.part};
    } else if (changing) {
      final was = quoteWas!.doc;
      if (quoteBefore) doc = was;
      (refs: changed, :grown) = _changedIn(doc, quoteBefore ? now : was);
    } else if (held != null) {
      final j = journeyFor(held);
      built = j.done ? null : j.standing;
    } else {
      lift = open;
      if (now.extras.cost.details.scope != CostScope.simple) {
        // What this state of the house leaves for later is not built.
        built = journeyFor(0).stops.lastOrNull?.step.parts;
      }
    }
    final under = night ||
        lift > 0 ||
        study != null ||
        home ||
        changing ||
        trial != null ||
        stop?.stage == 'found' ||
        line?.stage == 'found' ||
        stop?.stage == 'prep';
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
                roof: roof,
                foundation: under,
                hologram: night,
                // On the page itself, so nothing is behind the hologram but
                // paper.
                backdrop: night ? null : t.bg),
            walk: false,
            still: sceneStill,
            snug: true,
            sidePad: column,
            adjusting: quotePulling,
            overlay: column <= 0
                ? null
                : (context, shot) => _column(context, shot, labels),
            view: roof ? 'iso' : 'inside',
            // What the assistant just changed.
            selected: home ? scenePicked : null,
            cost: CostLook(
                render: lift > 0 ? CostRender.exploded : CostRender.solid,
                lift: lift,
                gone: gone,
                spread: spreadToFill(doc, homeView.yaw, homeView.pitch,
                    (size.width - column) / size.height),
                natural: !night,
                opaque: night || lift > 0,
                ghosts: built != null,
                built: built,
                marked: marked,
                only: only,
                lit: lit,
                // On the dark table only what is pointed out has a colour.
                colors: night
                    ? {
                        for (final p in costPartColors.keys)
                          p: lit.contains(p)
                              ? costLitDay
                              : const Color(0xff8FA3B5)
                      }
                    : null,
                changed: changed,
                grown: grown),
            marks: quoteTucked || held != null ? const [] : marks,
            tagStyle: night
                ? const SceneTagStyle(
                    panel: Color(0xff151B26),
                    ink: Color(0xffFFFFFF),
                    muted: Color(0xffB8C0CC),
                    line: Color(0xff3A4352))
                : SceneTagStyle(
                    panel: t.panel, ink: t.ink, muted: t.muted, line: t.line),
            study: study,
            homeButton: (home) => Material(
                color: Tokens.mix(t.ink, 0.07, t.bg).withValues(alpha: 0.9),
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: IconButton(
                    key: const Key('quote-view-home'),
                    tooltip: tr3('恢复视角', 'Үйді бастапқы қалпына қайтару',
                        'Вернуть вид', 'Reset the view',
                        ky: 'Көрүнүштү калыбына келтирүү',
                        uz: 'Koʻrinishni tiklash'),
                    constraints:
                        const BoxConstraints(minWidth: 44, minHeight: 44),
                    onPressed: home,
                    icon: Icon(YIcons.rotate, size: 20, color: t.ink))),
            onPick: pickOnHouse));
  }

  Widget _column(
      BuildContext context, SceneShot shot, List<HouseLabel> labels) {
    final (:width, :scaler) =
        quoteColumn(context, MediaQuery.sizeOf(context).width);
    final counts = quoteGood != null || quoteHome && quoteByGoods;
    return QuoteColumn(
        shot: shot,
        labels: labels,
        width: width,
        scaler: scaler,
        hidden: quoteTucked,
        restName: counts ? null : restName,
        restValue:
            quoteTrial != null || quoteChanging ? quoteSigned : quoteCash,
        onRest: quoteToRows);
  }

  // -------------------------------------------------------- one wall close

  /// A place on the face of [w]: [u] along it from its start, [y] up from
  /// its floor, [out] in front of it, all in metres.
  Vec3 Function(double u, double y, double out) _faceOf(HouseWall w) {
    final doc = history.present;
    final from = derived.floors[w.floor].base.wallSegments
            .firstWhere((s) => s.ref == w.ref)
            .start
            .pos /
        1000;
    final ground = [for (final f in doc.floors.take(w.floor)) f.height / 1000]
        .fold(0.0, (a, b) => a + b);
    final deep = doc.footprint.depth / 1000;
    final r = w.rect;
    final o = w.outward == 0 ? -1 : w.outward;
    return w.horizontal
        ? (u, y, out) => Vec3(from + u, ground + y,
            deep - (o < 0 ? r.bottom : r.top) / 1000 - o * out)
        : (u, y, out) => Vec3((o < 0 ? r.left : r.right) / 1000 + o * out,
            ground + y, deep - from - u);
  }

  SceneStudy _studyOf(HouseWall w, bool night) {
    final id = '${wallPageOf(w.ref)} $quoteLayers $night';
    return (_studies[derived] ??= {})[id] ??= _study(w, id, night);
  }

  SceneStudy _study(HouseWall w, String id, bool night) {
    final at = _faceOf(w);
    final o = w.outward == 0 ? -1 : w.outward;
    final (long, high) = (w.length / 1000, w.height / 1000);
    final yaw = w.horizontal
        ? (o < 0 ? 0.0 : math.pi)
        : (o < 0 ? -math.pi / 2 : math.pi / 2);
    final strokes = <SceneStroke>[];
    void line(StudyLine kind, Vec3 a, Vec3 b) =>
        strokes.add((kind: kind, a: a, b: b));
    // How far the layers come out of the wall, metres.
    final cost = quoteWallCost(w);
    final layers = [
      for (final l in const ['insulation', 'facade'])
        if (cost.goods.any((g) => wallLayerOf(g.key) == l)) l
    ];
    final apart = quoteLayers && layers.isNotEmpty;
    if (!apart) {
      // The blocks as they are laid, course by course.
      for (final (i, layout) in cost.layouts.indexed) {
        final from = w.pieces.take(i).fold(0.0, (s, p) => s + p.length) / 1000;
        _bond(layout, (u, z) => at(from + u / 1000, z / 1000, 0.01), line);
      }
      const off = 0.32;
      const tick = 0.1;
      for (final u in [0.0, long]) {
        line(StudyLine.dimension, at(u, -off - tick, 0), at(u, -off + tick, 0));
      }
      line(StudyLine.dimension, at(0, -off, 0), at(long, -off, 0));
      final side = _tallAtStart(w) ? -off : long + off;
      for (final y in [0.0, high]) {
        line(StudyLine.dimension, at(side - tick, y, 0), at(side + tick, y, 0));
      }
      line(StudyLine.dimension, at(side, 0, 0), at(side, high, 0));
    }
    const gap = 0.75;
    final reach = apart ? gap * layers.length : 0.0;
    final corners = [
      at(-0.6, -0.55, 0),
      at(long + 0.6, high + 0.15, reach),
    ];
    return SceneStudy(
        id: id,
        low: Vec3(
            math.min(corners[0].x, corners[1].x),
            math.min(corners[0].y, corners[1].y),
            math.min(corners[0].z, corners[1].z)),
        high: Vec3(
            math.max(corners[0].x, corners[1].x),
            math.max(corners[0].y, corners[1].y),
            math.max(corners[0].z, corners[1].z)),
        yaw: apart ? yaw + 0.75 : yaw,
        pitch: apart ? 0.3 : 0.05,
        strokes: apart ? null : (_) => strokes,
        faces: !apart
            ? null
            : (open) => [
                  for (final (i, l) in layers.indexed)
                    ..._sheet(
                        w,
                        at,
                        open * gap * (i + 1),
                        l == 'insulation'
                            ? const Color(0xffE9C46A)
                            : night
                                ? const Color(0xffC9D3DE)
                                : const Color(0xffF3EFE8))
                ]);
  }

  /// Whether the height is marked at the start of the wall: at the end the
  /// openings are farther from, where their own marks leave room.
  bool _tallAtStart(HouseWall w) {
    final long = w.length / 1000;
    final from = w.holes.fold(long, (m, h) => math.min(m, h.from));
    final to = w.holes.fold(0.0, (m, h) => math.max(m, h.to));
    return from >= long - to;
  }

  void _bond(WallLayout layout, Vec3 Function(double u, double z) at,
      void Function(StudyLine kind, Vec3 a, Vec3 b) line) {
    for (final c in layout.courses) {
      double? from;
      double? to;
      void joint() {
        final (a, b) = (from, to);
        if (a == null || b == null) return;
        for (final z in [c.z, c.z + c.height]) {
          line(StudyLine.joint, at(a, z), at(b, z));
        }
      }

      for (final b in c.blocks) {
        line(StudyLine.joint, at(b.u, c.z), at(b.u, c.z + c.height));
        line(StudyLine.joint, at(b.u + b.length, c.z),
            at(b.u + b.length, c.z + c.height));
        // Blocks a joint apart are one line; a door ends it.
        if (to != null && b.u - to < 40) {
          to = b.u + b.length;
        } else {
          joint();
          from = b.u;
          to = b.u + b.length;
        }
      }
      joint();
    }
  }

  /// A layer of the wall [out] in front of it, with its openings left out.
  List<Face3> _sheet(HouseWall w,
      Vec3 Function(double u, double y, double out) at, double out, Color c) {
    final us = {
      0.0,
      w.length / 1000,
      for (final h in w.holes) ...[h.from, h.to]
    }.toList()
      ..sort();
    final ys = {
      0.0,
      w.height / 1000,
      for (final h in w.holes) ...[h.sill, h.head]
    }.toList()
      ..sort();
    return [
      for (var i = 0; i + 1 < us.length; i++)
        for (var j = 0; j + 1 < ys.length; j++)
          if (!w.holes.any((h) =>
              us[i] >= h.from - 1e-6 &&
              us[i + 1] <= h.to + 1e-6 &&
              ys[j] >= h.sill - 1e-6 &&
              ys[j + 1] <= h.head + 1e-6))
            Face3([
              at(us[i], ys[j], out),
              at(us[i + 1], ys[j], out),
              at(us[i + 1], ys[j + 1], out),
              at(us[i], ys[j + 1], out),
            ], c, doubleSided: true, glow: true, castsShadow: false)
    ];
  }

  List<SceneMark> _sizesOf(HouseWall w) {
    if (quoteLayers) return const [];
    final at = _faceOf(w);
    final (long, high) = (w.length / 1000, w.height / 1000);
    String metres(double v) => '${quoteNumber(v)}\u00a0$unitM';
    SceneMark size(String id, String text, Vec3 p) =>
        SceneMark(id, text, at: p);
    return [
      size('long', metres(long), at(long / 2, -0.32, 0)),
      size('high', metres(high),
          at(_tallAtStart(w) ? -0.32 : long + 0.32, high / 2, 0)),
      for (final h in w.holes)
        size(
            h.id,
            '−${quoteNumber((h.to - h.from) * (h.head - h.sill))}\u00a0$unitM2',
            at((h.from + h.to) / 2, (h.sill + h.head) / 2, 0)),
    ];
  }

  /// A measure without the noughts nobody reads: 10, 3,6, 25,02.
  String quoteNumber(double v) {
    final two = v.toStringAsFixed(2);
    return dec(
        two.contains('.') ? two.replaceFirst(RegExp(r'\.?0+$'), '') : two);
  }
}

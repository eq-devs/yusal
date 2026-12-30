import 'package:yusal/features/editor/engine/core/document/structure_spec.dart';
import 'dart:ui';
import 'package:yusal/features/editor/engine/core/analysis/structure_members.dart';
import 'package:yusal/features/editor/cost/quote_column.dart';
import 'package:yusal/features/editor/editor_parts.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_breakdown.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_quote.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';
import 'package:yusal/features/editor/engine/render3d/scene_layers.dart';
import 'package:yusal/features/editor/engine/render3d/scene_marks.dart';
import 'package:yusal/features/editor/engine/render3d/scene_model.dart';
import 'package:yusal/features/editor/engine/render3d/scene_view.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/service/settings/settings.dart';

/// The prices that stand beside the house, and where on it each belongs.
extension CostQuoteLabelsPart on HouseEditorState {
  static final _roofs = Expando<List<HouseLayer>>();
  static final _grounds = Expando<List<HouseLayer>>();
  static final _studies = Expando<Map<String, SceneStudy?>>();

  /// A line of the estimate opened from its stage: `line:roof/roofIns`.
  ({String stage, CostLine line})? get quoteLine {
    final what = costOpen ?? '';
    if (!what.startsWith('line:')) return null;
    final [stage, ...rest] = what.substring(5).split('/');
    final line =
        linesOf(stage).where((l) => l.key == rest.join('/')).firstOrNull;
    return line == null ? null : (stage: stage, line: line);
  }

  /// What the estimate has for [stage], the dearest first.
  List<CostLine> linesOf(String stage) => [
        for (final l in estimate.lines)
          if (!l.custom && stageOfLine(l.stage) == stage) l
      ]..sort((a, b) => lineSum(b).compareTo(lineSum(a)));

  /// What a line comes to with its hands and its share of the reserve, as
  /// every sum here.
  double lineSum(CostLine l) =>
      (l.total + estimate.lineLabour(l)) * (1 + estimate.reserveShare);

  List<HouseLayer> get roofLayersNow =>
      _roofs[derived] ??= roofBuildUp(history.present, derived);
  List<HouseLayer> get groundLayersNow =>
      _grounds[derived] ??= groundBuildUp(history.present, derived);

  // ------------------------------------------------------- places to point at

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
  Offset? Function(SceneShot) placeOf(String part,
          {Iterable<SourceRef> sources = const [],
          double along = 0,
          bool open = false}) =>
      (s) {
        Offset? best;
        for (final r in sources) {
          final box = s.partBox(part, source: r);
          if (box == null) continue;
          final c = _middle(box.low, box.high);
          // With the house open the far walls are seen too, from inside.
          if (box.out case final out? when !open && out.dot(s.eye - c) <= 0) {
            continue;
          }
          final p = s.pointOf(c);
          if (p != null && (best == null || p.dx > best.dx)) best = p;
        }
        if (best != null) return best;
        final box = s.partBox(part);
        return box == null ? null : _edge(s, box.low, box.high, along);
      };

  Offset? Function(SceneShot) _layerPlace(HouseLayer l) => (s) {
        final (lo, hi) = l.box(s.studyOpen);
        return _edge(s, lo, hi, 0);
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
        _ => const [],
      };

  /// The part of the house a stage is pointed at on.
  static const stageParts = {
    'found': 'foundation',
    'walls': 'outerWalls',
    'roof': 'roof',
    'openings': 'openings',
    'finish': 'floors',
  };

  Offset? Function(SceneShot)? _stagePlace(String stage) {
    final part = stageParts[stage];
    return part == null ? null : placeOf(part, sources: sourcesOf(part));
  }

  // -------------------------------------------------------------- the labels

  String get restName => tr3('其余', 'Қалғаны', 'Остальное', 'The rest',
      ky: 'Калганы', uz: 'Qolgani');

  /// What stands beside the house on the page open now. Empty where the
  /// house says it all itself, as at one wall with its sizes.
  List<HouseLabel> quoteLabels() {
    if (quoteStage case final s?) return _ofStage(s);
    if (quoteLine case (:final stage, line: _)?) {
      if (memberOfLine != null) return const [];
      return stage == 'roof' || _groundLine != null
          ? _ofStage(stage)
          : const [];
    }
    if (quoteGood case (:final good, :final stage)?) {
      return _ofGood(good, stage);
    }
    if (quoteTrial != null || quoteChanging) return _ofChange();
    if (!quoteHome || costHeld.value != null) return const [];
    return quoteByGoods ? _ofGoods() : _ofHouse();
  }

  List<HouseLabel> _ofHouse() => [
        for (final s in [
          ...journeyFor(0).stops
        ]..sort((a, b) => b.step.amount.compareTo(a.step.amount)))
          HouseLabel(
              id: s.stage,
              name: costStageShort(s.stage),
              value: s.complete
                  ? quoteCash(s.step.amount)
                  : s.step.amount < 1
                      ? awaitingQuoteLabel
                      : atLeast(quoteCash(s.step.amount)),
              amount: s.step.amount,
              warn: !s.complete,
              place: _stagePlace(s.stage),
              onTap: () => openCostPage('stage:${s.stage}'))
      ];

  List<HouseLabel> _ofGoods() {
    final seen = <String, int>{};
    return [
      for (final g in quoteGoods(estimate))
        if (placesOf(g).firstOrNull case final part?)
          HouseLabel(
              id: g.id,
              name: buyName(g.key),
              value: quoteCount(g.count, g.unit),
              place: placeOf(part,
                  along: 0.28 * ((seen[part] = (seen[part] ?? -1) + 1) % 4)),
              onTap: () => openCostPage('mat:/${g.id}'))
    ].take(5).toList();
  }

  /// The columns, ties or beams whose line is open.
  MemberKind? get memberOfLine {
    final key = quoteLine?.line.key;
    return memberLines.entries.where((e) => e.value == key).firstOrNull?.key;
  }

  CostLine? get _groundLine => switch (quoteLine) {
        (:final line, stage: _) when line.key == 'groundFloor' => line,
        _ => null,
      };

  List<HouseLabel> _ofStage(String stage) {
    if (stage == 'openings') {
      return [
        for (final g in quoteGoods(estimate, stage))
          if (openingsOf(g) case final own when own.isNotEmpty)
            HouseLabel(
                id: g.id,
                name: '${buyName(g.key)} ${g.detail}',
                value: g.priced ? quoteCash(g.total) : awaitingQuoteLabel,
                warn: !g.priced,
                place: placeOf('openings', sources: own, open: true),
                onTap: () => openCostPage('mat:/${g.id}'))
      ];
    }
    if (stage == 'walls') {
      final split = this.costParts();
      return [
        for (final p in split.parts)
          if (linesOf(stage).any((l) => _partOf(l) == p.part))
            HouseLabel(
                id: p.part,
                name: costPartName(p.part),
                value: quoteCash(sumInStage(stage, p.part)),
                amount: sumInStage(stage, p.part),
                place: shownAs(p.part) == null
                    ? null
                    : placeOf(p.part, sources: sourcesOf(p.part)),
                onTap: p.part == 'outerWalls' || p.part == 'innerWalls'
                    ? () => openCostPage('part:${p.part}')
                    : null)
      ]..sort((a, b) => b.amount.compareTo(a.amount));
    }
    if (stageParts[stage] == null) return const [];
    final here = quoteLine?.line.key;
    final layers = {
      if (stage == 'roof')
        for (final l in roofLayersNow) l.line: l,
      if (here == 'groundFloor')
        for (final l in groundLayersNow) l.line: l,
    };
    final at = <String, int>{};
    return [
      for (final l in linesOf(stage))
        HouseLabel(
            id: l.key,
            name: costLineName(l.key),
            value: l.missing.isEmpty
                ? quoteCash(lineSum(l))
                : atLeast(quoteCash(lineSum(l))),
            amount: lineSum(l),
            warn: l.missing.isNotEmpty,
            on: here == l.key,
            faint: here != null && here != l.key,
            place: layers[l.key] != null
                ? _layerPlace(layers[l.key]!)
                : stage == 'roof' && layers.isNotEmpty
                    ? null
                    : switch (shownAs(_partOf(l))) {
                        null => null,
                        final part => placeOf(part,
                            sources: sourcesOf(part),
                            along:
                                0.28 * ((at[part] = (at[part] ?? -1) + 1) % 4)),
                      },
            onTap: () => here == null
                ? openCostPage('line:$stage/${l.key}')
                : here == l.key
                    ? costBackStep()
                    : swapCost('line:$stage/${l.key}'))
    ];
  }

  String _partOf(CostLine l) =>
      partOfLine(l, attic: history.present.roof.attic);

  double sumInStage(String stage, String part) => linesOf(stage)
      .where((l) => _partOf(l) == part)
      .fold(0.0, (s, l) => s + lineSum(l));

  /// Where a product goes and how much of it, by stage.
  List<HouseLabel> _ofGood(QuoteGood g, String? stage) => [
        for (final s in g.stages)
          if (g.at(s) case final own?)
            HouseLabel(
                id: s,
                name: costStageShort(s),
                value: quoteCount(own.count, own.unit),
                on: stage == s,
                faint: stage != null && stage != s,
                place: switch (placesOf(own).firstOrNull) {
                  null => null,
                  'openings' => placeOf('openings', sources: openingsOf(g)),
                  final part => placeOf(part, sources: sourcesOf(part)),
                },
                onTap: g.stages.length < 2
                    ? null
                    : () => swapCost('mat:${stage == s ? '' : s}/${g.id}'))
      ];

  /// What a change does to each stage, beside the part it is built in.
  List<HouseLabel> _ofChange() {
    final trial = quoteTrial;
    final (a, b) = trial != null
        ? (estimate, estimateOf(trial))
        : (quoteWas!.estimate, estimate);
    return [
      for (final (s, v) in quoteChange(a, b).stages)
        HouseLabel(
            id: s,
            name: costStageShort(s),
            value: quoteSigned(v),
            amount: v,
            less: v < 0,
            place: _stagePlace(s))
    ];
  }

  // ------------------------------------------------- close-ups of the inside

  /// The roof in layers, the bed of the floor in layers, or the bars where
  /// they are counted; null when the house itself shows what is asked.
  SceneStudy? insideStudy(bool night) {
    final (yaw, pitch) = (homeView.yaw, 0.42);
    T once<T extends SceneStudy?>(String id, T Function(String id) make) =>
        (_studies[derived] ??= {}).putIfAbsent(id, () => make(id)) as T;
    SceneStudy layered(String place, List<HouseLayer> layers, String? pick) {
      final boxes = [
        for (final l in layers) l.box(1),
        for (final l in layers) l.box(0)
      ];
      Vec3 of(double Function(double, double) f, List<Vec3> v) => Vec3(
          v.map((p) => p.x).reduce(f),
          v.map((p) => p.y).reduce(f),
          v.map((p) => p.z).reduce(f));
      double least(double a, double b) => a < b ? a : b;
      double most(double a, double b) => a > b ? a : b;
      final low = of(least, [for (final b in boxes) b.$1]);
      final high = of(most, [for (final b in boxes) b.$2]);
      // The same place whichever layer is picked, so the camera stays.
      return once(
          '$place $pick',
          (_) => SceneStudy(
              id: place,
              low: low,
              high: high,
              yaw: yaw,
              pitch: pitch,
              faces: (open) => [
                    for (final l in layers)
                      ...l.at(open, faint: pick != null && pick != l.line)
                  ]));
    }

    final line = quoteLine;
    if (quoteStage == 'roof' || line?.stage == 'roof') {
      final layers = roofLayersNow;
      final pick = line != null && layers.any((l) => l.line == line.line.key)
          ? line.line.key
          : null;
      return layers.isEmpty ? null : layered('roof', layers, pick);
    }
    if (_groundLine != null && groundLayersNow.isNotEmpty) {
      return layered('ground', groundLayersNow, null);
    }
    if (memberOfLine case final kind?) {
      final layer = memberLayer(history.present, derived, kind);
      return layer == null
          ? null
          : layered('members ${kind.name}', [layer], null);
    }
    // Bars: on their own page at one stage, or on the line that is them.
    final good = quoteGood;
    final (stage, sizes) = good != null && good.good.key == 'rebar'
        ? (
            good.stage ??
                (good.good.stages.length == 1 ? good.good.stages.single : null),
            [good.good.detail]
          )
        : line?.line.key == 'rebar'
            ? (
                line!.stage,
                [
                  for (final g in quoteGoods(estimate, line.stage))
                    if (g.key == 'rebar') g.detail
                ]
              )
            : (null, const <String>[]);
    if (stage == null) return null;
    return once('bars $stage ${sizes.join()}', (id) {
      final bars = [
        for (final d in sizes)
          if (int.tryParse(d.replaceAll(RegExp('[^0-9]'), '')) case final dia?)
            ...barLines(history.present, derived, stage, dia)
      ];
      if (bars.isEmpty) return null;
      var (lo, hi) = (bars.first.$1, bars.first.$1);
      for (final (a, b) in bars) {
        for (final p in [a, b]) {
          lo = Vec3(p.x < lo.x ? p.x : lo.x, p.y < lo.y ? p.y : lo.y,
              p.z < lo.z ? p.z : lo.z);
          hi = Vec3(p.x > hi.x ? p.x : hi.x, p.y > hi.y ? p.y : hi.y,
              p.z > hi.z ? p.z : hi.z);
        }
      }
      final strokes = [
        for (final (a, b) in bars) (kind: StudyLine.bar, a: a, b: b)
      ];
      return SceneStudy(
          id: id,
          low: lo,
          high: hi,
          yaw: yaw,
          pitch: 0.6,
          strokes: (_) => strokes);
    });
  }
}

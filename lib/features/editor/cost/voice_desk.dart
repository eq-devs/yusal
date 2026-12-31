import 'dart:async';

import 'package:yusal/features/editor/editor_parts.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_choices.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';
import 'package:yusal/features/editor/engine/core/geometry/source_ref.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/voice/model/scene.dart';
import 'package:yusal/features/voice/state/screen.dart';

/// What the assistant reaches of the editor besides the plan: what is open
/// and picked, the materials, and the way out to a builder.
class EditorDesk implements HouseDesk {
  const EditorDesk(this._page);
  final HouseEditorState _page;

  /// What the user has open and in hand. The scene says what a room, an
  /// opening or a piece of furniture is; this says the rest.
  Map<String, Object?> get focus {
    final aliases = {for (final e in _page.entities) e.id: e.alias};
    final picked = _page.selectedFurnitureId ??
        _page.selectedOpeningId ??
        _page.selectedRoomId;
    final wall = _page.selectedWall;
    final open = _page.costOpen;
    final page = _page.costPageName(open);
    final stage = _page.costStage;
    final steps = stage == null ? const <BuildStep>[] : buildSteps(_page.estimate);
    return {
      'page': _page.tab,
      'floor': aliases[_page.floor.id],
      if (aliases[picked] != null) 'selected': aliases[picked],
      if (wall != null && _page.tab == 'plan')
        'selected_wall': wallFacts(_page.base, wall, aliases,
            _page.history.present.footprint.northAngleDeg),
      if (_page.tab == 'cost' && open != null)
        'cost_page': page ??
            (open.contains(':') ? open.substring(open.indexOf(':') + 1) : open),
      if (_page.scenePicked case PartSource(:final part)) 'cost_part': part,
      if (stage != null && stage < steps.length)
        'cost_stage': steps[stage].stage,
    };
  }

  @override
  Map<String, Object?> options(String? part) {
    final said = _page.voiceCost(part);
    final doc = _page.history.present;
    return {
      'currency': said['currency'],
      'total': said['total'],
      'options': [
        for (final c in _page.costChoiceList())
          if (part == null || c.part == part)
            {
              'of': c.group,
              'material': c.value.name,
              if (c.current) 'now': true,
              if (!c.current) 'changes_total_by': c.delta.round(),
              if (choiceCautions(doc, c.group, c.value) case final k
                  when k.isNotEmpty)
                'cautions': [for (final x in k) x.risk.name],
            }
      ],
    };
  }

  @override
  ({CommandResult result, String was, int before, int after})? choose(
      String group, String material) {
    final to = _page
        .costChoiceList()
        .where((c) => c.group == group && c.value.name == material)
        .firstOrNull;
    if (to == null) return null;
    final was = choiceNow(_page.history.present, group).name;
    final before = _page.estimate.total.round();
    final (kind, args) = to.command;
    final result = _page.runDesign(kind, args);
    return (
      result: result,
      was: was,
      before: before,
      after: _page.estimate.total.round()
    );
  }

  // Not awaited, any of them: each ends when the user closes what opened.
  @override
  void openRegions() => unawaited(_page.pickRegion());

  @override
  void openBuilderLinks() => unawaited(_page.openBuilderLinks());

  @override
  void openExport() => unawaited(_page.exportWorkbook());
}

/// A wall in the words of the plan: what is on each side of it, which way
/// it runs, how long and thick it is.
Map<String, Object?> wallFacts(FloorBase base, WallSegment wall,
    Map<String, String> aliases, int northAngleDeg) {
  Set<String> side(Iterable<Cell?> cells) => {
        for (final c in cells)
          if (base.owners[c] case final room?)
            if (aliases[room] case final alias?) alias
      };
  final a = side(wall.edges.map((e) => e.negative));
  final b = side(wall.edges.map((e) => e.positive));
  // From the negative side to the positive one, as the plan is turned.
  final (dx, dy) = wall.axis.dir == AxisDir.V ? (1.0, 0.0) : (0.0, 1.0);
  return {
    'between': [
      a.isEmpty ? 'outside' : a.join('+'),
      b.isEmpty ? 'outside' : b.join('+')
    ],
    // The second of "between" lies on this side of the first.
    'second_is': planFacing(dx, dy, northAngleDeg).name,
    'length_mm': wall.end.pos - wall.start.pos,
    'thickness_mm': wall.thickness.round(),
  };
}

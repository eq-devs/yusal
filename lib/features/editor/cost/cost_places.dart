import 'package:flutter/material.dart';
import 'package:yusal/features/editor/cost/cost_structure.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/editor_parts.dart';
import 'package:yusal/features/editor/engine/core/analysis/part_places.dart';
import 'package:yusal/features/editor/engine/core/analysis/house_walls.dart';
import 'package:yusal/features/editor/engine/core/analysis/wall_cost.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/service/settings/settings.dart';

/// The way from a sum to where it stands on the plan, and from what is
/// picked on the plan to what it costs.
extension CostPlacesPart on HouseEditorState {
  String wallPageOf(WallRef w) =>
      'wall:${w.floorId}|${w.carrierId}|${w.startAxisId}|${w.endAxisId}';

  /// The wall a page is about, or null once the design has no such wall.
  WallCost? wallOfPage(String what) {
    if (!what.startsWith('wall:')) return null;
    final id = what.substring(5).split('|');
    if (id.length != 4) return null;
    final ref = WallRef(id[0], id[1], id[2], id[3]);
    return wallPlace(derived, ref) == null ? null : costFor(ref).cost;
  }

  String wallCostName(WallShare w) => w.inner
      ? tr3('内墙', 'Ішкі қабырға', 'Внутренняя стена', 'Inner wall',
          ky: 'Ички дубал', uz: 'Ichki devor')
      : tr3('外墙', 'Сыртқы қабырға', 'Наружная стена', 'Outside wall',
          ky: 'Сырткы дубал', uz: 'Tashqi devor');

  /// What the cost opens at, coming from the plan: the wall or opening in
  /// hand, else the page that was left for the plan.
  String? costFromPlan() {
    if (tab != 'plan') return null;
    final wall = selectedWall?.ref;
    if (wall != null && costFor(wall).cost != null) return wallPageOf(wall);
    if (selectedOpeningId != null) return 'part:openings';
    return costLeft;
  }

  String get _onPlan => tr3('在平面图上看', 'Жоспарда көру', 'Показать на плане',
      'Show on the plan',
      ky: 'Планда көрүү', uz: 'Rejada koʻrish');

  void _toPlan(String floorId, List<PlanRect> areas,
      {bool foundation = false}) {
    final from = costOpen;
    openCost(null);
    locate(floorId, areas, foundation: foundation);
    costLeft = from;
  }

  Widget wallPage(WallCost c) {
    final ref = c.wall.ref;
    final place = wallPlace(derived, ref);
    final cur = c.currency;
    return costPageList(wallPageOf(ref), [
      ...wallCostRows(c, costFor(ref).swaps, Tokens.of(context)),
      const SizedBox(height: 8),
      // The same sum the wall has in its part's list.
      factRow(
          tr3('这面墙一共', 'Осы қабырға барлығы', 'Вся стена', 'This wall in all',
              ky: 'Бул дубал баары', uz: 'Shu devor jami'),
          costCash((c.purchase + c.budgetLabour).round(), cur),
          key: const Key('cost-wall-total'),
          strong: true),
      if (wallAt(wallPageOf(ref)) case final w?) ...wallMasonryRows(w),
      if (place != null)
        factRow(_onPlan, '',
          key: const Key('cost-wall-plan'),
          onTap: () => _toPlan(place.floorId, [place.rect])),
    ]);
  }

  void wallToPlan(HouseWall w) {
    final floor = history.present.floors[w.floor].id;
    _toPlan(floor, w.rects);
  }
}

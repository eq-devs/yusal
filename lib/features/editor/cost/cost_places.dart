import 'package:flutter/material.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/editor_parts.dart';
import 'package:yusal/features/editor/engine/core/analysis/part_places.dart';
import 'package:yusal/features/editor/engine/core/analysis/wall_cost.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';
import 'package:yusal/features/editor/engine/core/geometry/source_ref.dart';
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

  /// One row for each floor [part] stands on; none for what has no place.
  List<Widget> partPlaceRows(String part) {
    final places = partPlaces(history.present, derived, part);
    return [
      for (final MapEntry(key: floor, value: areas) in places.entries)
        factRow(
            _onPlan,
            places.length == 1
                ? ''
                : displayFloorName(history.present.floors
                    .firstWhere((f) => f.id == floor)
                    .name),
            key: ValueKey('cost-place-$floor'),
            onTap: () =>
                _toPlan(floor, areas, foundation: part == 'foundation')),
      if (part == 'outerWalls' || part == 'innerWalls') ..._wallRows(part),
    ];
  }

  /// Every wall of [part] with what it comes to, the dearest first.
  List<Widget> _wallRows(String part) {
    final doc = history.present;
    final split = costParts();
    final whole = split.of(part)?.budget ?? 0;
    final walls = [
      ...(part == 'innerWalls'
          ? innerWallShares(doc, derived)
          : exteriorWallShares(doc, derived))
    ]..sort((a, b) => b.share.compareTo(a.share));
    return [
      if (walls.isNotEmpty)
        pageHeading(tr3('每面墙', 'Әр қабырға', 'Каждая стена', 'Each wall',
            ky: 'Ар бир дубал', uz: 'Har bir devor')),
      ...pageRows([
        for (final (i, w) in walls.indexed)
          factRow(
              [
                if (doc.floors.length > 1)
                  displayFloorName(doc.floors[w.floor].name),
                costQty(w.length / 1000, 'm'),
              ].join(' · '),
              costCash((whole * w.share).round(), split.estimate.currency),
              key: ValueKey('cost-wall-$i'),
              onTap: () => openCostPage(wallPageOf(w.ref))),
      ]),
    ];
  }

  Widget wallPage(WallCost c) {
    final ref = c.wall.ref;
    final place = wallPlace(derived, ref)!;
    final cur = c.currency;
    final whole = (costParts()
                .of(c.wall.inner ? 'innerWalls' : 'outerWalls')
                ?.budget ??
            0) *
        c.wall.share;
    return costPageList(wallPageOf(ref), [
      ...wallCostRows(c, costFor(ref).swaps, Tokens.of(context)),
      const SizedBox(height: 8),
      // The same sum the wall has in its part's list.
      factRow(
          tr3('圈梁、过梁和整包差额', 'Белдеу, маңдайша, бүтін қаптама',
              'Пояса, перемычки, целые упаковки', 'Belts, lintels, whole packs',
              ky: 'Белдем, перемычка, бүтүн таңгак',
              uz: 'Kamar, peremichka, butun qadoq'),
          costCash((whole - c.purchase - c.budgetLabour).round(), cur)),
      factRow(
          tr3('这面墙一共', 'Осы қабырға барлығы', 'Вся стена', 'This wall in all',
              ky: 'Бул дубал баары', uz: 'Shu devor jami'),
          costCash(whole.round(), cur),
          key: const Key('cost-wall-total'),
          strong: true),
      factRow(_onPlan, '',
          key: const Key('cost-wall-plan'),
          onTap: () => _toPlan(place.floorId, [place.rect])),
    ]);
  }

  /// A second tap on the walls opened in the model: the wall itself.
  bool openTappedWall(SourceRef? source, String part) {
    if (source is! WallSource || costOpen != 'part:$part') return false;
    if (costFor(source.wall).cost == null) return false;
    openCostPage(wallPageOf(source.wall));
    return true;
  }
}

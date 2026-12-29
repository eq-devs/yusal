import 'package:yusal/features/editor/engine/core/analysis/house_analysis.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/geometry/wall_gaps.dart';
import 'package:yusal/features/editor/engine/core/geometry/furniture_rules.dart';

class CheckResult {
  const CheckResult(
      this.ruleId, this.level, this.floorId, this.objectIds, this.message,
      {this.focus});
  final String ruleId;
  final String level;
  final String message;
  final String? floorId;
  final List<String> objectIds;
  final PlanRect? focus;
}

List<CheckResult> runChecks(HouseDocument doc, DerivedHouse derived) {
  final results = <CheckResult>[];
  void add(String rule, String level, String? floor, List<String> ids,
      String message,
      {PlanRect? at}) {
    PlanRect? focus = at;
    String? locatedFloor = floor;
    for (final g in derived.floors) {
      if (at != null) break;
      if (floor != null && g.base.axes.floorId != floor) continue;
      final space = [...g.base.roomGeometry, ...g.base.stairGeometryBase]
          .where((s) => ids.contains(s.id))
          .firstOrNull;
      final opening =
          g.openings.where((p) => ids.contains(p.opening.id)).firstOrNull;
      if (space != null) {
        final p = space.labelAnchor;
        focus = PlanRect(p.x, p.y, p.x, p.y);
        if (rule == 'R02' && space.collapsedCells.isNotEmpty) {
          final c = space.collapsedCells.first;
          final x = (g.base.axes.v[c.i].pos + g.base.axes.v[c.i + 1].pos) / 2;
          final y = (g.base.axes.h[c.j].pos + g.base.axes.h[c.j + 1].pos) / 2;
          focus = PlanRect(x, y, x, y);
        }
        if (rule == 'R06') {
          focus = g.stairs.firstWhere((s) => s.stairId == space.id).opening;
        }
      } else if (opening != null) {
        final u = (opening.start + opening.end) / 2;
        final cross = opening.axis.pos.toDouble();
        focus = opening.axis.dir == AxisDir.H
            ? PlanRect(u, cross, u, cross)
            : PlanRect(cross, u, cross, u);
      } else if (rule == 'R09' && g.base.unassignedCells.isNotEmpty) {
        final c = g.base.unassignedCells.first;
        focus = PlanRect(
            g.base.axes.v[c.i].pos.toDouble(),
            g.base.axes.h[c.j].pos.toDouble(),
            g.base.axes.v[c.i + 1].pos.toDouble(),
            g.base.axes.h[c.j + 1].pos.toDouble());
      }
      if (focus != null) {
        locatedFloor = g.base.axes.floorId;
        break;
      }
    }
    results.add(CheckResult(
        rule, level, locatedFloor, List.unmodifiable(ids), message,
        focus: focus));
  }

  for (var f = 0; f < doc.floors.length; f++) {
    final floor = doc.floors[f];
    final g = derived.floors[f];
    bool touches(OpeningPlacement p, String id) =>
        g.base.edgesOnAxis(p.axis.id).any((e) =>
            e.start.pos < p.end &&
            p.start < e.end.pos &&
            (g.base.owners[e.negative] == id ||
                g.base.owners[e.positive] == id));
    for (final room in floor.rooms) {
      final geometry = g.base.roomsById[room.id]!;
      final min = room.type == RoomType.bedroom
          ? 2700
          : room.type == RoomType.living
              ? 3300
              : 0;
      if (geometry.minClearSpan < min) {
        add('R01', 'suggestion', floor.id, [room.id],
            '${room.name}最窄处净宽  ${(geometry.minClearSpan / 1000).toStringAsFixed(2)} 米，建议不小于 ${(min / 1000).toStringAsFixed(2)} 米。');
      }
      if (geometry.clearArea == 0 || geometry.hasCollapsedCell) {
        add('R02', 'important', floor.id, [room.id],
            '${room.name}这里的墙已经占满了可用空间，净宽为 0。可以加宽这一格，或调整墙厚。');
      }
      final area = room.type == RoomType.bedroom
          ? 8.0
          : room.type == RoomType.bathroom
              ? 2.5
              : 0.0;
      if (geometry.clearArea / 1e6 < area) {
        add('R03', 'suggestion', floor.id, [room.id],
            '${room.name}净面积  ${(geometry.clearArea / 1e6).toStringAsFixed(1)} ㎡，建议至少 $area ㎡。');
      }
      final access = g.openings.any((p) =>
              p.status == 'ok' &&
              p.opening.kind != OpeningKind.window &&
              touches(p, room.id)) ||
          g.base.edges.any((e) =>
              e.kind == 'open' &&
              (g.base.owners[e.negative] == room.id ||
                  g.base.owners[e.positive] == room.id));
      if (!access) {
        add('R04', 'important', floor.id, [room.id],
            '${room.name}还没有门，进不去。可以在墙上加一扇门，或把一段墙设为开放。');
      }
      // Only from the outside. A boiler room may be; a floor of one room
      // has no inside to lead to.
      final inside = g.openings.any((p) =>
              p.status == 'ok' &&
              p.host?.kind != 'exterior' &&
              p.opening.kind != OpeningKind.window &&
              touches(p, room.id)) ||
          g.base.edges.any((e) =>
              e.kind == 'open' &&
              {g.base.owners[e.negative], g.base.owners[e.positive]}
                  .containsAll([room.id]) &&
              g.base.owners[e.negative] != g.base.owners[e.positive]);
      if (access &&
          !inside &&
          room.type != RoomType.boiler &&
          floor.rooms.length + floor.stairs.length > 1) {
        add('R17', 'suggestion', floor.id, [room.id],
            '${room.name}只能从外面进，和屋里不通。可以在内墙上加一扇门。');
      }
      if (room.type == RoomType.bedroom &&
          !g.openings.any((p) =>
              p.status == 'ok' &&
              p.host?.kind == 'exterior' &&
              p.opening.kind != OpeningKind.door &&
              touches(p, room.id))) {
        add('R05', 'suggestion', floor.id, [room.id],
            '${room.name}没有窗，采光和通风会很差。可以在外墙上加一扇窗。');
      }
      if ((room.type == RoomType.kitchen || room.type == RoomType.living) &&
          !g.openings.any((p) =>
              p.status == 'ok' &&
              p.host?.kind == 'exterior' &&
              p.opening.kind != OpeningKind.door &&
              touches(p, room.id))) {
        add('R12', 'suggestion', floor.id, [room.id],
            '${room.name}没有窗，白天也要开灯，做饭的油烟也散不出去。可以在外墙上加一扇窗。');
      }
    }
    // A bathroom door should open to a hall, not to where food is.
    for (final p in g.openings) {
      if (p.status == 'ok' && p.opening.kind != OpeningKind.window) {
        for (final bath
            in floor.rooms.where((r) => r.type == RoomType.bathroom)) {
          for (final other in floor.rooms.where(
              (r) => r.type == RoomType.kitchen || r.type == RoomType.dining)) {
            if (touches(p, bath.id) && touches(p, other.id)) {
              add('R11', 'suggestion', floor.id, [p.opening.id],
                  '${bath.name}的门直接开向${other.name}，气味和卫生都不好。可以把门改到走廊或门厅一侧。');
            }
          }
        }
      }
    }
    for (final stair in g.stairs) {
      final geometry =
          g.base.stairGeometryBase.firstWhere((s) => s.id == stair.stairId);
      if (geometry.clearArea == 0 || geometry.hasCollapsedCell) {
        add('R02', 'important', floor.id, [stair.stairId], '楼梯有空间被墙占满。');
      }
      if (!stair.fits) {
        add('R06', 'important', floor.id, [stair.stairId],
            '楼梯放不下，至少需要 ${(stair.requiredA / 1000).toStringAsFixed(2)} × ${(stair.requiredB / 1000).toStringAsFixed(2)} 米净空间。');
      }
    }
    for (final opening in g.openings) {
      if (opening.status != 'ok') {
        add(
            'R07',
            'important',
            floor.id,
            [opening.opening.id],
            '${switch (opening.status) {
              'tooLong' => '门窗超出了墙段的长度或跨过了墙的交接点。',
              'onOpen' => '门窗放在了开放段上。',
              'noWall' => '门窗所在位置没有墙。',
              _ => '门窗高度超过了本层净高。'
            }}可以删除它，或移到其他墙上。');
      }
    }
    // A door in the outside wall upstairs with nothing to step onto.
    if (f > 0) {
      final balconies = [
        for (final (b, r) in balconiesOn(doc, floor.id))
          if (b.kind == BalconyKind.balcony) (b, r)
      ];
      for (final p in g.openings) {
        if (p.status != 'ok' ||
            p.host?.kind != 'exterior' ||
            p.opening.kind == OpeningKind.window ||
            balconies
                .any((b) => opensOnto(doc, g, p, b.$1, b.$2, whole: true))) {
          continue;
        }
        add('R16', 'important', floor.id, [p.opening.id],
            '${floor.name}外墙上的这扇门外面没有阳台，会踩空。可以加阳台，或把门换成窗。');
      }
    }
    // A door too narrow for a person with a bag, or for furniture.
    for (final p in g.openings) {
      if (p.status != 'ok' || p.opening.kind != OpeningKind.door) continue;
      final entrance = p.opening.id == doc.mainEntranceOpeningId;
      final bath = floor.rooms
          .any((r) => r.type == RoomType.bathroom && touches(p, r.id));
      final min = entrance
          ? 900
          : bath
              ? 600
              : 700;
      if (p.opening.width < min) {
        add('R13', 'suggestion', floor.id, [p.opening.id],
            '${entrance ? '入户门' : '这扇门'}宽 ${(p.opening.width / 1000).toStringAsFixed(2)} 米，偏窄，建议不小于 ${(min / 1000).toStringAsFixed(2)} 米。');
      }
    }
    if (g.base.unassignedCells.isNotEmpty) {
      add('R09', 'suggestion', floor.id, [],
          '${floor.name}还有 ${(g.base.unassignedNominalArea / 1e6).toStringAsFixed(1)} ㎡ 没有划分成房间。');
    }
    // A drawn wall that stops short of the next one leaves both sides one
    // room: what a CAD program reports as a room that is not enclosed.
    if (floor.explicitWalls) {
      for (final gap in findWallGaps(g.base)) {
        add(
            'R14',
            'suggestion',
            floor.id,
            [if (gap.roomId != null) gap.roomId!],
            '${floor.name}有一段墙差 ${(gap.length / 1000).toStringAsFixed(2)} 米没有接上，两边还是同一个房间。可以把墙画到头，需要通道就在墙上开门洞。',
            at: gap.area);
      }
    }
    final ok = g.openings.where((p) => p.status == 'ok').toList();
    for (var i = 0; i < ok.length; i++) {
      for (var j = i + 1; j < ok.length; j++) {
        final a = ok[i];
        final b = ok[j];
        if (a.host?.ref == b.host?.ref &&
            a.start < b.end &&
            b.start < a.end &&
            a.opening.sill < b.opening.sill + b.opening.height &&
            b.opening.sill < a.opening.sill + a.opening.height) {
          add('R10', 'important', floor.id, [a.opening.id, b.opening.id],
              '这两扇门窗在墙上重叠了，可以挪开其中一扇。');
        }
      }
    }
  }
  // Furniture a wall, a stair or the outline runs through.
  for (final floor in doc.floors) {
    final pressed = furniturePressed(doc, floor.id);
    if (pressed.isEmpty) continue;
    final f = pressed.first;
    add('R15', 'suggestion', floor.id, [for (final p in pressed) p.id],
        '有 ${pressed.length} 件家具压在墙上、楼梯上或房子外面，可以把它们挪进房间。',
        at: PlanRect(f.x.toDouble(), f.y.toDouble(), f.right.toDouble(),
            f.top.toDouble()));
  }
  final entrance = derived.floors
      .expand((f) => f.openings)
      .where((p) => p.opening.id == doc.mainEntranceOpeningId)
      .firstOrNull;
  if (entrance == null) {
    add('R08', 'important', null, [], '还没有指定主入口，可以在首层外墙的门上设置。');
  } else if (!derived.floors.first.openings.contains(entrance) ||
      entrance.status != 'ok' ||
      entrance.host?.kind != 'exterior') {
    add('R08', 'important', null, [entrance.opening.id], '主入口需要是首层外墙上的有效门。');
  }
  final order = {for (var i = 0; i < results.length; i++) results[i]: i};
  results.sort((a, b) {
    final c = a.ruleId.compareTo(b.ruleId);
    return c != 0 ? c : order[a]!.compareTo(order[b]!);
  });
  return List.unmodifiable(results);
}

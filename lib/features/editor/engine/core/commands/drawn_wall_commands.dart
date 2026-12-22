import 'dart:math' as math;
import 'package:yusal/features/editor/engine/core/axis/axis_resolver.dart';
import 'package:yusal/features/editor/engine/core/canonicalization/room_canonicalizer.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/geometry/opening_constraints.dart';
import 'package:yusal/features/editor/engine/core/validation/document_validator.dart';
import 'package:yusal/features/editor/engine/core/commands/design_commands.dart';
import 'package:yusal/features/editor/engine/core/commands/room_commands.dart';

HouseDocument _replaceFloor(HouseDocument doc, Floor floor,
        {AxisSystem? axes, bool clearEntrance = false}) =>
    HouseDocument(
        // Independent walls need 2; a hip roof or cut-outs keep 4.
        meta: doc.meta,
        defaults: doc.defaults,
        footprint: doc.footprint,
        axes: axes ?? doc.axes,
        floors: [for (final f in doc.floors) f.id == floor.id ? floor : f],
        roof: doc.roof,
        mainEntranceOpeningId:
            clearEntrance ? null : doc.mainEntranceOpeningId);

/// Materialize the existing layout once. Legacy room boundaries, opening
/// anchors and physical coordinates remain unchanged during conversion.
HouseDocument enableWallDrawing(
    HouseDocument doc, String floorId, String Function() newId) {
  final floor = doc.floors.firstWhere((f) => f.id == floorId);
  if (floor.explicitWalls) return doc;
  final base = deriveFloorBase(doc, floorId);
  return _replaceFloor(
      doc,
      Floor(
          id: floor.id,
          name: floor.name,
          height: floor.height,
          explicitWalls: true,
          rooms: floor.rooms,
          openings: floor.openings,
          stairs: floor.stairs,
          outside: floor.outside,
          wallOverrides: [
            for (final w in floor.wallOverrides)
              if (w is OpenWall ||
                  base.axes.all
                          .firstWhere((a) => a.id == w.anchor.axisId)
                          .kind ==
                      'boundary')
                w,
            for (final wall in base.wallSegments)
              if (wall.axis.kind != 'boundary')
                SolidWall(
                    id: newId(),
                    anchor: wall.ref.anchor,
                    value: wall.thickness.round())
          ]));
}

/// Flood-fill the planar cells through all edges without a physical wall.
/// Closed chains become spaces; unfinished short partitions do not create
/// spurious rooms. Largest surviving overlaps retain names, types and IDs.
HouseDocument recognizeWallRooms(
    HouseDocument doc, String floorId, String Function() newId,
    {Map<String, List<({double x, double y})>> preferred = const {},
    bool keepUnassigned = false,
    bool preserveOpenZones = true}) {
  final floor = doc.floors.firstWhere((f) => f.id == floorId);
  if (!floor.explicitWalls) return doc;
  final base = deriveFloorBase(doc, floorId);
  final axes = base.axes;
  final stairs = floor.stairs.map((s) => s.id).toSet();
  if (axes.v.length > maxExplicitAxesPerDirection + 2 ||
      axes.h.length > maxExplicitAxesPerDirection + 2) {
    throw const FormatException('墙体坐标过多，请整理布局后再继续');
  }
  final remaining = <Cell>{
    for (var j = 0; j < axes.ny; j++)
      for (var i = 0; i < axes.nx; i++)
        if (!stairs.contains(base.owners[Cell(i, j)]) &&
            !base.outside.contains(Cell(i, j)))
          Cell(i, j)
  };
  final adjacency = <Cell, Set<Cell>>{};
  for (final e in base.edges) {
    if (e.hasWall || e.negative == null || e.positive == null) continue;
    // Legacy open-plan zones retain their distinct room metadata.
    if (preserveOpenZones &&
        e.kind == 'open' &&
        base.owners[e.negative] != null &&
        base.owners[e.positive] != null &&
        base.owners[e.negative] != base.owners[e.positive]) {
      continue;
    }
    (adjacency[e.negative!] ??= {}).add(e.positive!);
    (adjacency[e.positive!] ??= {}).add(e.negative!);
  }
  final groups = <Set<Cell>>[];
  while (remaining.isNotEmpty) {
    final pending = <Cell>[remaining.first];
    final group = <Cell>{};
    remaining.remove(pending.first);
    while (pending.isNotEmpty) {
      final c = pending.removeLast();
      group.add(c);
      for (final n in adjacency[c] ?? <Cell>{}) {
        if (remaining.remove(n)) pending.add(n);
      }
    }
    groups.add(group);
  }
  groups.sort((a, b) {
    double area(Set<Cell> cells) => cells.fold(
        0,
        (sum, c) =>
            sum +
            (axes.v[c.i + 1].pos - axes.v[c.i].pos) *
                (axes.h[c.j + 1].pos - axes.h[c.j].pos));
    return area(b).compareTo(area(a));
  });
  // Each old room goes to the space it best matches, best matches first
  // (seeds, then shared area), not to the first big space that touches
  // it: a wall moved between two rooms must not hand one room's name to
  // its neighbour's space.
  final roomCells = <String, Set<Cell>>{};
  final pairs = <({int group, Room room, int seeds, double overlap})>[];
  for (var g = 0; g < groups.length; g++) {
    final group = groups[g];
    for (final room in floor.rooms) {
      final cells =
          roomCells[room.id] ??= regionCells(axes, room.regions).cells;
      var overlap = 0.0;
      for (final c in group.intersection(cells)) {
        overlap += (axes.v[c.i + 1].pos - axes.v[c.i].pos) *
            (axes.h[c.j + 1].pos - axes.h[c.j].pos);
      }
      final seeds = (preferred[room.id] ?? []).where((p) {
        final i = axes.v.indexWhere((a) => a.pos > p.x) - 1;
        final j = axes.h.indexWhere((a) => a.pos > p.y) - 1;
        return group.contains(Cell(i, j));
      }).length;
      if (seeds > 0 || overlap > 0) {
        pairs.add((group: g, room: room, seeds: seeds, overlap: overlap));
      }
    }
  }
  pairs.sort((a, b) => a.seeds != b.seeds
      ? b.seeds.compareTo(a.seeds)
      : a.overlap != b.overlap
          ? b.overlap.compareTo(a.overlap)
          : a.group.compareTo(b.group));
  final owner = <int, Room>{};
  final taken = <String>{};
  for (final p in pairs) {
    if (owner.containsKey(p.group) || taken.contains(p.room.id)) continue;
    owner[p.group] = p.room;
    taken.add(p.room.id);
  }
  final rooms = <Room>[];
  for (var g = 0; g < groups.length; g++) {
    final prior = owner[g];
    if (prior == null && keepUnassigned) continue;
    rooms.add(Room(
        id: prior?.id ?? newId(),
        name: prior?.name ?? roomNames[RoomType.custom]!,
        type: prior?.type ?? RoomType.custom,
        regions: canonicalizeCells(axes, groups[g]).regions));
  }
  return _replaceFloor(
      doc,
      Floor(
          id: floor.id,
          name: floor.name,
          height: floor.height,
          explicitWalls: true,
          rooms: rooms,
          wallOverrides: floor.wallOverrides,
          openings: floor.openings,
          stairs: floor.stairs,
          outside: floor.outside));
}

/// Whether [syncRoomWalls] leaves a floor alone when its geometry is the
/// same as before. A test turns it off to compare the two.
bool skipUnchangedFloors = true;

/// Keep room-based tools usable after upgrading to physical wall segments.
/// Preserve unfinished partitions; materialize new boundaries and remove only
/// the boundaries that a room edit actually merged.
HouseDocument syncRoomWalls(HouseDocument before, HouseDocument after,
    String floorId, String Function() newId) {
  final floor = after.floors.firstWhere((f) => f.id == floorId);
  if (!floor.explicitWalls) return after;
  final old = deriveFloorBase(before, floorId);
  final current = deriveFloorBase(after, floorId);
  // The same geometry object means nothing this floor's walls and rooms
  // are made from has changed, so there is nothing to bring in line: an
  // edit to one floor leaves the others alone.
  if (skipUnchangedFloors && identical(old, current)) return after;
  final natural = _replaceFloor(
      after,
      Floor(
          id: floor.id,
          name: floor.name,
          height: floor.height,
          rooms: floor.rooms,
          wallOverrides: [
            for (final w in floor.wallOverrides)
              if (w is! SolidWall) w
          ],
          openings: floor.openings,
          stairs: floor.stairs,
          outside: floor.outside));
  final wanted = deriveFloorBase(natural, floorId);
  String? oldOwner(Cell? c) {
    if (c == null) return null;
    final x = (current.axes.v[c.i].pos + current.axes.v[c.i + 1].pos) / 2;
    final y = (current.axes.h[c.j].pos + current.axes.h[c.j + 1].pos) / 2;
    final i = old.axes.v.indexWhere((a) => a.pos > x) - 1;
    final j = old.axes.h.indexWhere((a) => a.pos > y) - 1;
    return old.owners[Cell(i, j)];
  }

  final edges = <UnitEdge>[];
  for (var i = 0; i < current.edges.length; i++) {
    final e = current.edges[i];
    final n = current.owners[e.negative];
    final p = current.owners[e.positive];
    if (e.axis.kind == 'boundary') continue;
    final wasBoundary = oldOwner(e.negative) != oldOwner(e.positive);
    if (e.hasWall && !(wasBoundary && n == p)) {
      edges.add(e);
    } else if (wanted.edges[i].hasWall && n != p) {
      edges.add(wanted.edges[i]);
    }
  }
  // Low walls divide no room, so no room edit makes or removes one: they
  // are carried over as they are, ahead of the walls that do.
  final originals =
      floor.wallOverrides.whereType<SolidWall>().where((w) => !w.low).toList();
  // Where each wall runs, found once instead of for every edge tried
  // against it.
  final runs = Map<SolidWall, ResolvedChain?>.identity();
  ResolvedChain run(SolidWall w) =>
      (runs[w] ??= resolveAnchor(current.axes, w.anchor).chain)!;
  final used = <String>{};
  final walls = <WallOverride>[
    for (final w in floor.wallOverrides)
      if (w is OpenWall ||
          (w is SolidWall && w.low) ||
          (w is! SolidWall &&
              current.axes.all
                      .firstWhere((a) => a.id == w.anchor.axisId)
                      .kind ==
                  'boundary'))
        w
  ];
  var group = <UnitEdge>[];
  void flush() {
    if (group.isEmpty) return;
    final first = group.first;
    final last = group.last;
    final prior = originals.where((w) {
      final c = run(w);
      return c.carrier.id == first.axis.id &&
          c.startPos <= first.start.pos &&
          c.endPos >= last.end.pos &&
          !used.contains(w.id);
    }).firstOrNull;
    final id = prior?.id ?? newId();
    used.add(id);
    walls.add(SolidWall(
        id: id,
        anchor: BoundaryAnchor(
            axisId: first.axis.id,
            startAxisId: first.start.id,
            endAxisId: last.end.id),
        value: first.thickness.round()));
    group = [];
  }

  final owning = <UnitEdge, String?>{};
  String? originalId(UnitEdge edge) => owning.containsKey(edge)
      ? owning[edge]
      : owning[edge] = originals
          .where((w) {
            final c = run(w);
            return c.carrier.id == edge.axis.id &&
                c.startPos <= edge.start.pos &&
                c.endPos >= edge.end.pos;
          })
          .firstOrNull
          ?.id;
  for (final e in edges) {
    if (group.isNotEmpty &&
        (group.last.axis.id != e.axis.id ||
            group.last.end.pos != e.start.pos ||
            group.last.thickness != e.thickness ||
            originalId(group.last) != originalId(e))) {
      flush();
    }
    group.add(e);
  }
  flush();
  return recognizeWallRooms(
      _replaceFloor(
          after,
          Floor(
              id: floor.id,
              name: floor.name,
              height: floor.height,
              explicitWalls: true,
              rooms: floor.rooms,
              wallOverrides: walls,
              openings: floor.openings,
              stairs: floor.stairs,
              outside: floor.outside)),
      floorId,
      newId,
      keepUnassigned: true);
}

/// Move one physical wall sideways to [args]['pos'] and keep every wall that
/// ends on it attached by stretching or shortening that wall. Walls that only
/// grow are updated first so that rooms never open up mid-transaction (which
/// would lose their names); shrinking walls follow the moved wall.
EditResult moveDrawnWall(HouseDocument original, Map<String, dynamic> args,
    String Function() newId) {
  try {
    final floorId = args['floorId'] as String;
    final doc = enableWallDrawing(original, floorId, newId);
    final floor = doc.floors.firstWhere((f) => f.id == floorId);
    final axes = resolveFloorAxes(doc, floorId)!;
    final solids = floor.wallOverrides.whereType<SolidWall>().toList();
    final wallId = args['wallId'] as String?;
    final anchor = args['anchor'] as BoundaryAnchor?;
    final target = solids
        .where((w) => wallId != null ? w.id == wallId : w.anchor == anchor)
        .firstOrNull;
    if (target == null) return const EditResult(null, '找不到这段墙，请重新选择');
    final chain = resolveAnchor(axes, target.anchor).chain!;
    final from = chain.carrier.pos;
    final to = args['pos'] as int;
    if (from == to) return EditResult(original, null);
    final vertical = chain.carrier.dir == AxisDir.V;
    Map<String, dynamic> wall(String id, bool v, int carrier, int lo, int hi) =>
        {
          'floorId': floorId,
          'wallId': id,
          'x0': v ? carrier : lo,
          'y0': v ? lo : carrier,
          'x1': v ? carrier : hi,
          'y1': v ? hi : carrier
        };
    final grow = <Map<String, dynamic>>[];
    final shrink = <Map<String, dynamic>>[];
    for (final w in solids) {
      if (w.id == target.id) continue;
      final c = resolveAnchor(axes, w.anchor).chain!;
      if (c.carrier.dir == chain.carrier.dir ||
          c.carrier.pos < chain.startPos ||
          c.carrier.pos > chain.endPos) {
        continue;
      }
      final atStart = c.startPos == from;
      final atEnd = c.endPos == from;
      if (!atStart && !atEnd) continue;
      // At the moved wall's own end, a line that continues past it is a
      // through wall the end simply slides along, not an attached wall.
      if ((c.carrier.pos == chain.startPos || c.carrier.pos == chain.endPos) &&
          solids.any((o) {
            if (o.id == w.id || o.id == target.id) return false;
            final other = resolveAnchor(axes, o.anchor).chain!;
            return other.carrier.id == c.carrier.id &&
                (atStart ? other.endPos == from : other.startPos == from);
          })) {
        continue;
      }
      final lo = atStart ? to : c.startPos;
      final hi = atEnd ? to : c.endPos;
      if (hi - lo < 300) return const EditResult(null, '相连的墙会短于 0.30 米，请少移动一些');
      (hi - lo > c.endPos - c.startPos ? grow : shrink)
          .add(wall(w.id, !vertical, c.carrier.pos, lo, hi));
    }
    final moved = wall(target.id, vertical, to, chain.startPos, chain.endPos);
    String? firstError;
    for (final order in [
      [...grow, moved, ...shrink],
      [moved, ...grow, ...shrink]
    ]) {
      var current = doc;
      String? error;
      for (final step in order) {
        final result = editDrawnWall(current, 'UpdateDrawnWall', step, newId);
        if (!result.accepted) {
          error = result.error;
          break;
        }
        current = result.document!;
      }
      // A wall moved must not open one room into the next: every room
      // the floor had is still there, on its own.
      if (error == null) {
        final before = {for (final r in floor.rooms) r.id};
        final after = {
          for (final r
              in current.floors.firstWhere((f) => f.id == floorId).rooms)
            r.id
        };
        if (before.difference(after).isEmpty || args['joinRooms'] == true) {
          return EditResult(current, null);
        }
        error = '这样移动会把两个房间连成一间，请少移一些或先调整旁边的墙';
      }
      firstError ??= error;
      if (grow.isEmpty) break;
    }
    return EditResult(null, firstError);
  } on FormatException catch (e) {
    return EditResult(null, e.message);
  }
}

/// [doc] without those of the floor's own axes in [candidates] that no
/// room, stair, wall or opening of any floor refers to any more.
HouseDocument _withoutUnusedAxes(
    HouseDocument doc, String floorId, Set<String> candidates) {
  final refs = <String>{};
  void rect(AxisRectangle r) => refs.addAll([r.x0, r.x1, r.y0, r.y1]);
  void wallAnchor(BoundaryAnchor a) =>
      refs.addAll([a.axisId, a.startAxisId, a.endAxisId]);
  for (final f in doc.floors) {
    for (final r in f.rooms) {
      for (final region in r.regions) {
        rect(region);
      }
    }
    for (final s in f.stairs) {
      rect(s.region);
    }
    for (final w in f.wallOverrides) {
      wallAnchor(w.anchor);
    }
    for (final o in f.openings) {
      wallAnchor(o.anchor);
    }
  }
  return _replaceFloor(doc, doc.floors.firstWhere((f) => f.id == floorId),
      axes: AxisSystem(global: doc.axes.global, floor: [
        for (final a in doc.axes.floor)
          if (a.floorId != floorId ||
              !candidates.contains(a.id) ||
              refs.contains(a.id))
            a
      ]));
}

/// Insert or alter one physical wall as a single transaction. Endpoints share
/// existing axes when exact; new coordinates are local to this floor.
EditResult editDrawnWall(HouseDocument original, String kind,
    Map<String, dynamic> args, String Function() newId) {
  try {
    final floorId = args['floorId'] as String;
    var doc = enableWallDrawing(original, floorId, newId);
    var floor = doc.floors.firstWhere((f) => f.id == floorId);
    final oldAxes = resolveFloorAxes(doc, floorId)!;
    List<OpeningPlacement>? openingsBefore;
    List<OpeningPlacement> originalOpenings() =>
        openingsBefore ??= documentOpenings(original, floorId: floorId);
    final walls = [...floor.wallOverrides];
    final wallId = args['wallId'] as String?;
    final targetAnchor = args['anchor'] as BoundaryAnchor?;
    final prior = walls
        .whereType<SolidWall>()
        .where((w) => wallId != null
            ? w.id == wallId
            : targetAnchor != null && w.anchor == targetAnchor)
        .firstOrNull;
    if (kind != 'AddDrawnWall' && prior == null) {
      return const EditResult(null, '找不到这段墙，请重新选择');
    }
    final oldChain =
        prior == null ? null : resolveAnchor(oldAxes, prior.anchor).chain!;
    // No height given keeps the wall as high as it was; 0 or less makes
    // it a wall to the ceiling again.
    final givenHeight = (args['height'] as num?)?.round();
    final height = givenHeight == null
        ? prior?.height
        : givenHeight <= 0
            ? null
            : givenHeight;
    if (height != null && (height < lowWallMin || height > lowWallMax)) {
      return const EditResult(null, '矮墙高度必须在 0.30 到 2.10 米之间');
    }
    if (kind == 'UpdateDrawnWall' && oldChain != null) {
      final x0 = args['x0'] as int;
      final y0 = args['y0'] as int;
      final x1 = args['x1'] as int;
      final y1 = args['y1'] as int;
      final vertical = oldChain.carrier.dir == AxisDir.V;
      if ((vertical
              ? x0 == x1 && x0 == oldChain.carrier.pos
              : y0 == y1 && y0 == oldChain.carrier.pos) &&
          math.min(vertical ? y0 : x0, vertical ? y1 : x1) ==
              oldChain.startPos &&
          math.max(vertical ? y0 : x0, vertical ? y1 : x1) == oldChain.endPos &&
          height == prior!.height) {
        return EditResult(original, null);
      }
    }
    if (prior != null) walls.remove(prior);
    final localAxes = [...doc.axes.floor];
    final coords = <String, String>{
      for (final a in oldAxes.all) '${a.dir.name}:${a.pos}': a.id
    };
    String coordinate(AxisDir dir, int value) {
      final limit =
          dir == AxisDir.V ? doc.footprint.width : doc.footprint.depth;
      if (value < 0 || value > limit) throw const FormatException('墙体必须在房屋范围内');
      final key = '${dir.name}:$value';
      if (coords.containsKey(key)) return coords[key]!;
      final id = newId();
      coords[key] = id;
      localAxes.add(FloorAxis(id: id, floorId: floorId, dir: dir, pos: value));
      return id;
    }

    BoundaryAnchor? anchor;
    int? lo;
    int? hi;
    int? carrier;
    AxisDir? direction;
    if (kind != 'DeleteDrawnWall') {
      final x0 = args['x0'] as int;
      final y0 = args['y0'] as int;
      final x1 = args['x1'] as int;
      final y1 = args['y1'] as int;
      if ((x0 == x1) == (y0 == y1)) return const EditResult(null, '请拉出一段横墙或竖墙');
      direction = x0 == x1 ? AxisDir.V : AxisDir.H;
      lo = math.min(
          direction == AxisDir.V ? y0 : x0, direction == AxisDir.V ? y1 : x1);
      hi = math.max(
          direction == AxisDir.V ? y0 : x0, direction == AxisDir.V ? y1 : x1);
      carrier = direction == AxisDir.V ? x0 : y0;
      if (hi - lo < 300) return const EditResult(null, '墙长至少 0.30 米');
      anchor = BoundaryAnchor(
          axisId: coordinate(direction, carrier),
          startAxisId:
              coordinate(direction == AxisDir.V ? AxisDir.H : AxisDir.V, lo),
          endAxisId:
              coordinate(direction == AxisDir.V ? AxisDir.H : AxisDir.V, hi));
      if (anchor.axisId.startsWith('@')) {
        return const EditResult(null, '外墙请通过房屋长宽调整');
      }
      for (final w in [...walls]) {
        final c = resolveAnchor(oldAxes, w.anchor).chain!;
        if (c.carrier.dir == direction &&
            c.carrier.pos == carrier &&
            c.startPos < hi &&
            lo < c.endPos) {
          if (w is! OpenWall) {
            return const EditResult(null, '这段位置已有墙体，请拖动端点延长已有墙');
          }
          walls.remove(w);
          if (c.startPos < lo) {
            walls.add(OpenWall(
                id: w.id,
                anchor: BoundaryAnchor(
                    axisId: w.anchor.axisId,
                    startAxisId: w.anchor.startAxisId,
                    endAxisId: anchor.startAxisId)));
          }
          if (hi < c.endPos) {
            walls.add(OpenWall(
                id: c.startPos < lo ? newId() : w.id,
                anchor: BoundaryAnchor(
                    axisId: w.anchor.axisId,
                    startAxisId: anchor.endAxisId,
                    endAxisId: w.anchor.endAxisId)));
          }
        }
      }
      for (final stair in floor.stairs) {
        final r = resolveRect(oldAxes, stair.region).rect!;
        if (direction == AxisDir.V
            ? carrier > r.left &&
                carrier < r.right &&
                lo < r.top &&
                hi > r.bottom
            : carrier > r.bottom &&
                carrier < r.top &&
                lo < r.right &&
                hi > r.left) {
          return const EditResult(null, '墙体不能穿过楼梯');
        }
      }
      final placed = identical(doc, original)
          ? originalOpenings()
          : deriveOpenings(doc, deriveFloorBase(doc, floorId), floorId);
      final moved = <String, (OpeningPosition, int?)>{};
      for (final opening in placed) {
        if (opening.status == 'ok' &&
            opening.axis.dir != direction &&
            carrier > opening.start &&
            carrier < opening.end &&
            lo <= opening.axis.pos &&
            hi >= opening.axis.pos) {
          // The new wall would meet the wall it runs into where a door or
          // window is: the opening slides along its wall to clear it, to
          // the side most of it is on, else the other side.
          final shift = _clearOpening(opening, placed, carrier,
              (prior?.value ?? doc.defaults.innerWallThickness) / 2, oldAxes);
          if (shift == null) {
            return EditResult(
                null,
                opening.opening is DoorOpening
                    ? '墙会碰到一扇门，门旁边没有地方挪开，请先移走这扇门'
                    : '墙会碰到一扇窗，窗旁边没有地方挪开，请先移走这扇窗');
          }
          moved[opening.opening.id] = shift;
        }
      }
      if (moved.isNotEmpty) {
        floor = floor.copyWith(openings: [
          for (final o in floor.openings)
            if (moved[o.id] case (final at, final width)?)
              openingMovedTo(o, at, width: width)
            else
              o
        ]);
      }
      walls.add(SolidWall(
          id: prior?.id ?? newId(),
          anchor: anchor,
          value: prior?.value ?? doc.defaults.innerWallThickness,
          height: height));
    }
    final rehosted = _rehostOpenings(floor, oldAxes, oldChain, kind, height,
        args['deleteHostedObjects'] == true, lo, hi, anchor);
    if (rehosted.error != null) return EditResult(null, rehosted.error);
    final opens = rehosted.openings;
    final removed = rehosted.removed;
    doc = _replaceFloor(
        doc,
        Floor(
            id: floor.id,
            name: floor.name,
            height: floor.height,
            explicitWalls: true,
            rooms: floor.rooms,
            wallOverrides: walls,
            openings: opens,
            stairs: floor.stairs,
            outside: floor.outside),
        clearEntrance: removed.contains(doc.mainEntranceOpeningId),
        axes: AxisSystem(global: doc.axes.global, floor: localAxes));
    final preferred = <String, List<({double x, double y})>>{};
    if (oldChain != null &&
        kind == 'UpdateDrawnWall' &&
        direction == oldChain.carrier.dir) {
      final oldBase = deriveFloorBase(original, floorId);
      final alongShift = lo! - oldChain.startPos;
      for (final e in oldBase.edges.where((e) =>
          e.axis.id == oldChain.carrier.id &&
          e.start.pos >= oldChain.startPos &&
          e.end.pos <= oldChain.endPos)) {
        final along = (e.start.pos + e.end.pos) / 2 + alongShift;
        for (final side in [(-1, e.negative), (1, e.positive)]) {
          final id = oldBase.owners[side.$2];
          if (id == null) continue;
          final cross = carrier! + side.$1.toDouble();
          (preferred[id] ??= []).add(direction == AxisDir.V
              ? (x: cross, y: along)
              : (x: along, y: cross));
        }
      }
    }
    doc = recognizeWallRooms(doc, floorId, newId, preferred: preferred);
    if (oldChain != null) {
      final candidates = {
        oldChain.carrier.id,
        prior!.anchor.startAxisId,
        prior.anchor.endAxisId
      };
      doc = _withoutUnusedAxes(doc, floorId, candidates);
    }
    final errors = validateHouse(doc);
    if (errors.isNotEmpty) return EditResult(null, errors.first.message);
    if (height != null &&
        deriveFloorBase(doc, floorId).edges.any((e) =>
            e.kind == 'exterior' &&
            e.axis.dir == direction &&
            e.axis.pos == carrier &&
            e.start.pos < hi! &&
            lo! < e.end.pos)) {
      return const EditResult(null, '外墙上不能做矮墙');
    }
    // Only this floor's walls, openings and local axes changed, so doors
    // and windows on other floors keep their state by construction.
    final healthy = originalOpenings()
        .where((o) => o.status == 'ok')
        .map((o) => o.opening.id)
        .toSet();
    if (documentOpenings(doc, floorId: floorId)
        .any((o) => healthy.contains(o.opening.id) && o.status != 'ok')) {
      return const EditResult(null, '此调整会影响已有门窗，请避开门窗位置');
    }
    return EditResult(doc, null);
  } on FormatException catch (e) {
    return EditResult(null, e.message);
  }
}

/// Make a drawn wall a low wall of [args]['height'] millimetres, or a wall
/// to the ceiling again when the height is 0. The wall stays where it is.
EditResult setDrawnWallHeight(HouseDocument original, Map<String, dynamic> args,
    String Function() newId) {
  try {
    final floorId = args['floorId'] as String;
    final floor = original.floors.firstWhere((f) => f.id == floorId);
    final wallId = args['wallId'] as String?;
    final anchor = args['anchor'] as BoundaryAnchor?;
    final target = floor.wallOverrides
        .whereType<SolidWall>()
        .where((w) => wallId != null ? w.id == wallId : w.anchor == anchor)
        .firstOrNull;
    if (target == null) return const EditResult(null, '找不到这段墙，请重新选择');
    final chain =
        resolveAnchor(resolveFloorAxes(original, floorId)!, target.anchor)
            .chain!;
    final vertical = chain.carrier.dir == AxisDir.V;
    return editDrawnWall(
        original,
        'UpdateDrawnWall',
        {
          'floorId': floorId,
          'wallId': target.id,
          'x0': vertical ? chain.carrier.pos : chain.startPos,
          'y0': vertical ? chain.startPos : chain.carrier.pos,
          'x1': vertical ? chain.carrier.pos : chain.endPos,
          'y1': vertical ? chain.endPos : chain.carrier.pos,
          'height': (args['height'] as num).round(),
        },
        newId);
  } on FormatException catch (e) {
    return EditResult(null, e.message);
  }
}

/// Keeps the openings of [floor] that the edited wall does not host, and
/// moves or removes the ones it does.
({List<Opening> openings, Set<String> removed, String? error}) _rehostOpenings(
    Floor floor,
    ResolvedAxes oldAxes,
    ResolvedChain? oldChain,
    String kind,
    int? height,
    bool deleteHosted,
    int? lo,
    int? hi,
    BoundaryAnchor? anchor) {
  final opens = <Opening>[];
  final removed = <String>{};
  for (final o in floor.openings) {
    final c = resolveAnchor(oldAxes, o.anchor).chain!;
    final start = switch (o.position) {
      CenterPosition() => (c.startPos + c.endPos - o.width) / 2,
      FromStartPosition(:final d) => c.startPos + d.toDouble(),
      FromEndPosition(:final d) => c.endPos - d - o.width.toDouble()
    };
    final hosted = oldChain != null &&
        c.carrier.id == oldChain.carrier.id &&
        start < oldChain.endPos &&
        start + o.width > oldChain.startPos;
    if (!hosted) {
      opens.add(o);
      continue;
    }
    if (kind != 'DeleteDrawnWall' && height != null) {
      return (openings: opens, removed: removed, error: '矮墙上不能有门窗，请先移走这面墙上的门窗');
    }
    if (kind == 'DeleteDrawnWall') {
      if (!deleteHosted) {
        return (openings: opens, removed: removed, error: '删除墙体会移除其门窗，请确认后再删除');
      }
      removed.add(o.id);
      continue;
    }
    final shift = lo! - oldChain.startPos;
    final translated = hi! - oldChain.endPos == shift ? shift : 0;
    final offset = (start + translated - lo).round();
    if (offset < 0 || offset + o.width > hi - lo) {
      return (openings: opens, removed: removed, error: '墙体调整后无法容纳已有门窗');
    }
    final p = FromStartPosition(offset);
    opens.add(switch (o) {
      DoorOpening() => DoorOpening(
          id: o.id,
          anchor: anchor!,
          position: p,
          width: o.width,
          height: o.height,
          sill: o.sill,
          hinge: o.hinge,
          opensTo: o.opensTo),
      WindowOpening() => WindowOpening(
          id: o.id,
          anchor: anchor!,
          position: p,
          width: o.width,
          height: o.height,
          sill: o.sill),
      SlidingOpening() => SlidingOpening(
          id: o.id,
          anchor: anchor!,
          position: p,
          width: o.width,
          height: o.height,
          sill: o.sill)
    });
  }
  return (openings: opens, removed: removed, error: null);
}

/// Where [opening] goes so a wall of half thickness [half] on [carrier]
/// meets its wall beside it rather than through it: 100 mm clear of the
/// wall's face, on the side most of it is on, else the other side, else
/// (a window) narrowed to fit on its own side, with its new width; null
/// when neither side has room on its wall or another opening is there.
(OpeningPosition, int?)? _clearOpening(OpeningPlacement opening,
    List<OpeningPlacement> all, num carrier, double half, ResolvedAxes axes) {
  final chain = resolveAnchor(axes, opening.opening.anchor).chain!;
  final width = opening.end - opening.start;
  final centre = (opening.start + opening.end) / 2;
  final below = carrier - half - 100 - width;
  final above = carrier + half + 100;
  for (final start in centre < carrier ? [below, above] : [above, below]) {
    final end = start + width;
    if (start < chain.startPos + 100 || end > chain.endPos - 100) continue;
    final clash = all.any((o) =>
        o.opening.id != opening.opening.id &&
        o.axis.id == opening.axis.id &&
        o.start < end + 100 &&
        start - 100 < o.end);
    if (clash) continue;
    return (FromStartPosition((start - chain.startPos).round()), null);
  }
  // No room to slide it whole: a window narrows to the room it has on
  // its own side of the wall (down to 600 mm); a door keeps its width.
  if (opening.opening is DoorOpening) return null;
  final ownSide = centre < carrier;
  var lo = ownSide ? chain.startPos + 100.0 : carrier + half + 100;
  var hi = ownSide ? carrier - half - 100 : chain.endPos - 100.0;
  for (final o in all) {
    if (o.opening.id == opening.opening.id || o.axis.id != opening.axis.id) {
      continue;
    }
    if (o.end + 100 <= centre && o.end + 100 > lo) lo = o.end + 100;
    if (o.start - 100 >= centre && o.start - 100 < hi) hi = o.start - 100;
  }
  final room = ((hi - lo) / 10).floor() * 10;
  if (room < 600) return null;
  final narrower = math.min(room, width.round());
  final start = ownSide ? hi - narrower : lo;
  return (FromStartPosition((start - chain.startPos).round()), narrower);
}

/// A side of a room, as the plan is drawn: x to the right, y up.
enum RoomSide {
  left,
  right,
  bottom,
  top;

  /// Moved along x: its wall is upright on the plan.
  bool get horizontal => this == left || this == right;

  /// The side with the greater x or y.
  bool get high => this == right || this == top;
}

/// The inner wall on one side of a room, and how far it can go: the room
/// and the rooms behind the wall each keep [RoomSideLine.least] clear.
class RoomSideLine {
  const RoomSideLine(
      {required this.side,
      required this.pos,
      required this.half,
      required this.face,
      required this.from,
      required this.to,
      required this.min,
      required this.max});

  /// The narrowest a room is left by moving a wall, mm clear: a person
  /// still walks through. A room already narrower keeps what it has.
  static const least = 900;

  final RoomSide side;

  /// Where the wall's axis is, and half its thickness.
  final int pos;
  final double half;

  /// The room's face on the opposite side: clear sizes run from here.
  final double face;

  /// Where the side runs along the wall: the room's clear extent.
  final double from;
  final double to;

  /// The range [pos] may take.
  final int min;
  final int max;

  /// The room's clear size with the wall at [at].
  int clearAt(int at) => ((at - face).abs() - half).round();
}

/// The part of a room its size is read from: its largest clear rectangle.
PlanRect? _mainRect(FloorBase base, String roomId) {
  final rects =
      base.roomGeometry.where((g) => g.id == roomId).firstOrNull?.clearRects;
  if (rects == null || rects.isEmpty) return null;
  return rects.reduce((a, b) => a.area >= b.area ? a : b);
}

/// The inner wall whose face is [side] of a room clear in [clear]; null
/// where that side is an outer wall.
WallSegment? _wallOnSide(FloorBase base, PlanRect clear, RoomSide side) {
  final h = side.horizontal;
  final face = switch (side) {
    RoomSide.left => clear.left,
    RoomSide.right => clear.right,
    RoomSide.bottom => clear.bottom,
    RoomSide.top => clear.top,
  };
  final lo = h ? clear.bottom : clear.left;
  final hi = h ? clear.top : clear.right;
  final sign = side.high ? 1 : -1;
  return base.wallSegments
      .where((w) =>
          w.axis.kind != 'boundary' &&
          w.axis.dir == (h ? AxisDir.V : AxisDir.H) &&
          (w.axis.pos - sign * w.thickness / 2 - face).abs() < 2 &&
          w.start.pos < hi - 1 &&
          w.end.pos > lo + 1)
      .firstOrNull;
}

/// The sides of room [roomId] that can be moved, with how far each goes.
/// Outer walls are not among them: they are the house's size.
List<RoomSideLine> roomSideLines(FloorBase base, String roomId) {
  final clear = _mainRect(base, roomId);
  if (clear == null) return const [];
  final lines = <RoomSideLine>[];
  for (final side in RoomSide.values) {
    final wall = _wallOnSide(base, clear, side);
    if (wall == null) continue;
    final h = side.horizontal;
    final from = h ? clear.bottom : clear.left;
    final to = h ? clear.top : clear.right;
    final near = h ? clear.left : clear.bottom;
    final far = h ? clear.right : clear.top;
    final half = wall.thickness / 2;
    final sign = side.high ? 1 : -1;
    final face = side.high ? near : far;
    double kept(double size) => math.min(size, RoomSideLine.least.toDouble());
    // How far in: until the room itself is at its least.
    final inner = face + sign * (kept(far - near) + half);
    // How far out: until the first room behind the wall is at its least.
    final ends = h ? base.axes.v : base.axes.h;
    var outer = side.high
        ? ends.last.pos - RoomSideLine.least - half
        : ends.first.pos + RoomSideLine.least + half;
    final back = wall.axis.pos + sign * half;
    for (final g in base.roomGeometry) {
      if (g.id == roomId) continue;
      for (final r in g.clearRects) {
        final a = h ? r.bottom : r.left;
        final b = h ? r.top : r.right;
        if (a >= to - 1 || b <= from + 1) continue;
        final low = h ? r.left : r.bottom;
        final high = h ? r.right : r.top;
        if (((side.high ? low : high) - back).abs() > 2) continue;
        final stop = side.high
            ? high - kept(high - low) - half
            : low + kept(high - low) + half;
        outer = side.high ? math.min(outer, stop) : math.max(outer, stop);
      }
    }
    final pos = wall.axis.pos;
    lines.add(RoomSideLine(
        side: side,
        pos: pos,
        half: half,
        face: face,
        from: from,
        to: to,
        min: math.min(pos, (side.high ? inner : outer).ceil()),
        max: math.max(pos, (side.high ? outer : inner).floor())));
  }
  return lines;
}

/// Room [roomId] on [floorId] at [width] × [depth] mm clear. Each size
/// moves one side, the right (else left) and the top (else bottom).
/// Refused, with why, when a room would be lost or cut in two.
EditResult resizeRoom(HouseDocument original, String floorId, String roomId,
    int width, int depth, String Function() newId) {
  var doc = original;
  for (final (sides, size) in [
    ((RoomSide.right, RoomSide.left), width),
    ((RoomSide.top, RoomSide.bottom), depth)
  ]) {
    final base = deriveFloorBase(doc, floorId);
    final clear = _mainRect(base, roomId);
    if (clear == null) return const EditResult(null, '找不到要编辑的对象');
    final h = sides.$1.horizontal;
    final now =
        (h ? clear.right - clear.left : clear.top - clear.bottom).round();
    if (size == now) continue;
    final lines = roomSideLines(base, roomId);
    final line = lines.where((l) => l.side == sides.$1).firstOrNull ??
        lines.where((l) => l.side == sides.$2).firstOrNull;
    if (line == null) {
      return const EditResult(null, '这间房两边都是外墙，请改房屋的长宽');
    }
    final step = _shiftSide(doc, floorId, roomId, line.side,
        line.pos + (line.side.high ? size - now : now - size), newId);
    if (!step.accepted) return step;
    doc = step.document!;
  }
  return EditResult(doc, null);
}

/// One side of room [roomId] with its wall's axis at [pos]: the room behind
/// it gives way, and every room stays. Kept inside what [roomSideLines]
/// allows, so a neighbour is never squeezed shut.
EditResult moveRoomSide(HouseDocument original, String floorId, String roomId,
    RoomSide side, int pos, String Function() newId) {
  final line = roomSideLines(deriveFloorBase(original, floorId), roomId)
      .where((l) => l.side == side)
      .firstOrNull;
  if (line == null) return const EditResult(null, '这一边是外墙，请改房屋的长宽');
  return _shiftSide(
      original, floorId, roomId, side, pos.clamp(line.min, line.max), newId);
}

/// Moves the wall on [side] of the room to [to], over the room's own width:
/// the strip it passes changes hands, and the walls follow from that. The
/// wall keeps its thickness and its doors and windows; a wall that stood
/// between two rooms behind it still reaches it.
EditResult _shiftSide(HouseDocument original, String floorId, String roomId,
    RoomSide side, int to, String Function() newId) {
  try {
    final doc = enableWallDrawing(original, floorId, newId);
    final floor = doc.floors.firstWhere((f) => f.id == floorId);
    final base = deriveFloorBase(doc, floorId);
    final axes = base.axes;
    final clear = _mainRect(base, roomId);
    final wall = clear == null ? null : _wallOnSide(base, clear, side);
    if (clear == null || wall == null) {
      return const EditResult(null, '这一边是外墙，请改房屋的长宽');
    }
    final from = wall.axis.pos;
    if (to == from) return EditResult(original, null);
    final h = side.horizontal;
    final dir = h ? AxisDir.V : AxisDir.H;
    final cross = h ? axes.v : axes.h;
    if (to <= cross.first.pos || to >= cross.last.pos) {
      return const EditResult(null, '墙体必须在房屋范围内');
    }
    // Where the side runs: between the wall lines just outside the room.
    final along = h ? axes.h : axes.v;
    final a = along.lastWhere((x) => x.pos <= (h ? clear.bottom : clear.left));
    final b = along.firstWhere((x) => x.pos >= (h ? clear.top : clear.right));

    final existing = cross.where((x) => x.pos == to).firstOrNull;
    final lineId = existing?.id ?? newId();
    final system = AxisSystem(global: doc.axes.global, floor: [
      ...doc.axes.floor,
      if (existing == null)
        FloorAxis(id: lineId, floorId: floorId, dir: dir, pos: to)
    ]);
    final expanded =
        resolveFloorAxes(_replaceFloor(doc, floor, axes: system), floorId)!;
    if (expanded.issues.isNotEmpty) {
      return const EditResult(null, '此处与已有墙线过近');
    }

    // The strip between the old line and the new one: the room's when it
    // grows, else whoever is just behind the old line.
    final low = math.min(from, to);
    final high = math.max(from, to);
    final grows = side.high ? to > from : to < from;
    Cell cellAt(double x, double y) => Cell(
        axes.v.indexWhere((v) => v.pos > x) - 1,
        axes.h.indexWhere((v) => v.pos > y) - 1);
    final behind = from + (side.high ? 0.5 : -0.5);
    final stairs = {for (final s in floor.stairs) s.id};
    final cells = {for (final r in floor.rooms) r.id: <Cell>{}};
    for (var j = 0; j < expanded.ny; j++) {
      for (var i = 0; i < expanded.nx; i++) {
        final x = (expanded.v[i].pos + expanded.v[i + 1].pos) / 2;
        final y = (expanded.h[j].pos + expanded.h[j + 1].pos) / 2;
        final c = h ? x : y;
        final l = h ? y : x;
        var at = cellAt(x, y);
        var owner = base.owners[at];
        if (c > low && c < high && l > a.pos && l < b.pos) {
          if (!grows) at = h ? cellAt(behind, y) : cellAt(x, behind);
          if (base.outside.contains(at)) {
            return const EditResult(null, '房间和楼梯不能放在房屋外（缺角处）');
          }
          if (stairs.contains(owner) || stairs.contains(base.owners[at])) {
            return const EditResult(null, '此调整会影响楼梯，请先调整楼梯');
          }
          owner = grows ? roomId : base.owners[at];
        }
        cells[owner]?.add(Cell(i, j));
      }
    }
    final rooms = <Room>[];
    for (final r in floor.rooms) {
      final parts = components(expanded, cells[r.id]!).cells;
      if (parts.length != 1) {
        return const EditResult(null, '此调整会切断或移除房间，请换一个位置');
      }
      rooms.add(Room(
          id: r.id,
          name: r.name,
          type: r.type,
          regions: canonicalizeCells(expanded, parts.single).regions));
    }

    // Whatever the old line was between a and b, the new one is.
    BoundaryAnchor span(String line, String s, String e) =>
        BoundaryAnchor(axisId: line, startAxisId: s, endAxisId: e);
    bool onLine(ResolvedChain c) =>
        c.carrier.id == wall.axis.id && c.startPos < b.pos && c.endPos > a.pos;
    final walls = <WallOverride>[];
    for (final w in floor.wallOverrides) {
      final c = resolveAnchor(axes, w.anchor).chain!;
      if (!onLine(c) || (w is SolidWall && w.low)) {
        walls.add(w);
        continue;
      }
      var id = w.id;
      void piece(String line, String s, String e) {
        walls.add(_wallAt(w, id, span(line, s, e)));
        id = newId();
      }

      final starts = c.startPos < a.pos;
      final ends = c.endPos > b.pos;
      piece(lineId, starts ? a.id : w.anchor.startAxisId,
          ends ? b.id : w.anchor.endAxisId);
      if (starts) piece(wall.axis.id, w.anchor.startAxisId, a.id);
      if (ends) piece(wall.axis.id, b.id, w.anchor.endAxisId);
    }

    // Doors and windows of the line go with it; one on a wall that the new
    // line now meets slides along its wall to clear it.
    final placed = deriveOpenings(doc, base, floorId);
    final openings = <Opening>[];
    for (final o in floor.openings) {
      final p = placed.firstWhere((p) => p.opening.id == o.id);
      Opening on(String line, ResolvedAxis s, ResolvedAxis e) =>
          openingMovedTo(o, FromStartPosition((p.start - s.pos).round()),
              anchor: span(line, s.id, e.id));
      if (p.axis.id == wall.axis.id) {
        final c = resolveAnchor(axes, o.anchor).chain!;
        if (!onLine(c)) {
          openings.add(o);
        } else if (p.start >= a.pos && p.end <= b.pos) {
          openings.add(on(lineId, a, b));
        } else if (p.end <= a.pos) {
          openings.add(on(wall.axis.id,
              along.firstWhere((x) => x.id == o.anchor.startAxisId), a));
        } else if (p.start >= b.pos) {
          openings.add(on(wall.axis.id, b,
              along.firstWhere((x) => x.id == o.anchor.endAxisId)));
        } else {
          return const EditResult(null, '此调整会影响已有门窗，请避开门窗位置');
        }
        continue;
      }
      final half = wall.thickness / 2;
      final met = p.status == 'ok' &&
          p.axis.dir != dir &&
          p.axis.pos >= a.pos &&
          p.axis.pos <= b.pos &&
          to + half > p.start &&
          to - half < p.end;
      if (!met) {
        openings.add(o);
        continue;
      }
      final shift = _clearOpening(p, placed, to, half, axes);
      if (shift == null) {
        return EditResult(
            null,
            o is DoorOpening
                ? '墙会碰到一扇门，门旁边没有地方挪开，请先移走这扇门'
                : '墙会碰到一扇窗，窗旁边没有地方挪开，请先移走这扇窗');
      }
      openings.add(openingMovedTo(o, shift.$1, width: shift.$2));
    }

    var next = syncRoomWalls(
        doc,
        _replaceFloor(
            doc,
            floor.copyWith(
                rooms: rooms, wallOverrides: walls, openings: openings),
            axes: system),
        floorId,
        newId);
    next = _withoutUnusedAxes(next, floorId, {wall.axis.id});
    final kept = {
      for (final r in next.floors.firstWhere((f) => f.id == floorId).rooms) r.id
    };
    if (floor.rooms.any((r) => !kept.contains(r.id))) {
      return const EditResult(null, '这样移动会把两个房间连成一间，请少移一些或先调整旁边的墙');
    }
    final errors = validateHouse(next);
    if (errors.isNotEmpty) return EditResult(null, errors.first.message);
    final healthy = {
      for (final p in placed)
        if (p.status == 'ok') p.opening.id
    };
    if (documentOpenings(next, floorId: floorId)
        .any((p) => healthy.contains(p.opening.id) && p.status != 'ok')) {
      return const EditResult(null, '此调整会影响已有门窗，请避开门窗位置');
    }
    return EditResult(next, null);
  } on FormatException catch (e) {
    return EditResult(null, e.message);
  }
}

/// [w] as it is, on [anchor].
WallOverride _wallAt(WallOverride w, String id, BoundaryAnchor anchor) =>
    switch (w) {
      OpenWall() => OpenWall(id: id, anchor: anchor),
      ThicknessWall(:final value) =>
        ThicknessWall(id: id, anchor: anchor, value: value),
      SolidWall(:final value, :final height) =>
        SolidWall(id: id, anchor: anchor, value: value, height: height),
    };

/// [after] with the rooms of [floorId] named after [before]'s by where
/// they lie: each old room goes to the new space it shares most area
/// with, largest shares first; a space no old room matches keeps what it
/// was given.
HouseDocument relabelRooms(HouseDocument before, HouseDocument after,
    String floorId, String Function() newId) {
  List<PlanRect> rects(HouseDocument d, String id) =>
      deriveFloorBase(d, floorId)
          .roomGeometry
          .where((g) => g.id == id)
          .expand((g) => g.clearRects)
          .toList();
  double shared(List<PlanRect> x, List<PlanRect> y) {
    var total = 0.0;
    for (final p in x) {
      for (final q in y) {
        final w = math.min(p.right, q.right) - math.max(p.left, q.left);
        final h = math.min(p.top, q.top) - math.max(p.bottom, q.bottom);
        if (w > 0 && h > 0) total += w * h;
      }
    }
    return total;
  }

  final old = before.floors.firstWhere((f) => f.id == floorId).rooms;
  final now = after.floors.firstWhere((f) => f.id == floorId);
  final pairs = <({Room from, int to, double area})>[];
  for (var i = 0; i < now.rooms.length; i++) {
    final mine = rects(after, now.rooms[i].id);
    for (final r in old) {
      final area = shared(rects(before, r.id), mine);
      if (area > 0) pairs.add((from: r, to: i, area: area));
    }
  }
  pairs.sort((x, y) => y.area.compareTo(x.area));
  final given = <int, Room>{};
  final used = <String>{};
  for (final p in pairs) {
    if (given.containsKey(p.to) || used.contains(p.from.id)) continue;
    given[p.to] = p.from;
    used.add(p.from.id);
  }
  final rooms = [
    for (var i = 0; i < now.rooms.length; i++)
      if (given[i] case final prior?)
        Room(
            id: prior.id,
            name: prior.name,
            type: prior.type,
            regions: now.rooms[i].regions)
      else
        Room(
            id: used.contains(now.rooms[i].id) ? newId() : now.rooms[i].id,
            name: now.rooms[i].name,
            type: now.rooms[i].type,
            regions: now.rooms[i].regions)
  ];
  return _replaceFloor(after, now.copyWith(rooms: rooms));
}

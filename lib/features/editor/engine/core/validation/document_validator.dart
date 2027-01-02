import 'dart:typed_data';

import 'package:yusal/features/editor/engine/core/axis/axis_resolver.dart';
import 'package:yusal/features/editor/engine/core/canonicalization/room_canonicalizer.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';

class ValidationError {
  const ValidationError(
    this.code,
    this.path,
    this.message, {
    this.related = const [],
  });
  final String code;
  final String path;
  final String message;
  final List<String> related;
}

const maxExplicitAxesPerDirection = 512;

/// The range every number in a document must lie in, in millimetres
/// (inclusive). Commands reject a result outside them, so the voice
/// assistant cannot write a house that derives nonsense.
abstract final class DocumentLimits {
  // A two-and-a-half-brick wall with insulation is about 640 mm.
  static const wall = (60, 800);
  static const slab = (60, 500);
  static const riser = (100, 250);
  static const tread = (180, 400);
  static const stairWidth = (600, 2000);
  static const floorHeight = (2400, 6000);
  static const openingWidth = (200, 12000);
  static const openingHeight = (200, 6000);
  static const sill = (0, 3000);
  static const maxFloors = 6;
}

List<ValidationError> validateHouse(HouseDocument d) {
  final out = <ValidationError>[];
  void outerAdd(
    int n,
    String path,
    String message, {
    List<String> related = const [],
  }) {
    if (out.length < 100) {
      out.add(
        ValidationError(
          'INV${n.toString().padLeft(2, '0')}',
          path,
          message,
          related: related,
        ),
      );
    }
  }

  void add(int n, String path, String message,
          {List<String> related = const []}) =>
      outerAdd(n, path, message, related: related);

  final first = <String, JsonPath>{};
  void id(String value, JsonPath path) {
    final prior = first[value];
    if (prior == null) {
      first[value] = path;
    } else {
      add(1, '$path/id', 'id $value 重复', related: ['$prior/id']);
    }
  }

  final globals = JsonPath.root / 'axes' / 'global';
  for (var i = 0; i < d.axes.global.length; i++) {
    id(d.axes.global[i].id, globals / i);
  }
  final locals = JsonPath.root / 'axes' / 'floor';
  for (var i = 0; i < d.axes.floor.length; i++) {
    id(d.axes.floor[i].id, locals / i);
  }
  for (var f = 0; f < d.floors.length; f++) {
    final floor = d.floors[f];
    final at = JsonPath.root / 'floors' / f;
    id(floor.id, at);
    for (var r = 0; r < floor.rooms.length; r++) {
      id(floor.rooms[r].id, at / 'rooms' / r);
    }
    for (var w = 0; w < floor.wallOverrides.length; w++) {
      id(floor.wallOverrides[w].id, at / 'wallOverrides' / w);
    }
    for (var o = 0; o < floor.openings.length; o++) {
      id(floor.openings[o].id, at / 'openings' / o);
    }
    for (var s = 0; s < floor.stairs.length; s++) {
      id(floor.stairs[s].id, at / 'stairs' / s);
    }
  }
  if (d.footprint.width < 3000 || d.footprint.width > 100000) {
    add(3, '/footprint/width', 'width 必须在 3000 到 100000 毫米之间');
  }
  if (d.footprint.depth < 3000 || d.footprint.depth > 100000) {
    add(3, '/footprint/depth', 'depth 必须在 3000 到 100000 毫米之间');
  }
  for (var i = 0; i < d.axes.global.length; i++) {
    final a = d.axes.global[i];
    if (a.id.startsWith('@')) add(6, '/axes/global/$i/id', '已保存轴线不得使用保留 id');
  }
  for (var i = 0; i < d.axes.floor.length; i++) {
    final a = d.axes.floor[i];
    if (a.id.startsWith('@')) add(6, '/axes/floor/$i/id', '已保存轴线不得使用保留 id');
    if (!d.floors.any((f) => f.id == a.floorId)) {
      add(7, '/axes/floor/$i/floorId', 'FloorAxis.floorId 必须存在');
    }
  }
  for (var f = 0; f < d.floors.length; f++) {
    final floor = d.floors[f];
    for (var w = 0; w < floor.wallOverrides.length; w++) {
      final x = floor.wallOverrides[w];
      final thickness = x is ThicknessWall
          ? x.value
          : x is SolidWall
              ? x.value
              : null;
      if (thickness != null &&
          (thickness < DocumentLimits.wall.$1 ||
              thickness > DocumentLimits.wall.$2)) {
        add(13, '/floors/$f/wallOverrides/$w/value', '墙厚必须在 60 到 800 毫米之间');
      }
      if (x is SolidWall &&
          x.height != null &&
          (x.height! < lowWallMin || x.height! > lowWallMax)) {
        add(13, '/floors/$f/wallOverrides/$w/height',
            '矮墙高度必须在 0.30 到 2.10 米之间');
      }
    }
    if (floor.height < DocumentLimits.floorHeight.$1 ||
        floor.height > DocumentLimits.floorHeight.$2) {
      add(15, '/floors/$f/height', '层高必须在 2400 到 6000 毫米之间');
    }
    if (f == d.floors.length - 1) {
      for (var s = 0; s < floor.stairs.length; s++) {
        add(16, '/floors/$f/stairs/$s', '楼梯不能放在顶层');
      }
    }
    for (var o = 0; o < floor.openings.length; o++) {
      final x = floor.openings[o];
      final p = JsonPath.root / 'floors' / f / 'openings' / o;
      if (x.width < DocumentLimits.openingWidth.$1 ||
          x.width > DocumentLimits.openingWidth.$2) {
        add(18, '$p/width', '门窗宽度必须在 0.20 到 12 米之间');
      }
      if (x.height < DocumentLimits.openingHeight.$1 ||
          x.height > DocumentLimits.openingHeight.$2) {
        add(18, '$p/height', '门窗高度必须在 0.20 到 6 米之间');
      }
      if (x.sill < DocumentLimits.sill.$1 || x.sill > DocumentLimits.sill.$2) {
        add(18, '$p/sill', '窗台高度必须在 0 到 3 米之间');
      }
      if (x.position is FromStartPosition &&
          (x.position as FromStartPosition).d < 0) {
        add(18, '$p/position/d', '定位距离不得为负');
      }
      if (x.position is FromEndPosition &&
          (x.position as FromEndPosition).d < 0) {
        add(18, '$p/position/d', '定位距离不得为负');
      }
    }
  }
  if (d.floors.isEmpty) add(15, '/floors', '至少需要一层');
  if (d.footprint.northAngleDeg < 0 || d.footprint.northAngleDeg >= 360) {
    add(23, '/footprint/northAngleDeg', '方位角必须在 0 到 359 之间');
  }
  final defs = d.defaults;
  for (final (key, value, (lo, hi)) in [
    ('outerWallThickness', defs.outerWallThickness, DocumentLimits.wall),
    ('innerWallThickness', defs.innerWallThickness, DocumentLimits.wall),
    ('slabThickness', defs.slabThickness, DocumentLimits.slab),
    ('stairRiserMax', defs.stairRiserMax, DocumentLimits.riser),
    ('stairTread', defs.stairTread, DocumentLimits.tread),
    ('stairWidthMin', defs.stairWidthMin, DocumentLimits.stairWidth),
    ('floorHeight', defs.floorHeight, DocumentLimits.floorHeight),
    ('doorWidth', defs.doorWidth, DocumentLimits.openingWidth),
    ('doorHeight', defs.doorHeight, DocumentLimits.openingHeight),
    ('windowWidth', defs.windowWidth, DocumentLimits.openingWidth),
    ('windowHeight', defs.windowHeight, DocumentLimits.openingHeight),
    ('windowSill', defs.windowSill, DocumentLimits.sill),
  ]) {
    if (value < lo || value > hi) {
      add(22, '/defaults/$key', '默认值 $key 必须在 $lo 到 $hi 毫米之间');
    }
  }
  if (d.floors.length > DocumentLimits.maxFloors) {
    add(15, '/floors', '最多 ${DocumentLimits.maxFloors} 层');
  }
  if (d.roof.pitched) {
    if (d.roof.pitchDeg! <= 0 || d.roof.pitchDeg! > 60) {
      add(21, '/roof/pitchDeg', '坡度必须在 1 到 60 度之间');
    }
    if (d.roof.overhang! < 0 || d.roof.overhang! > 1500) {
      add(21, '/roof/overhang', '挑檐必须在 0 到 1500 毫米之间');
    }
    if (d.roof.attic && (d.roof.knee! < 0 || d.roof.knee! > 2000)) {
      add(21, '/roof/knee', '阁楼矮墙高度必须在 0 到 2000 毫米之间');
    }
    if (d.roof.attic && d.floors.length < 2) {
      add(21, '/roof/knee', '阁楼层要建在另一层上面，请先加一层');
    }
  } else if (d.roof.parapetHeight! < 0 || d.roof.parapetHeight! > 1500) {
    add(21, '/roof/parapetHeight', '女儿墙高度必须在 0 到 1500 毫米之间');
  }
  for (final (path, message) in d.extras.problems()) {
    add(25, path, message);
  }
  for (var i = 0; i < d.floors.length; i++) {
    if (!d.floors[i].explicitWalls &&
        d.floors[i].wallOverrides.any((w) => w is SolidWall)) {
      add(24, '/floors/$i', '独立墙段需要独立墙体模式');
    }
  }
  final orderedA1 = [for (var i = 0; i < out.length; i++) (i: i, error: out[i])]
    ..sort((a, b) {
      final code = a.error.code.compareTo(b.error.code);
      return code != 0 ? code : a.i.compareTo(b.i);
    });
  out
    ..clear()
    ..addAll(orderedA1.map((item) => item.error));
  if (out.any((e) => e.code == 'INV01' || e.code == 'INV03')) {
    return List.unmodifiable(out);
  }
  for (var i = 0; i < d.axes.global.length; i++) {
    final a = d.axes.global[i];
    if (a.dir == AxisDir.V
        ? (a.pos <= 0 || a.pos >= d.footprint.width)
        : (a.pos <= 0 || a.pos >= d.footprint.depth)) {
      add(4, '/axes/global/$i/pos', '内部轴线超出外轮廓');
    }
  }
  for (var i = 0; i < d.axes.floor.length; i++) {
    final a = d.axes.floor[i];
    if (a.dir == AxisDir.V
        ? (a.pos <= 0 || a.pos >= d.footprint.width)
        : (a.pos <= 0 || a.pos >= d.footprint.depth)) {
      add(4, '/axes/floor/$i/pos', '内部轴线超出外轮廓');
    }
  }
  if (d.mainEntranceOpeningId != null) {
    final doors = d.floors
        .expand((f) => f.openings)
        .where((o) => o.id == d.mainEntranceOpeningId && o is DoorOpening);
    if (doors.length != 1) add(20, '/mainEntranceOpeningId', '主入口必须引用唯一存在的门');
  }
  for (var i = 0; i < d.floors.length; i++) {
    final floor = d.floors[i];
    if (!floor.explicitWalls) continue;
    for (final dir in AxisDir.values) {
      final count = d.axes.global.where((a) => a.dir == dir).length +
          d.axes.floor
              .where((a) => a.floorId == floor.id && a.dir == dir)
              .length;
      if (count > maxExplicitAxesPerDirection) {
        add(24, '/floors/$i', '墙体坐标过多，请整理布局后再继续');
      }
    }
  }
  if (out.any((e) => e.code == 'INV24')) return List.unmodifiable(out);
  final resolvedFloors = [
    for (final floor in d.floors) resolveFloorAxes(d, floor.id)!
  ];
  final globalIssues = <ValidationError>[];
  final localIssues = <ValidationError>[];
  final reported = <({AxisDir? dir, String first, String second})>{};
  for (final axes in resolvedFloors) {
    final bad = {
      for (final issue
          in axes.issues.where((e) => e.code == 'POSITION_OUT_OF_RANGE'))
        ...issue.axisIds
    };
    for (final issue in axes.issues.where((e) =>
        e.code == 'POSITION_COLLISION' || e.code == 'SPACING_TOO_SMALL')) {
      if (issue.axisIds.any(bad.contains)) continue;
      final a = lookupAxis(axes, issue.axisIds.first).axis!;
      final b = lookupAxis(axes, issue.axisIds.last).axis!;
      final key = (dir: issue.dir, first: a.id, second: b.id);
      String path(ResolvedAxis axis) {
        if (axis.kind == 'global') {
          return '/axes/global/${d.axes.global.indexWhere((v) => v.id == axis.id)}/pos';
        }
        return '/axes/floor/${d.axes.floor.indexWhere((v) => v.id == axis.id)}/pos';
      }

      final local = a.kind == 'floor' || b.kind == 'floor';
      if (!local && !reported.add(key)) continue;
      final target =
          local ? (b.kind == 'floor' ? b : a) : (b.kind == 'global' ? b : a);
      final other = identical(target, a) ? b : a;
      final error = ValidationError(
          'INV05', path(target), '轴线 ${a.id} 与 ${b.id} 的间距不足或重合',
          related: other.kind == 'boundary' ? [] : [path(other)]);
      (local ? localIssues : globalIssues).add(error);
    }
  }
  for (final error in [...globalIssues, ...localIssues]) {
    if (out.length >= 100) break;
    out.add(error);
  }
  for (var f = 0; f < d.floors.length; f++) {
    final floor = d.floors[f];
    final axes = resolvedFloors[f];
    if (axes.issues.isNotEmpty) continue;
    // A floor whose own objects and lines are as last checked has the same
    // findings: an edit to one floor re-checks only that floor.
    final key = _FloorKey(d, f);
    final kept = _floorFindings[floor];
    if (kept != null && kept.key.matches(key)) {
      for (final e in kept.errors) {
        outerAdd(e.n, e.path, e.message, related: e.related);
      }
      continue;
    }
    final found = <_Finding>[];
    void add(int n, String path, String message,
        {List<String> related = const []}) {
      found.add((n: n, path: path, message: message, related: related));
      outerAdd(n, path, message, related: related);
    }

    final at = JsonPath.root / 'floors' / f;
    final validObjects =
        <({String id, JsonPath path, List<ResolvedRect> parts})>[];
    for (var r = 0; r < floor.rooms.length; r++) {
      final room = floor.rooms[r];
      String path() => '/floors/$f/rooms/$r/regions';
      if (room.regions.isEmpty) {
        add(12, path(), '房间必须有区域');
        continue;
      }
      // One rectangle whose lines are found is canonical and connected.
      if (room.regions.length == 1) {
        final only = resolveRect(axes, room.regions.single);
        if (only.isSuccess) {
          validObjects.add((
            id: room.id,
            path: at / 'rooms' / r,
            parts: [only.rect!],
          ));
          continue;
        }
      }
      final expanded = regionCells(axes, room.regions);
      if (!expanded.isSuccess) {
        for (final e in expanded.errors) {
          final pieces = e.field.split('/');
          final idx = pieces.length > 1 ? pieces[1] : '0';
          final fld = pieces.length > 2 ? pieces[2] : '';
          add(
              e.code == 'AXIS_NOT_VISIBLE'
                  ? 9
                  : e.code == 'INVALID_RESERVED_REF'
                      ? 6
                      : 8,
              '${path()}/$idx${fld == 'x' || fld == 'y' ? '' : '/$fld'}',
              '房间区域引用无效（${e.code}）');
        }
        continue;
      }
      if (expanded.selfOverlap || !isCanonical(axes, room.regions)) {
        add(12, path(), '房间区域不是规范形式');
      }
      if (!isConnected(expanded.cells)) add(12, path(), '房间区域不连通');
      validObjects.add((
        id: room.id,
        path: at / 'rooms' / r,
        parts: [
          for (final region in room.regions) resolveRect(axes, region).rect!
        ],
      ));
    }
    for (var s = 0; s < floor.stairs.length; s++) {
      final stair = floor.stairs[s];
      final resolved = resolveRect(axes, stair.region);
      if (!resolved.isSuccess) {
        for (final error in resolved.errors) {
          add(
              error.code == 'AXIS_NOT_VISIBLE'
                  ? 9
                  : error.code == 'INVALID_RESERVED_REF'
                      ? 6
                      : 8,
              '/floors/$f/stairs/$s/region${error.field == 'x' || error.field == 'y' ? '' : '/${error.field}'}',
              '楼梯区域引用无效（${error.code}）');
        }
        continue;
      }
      validObjects.add((
        id: stair.id,
        path: at / 'stairs' / s,
        parts: [resolved.rect!],
      ));
    }
    // Which object placed so far holds each cell (-1: none): one pass over
    // the cells instead of every pair of objects.
    final holder = Int32List(axes.nx * axes.ny)
      ..fillRange(0, axes.nx * axes.ny, -1);
    for (var k = 0; k < validObjects.length; k++) {
      final obj = validObjects[k];
      Set<int>? hits;
      for (final part in obj.parts) {
        for (var j = part.j0; j < part.j1; j++) {
          for (var c = j * axes.nx + part.i0; c < j * axes.nx + part.i1; c++) {
            final h = holder[c];
            if (h < 0) {
              holder[c] = k;
            } else if (h != k) {
              (hits ??= {}).add(h);
            }
          }
        }
      }
      if (hits == null) continue;
      for (final h in hits.toList()..sort()) {
        final prior = validObjects[h];
        add(11, '${obj.path}', '对象 ${obj.id} 与 ${prior.id} 占用重叠',
            related: ['${prior.path}']);
      }
    }
    final cut = <Cell>{};
    for (var o = 0; o < floor.outside.length; o++) {
      final resolved = resolveRect(axes, floor.outside[o]);
      if (!resolved.isSuccess) {
        for (final error in resolved.errors) {
          add(
              error.code == 'AXIS_NOT_VISIBLE'
                  ? 9
                  : error.code == 'INVALID_RESERVED_REF'
                      ? 6
                      : 8,
              '/floors/$f/outside/$o${error.field == 'x' || error.field == 'y' ? '' : '/${error.field}'}',
              '室外区域引用无效（${error.code}）');
        }
        continue;
      }
      cut.addAll(cellsOfRect(resolved.rect!));
    }
    for (final obj in validObjects) {
      if (cut.isNotEmpty &&
          obj.parts.any((part) => cellsOfRect(part).any(cut.contains))) {
        add(11, '${obj.path}', '房间和楼梯不能放在房屋外（缺角处）');
      }
    }
    if (cut.isNotEmpty && cut.length >= axes.nx * axes.ny) {
      add(12, '/floors/$f/outside', '不能把整层都设为室外');
    }
    final spansOn = <String, List<_Span>>{};
    for (var w = 0; w < floor.wallOverrides.length; w++) {
      final wall = floor.wallOverrides[w];
      final res = resolveAnchor(axes, wall.anchor);
      if (!res.isSuccess) {
        for (final error in res.errors) {
          add(
              error.code == 'AXIS_NOT_VISIBLE'
                  ? 9
                  : error.code == 'INVALID_RESERVED_REF'
                      ? 6
                      : 10,
              '/floors/$f/wallOverrides/$w/anchor${error.code.startsWith('ANCHOR_') ? '' : '/${error.field}'}',
              '墙例外锚点无效（${error.code}）');
        }
        continue;
      }
      final c = res.chain!;
      for (final prev in spansOn[c.carrier.id] ?? const <_Span>[]) {
        if (prev.start < c.endPos && c.startPos < prev.end) {
          add(
            14,
            '/floors/$f/wallOverrides/$w',
            '墙例外区间重叠',
            related: ['${prev.path}'],
          );
        }
      }
      (spansOn[c.carrier.id] ??= []).add((
        axis: c.carrier.id,
        start: c.startPos,
        end: c.endPos,
        path: at / 'wallOverrides' / w,
      ));
    }
    for (var o = 0; o < floor.openings.length; o++) {
      final res = resolveAnchor(axes, floor.openings[o].anchor);
      if (!res.isSuccess) {
        for (final error in res.errors) {
          add(
              error.code == 'AXIS_NOT_VISIBLE'
                  ? 9
                  : error.code == 'INVALID_RESERVED_REF'
                      ? 6
                      : 10,
              '/floors/$f/openings/$o/anchor${error.code.startsWith('ANCHOR_') ? '' : '/${error.field}'}',
              '门窗锚点无效（${error.code}）');
        }
      }
    }
    _floorFindings[floor] = (key: key, errors: found);
  }
  return List.unmodifiable(out);
}

typedef _Finding = ({int n, String path, String message, List<String> related});

final _floorFindings =
    Expando<({_FloorKey key, List<_Finding> errors})>('floorFindings');

/// What one floor's checks read besides the floor itself: where it is in
/// the list, the footprint, the shared lines and its own.
class _FloorKey {
  _FloorKey(HouseDocument d, this.index)
      : footprint = d.footprint,
        global = d.axes.global,
        local = [
          for (final a in d.axes.floor)
            if (a.floorId == d.floors[index].id) a
        ];
  final int index;
  final BuildingFootprint footprint;
  final List<GlobalAxis> global;
  final List<FloorAxis> local;

  bool matches(_FloorKey o) =>
      index == o.index &&
      footprint == o.footprint &&
      _same(global, o.global) &&
      _same(local, o.local);

  static bool _same<T>(List<T> a, List<T> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

typedef _Span = ({String axis, int start, int end, JsonPath path});

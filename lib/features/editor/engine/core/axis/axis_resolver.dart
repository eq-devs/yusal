import 'package:meta/meta.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';

@immutable
class ResolvedAxis {
  const ResolvedAxis({
    required this.id,
    required this.dir,
    required this.pos,
    required this.kind,
    required this.index,
  });
  final String id;
  final AxisDir dir;
  final int pos;
  final String kind;
  final int index;
  @override
  bool operator ==(Object other) =>
      other is ResolvedAxis &&
      id == other.id &&
      dir == other.dir &&
      pos == other.pos &&
      kind == other.kind &&
      index == other.index;
  @override
  int get hashCode => Object.hash(id, dir, pos, kind, index);
}

@immutable
class AxisIssue {
  AxisIssue(this.code, this.dir, List<String> axisIds)
      : axisIds = List.unmodifiable(axisIds);
  final String code;
  final AxisDir? dir;
  final List<String> axisIds;
  @override
  bool operator ==(Object other) =>
      other is AxisIssue &&
      code == other.code &&
      dir == other.dir &&
      axisIds.length == other.axisIds.length &&
      [for (var i = 0; i < axisIds.length; i++) axisIds[i] == other.axisIds[i]]
          .every((v) => v);
  @override
  int get hashCode => Object.hash(code, dir, Object.hashAll(axisIds));
}

class AxisRecord {
  const AxisRecord(this.kind, this.floorId, this.dir, this.pos);
  final String kind;
  final String? floorId;
  final AxisDir dir;
  final int pos;
}

class ResolvedAxes {
  ResolvedAxes({
    required this.floorId,
    required List<ResolvedAxis> v,
    required List<ResolvedAxis> h,
    required List<AxisIssue> issues,
    required Map<String, List<AxisRecord>> axisRegistry,
  })  : v = List.unmodifiable(v),
        h = List.unmodifiable(h),
        issues = List.unmodifiable(issues),
        axisRegistry = Map.unmodifiable(axisRegistry.map((key, value) =>
            MapEntry(key, List<AxisRecord>.unmodifiable(value))));
  final String floorId;
  final List<ResolvedAxis> v;
  final List<ResolvedAxis> h;
  final List<AxisIssue> issues;
  final Map<String, List<AxisRecord>> axisRegistry;
  int get nx => v.length - 1;
  int get ny => h.length - 1;
  late final List<ResolvedAxis> all = List.unmodifiable([...v, ...h]);

  /// The axes of [all] by id, so a lookup does not scan them.
  late final Map<String, List<ResolvedAxis>> _byId = () {
    final out = <String, List<ResolvedAxis>>{};
    for (final a in all) {
      (out[a.id] ??= []).add(a);
    }
    return out;
  }();
}

class AxisLookupFailure {
  const AxisLookupFailure(this.code);
  final String code;
}

@immutable
class Cell {
  const Cell(this.i, this.j);
  final int i;
  final int j;
  @override
  bool operator ==(Object other) =>
      other is Cell && i == other.i && j == other.j;
  @override
  int get hashCode => Object.hash(i, j);
  @override
  String toString() => '($i,$j)';
}

class ResolvedRect {
  const ResolvedRect({
    required this.left,
    required this.right,
    required this.bottom,
    required this.top,
    required this.i0,
    required this.i1,
    required this.j0,
    required this.j1,
  });
  final int left;
  final int right;
  final int bottom;
  final int top;
  final int i0;
  final int i1;
  final int j0;
  final int j1;
  int get nominalArea => (right - left) * (top - bottom);
}

@immutable
class AxisReferenceError {
  const AxisReferenceError(this.code, this.field);
  final String code;
  final String field;
  @override
  bool operator ==(Object other) =>
      other is AxisReferenceError && code == other.code && field == other.field;
  @override
  int get hashCode => Object.hash(code, field);
}

class ResolveRectResult {
  const ResolveRectResult.success(this.rect) : errors = const [];
  const ResolveRectResult.failure(this.errors) : rect = null;
  final ResolvedRect? rect;
  final List<AxisReferenceError> errors;
  bool get isSuccess => rect != null;
}

class ChainSegment {
  const ChainSegment({
    required this.start,
    required this.end,
    required this.negativeSide,
    required this.positiveSide,
  });
  final int start;
  final int end;
  final Cell? negativeSide;
  final Cell? positiveSide;
}

class ResolvedChain {
  ResolvedChain._(this._axes, this.carrier, this.start, this.end);
  final ResolvedAxes _axes;
  final ResolvedAxis carrier;
  final ResolvedAxis start;
  final ResolvedAxis end;
  int get startPos => start.pos;
  int get endPos => end.pos;

  /// The pieces between the lines that cross it, made when asked for: a
  /// check of where it starts and ends needs none.
  late final List<ChainSegment> segments = _segments();
  List<ChainSegment> _segments() {
    final idx = carrier.index;
    final h = carrier.dir == AxisDir.H;
    final perpendicular = h ? _axes.v : _axes.h;
    final inside = idx < (h ? _axes.ny : _axes.nx);
    return List.unmodifiable([
      for (var k = start.index; k < end.index; k++)
        ChainSegment(
          start: perpendicular[k].pos - startPos,
          end: perpendicular[k + 1].pos - startPos,
          negativeSide: idx == 0
              ? null
              : h
                  ? Cell(k, idx - 1)
                  : Cell(idx - 1, k),
          positiveSide: !inside
              ? null
              : h
                  ? Cell(k, idx)
                  : Cell(idx, k),
        ),
    ]);
  }

  int get nominalLength => endPos - startPos;
  ChainSegment? locate(int t) {
    if (t < 0 || t > nominalLength) return null;
    for (var i = 0; i < segments.length; i++) {
      final s = segments[i];
      if (t >= s.start && (t < s.end || i == segments.length - 1)) return s;
    }
    return null;
  }
}

class ResolveChainResult {
  const ResolveChainResult.success(this.chain) : errors = const [];
  const ResolveChainResult.failure(this.errors) : chain = null;
  final ResolvedChain? chain;
  final List<AxisReferenceError> errors;
  bool get isSuccess => chain != null;
}

ResolvedAxes? resolveFloorAxes(HouseDocument doc, String floorId) {
  if (!doc.floors.any((f) => f.id == floorId)) return null;
  final registry = <String, List<AxisRecord>>{};
  for (final a in doc.axes.global) {
    (registry[a.id] ??= []).add(AxisRecord('global', null, a.dir, a.pos));
  }
  for (final a in doc.axes.floor) {
    (registry[a.id] ??= []).add(AxisRecord('floor', a.floorId, a.dir, a.pos));
  }
  final visible = <ResolvedAxis>[
    const ResolvedAxis(
      id: '@left',
      dir: AxisDir.V,
      pos: 0,
      kind: 'boundary',
      index: 0,
    ),
    for (final a in doc.axes.global.where((a) => !a.id.startsWith('@')))
      ResolvedAxis(id: a.id, dir: a.dir, pos: a.pos, kind: 'global', index: -1),
    for (final a in doc.axes.floor.where(
      (a) => a.floorId == floorId && !a.id.startsWith('@'),
    ))
      ResolvedAxis(id: a.id, dir: a.dir, pos: a.pos, kind: 'floor', index: -1),
    ResolvedAxis(
      id: '@right',
      dir: AxisDir.V,
      pos: doc.footprint.width,
      kind: 'boundary',
      index: -1,
    ),
    const ResolvedAxis(
      id: '@bottom',
      dir: AxisDir.H,
      pos: 0,
      kind: 'boundary',
      index: -1,
    ),
    ResolvedAxis(
      id: '@top',
      dir: AxisDir.H,
      pos: doc.footprint.depth,
      kind: 'boundary',
      index: -1,
    ),
  ];
  int kindOrder(String k) => switch (k) {
        'boundary' => 0,
        'global' => 1,
        _ => 2,
      };
  List<ResolvedAxis> sort(AxisDir d) {
    final list = visible.where((a) => a.dir == d).toList()
      ..sort((a, b) {
        final p = a.pos.compareTo(b.pos);
        if (p != 0) return p;
        final k = kindOrder(a.kind).compareTo(kindOrder(b.kind));
        return k != 0 ? k : a.id.compareTo(b.id);
      });
    return List.unmodifiable([
      for (var i = 0; i < list.length; i++)
        ResolvedAxis(
          id: list[i].id,
          dir: d,
          pos: list[i].pos,
          kind: list[i].kind,
          index: i,
        ),
    ]);
  }

  final v = sort(AxisDir.V);
  final h = sort(AxisDir.H);
  final issues = <AxisIssue>[];
  final reserved = [
    ...doc.axes.global.where((a) => a.id.startsWith('@')).map((a) => a.id),
    ...doc.axes.floor.where((a) => a.id.startsWith('@')).map((a) => a.id),
  ];
  for (final id in reserved) {
    issues.add(AxisIssue('RESERVED_ID', null, [id]));
  }
  for (final dir in AxisDir.values) {
    final list = dir == AxisDir.V ? v : h;
    for (var i = 0; i < list.length; i++) {
      final a = list[i];
      if (a.kind != 'boundary' &&
          (a.pos <= 0 ||
              a.pos >=
                  (dir == AxisDir.V
                      ? doc.footprint.width
                      : doc.footprint.depth))) {
        issues.add(AxisIssue('POSITION_OUT_OF_RANGE', dir, [a.id]));
      }
      for (var j = i + 1; j < list.length; j++) {
        if (list[j].id == a.id) {
          issues.add(AxisIssue('DUPLICATE_ID', dir, [a.id, list[j].id]));
        }
      }
      if (i > 0) {
        final delta = a.pos - list[i - 1].pos;
        if (delta == 0) {
          issues.add(
            AxisIssue('POSITION_COLLISION', dir, [list[i - 1].id, a.id]),
          );
        } else if (delta > 0 &&
            delta <
                (doc.floors.firstWhere((f) => f.id == floorId).explicitWalls
                    ? 1
                    : 300)) {
          issues.add(
            AxisIssue('SPACING_TOO_SMALL', dir, [list[i - 1].id, a.id]),
          );
        }
      }
    }
  }
  const issueOrder = {
    'RESERVED_ID': 0,
    'DUPLICATE_ID': 1,
    'POSITION_OUT_OF_RANGE': 2,
    'POSITION_COLLISION': 3,
    'SPACING_TOO_SMALL': 4,
  };
  final ordinal = {for (var i = 0; i < issues.length; i++) issues[i]: i};
  issues.sort((a, b) {
    final c = (issueOrder[a.code] ?? 9).compareTo(issueOrder[b.code] ?? 9);
    if (c != 0) return c;
    final d = (a.dir == AxisDir.V ? 0 : 1).compareTo(
      b.dir == AxisDir.V ? 0 : 1,
    );
    if (d != 0) return d;
    if (a.dir != null) {
      final axes = a.dir == AxisDir.V ? v : h;
      final ai = axes.indexWhere((axis) => axis.id == a.axisIds.first);
      final bi = axes.indexWhere((axis) => axis.id == b.axisIds.first);
      if (ai != bi) return ai.compareTo(bi);
    }
    return ordinal[a]!.compareTo(ordinal[b]!);
  });
  return ResolvedAxes(
    floorId: floorId,
    v: v,
    h: h,
    issues: issues,
    axisRegistry: registry,
  );
}

({ResolvedAxis? axis, AxisLookupFailure? failure}) lookupAxis(
  ResolvedAxes axes,
  String id,
) {
  final matches = axes._byId[id] ?? const <ResolvedAxis>[];
  if (id.startsWith('@')) {
    for (final a in matches) {
      if (a.kind == 'boundary') return (axis: a, failure: null);
    }
    return (
      axis: null,
      failure: const AxisLookupFailure('INVALID_RESERVED_REF'),
    );
  }
  if (matches.length == 1) return (axis: matches.single, failure: null);
  if (matches.length > 1) {
    return (axis: null, failure: const AxisLookupFailure('AXIS_AMBIGUOUS'));
  }
  if ((axes.axisRegistry[id] ?? const <AxisRecord>[]).any(
    (a) => a.kind == 'floor' && a.floorId != axes.floorId,
  )) {
    return (axis: null, failure: const AxisLookupFailure('AXIS_NOT_VISIBLE'));
  }
  return (axis: null, failure: const AxisLookupFailure('AXIS_NOT_FOUND'));
}

ResolveRectResult resolveRect(ResolvedAxes axes, AxisRectangle rect) {
  final errors = <AxisReferenceError>[];
  ResolvedAxis? find(String field, String id) {
    final r = lookupAxis(axes, id);
    if (r.axis == null) errors.add(AxisReferenceError(r.failure!.code, field));
    return r.axis;
  }

  final x0 = find('x0', rect.x0);
  final x1 = find('x1', rect.x1);
  final y0 = find('y0', rect.y0);
  final y1 = find('y1', rect.y1);
  if (x0 == null || x1 == null || y0 == null || y1 == null) {
    return ResolveRectResult.failure(List.unmodifiable(errors));
  }
  void expect(ResolvedAxis axis, AxisDir dir, String field) {
    if (axis.dir != dir) {
      errors.add(AxisReferenceError('RECT_WRONG_DIR', field));
    }
  }

  expect(x0, AxisDir.V, 'x0');
  expect(x1, AxisDir.V, 'x1');
  expect(y0, AxisDir.H, 'y0');
  expect(y1, AxisDir.H, 'y1');
  if (errors.isEmpty) {
    if (x0.pos >= x1.pos) {
      errors.add(const AxisReferenceError('RECT_EMPTY_OR_INVERTED', 'x'));
    }
    if (y0.pos >= y1.pos) {
      errors.add(const AxisReferenceError('RECT_EMPTY_OR_INVERTED', 'y'));
    }
  }
  if (errors.isNotEmpty) {
    return ResolveRectResult.failure(List.unmodifiable(errors));
  }
  return ResolveRectResult.success(
    ResolvedRect(
      left: x0.pos,
      right: x1.pos,
      bottom: y0.pos,
      top: y1.pos,
      i0: x0.index,
      i1: x1.index,
      j0: y0.index,
      j1: y1.index,
    ),
  );
}

List<Cell> cellsOfRect(ResolvedRect rect) => [
      for (var j = rect.j0; j < rect.j1; j++)
        for (var i = rect.i0; i < rect.i1; i++) Cell(i, j),
    ];

ResolveChainResult resolveAnchor(ResolvedAxes axes, BoundaryAnchor anchor) {
  final errors = <AxisReferenceError>[];
  ResolvedAxis? find(String field, String id) {
    final r = lookupAxis(axes, id);
    if (r.axis == null) errors.add(AxisReferenceError(r.failure!.code, field));
    return r.axis;
  }

  final c = find('axisId', anchor.axisId);
  final s = find('startAxisId', anchor.startAxisId);
  final e = find('endAxisId', anchor.endAxisId);
  if (c == null || s == null || e == null) {
    return ResolveChainResult.failure(List.unmodifiable(errors));
  }
  if (s.dir == c.dir) {
    errors.add(const AxisReferenceError('ANCHOR_WRONG_DIR', 'startAxisId'));
  }
  if (e.dir == c.dir) {
    errors.add(const AxisReferenceError('ANCHOR_WRONG_DIR', 'endAxisId'));
  }
  if (errors.isNotEmpty) return ResolveChainResult.failure(errors);
  if (s.pos >= e.pos) {
    return const ResolveChainResult.failure([
      AxisReferenceError('ANCHOR_EMPTY_OR_INVERTED', 'anchor'),
    ]);
  }
  return ResolveChainResult.success(ResolvedChain._(axes, c, s, e));
}

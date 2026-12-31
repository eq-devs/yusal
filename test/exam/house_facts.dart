import 'dart:convert';

import 'package:yusal/features/editor/engine/core/analysis/house_analysis.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';

/// A house as facts a person could check on the plan: what there is, by id,
/// each with its fields. Two ways to the same house give the same facts.
typedef Facts = Map<String, Map<String, Object?>>;

Facts houseFacts(HouseDocument doc) {
  final json = jsonDecode(encodeHouse(doc)) as Map<String, dynamic>;
  final extras = {...json['extras'] as Map? ?? const {}}
    ..remove('furniture')
    ..remove('utilities');
  final derived = deriveHouse(doc);
  final north = doc.footprint.northAngleDeg;
  final out = <String, Map<String, Object?>>{
    'house': {
      'width': doc.footprint.width,
      'depth': doc.footprint.depth,
      'north': north,
      'floors': doc.floors.length,
      'entrance': doc.mainEntranceOpeningId,
    },
    'roof': {
      for (final MapEntry(:key, :value) in (json['roof'] as Map).entries)
        '$key': value
    },
    'defaults': {
      for (final MapEntry(:key, :value) in (json['defaults'] as Map).entries)
        '$key': value is num ? value : jsonEncode(value)
    },
    // Everything else kept with a design: finishes, prices, foundation…
    'extras': {
      for (final MapEntry(:key, :value) in extras.entries)
        '$key': jsonEncode(value)
    },
  };
  for (final (i, f) in doc.floors.indexed) {
    final level = derived.floors[i];
    final base = level.base;
    String? roomAt(num x, num y) {
      final c = base.axes.v.indexWhere((a) => a.pos > x) - 1;
      final r = base.axes.h.indexWhere((a) => a.pos > y) - 1;
      return c < 0 || r < 0 ? null : base.owners[Cell(c, r)];
    }

    out['floor:${f.id}'] = {'level': i, 'height': f.height, 'name': f.name};
    for (final w in base.wallSegments) {
      if (w.thickness > 0) {
        // The room on each side, and which way the wall runs.
        String side(Iterable<Cell?> cells) => ({
              for (final c in cells) base.owners[c] ?? 'out'
            }.toList()
                  ..sort())
                .join(',');
        final key = 'wall:${f.id}:${w.axis.dir.name}:'
            '${side(w.edges.map((e) => e.negative))}+'
            '${side(w.edges.map((e) => e.positive))}';
        (out[key] ??= {})['thickness'] = w.thickness;
      }
    }
    for (final r in f.rooms) {
      final cells = base.roomsById[r.id]?.cells ?? const <Cell>{};
      if (cells.isEmpty) continue;
      final v = base.axes.v;
      final h = base.axes.h;
      num low(Iterable<num> x) => x.reduce((a, b) => a < b ? a : b);
      num high(Iterable<num> x) => x.reduce((a, b) => a > b ? a : b);
      out['room:${r.id}'] = {
        'floor': f.id,
        'type': r.type.name,
        'name': r.name.trim().toLowerCase(),
        'west': low(cells.map((c) => v[c.i].pos)),
        'east': high(cells.map((c) => v[c.i + 1].pos)),
        'south': low(cells.map((c) => h[c.j].pos)),
        'north': high(cells.map((c) => h[c.j + 1].pos)),
        'area': base.roomsById[r.id]!.nominalArea / 1e6,
      };
    }
    for (final p in level.openings) {
      final (a, b) = roomsBeside(p, base);
      final o = p.opening;
      out['opening:${o.id}'] = {
        'floor': f.id,
        'kind': switch (o) { DoorOpening() => 'door', _ => 'window' },
        'between': ([a ?? 'out', b ?? 'out']..sort()).join('+'),
        'side': facingOf(p, base, north)?.name,
        'at': p.start,
        'width': o.width,
        'height': o.height,
        if (o is WindowOpening) 'sill': o.sill,
        if (o is DoorOpening) ...{
          'opens': o.opensTo.name,
          'hinge': o.hinge.name,
        },
      };
    }
    for (final s in f.stairs) {
      final r = resolveRect(base.axes, s.region).rect;
      out['stair:${s.id}'] = {
        'floor': f.id,
        'type': s.type.name,
        'start': s.startEdge.name,
        'turn': s is TurnStair ? s.turn.name : null,
        'x': r?.left,
        'y': r?.bottom,
        'w': r == null ? null : r.right - r.left,
        'd': r == null ? null : r.top - r.bottom,
      };
    }
    for (final u in doc.extras.utilities.where((u) => u.floorId == f.id)) {
      out['point:${u.id}'] = {
        'floor': f.id,
        'kind': u.kind.name,
        'room': roomAt(u.x, u.y),
        'x': u.x,
        'y': u.y,
      };
    }
    for (final u in doc.extras.furniture.where((u) => u.floorId == f.id)) {
      out['furniture:${u.id}'] = {
        'floor': f.id,
        'kind': u.kind.name,
        'room': roomAt(u.x + u.width / 2, u.y + u.depth / 2),
        'x': u.x,
        'y': u.y,
        'width': u.width,
        'depth': u.depth,
      };
    }
  }
  return out;
}

/// How far two numbers may lie apart and still be the same place or size:
/// what a snap to the grid can move.
const _near = {'area': 0.6, 'thickness': 1, 'height': 1, 'width': 1};
const _nearMm = 60;

/// Where a new thing stands is the engine's pick, not the assistant's.
const _placeOfNew = {'x', 'y', 'at', 'opens', 'hinge', 'width', 'depth', 'height', 'sill'};

/// What differs between two houses that both came from [start]: empty when
/// they are the same house. [loose] fields only have to change the same
/// way ("wider"), for a sentence that gave no number.
List<String> differences(Facts start, Facts want, Facts got,
    {Set<String> loose = const {}}) {
  final out = <String>[];
  for (final key in {...want.keys, ...got.keys}) {
    if (!start.containsKey(key) && !key.startsWith('wall:')) continue;
    final w = want[key];
    final g = got[key];
    final s = start[key];
    if (key.startsWith('wall:') && (s == null || w == null || g == null)) {
      continue; // walls come and go with their rooms
    }
    if (w == null || g == null) {
      if ((w == null) != (g == null)) {
        out.add(w == null ? '$key should be gone' : '$key is gone');
      }
      continue;
    }
    for (final f in {...w.keys, ...g.keys}) {
      final a = w[f];
      final b = g[f];
      if (_same(f, a, b)) continue;
      final from = s?[f];
      if (loose.contains(f) && a is num && b is num && from is num) {
        if ((a - from).sign == (b - from).sign) continue;
      }
      // A new thing's id differs every time.
      if (a is String && b is String && _fresh(a, start) == _fresh(b, start)) {
        continue;
      }
      out.add('$key.$f: want $a, got $b (was $from)');
    }
  }
  // New things have new ids, so they are compared as a bag.
  List<String> added(Facts x) => [
        for (final e in x.entries)
          if (!start.containsKey(e.key) && !e.key.startsWith('wall:'))
            '${e.key.split(':').first} ${_fresh(jsonEncode({
                  for (final f in e.value.entries)
                    if (!_placeOfNew.contains(f.key) || loose.contains('+${f.key}'))
                      f.key: f.value is num ? _round(f.value! as num) : f.value
                }), start)}'
      ];
  final left = added(got);
  for (final a in added(want)) {
    if (!left.remove(a)) out.add('missing: $a');
  }
  for (final a in left) {
    out.add('extra: $a');
  }
  return out;
}

num _round(num v) => v.abs() < 1000 ? v.round() : (v / 100).round() * 100;

bool _same(String field, Object? a, Object? b) => a is num && b is num
    ? (a - b).abs() <= (_near[field] ?? _nearMm)
    : a == b;

/// [text] with every id that is not of [start] as "new".
String _fresh(String text, Facts start) {
  final known = {for (final k in start.keys) k.substring(k.indexOf(':') + 1)};
  return text.replaceAllMapped(
      RegExp(r'[0-9a-f]{8}-[0-9a-f-]{27}|\bnew\d+\b'),
      (m) => known.contains(m[0]) ? m[0]! : 'new');
}

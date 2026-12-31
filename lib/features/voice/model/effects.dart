import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';

/// What a call changed in the design, measured by comparing the house
/// before and after it: "r4 area 22.1 → 18.0 m2", "o3 width 1800 → 1500 mm",
/// "u7 gone". So the assistant can speak of the side effects of what it did
/// ("the kitchen is 4 m² smaller now") from the house, not from its guess.
///
/// [names] gives the short name of an id, the ones that are gone included.
/// At most [most] lines; a last one says how many more there are.
List<String> designEffects(
    HouseDocument before, HouseDocument after, String? Function(String) names,
    {int most = 12}) {
  final was = _facts(before);
  final now = _facts(after);
  final out = <String>[];
  String name(String id) => names(id) ?? 'a thing';
  for (final MapEntry(key: id, value: a) in was.entries) {
    final b = now[id];
    if (b == null) {
      out.add('${name(id)} gone');
      continue;
    }
    for (final MapEntry(key: field, value: (from, unit)) in a.entries) {
      final to = b[field]?.$1;
      if (to != null && '$to' != '$from') {
        out.add([id.isEmpty ? 'house' : name(id), field, '$from → $to', unit]
            .where((s) => s.isNotEmpty)
            .join(' '));
      }
    }
  }
  for (final MapEntry(key: id, value: b) in now.entries) {
    if (!was.containsKey(id)) {
      out.add('${name(id)} new'
          '${[for (final f in b.entries) ', ${f.key} ${f.value.$1}${f.value.$2.isEmpty ? '' : ' ${f.value.$2}'}'].join()}');
    }
  }
  return out.length <= most
      ? out
      : [...out.take(most), 'and ${out.length - most} more changes'];
}

/// Id → field → value and unit; the house itself has the id ''.
Map<String, Map<String, (Object, String)>> _facts(HouseDocument doc) {
  final derived = deriveHouse(doc);
  return {
    '': {
      'width': (doc.footprint.width, 'mm'),
      'depth': (doc.footprint.depth, 'mm'),
      'roof': (doc.roof.type.name, ''),
      'floors': (doc.floors.length, ''),
      'outer wall material': (doc.extras.cost.outerUnit.name, ''),
      'inner wall material': (doc.extras.cost.innerUnit.name, ''),
      'facade': (doc.extras.exterior.facade.name, ''),
      'roof covering': (doc.extras.exterior.roof.name, ''),
    },
    for (final (i, f) in doc.floors.indexed) ...{
      f.id: {'height': (f.height, 'mm')},
      for (final r in f.rooms)
        r.id: {
          'name': ('"${r.name}"', ''),
          'type': (r.type.name, ''),
          if (derived.floors[i].base.roomsById[r.id] case final g?)
            'area': ((g.nominalArea / 1e6).toStringAsFixed(1), 'm2'),
        },
      for (final o in f.openings)
        o.id: {
          'width': (o.width, 'mm'),
          'height': (o.height, 'mm'),
          'sill': (o.sill, 'mm'),
          if (derived.floors[i].openings
                  .where((p) => p.opening.id == o.id)
                  .firstOrNull
              case final p?) ...{
            'wall': (p.axis.pos, 'mm'),
            'along the wall': (p.start.round(), 'mm'),
          },
          'main entrance': (o.id == doc.mainEntranceOpeningId ? 'yes' : 'no', ''),
        },
      for (final s in f.stairs) s.id: {'type': (s.type.name, '')},
    },
    for (final u in doc.extras.furniture)
      u.id: {
        'kind': (u.kind.name, ''),
        'at': ('x${u.x} y${u.y}', ''),
      },
  };
}

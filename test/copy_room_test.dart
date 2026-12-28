import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/analysis/house_analysis.dart';
import 'package:yusal/features/editor/engine/core/commands/house_templates.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/geometry/furniture_rules.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';

/// Fitting out one room as another, and sizing several doors and windows
/// together: whole or not at all, and nothing else is touched.
void main() {
  var n = 0;
  String next() => 'cr${n++}';
  const stamp = '2026-12-28T00:00:00Z';
  CommandResult attempt(
          HouseDocument doc, String kind, Map<String, dynamic> args) =>
      executeCommand(extractDesignState(doc), DesignCommand(kind, args),
          CommandContext(newId: next, now: () => stamp));
  HouseDocument run(HouseDocument doc, String kind, Map<String, dynamic> args) {
    final result = attempt(doc, kind, args);
    expect(result, isA<Applied>(),
        reason: result is Rejected ? result.message : kind);
    return composeDocument(doc.meta, (result as Applied).newState);
  }

  /// The house with every room of the ground floor furnished.
  HouseDocument furnished(HouseDocument doc) => run(doc, 'FurnishRooms', {
        'floorId': doc.floors.first.id,
        'roomIds': [for (final r in doc.floors.first.rooms) r.id],
        'variant': 0,
        'replace': true
      });

  List<String> layout(HouseDocument doc, int floor, String room) => [
        for (final f in furnitureInRoom(doc, doc.floors[floor].id, room))
          '${f.kind.name} ${f.x} ${f.y} ${f.width} ${f.depth}'
      ]..sort();

  final houses = {
    'kz': createKazakhTemplate(stamp, next),
    for (final kind in ['three', 'five', 'two'])
      kind: createTemplate(kind, stamp, next),
  };

  test('a room the same upstairs gets the very same layout', () {
    var doc = createKazakhTemplate(stamp, next);
    doc = run(doc, 'CopyFloor', {'floorId': doc.floors.first.id});
    doc = furnished(doc);
    final pairs = [
      for (final (i, r) in doc.floors[0].rooms.indexed)
        (r.id, doc.floors[1].rooms[i].id)
    ];
    var copied = 0;
    for (final (from, to) in pairs) {
      if (layout(doc, 0, from).isEmpty) continue;
      final after = run(doc, 'CopyRoom',
          {'roomId': from, 'toRoomId': to, 'replace': true});
      expect(layout(after, 1, to), layout(doc, 0, from));
      expect(layout(after, 0, from), layout(doc, 0, from));
      copied++;
    }
    expect(copied, greaterThan(2));
  });

  test('any room into any other: whole and sound, or nothing', () {
    var done = 0;
    var refused = 0;
    for (final MapEntry(:key, :value) in houses.entries) {
      final doc = furnished(value);
      final rooms = doc.floors.first.rooms;
      for (final from in rooms) {
        for (final to in rooms) {
          if (from.id == to.id) continue;
          for (final mirror in [null, 'horizontal', 'vertical']) {
            final result = attempt(doc, 'CopyRoom', {
              'roomId': from.id,
              'toRoomId': to.id,
              if (mirror != null) 'mirror': mirror,
              'replace': true,
            });
            final why = '$key ${from.type} to ${to.type} $mirror';
            if (result is! Applied) {
              refused++;
              continue;
            }
            done++;
            final after = composeDocument(doc.meta, result.newState);
            expect(layout(after, 0, to.id).length,
                layout(doc, 0, from.id).length,
                reason: why);
            for (final other in rooms) {
              if (other.id == to.id) continue;
              expect(layout(after, 0, other.id), layout(doc, 0, other.id),
                  reason: why);
            }
            expect(
                after.floors.first.rooms.firstWhere((r) => r.id == to.id).type,
                from.type,
                reason: why);
            expect(after.extras.furniture.map((f) => f.id).toSet().length,
                after.extras.furniture.length);
          }
        }
      }
    }
    expect(done, greaterThan(20));
    expect(refused, greaterThan(0));
  });

  test('what stands in the other room stays unless it is to be replaced', () {
    final doc = furnished(houses['kz']!);
    final rooms = [
      for (final r in doc.floors.first.rooms)
        if (layout(doc, 0, r.id).isNotEmpty) r.id
    ];
    final result =
        attempt(doc, 'CopyRoom', {'roomId': rooms[0], 'toRoomId': rooms[1]});
    expect((result as Rejected).reason, 'OCCUPIED');
  });

  test('windows go along to the room upstairs', () {
    var doc = createKazakhTemplate(stamp, next);
    doc = run(doc, 'CopyFloor', {'floorId': doc.floors.first.id});
    final derived = deriveHouse(doc);
    List<String> windows(HouseDocument d, int floor, String room) {
      final g = deriveHouse(d).floors[floor];
      return [
        for (final p in g.openings)
          if (p.opening is WindowOpening && openingTouches(p, g.base, room))
            '${p.start} ${p.end} ${p.opening.height} ${p.opening.sill}'
      ]..sort();
    }

    final i = doc.floors[0].rooms
        .indexWhere((r) => windows(doc, 0, r.id).isNotEmpty);
    final from = doc.floors[0].rooms[i].id;
    final to = doc.floors[1].rooms[i].id;
    // The one upstairs loses its windows first.
    for (final p in derived.floors[1].openings) {
      if (p.opening is WindowOpening &&
          openingTouches(p, derived.floors[1].base, to)) {
        doc = run(doc, 'DeleteOpening', {'openingId': p.opening.id});
      }
    }
    expect(windows(doc, 1, to), isEmpty);
    doc = run(doc, 'CopyRoom',
        {'roomId': from, 'toRoomId': to, 'replace': true, 'windows': true});
    expect(windows(doc, 1, to), windows(doc, 0, from));
  });

  test('several windows take one size together, or none do', () {
    final doc = houses['kz']!;
    final windows = [
      for (final o in doc.floors.first.openings)
        if (o is WindowOpening) o.id
    ];
    expect(windows.length, greaterThan(1));
    final lower = run(doc, 'ResizeOpenings',
        {'openingIds': windows, 'height': 1300, 'sill': 800});
    for (final o in lower.floors.first.openings) {
      if (windows.contains(o.id)) {
        expect((o.height, o.sill), (1300, 800));
      } else {
        expect(o.height,
            doc.floors.first.openings.firstWhere((x) => x.id == o.id).height);
      }
    }
    expect(
        attempt(doc, 'ResizeOpenings', {'openingIds': windows, 'width': 9000}),
        isA<Rejected>());
  });
}

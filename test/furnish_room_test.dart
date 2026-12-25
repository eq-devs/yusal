import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';

/// One tap furnishes a room: what it has to have, where it can be used.
void main() {
  var n = 0;
  String next() => 'f${n++}';
  final template = createKazakhTemplate('2026-12-22T00:00:00Z', next);
  final doc = composeDocument(
      template.meta, extractDesignState(template).withExtras(HouseExtras()));
  final floor = doc.floors.first;
  final derived = deriveHouse(doc).floors.first;

  CommandResult furnish(HouseDocument d, List<String> rooms, int variant) =>
      executeCommand(
          extractDesignState(d),
          DesignCommand('FurnishRooms',
              {'floorId': floor.id, 'roomIds': rooms, 'variant': variant}),
          CommandContext(newId: next, now: () => ''));
  List<FurnitureItem> pieces(CommandResult r) =>
      (r as Applied).newState.extras.furniture;

  bool overlap(FurnitureItem a, FurnitureItem b) =>
      a.x < b.right && b.x < a.right && a.y < b.top && b.y < a.top;

  test('every furnished piece can stand where it is put', () {
    for (final room in floor.rooms) {
      final clear = derived.base.roomsById[room.id]!.clearRects;
      for (var v = 0; v < 6; v++) {
        final r = furnish(doc, [room.id], v);
        if (r is! Applied) continue;
        final items = pieces(r);
        for (final f in items) {
          final name = '${room.type.name} $v ${f.kind.name}';
          var inside = 0.0;
          for (final c in clear) {
            final w = (f.right < c.right ? f.right : c.right) -
                (f.x > c.left ? f.x : c.left);
            final h = (f.top < c.top ? f.top : c.top) -
                (f.y > c.bottom ? f.y : c.bottom);
            if (w > 0 && h > 0) inside += w * h;
          }
          expect(inside, closeTo(f.width * f.depth, f.width * f.depth * 0.01),
              reason: '$name is in the room');
          for (final g in items) {
            // Chairs are pushed in under their table.
            if (g.id == f.id ||
                f.kind == FurnitureKind.chair ||
                g.kind == FurnitureKind.chair) {
              continue;
            }
            expect(overlap(f, g), isFalse, reason: '$name on ${g.kind.name}');
          }
          for (final p in derived.openings) {
            if (p.opening is WindowOpening) continue;
            final h = p.axis.dir == AxisDir.H;
            final from = h ? f.x : f.y;
            final to = h ? f.right : f.top;
            final low = h ? f.y : f.x;
            final high = h ? f.top : f.right;
            final before = from < p.end &&
                to > p.start &&
                low < p.axis.pos + 700 &&
                high > p.axis.pos - 700;
            expect(before, isFalse, reason: '$name stands in a doorway');
          }
        }
      }
    }
  });

  test('a room gets what it is for', () {
    const needs = {
      RoomType.bedroom: [FurnitureKind.wardrobe],
      RoomType.living: [FurnitureKind.sofa, FurnitureKind.tvStand],
      RoomType.kitchen: [FurnitureKind.sink, FurnitureKind.stove],
      RoomType.bathroom: [FurnitureKind.toilet, FurnitureKind.basin],
    };
    for (final room in floor.rooms) {
      final wanted = needs[room.type];
      if (wanted == null) continue;
      final kinds = {
        for (final f in pieces(furnish(doc, [room.id], 0))) f.kind
      };
      expect(kinds, containsAll(wanted), reason: room.type.name);
      if (room.type == RoomType.bedroom) {
        expect(
            kinds.contains(FurnitureKind.bed) ||
                kinds.contains(FurnitureKind.singleBed),
            isTrue);
      }
    }
  });

  test('another go is another layout, and what stands there stays', () {
    final living = floor.rooms.firstWhere((r) => r.type == RoomType.living);
    String at(List<FurnitureItem> items) =>
        [for (final f in items) '${f.kind.name}@${f.x},${f.y}'].join(' ');
    final layouts = {
      for (var v = 0; v < 3; v++) at(pieces(furnish(doc, [living.id], v)))
    };
    expect(layouts.length, greaterThan(1));

    final once = furnish(doc, [living.id], 0) as Applied;
    final again =
        furnish(composeDocument(doc.meta, once.newState), [living.id], 1);
    expect(again, isA<Rejected>(), reason: 'nothing is missing any more');
  });

  test('T31: a furnished room is refilled only when asked to replace', () {
    final living = floor.rooms.firstWhere((r) => r.type == RoomType.living).id;
    final once = composeDocument(
        doc.meta, (furnish(doc, [living], 0) as Applied).newState);
    final count = once.extras.furniture.length;
    // Again without replace adds nothing: nothing is missing.
    expect(furnish(once, [living], 1), isA<Rejected>());
    final again = executeCommand(
        extractDesignState(once),
        DesignCommand('FurnishRooms', {
          'floorId': floor.id,
          'roomIds': [living],
          'variant': 1,
          'replace': true
        }),
        CommandContext(newId: next, now: () => ''));
    final replaced = pieces(again);
    expect(replaced.length, count);
    expect(
        replaced
            .map((f) => f.id)
            .toSet()
            .intersection(once.extras.furniture.map((f) => f.id).toSet()),
        isEmpty);
  });

  test('no table stands between the sofa and the screen', () {
    final living = floor.rooms.firstWhere((r) => r.type == RoomType.living);
    for (var v = 0; v < 6; v++) {
      final by = {
        for (final f in pieces(furnish(doc, [living.id], v))) f.kind: f
      };
      final (sofa, tv) = (by[FurnitureKind.sofa], by[FurnitureKind.tvStand]);
      final table = by[FurnitureKind.diningTable];
      if (sofa == null || tv == null || table == null) continue;
      final h = sofa.width < sofa.depth;
      final middle = h ? table.y + table.depth / 2 : table.x + table.width / 2;
      expect(
          middle > (h ? sofa.y : sofa.x) &&
              middle < (h ? sofa.top : sofa.right),
          isFalse,
          reason: 'layout $v');
    }
  });

  test('a whole floor at once is quick', () {
    final clock = Stopwatch()..start();
    final items = pieces(furnish(doc, [for (final r in floor.rooms) r.id], 0));
    expect(items.length, greaterThan(12));
    expect(clock.elapsedMilliseconds, lessThan(3000));
    // ignore: avoid_print
    print('${items.length} pieces in ${clock.elapsedMilliseconds} ms');
  });
}

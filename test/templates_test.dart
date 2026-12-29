import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/core/commands/house_templates.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/checks/check_engine.dart';

void main() {
  for (final kind in houseTemplates.keys) {
    test('$kind template is valid and renders without invalid openings', () {
      var sequence = 0;
      final doc =
          createTemplate(kind, '2026-09-30T00:00:00Z', () => 'id${sequence++}');
      expect(validateHouse(doc), isEmpty);
      expect(loadHouse(utf8.encode(encodeHouse(doc))).document, doc);
      final derived = deriveHouse(doc);
      expect(derived.scene3d, isNotEmpty);
      expect(
          derived.floors
              .expand((f) => f.openings)
              .every((p) => p.status == 'ok'),
          isTrue);
      // A blank page has no doors yet, so no way in (R04, R08).
      expect(
          runChecks(doc, derived).where((r) =>
              r.level == 'important' &&
              (kind != 'blank' || !const {'R04', 'R08'}.contains(r.ruleId))),
          isEmpty);
    });
  }

  const stamp = '2026-12-29T00:00:00Z';
  for (final kind in ['kz', ...houseTemplates.keys.where((k) => k != 'blank')]) {
    group('$kind template is a house one can live in:', () {
      var n = 0;
      final doc = kind == 'kz'
          ? createKazakhTemplate(stamp, () => 'k${n++}')
          : createTemplate(kind, stamp, () => 'k${n++}');
      final derived = deriveHouse(doc);

      /// The rooms on the two sides of [p]; outside is left out.
      Set<String> sides(DerivedFloor f, OpeningPlacement p) => {
            for (final e in f.base.edgesOnAxis(p.axis.id))
              if (e.start.pos < p.end && p.start < e.end.pos)
                for (final cell in [e.negative, e.positive])
                  if (f.base.owners[cell] case final id?) id
          };
      bool door(OpeningPlacement p) => p.opening.kind != OpeningKind.window;

      test('one way in, and no door in the outer wall upstairs', () {
        for (final (i, f) in derived.floors.indexed) {
          final out = [
            for (final p in f.openings)
              if (door(p) && p.host?.kind == 'exterior') p
          ];
          // A boiler room has a way out of its own.
          final other = [
            for (final p in out)
              if (p.opening.id != doc.mainEntranceOpeningId)
                doc.floors[i].rooms
                    .firstWhere((r) => r.id == sides(f, p).single)
                    .name
          ];
          expect(other, kind == 'kz' ? ['锅炉房'] : isEmpty);
          expect(out.length - other.length, i == 0 ? 1 : 0);
        }
      });

      test('every room is reached from inside, none through a bedroom', () {
        for (final (i, f) in derived.floors.indexed) {
          final floor = doc.floors[i];
          final next = <String, Set<String>>{
            for (final r in floor.rooms) r.id: {}
          };
          void join(Set<String> both) {
            final pair = both.where(next.containsKey).toSet();
            if (pair.length != 2) return;
            next[pair.first]!.add(pair.last);
            next[pair.last]!.add(pair.first);
          }

          for (final p in f.openings.where(door)) {
            join(sides(f, p));
          }
          for (final e in f.base.edges.where((e) => e.kind == 'open')) {
            join({
              for (final cell in [e.negative, e.positive])
                if (f.base.owners[cell] case final id?) id
            });
          }
          final start = i == 0
              ? sides(
                  f,
                  f.openings.firstWhere(
                      (p) => p.opening.id == doc.mainEntranceOpeningId))
              : {floor.rooms.firstWhere((r) => r.name == '楼梯间').id};
          final seen = {...start};
          final queue = [...start];
          while (queue.isNotEmpty) {
            final at = queue.removeLast();
            final type = floor.rooms.firstWhere((r) => r.id == at).type;
            if (type == RoomType.bedroom || type == RoomType.bathroom) continue;
            queue.addAll(next[at]!.where(seen.add));
          }
          expect(seen, hasLength(floor.rooms.length), reason: floor.name);
        }
      });

      if (kind == 'two') {
        test('the stairs stay inside their own place', () {
          final stair = derived.floors.first.stairs.single;
          final place = stair.opening;
          for (final p in [...stair.steps, ...stair.landings]) {
            expect(p.rect.left, greaterThanOrEqualTo(place.left));
            expect(p.rect.right, lessThanOrEqualTo(place.right));
            expect(p.rect.bottom, greaterThanOrEqualTo(place.bottom));
            expect(p.rect.top, lessThanOrEqualTo(place.top));
          }
        });

        test('the stairs come up at a door, not at a wall', () {
          final steps = derived.floors.first.stairs.single.steps;
          final top = steps.reduce((a, b) => a.height > b.height ? a : b).rect;
          final hall =
              doc.floors[1].rooms.firstWhere((r) => r.name == '楼梯间').id;
          final way = derived.floors[1].openings.singleWhere(
              (p) => door(p) && sides(derived.floors[1], p).contains(hall));
          expect(way.start, greaterThanOrEqualTo(top.bottom));
          expect(way.end, lessThanOrEqualTo(top.top));
          expect((way.axis.pos - top.left).abs(), lessThan(400));
        });
      }

      test('glass is an eighth of the floor or more where people stay', () {
        const lit = {RoomType.living, RoomType.bedroom, RoomType.kitchen};
        for (final (i, f) in derived.floors.indexed) {
          for (final r in doc.floors[i].rooms.where((r) => lit.contains(r.type))) {
            final glass = [
              for (final p in f.openings)
                if (!door(p) &&
                    p.status == 'ok' &&
                    p.host?.kind == 'exterior' &&
                    sides(f, p).contains(r.id))
                  p.opening.width * p.opening.height
            ].fold(0, (a, b) => a + b);
            expect(glass / f.base.roomsById[r.id]!.clearArea,
                greaterThanOrEqualTo(1 / 8),
                reason: '${doc.floors[i].name} ${r.name}');
          }
        }
      });
    });
  }
}

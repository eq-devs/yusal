import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/commands/room_commands.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';

/// T29: a door keeps a jamb from the corner, and the way in stays on an
/// outside wall of the ground floor.
void main() {
  var n = 0;
  String next() => 'or_${n++}';
  final ctx = CommandContext(newId: next, now: () => '2026-12-25T00:00:00Z');
  CommandResult exec(HouseDocument doc, String kind, Map<String, dynamic> a) =>
      executeCommand(extractDesignState(doc), DesignCommand(kind, a), ctx);
  HouseDocument run(HouseDocument doc, String kind, Map<String, dynamic> a) {
    final r = exec(doc, kind, a);
    expect(r, isA<Applied>(), reason: r is Rejected ? r.message : kind);
    return composeDocument(doc.meta, (r as Applied).newState);
  }

  /// Two rooms split at x = 5000, a door on the front wall of the left one
  /// and one in the wall between them.
  (HouseDocument, String front, String inner) house() {
    var doc = createHouse(
        name: 'O',
        width: 10000,
        depth: 8000,
        columns: 1,
        rows: 1,
        initialRoom: true,
        timestamp: ctx.now(),
        newId: next);
    final floor = doc.floors.first.id;
    doc = run(doc, 'AddDrawnWall',
        {'floorId': floor, 'x0': 5000, 'y0': 0, 'x1': 5000, 'y1': 8000});
    final base = deriveFloorBase(doc, floor);
    final front = base.wallSegments.firstWhere((w) =>
        w.axis.kind == 'boundary' &&
        w.axis.dir == AxisDir.H &&
        w.axis.pos == 0 &&
        w.end.pos <= 5000);
    final split =
        base.wallSegments.firstWhere((w) => w.axis.kind != 'boundary');
    doc = run(doc, 'AddOpening', {
      'floorId': floor,
      'anchor': front.ref.anchor,
      'kind': OpeningKind.door,
      'tapT': 2000,
      'centerAtTap': true,
    });
    final frontId = doc.floors.first.openings.last.id;
    doc = run(doc, 'AddOpening', {
      'floorId': floor,
      'anchor': split.ref.anchor,
      'kind': OpeningKind.door,
      'tapT': 3000,
      'centerAtTap': true,
    });
    return (doc, frontId, doc.floors.first.openings.last.id);
  }

  test('a door is not pushed up against the wall beside it', () {
    final (doc, front, _) = house();
    final r = exec(doc, 'MoveOpening', {
      'openingId': front,
      'position': {'type': 'fromStart', 'd': 0}
    });
    expect(r, isA<Rejected>());
    expect((r as Rejected).message, '门离墙角至少留 0.10 米');
    final atSplit = exec(doc, 'MoveOpening', {
      'openingId': front,
      'position': {'type': 'fromStart', 'd': 4000}
    });
    expect((atSplit as Rejected).message, '门离墙角至少留 0.10 米');
    expect(
        exec(doc, 'MoveOpening', {
          'openingId': front,
          'position': {'type': 'fromStart', 'd': 800}
        }),
        isA<Applied>());
  });

  test('the way in is a door on an outside wall of the ground floor', () {
    var (doc, front, inner) = house();
    final r = exec(doc, 'SetMainEntrance', {'openingId': inner});
    expect((r as Rejected).message, '入户门要在一楼的外墙上');
    doc = run(doc, 'SetMainEntrance', {'openingId': front});
    expect(doc.mainEntranceOpeningId, front);
  });
}

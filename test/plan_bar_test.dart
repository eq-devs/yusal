import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/core/checks/check_engine.dart';
import 'package:yusal/features/editor/engine/core/commands/room_commands.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';
import 'package:yusal/features/editor/engine/core/geometry/furniture_rules.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/render2d/floor_plan_painter.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/shared/ui/toast.dart';
import 'package:yusal/service/storage/project_store.dart';

import 'storage_test.dart' show MemoryFiles;
import 'tabs.dart';

/// The phone's plan: what is tapped is worked on in the bar, one thing in
/// hand serves many walls, floors are one tap apart.
void main() {
  var sequence = 0;
  String next() => 'pb${sequence++}';
  final ctx = CommandContext(newId: next, now: () => '2026-12-22T00:00:00Z');
  HouseDocument run(HouseDocument doc, String kind, Map<String, dynamic> args) {
    final r =
        executeCommand(extractDesignState(doc), DesignCommand(kind, args), ctx);
    expect(r, isA<Applied>(), reason: '$kind: $r');
    return composeDocument(doc.meta, (r as Applied).newState);
  }

  /// Two rooms, one over the other, with a wall at 5 m.
  HouseDocument house() {
    final doc = createHouse(
        name: '底栏',
        width: 10000,
        depth: 12000,
        columns: 1,
        rows: 1,
        initialRoom: true,
        timestamp: ctx.now(),
        newId: next);
    return run(doc, 'AddDrawnWall', {
      'floorId': doc.floors.first.id,
      'x0': 0,
      'y0': 5000,
      'x1': 10000,
      'y1': 5000
    });
  }

  final canvas = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is FloorPlanPainter);
  FloorPlanPainter painter(WidgetTester t) =>
      t.widget<CustomPaint>(canvas).painter! as FloorPlanPainter;
  Offset point(WidgetTester t, double x, double y) =>
      t.getTopLeft(canvas) + painter(t).point(x, y, t.getSize(canvas));

  Future<Future<HouseDocument> Function()> mount(
      WidgetTester t, HouseDocument doc) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final store = ProjectStore(fileSystem: MemoryFiles());
    final id = await store.createProject(doc);
    await t.pumpWidget(ProviderScope(
        child: MaterialApp(
            home: HouseEditor(entry: ProjectEntry(id, doc), store: store))));
    await t.pumpAndSettle();
    addTearDown(() async {
      await t.pumpWidget(const ProviderScope(child: SizedBox.shrink()));
      await t.pumpAndSettle();
    });
    return () async {
      await t.pump(const Duration(milliseconds: 1600));
      await t.pumpAndSettle();
      return store.openProject(id);
    };
  }

  Future<void> tap(WidgetTester t, String key) async {
    await t.tap(find.byKey(ValueKey(key)));
    await t.pumpAndSettle();
  }

  testWidgets('a tapped wall is worked on in the bar', (t) async {
    final saved = await mount(t, house());
    await t.tapAt(point(t, 3000, 5000));
    await t.pumpAndSettle();
    expect(find.text('内墙'), findsOneWidget);
    // In the bar at the bottom, nothing over the plan.
    expect(t.getTopLeft(find.byKey(const ValueKey('wall-thickness'))).dy,
        greaterThan(844 - 120));

    // It stays while the wall is dragged.
    final g = await t.startGesture(point(t, 5000, 5000));
    await t.pump();
    await g.moveTo(point(t, 5000, 5400));
    await t.pump();
    await g.moveTo(point(t, 5000, 6000));
    await t.pump();
    expect(find.text('内墙'), findsOneWidget);
    await g.up();
    await t.pumpAndSettle();
    expect(find.text('内墙'), findsOneWidget);
    final moved = await saved();
    expect(
        resolveFloorAxes(moved, moved.floors.first.id)!
            .h
            .map((a) => a.pos)
            .toList(),
        contains(6000));

    await tap(t, 'wall-add-door');
    expect((await saved()).floors.first.openings.single, isA<DoorOpening>());
    expect(t.takeException(), isNull);
  });

  testWidgets(
      'T2: three taps on one spot put down one sofa, and Done stays in view',
      (t) async {
    final saved = await mount(t, house());
    await openPanel(t, 'quick-furniture');
    await t.tap(find.byKey(const ValueKey('furniture-sofa')));
    await t.pumpAndSettle();
    final spot = point(t, 4000, 8000);
    await t.tapAt(spot);
    await t.pumpAndSettle();
    // No card comes up over the piece; the way out stays.
    expect(find.byKey(const Key('tool-done')), findsOneWidget);
    expect(find.textContaining('再放一件'), findsOneWidget);
    expect(find.byKey(const Key('selection-grip')), findsNothing);
    await t.tapAt(spot);
    await t.pumpAndSettle();
    await t.tapAt(spot);
    await t.pumpAndSettle();
    // The next tap on it picked it instead of stacking another.
    expect((await saved()).extras.furniture, hasLength(1));
    expect(find.byKey(const Key('selection-grip')), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('T1: a tap outside the house puts no sofa down, and says why',
      (t) async {
    final saved = await mount(t, house());
    await openPanel(t, 'quick-furniture');
    await t.tap(find.byKey(const ValueKey('furniture-sofa')));
    await t.pumpAndSettle();
    await t.tapAt(point(t, 11500, 6000));
    await t.pumpAndSettle();
    expect(find.text('家具要放在房子里面'), findsOneWidget);
    expect((await saved()).extras.furniture, isEmpty);
    // Near a wall inside, it stands against the wall, not in it.
    await t.tapAt(point(t, 300, 2000));
    await t.pumpAndSettle();
    final sofa = (await saved()).extras.furniture.single;
    expect(sofa.x, greaterThanOrEqualTo(200));
    expect(t.takeException(), isNull);
  });

  testWidgets('T3: deleting a room says what goes with it, and can be undone',
      (t) async {
    var doc = house();
    doc = run(doc, 'AddFurniture', {
      'floorId': doc.floors.first.id,
      'kind': FurnitureKind.sofa,
      'x': 3000,
      'y': 8000
    });
    final saved = await mount(t, doc);
    await t.tapAt(point(t, 7000, 10000));
    await t.pumpAndSettle();
    await t.fling(
        find.byKey(const Key('selection-grip')), const Offset(0, -60), 900);
    await t.pumpAndSettle();
    await t.tap(find.text('删除房间'));
    await t.pumpAndSettle();
    expect(find.textContaining('会一起删掉1 件家具'), findsOneWidget);
    await t.tap(find.text('删除').last);
    await t.pumpAndSettle();
    final after = await saved();
    expect(after.floors.first.rooms, hasLength(1));
    expect(after.extras.furniture, isEmpty);
    expect(find.textContaining('已删除'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('an outer wall has the same card, and can be let go', (t) async {
    final saved = await mount(t, house());
    await t.tapAt(point(t, 3000, 60));
    await t.pumpAndSettle();
    expect(find.text('外墙'), findsOneWidget);
    expect(find.byKey(const ValueKey('selection-delete')), findsNothing);
    expect(painter(t).highlights, hasLength(1), reason: 'marked on the plan');
    await tap(t, 'wall-add-window');
    expect((await saved()).floors.first.openings.single, isA<WindowOpening>());

    await t.tapAt(point(t, 7000, 60));
    await t.pumpAndSettle();
    expect(find.text('外墙'), findsOneWidget);
    await t.tap(find.byTooltip('关闭'));
    await t.pumpAndSettle();
    expect(find.text('外墙'), findsNothing);
    expect(find.byKey(const ValueKey('quick-opening')), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('T8: an outer wall is taken away only when asked, and given back',
      (t) async {
    final saved = await mount(t, house());
    await t.tapAt(point(t, 3000, 60));
    await t.pumpAndSettle();
    final open = find.byKey(const ValueKey('wall-open'));
    if (open.evaluate().isEmpty) {
      await t.fling(
          find.byKey(const Key('selection-grip')), const Offset(0, -60), 900);
      await t.pumpAndSettle();
    }
    await t.tap(open);
    await t.pumpAndSettle();
    expect(find.text('去掉这段外墙？'), findsOneWidget);
    expect(find.text('房子这一面会敞开。'), findsOneWidget);
    await t.tap(find.text('去掉'));
    await t.pumpAndSettle();
    expect((await saved()).floors.first.wallOverrides.whereType<OpenWall>(),
        hasLength(1));
    await t.tap(find.text('恢复原样').last);
    await t.pumpAndSettle();
    expect((await saved()).floors.first.wallOverrides.whereType<OpenWall>(),
        isEmpty);
    expect(t.takeException(), isNull);
  });

  testWidgets('T12: deleting the front door asks first, and can be undone',
      (t) async {
    var doc = house();
    final front = deriveFloorBase(doc, doc.floors.first.id)
        .wallSegments
        .firstWhere((w) => w.axis.id == '@bottom');
    doc = run(doc, 'AddOpening', {
      'floorId': doc.floors.first.id,
      'anchor': front.ref.anchor,
      'kind': OpeningKind.door,
      'tapT': 5000,
      'centerAtTap': true,
    });
    final door = doc.floors.first.openings.single.id;
    doc = run(doc, 'SetMainEntrance', {'openingId': door});
    final saved = await mount(t, doc);
    await t.tapAt(point(t, 5000, 120));
    await t.pumpAndSettle();
    await tap(t, 'selection-delete');
    expect(find.text('删掉入户门？'), findsOneWidget);
    await t.tap(find.text('取消'));
    await t.pumpAndSettle();
    expect((await saved()).floors.first.openings, hasLength(1));
    await tap(t, 'selection-delete');
    await t.tap(find.text('删除').last);
    await t.pumpAndSettle();
    final gone = await saved();
    expect(gone.floors.first.openings, isEmpty);
    // The house with no way in is an important problem, not a suggestion.
    expect(
        runChecks(gone, deriveHouse(gone))
            .where((r) => r.ruleId == 'R08' || r.ruleId == 'R04')
            .map((r) => r.level)
            .toSet(),
        {'important'});
    await t.tap(find.text('撤销').last);
    await t.pumpAndSettle();
    expect((await saved()).mainEntranceOpeningId, door);
    expect(t.takeException(), isNull);
  });

  testWidgets('T30: the wall decides door or window; a window inside asks',
      (t) async {
    var doc = house();
    final front = deriveFloorBase(doc, doc.floors.first.id)
        .wallSegments
        .firstWhere((w) => w.axis.id == '@bottom');
    doc = run(doc, 'AddOpening', {
      'floorId': doc.floors.first.id,
      'anchor': front.ref.anchor,
      'kind': OpeningKind.door,
      'tapT': 5000,
      'centerAtTap': true,
    });
    final saved = await mount(t, doc);
    expect(find.text('门窗'), findsWidgets);
    // A door already: an outside wall gets a window, the wall between the
    // rooms a door.
    await openPanel(t, 'quick-opening');
    await t.tapAt(point(t, 60, 2500));
    await t.pumpAndSettle();
    await t.tapAt(point(t, 3000, 5000));
    await t.pumpAndSettle();
    var floor = (await saved()).floors.first;
    expect(floor.openings.whereType<WindowOpening>(), hasLength(1));
    expect(floor.openings.whereType<DoorOpening>(), hasLength(2));
    // A window picked by hand on that wall is put, and the plan asks.
    await tap(t, 'quick-window');
    await t.tapAt(point(t, 7500, 5000));
    await t.pumpAndSettle();
    expect(find.text('这扇窗在两间房之间'), findsOneWidget);
    await t.tap(find.text('换成门'));
    await t.pumpAndSettle();
    floor = (await saved()).floors.first;
    expect(floor.openings.whereType<DoorOpening>(), hasLength(3));
    expect(t.takeException(), isNull);
  });

  testWidgets('T31: three copies of a bed land in three free spots', (t) async {
    final plain = house();
    final doc = run(plain, 'AddFurniture', {
      'id': 'bed',
      'floorId': plain.floors.first.id,
      'kind': FurnitureKind.bed,
      'x': 3000,
      'y': 1500,
    });
    final saved = await mount(t, doc);
    final bed = doc.extras.furniture.single;
    await t.tapAt(point(t, bed.x + bed.width / 2, bed.y + bed.depth / 2));
    await t.pumpAndSettle();
    final copy = find.text('复制');
    if (copy.evaluate().isEmpty) {
      await t.fling(
          find.byKey(const Key('selection-grip')), const Offset(0, -60), 900);
      await t.pumpAndSettle();
    }
    for (var i = 0; i < 3; i++) {
      await t.tap(find.text('复制').last);
      await t.pumpAndSettle();
    }
    final beds = (await saved()).extras.furniture;
    expect(beds, hasLength(4));
    for (final a in beds) {
      for (final b in beds) {
        if (a.id != b.id) expect(standInEachOther(a, b), isFalse);
      }
    }
    expect(t.takeException(), isNull);
  });

  testWidgets('T20: undo says what came back, under the 3D switch', (t) async {
    final plain = house();
    final doc = run(plain, 'AddFurniture', {
      'id': 'bed',
      'floorId': plain.floors.first.id,
      'kind': FurnitureKind.bed,
      'x': 3000,
      'y': 1500,
    });
    final saved = await mount(t, doc);
    final bed = doc.extras.furniture.single;
    await t.tapAt(point(t, bed.x + bed.width / 2, bed.y + bed.depth / 2));
    await t.pumpAndSettle();
    await tap(t, 'selection-delete');
    expect((await saved()).extras.furniture, isEmpty);
    await t.tap(find.text('撤销').last);
    await t.pump();
    expect(find.text('刚删的家具回来了'), findsOneWidget);
    final pill = find.ancestor(
        of: find.text('刚删的家具回来了'), matching: find.byType(ToastPill));
    expect(
        t.getRect(pill).top,
        greaterThanOrEqualTo(
            t.getRect(find.byKey(const ValueKey('quick-3d'))).bottom));
    await t.pumpAndSettle();
    expect((await saved()).extras.furniture, hasLength(1));
    expect(t.takeException(), isNull);
  });

  testWidgets('T18: an issue is fixed for you, or put aside for now',
      (t) async {
    final saved = await mount(t, house());
    await openIssues(t);
    await t.pumpAndSettle();
    final fix = find.byWidgetPredicate((w) =>
        w.key is ValueKey<String> &&
        (w.key! as ValueKey<String>).value.startsWith('issue-fix-R04'));
    final before = find.byKey(const Key('issues-to-fix'));
    final count = (t.widget<Text>(before)).data!;
    await t.ensureVisible(fix.first);
    await t.tap(fix.first);
    await t.pumpAndSettle();
    expect((await saved()).floors.first.openings.whereType<DoorOpening>(),
        hasLength(1));
    final ignore = find.byWidgetPredicate((w) =>
        w.key is ValueKey<String> &&
        (w.key! as ValueKey<String>).value.startsWith('issue-ignore-'));
    final ignored = ignore.evaluate().length;
    await t.ensureVisible(ignore.first);
    await t.tap(ignore.first);
    await t.pumpAndSettle();
    expect(ignore.evaluate().length, ignored - 1);
    expect(t.widget<Text>(before).data, isNot(count));
    expect(t.takeException(), isNull);
  });

  testWidgets('T33: mirroring and cutting a corner sit on the wall panel',
      (t) async {
    final doc = house();
    final saved = await mount(t, doc);
    await openPanel(t, 'quick-wall', 'add-flip');
    expect(find.byKey(const ValueKey('add-cut')), findsOneWidget);
    await t.tap(find.byKey(const Key('flip-vertical')));
    await t.pumpAndSettle();
    expect(find.text('房子翻转了'), findsOneWidget);
    final flipped = await saved();
    final wall = deriveFloorBase(flipped, flipped.floors.first.id)
        .wallSegments
        .firstWhere((w) => w.axis.kind != 'boundary');
    expect(wall.axis.pos, doc.footprint.depth - 5000);
    expect(t.takeException(), isNull);
  });

  testWidgets('T27: the first hint names the button that is there', (t) async {
    // A new house: one room, no inner wall or door yet. The bar shows
    // 房间, so the hint must not send the user looking for 加房间.
    await mount(
        t,
        createHouse(
            name: '提示',
            width: 10000,
            depth: 8000,
            columns: 1,
            rows: 1,
            initialRoom: true,
            timestamp: ctx.now(),
            newId: next));
    expect(find.byKey(const Key('plan-add-room')), findsOneWidget);
    expect(find.textContaining('「房间」'), findsOneWidget);
    expect(find.textContaining('加房间'), findsNothing);
  });

  testWidgets('T27: a figure that does not fit says the range', (t) async {
    await mount(t, house());
    await t.tap(find.byKey(const Key('floor-pill')));
    await t.pumpAndSettle();
    await t.scrollUntilVisible(find.text('层高'), 80,
        scrollable: find.byType(Scrollable).last);
    await t.tap(find.text('层高'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).last, '20');
    await t.tap(find.text('确定'));
    await t.pumpAndSettle();
    expect(find.text('要在 2.40 到 6.00 米之间'), findsOneWidget);
    await t.enterText(find.byType(TextField).last, 'abc');
    await t.tap(find.text('确定'));
    await t.pumpAndSettle();
    expect(find.text('请输入数字'), findsOneWidget);
    await t.enterText(find.byType(TextField).last, '3');
    await t.tap(find.text('确定'));
    await t.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('T37: a room in hand lies where it can go, or says why not',
      (t) async {
    final doc = createKazakhTemplate(ctx.now(), next);
    final saved = await mount(t, doc);
    // A bathroom: no room for it by the lower left corner, so it waits in
    // the nearest room it fits, ready to put down.
    await openPanel(t, 'plan-add-room', 'room-kind-bathroom');
    await t.pumpAndSettle();
    expect(find.textContaining('请对齐或留出'), findsNothing);
    await t.tap(find.byKey(const Key('stamp-place')));
    await t.pumpAndSettle();
    final now = await saved();
    expect(now.floors.first.rooms.length, doc.floors.first.rooms.length + 1);
    // A living room fits nowhere: 放下 is grey, and a press says why.
    await t.tap(find.byTooltip('关闭').last);
    await t.pumpAndSettle();
    await openPanel(t, 'plan-add-room', 'room-kind-living');
    await t.pumpAndSettle();
    final place = t.widget<FilledButton>(find.byKey(const Key('stamp-place')));
    expect(place.style?.backgroundColor?.resolve({}), isNotNull);
    // The reason under the plan, and said again by the press.
    final why = find.byWidgetPredicate((w) =>
        w is Text && (w.data ?? '').contains(RegExp('过近|落在一间房里|放不下')));
    final shown = why.evaluate().length;
    expect(shown, greaterThan(0));
    await t.tap(find.byKey(const Key('stamp-place')));
    await t.pump(const Duration(milliseconds: 300));
    expect(why.evaluate().length, greaterThan(shown));
    expect((await saved()).floors.first.rooms.length,
        now.floors.first.rooms.length);
    await t.pumpAndSettle(const Duration(seconds: 5));
  });

  testWidgets('T37: the floor menu says each thing once, delete in reach',
      (t) async {
    await mount(t, house());
    await t.tap(find.byKey(const Key('floor-pill')));
    await t.pumpAndSettle();
    // 加一层 asks empty or copy; the two do not stand beside it again.
    expect(find.byKey(const Key('add-floor')), findsOneWidget);
    expect(find.text('新增空层'), findsNothing);
    expect(find.text('复制本层'), findsNothing);
    expect(find.text('删除本层').hitTestable(), findsOneWidget);
  });

  testWidgets('T23: several pieces picked move and go together', (t) async {
    final plain = house();
    var doc = run(plain, 'AddFurniture', {
      'id': 'bed',
      'floorId': plain.floors.first.id,
      'kind': FurnitureKind.bed,
      'x': 1000,
      'y': 1000,
    });
    doc = run(doc, 'AddFurniture', {
      'id': 'chair',
      'floorId': plain.floors.first.id,
      'kind': FurnitureKind.chair,
      'x': 5000,
      'y': 1000,
    });
    final saved = await mount(t, doc);
    FurnitureItem piece(HouseDocument d, String id) =>
        d.extras.furniture.firstWhere((f) => f.id == id);
    Offset middle(FurnitureItem f) =>
        point(t, f.x + f.width / 2, f.y + f.depth / 2);
    final bed = piece(doc, 'bed');
    final chair = piece(doc, 'chair');
    await t.tapAt(middle(bed));
    await t.pumpAndSettle();
    final several = find.byKey(const ValueKey('furniture-pick-several'));
    if (several.evaluate().isEmpty) {
      await t.fling(
          find.byKey(const Key('selection-grip')), const Offset(0, -60), 900);
      await t.pumpAndSettle();
    }
    await t.tap(several);
    await t.pumpAndSettle();
    await t.tapAt(middle(chair));
    await t.pumpAndSettle();
    expect(find.text('已选 2 件家具'), findsOneWidget);
    // Drag the bed: the chair goes along.
    final start = middle(bed);
    final to = point(t, bed.x + bed.width / 2 + 600, bed.y + bed.depth / 2);
    final g = await t.startGesture(start);
    await t.pump();
    await g.moveTo(Offset.lerp(start, to, 0.5)!);
    await t.pump();
    await g.moveTo(to);
    await t.pump();
    await g.up();
    await t.pumpAndSettle();
    var now = await saved();
    final dx = piece(now, 'bed').x - bed.x;
    expect(dx, greaterThan(300));
    expect(piece(now, 'chair').x - chair.x, dx);
    await tap(t, 'selection-delete');
    now = await saved();
    expect(now.extras.furniture, isEmpty);
    expect(t.takeException(), isNull);
  });

  testWidgets('one window in hand goes on wall after wall', (t) async {
    final saved = await mount(t, house());
    // The first thing a floor needs is a door, after it windows.
    await openPanel(t, 'quick-opening');
    await t.tapAt(point(t, 5000, 60));
    await t.pumpAndSettle();
    expect((await saved()).floors.first.openings.single, isA<DoorOpening>());
    await tap(t, 'tool-done');

    await openPanel(t, 'quick-opening');
    for (final (x, y) in const [(60.0, 2500.0), (9940.0, 2500.0)]) {
      await t.tapAt(point(t, x, y));
      await t.pumpAndSettle();
    }
    expect((await saved()).floors.first.openings.whereType<WindowOpening>(),
        hasLength(2));
    await tap(t, 'tool-done');
    expect(find.byKey(const ValueKey('quick-opening')), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('floors are one tap apart once there are two', (t) async {
    final one = house();
    await mount(t, one);
    expect(find.byKey(const ValueKey('see-floor-0')), findsNothing);
    await t.pumpWidget(const ProviderScope(child: SizedBox.shrink()));

    await mount(t, run(one, 'AddFloor', {'floorId': one.floors.first.id}));
    expect(painter(t).below, isNull);
    await tap(t, 'see-floor-1');
    expect(painter(t).below, isNotNull);
    await tap(t, 'see-floor-0');
    expect(painter(t).below, isNull);
    expect(t.takeException(), isNull);
  });

  testWidgets('a tapped socket has its card in the bar', (t) async {
    final doc = house();
    final saved = await mount(
        t,
        run(doc, 'AddUtility', {
          'id': 'socket',
          'floorId': doc.floors.first.id,
          'kind': UtilityKind.socket,
          'x': 3000,
          'y': 2000
        }));
    final dynamic editor = t.state(find.byType(HouseEditor));
    // ignore: avoid_dynamic_calls
    editor.update(() => editor.showUtilities = true);
    await t.pumpAndSettle();
    await t.tapAt(point(t, 3000, 2000));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('utility-kind')), findsOneWidget);
    await tap(t, 'selection-delete');
    expect((await saved()).extras.utilities, isEmpty);
    expect(t.takeException(), isNull);
  });

  testWidgets('one tap furnishes the room, another way is one tap more',
      (t) async {
    var doc = house();
    final room = doc.floors.first.rooms.first;
    doc =
        run(doc, 'SetRoomType', {'roomId': room.id, 'value': RoomType.bedroom});
    final saved = await mount(t, doc);
    final clear = deriveFloorBase(doc, doc.floors.first.id).roomsById[room.id];
    await t.tapAt(point(t, clear!.labelAnchor.x, clear.labelAnchor.y));
    await t.pumpAndSettle();
    await tap(t, 'room-furniture');
    await tap(t, 'furnish');
    String layout(HouseDocument d) => [
          for (final f in d.extras.furniture) '${f.kind.name} ${f.x} ${f.y}'
        ].join(', ');
    final first = layout(await saved());
    expect(first, contains('bed'));
    await tap(t, 'furnish-other');
    final second = layout(await saved());
    expect(second, isNot(first));
    expect(second, contains('bed'));
    await tap(t, 'furnish-done');
    // One step back, and the room is as it was.
    await tap(t, 'phone-undo');
    expect((await saved()).extras.furniture, isEmpty);
    expect(t.takeException(), isNull);
  });
}

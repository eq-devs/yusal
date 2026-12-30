import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/commands/room_commands.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/render2d/floor_plan_painter.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/editor/widgets/dock_sheet.dart';
import 'package:yusal/features/editor/widgets/editor_kit.dart';
import 'package:yusal/features/shared/ui/voice_slot.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/storage/project_store.dart';

import 'storage_test.dart' show MemoryFiles;
import 'tabs.dart' show openPanel;

/// The phone layout of the design tool: the drawing fills the page under
/// two floating bars, and everything else is one tap away on a sheet.
void main() {
  var n = 0;
  String next() => 'p${n++}';
  final ctx = CommandContext(newId: next, now: () => '2026-11-24T00:00:00Z');

  HouseDocument house({bool twoFloors = false}) {
    var doc = createHouse(
        name: '手机布局',
        width: 10000,
        depth: 12000,
        columns: 1,
        rows: 1,
        initialRoom: true,
        timestamp: ctx.now(),
        newId: next);
    if (twoFloors) {
      final r = executeCommand(
          extractDesignState(doc),
          DesignCommand('AddFloor', {'floorId': doc.floors.first.id}),
          ctx) as Applied;
      doc = composeDocument(doc.meta, r.newState);
    }
    return doc;
  }

  final canvas = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is FloorPlanPainter);
  FloorPlanPainter painter(WidgetTester t) =>
      t.widget<CustomPaint>(canvas).painter! as FloorPlanPainter;

  Future<void> mount(WidgetTester t, HouseDocument doc,
      {Size size = const Size(390, 844)}) async {
    t.view.physicalSize = size;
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
  }

  testWidgets('the drawing has most of the page, under two bars',
      (t) async {
    await mount(t, house());
    // Before: 42% of the height at this size. Now nothing but the two
    // bars takes height from it.
    expect(t.getSize(canvas).height, greaterThan(844 * 0.78));
    // No rows of tools, layer chips or zoom buttons around it.
    expect(find.byTooltip('浏览'), findsNothing);
    expect(find.byTooltip('放大'), findsNothing);
    expect(find.byTooltip('立即保存'), findsNothing);
    // One accent button; the assistant keeps the bottom right corner.
    final add = t.getRect(find.byKey(const Key('plan-add-room')));
    final orb = t.getRect(find.byType(VoiceSlot));
    expect(orb.left, greaterThan(add.right));
    expect(orb.right, greaterThan(390 - 24));
    expect(orb.center.dy, closeTo(add.center.dy, 2));
    expect(t.takeException(), isNull);
  });

  testWidgets('the selection sheet has three stops over the bar',
      (t) async {
    await mount(t, house());
    await t.tapAt(t.getCenter(canvas));
    await t.pumpAndSettle();
    final grip = find.byKey(const Key('selection-grip'));
    expect(grip, findsOneWidget);
    // Its card takes the tools' place in the one sheet; the assistant
    // keeps its own place beside it.
    expect(find.byKey(const Key('plan-add-room')), findsNothing);
    expect(t.getRect(find.byType(VoiceSlot)).top,
        greaterThan(t.getRect(grip).bottom));
    // Its buttons first; the rest is below the page's edge.
    expect(find.text('删除房间'), findsNothing);
    final folded = t.getRect(grip).top;
    // Pulled up: the usual card.
    await t.fling(grip, const Offset(0, -60), 900);
    await t.pumpAndSettle();
    expect(find.text('删除房间'), findsOneWidget);
    final open = t.getRect(grip).top;
    expect(open, lessThan(folded));
    // Pulled up again: as tall as it gets, never taller than the drawing.
    await t.fling(grip, const Offset(0, -60), 900);
    await t.pumpAndSettle();
    expect(t.getRect(grip).top, lessThanOrEqualTo(open));
    expect(t.getRect(grip).top, greaterThan(56));
    // Pushed down twice: back to one line, not gone.
    await t.fling(grip, const Offset(0, 60), 900);
    await t.pumpAndSettle();
    expect(find.text('删除房间'), findsOneWidget);
    await t.fling(grip, const Offset(0, 60), 900);
    await t.pumpAndSettle();
    expect(find.text('删除房间'), findsNothing);
    expect(t.getRect(grip).top, closeTo(folded, 1));
    expect(t.takeException(), isNull);
  });

  testWidgets("furniture rises in the bar's place; it never dims the plan",
      (t) async {
    await mount(t, house());
    final rest = t.getRect(find.byType(DockSheet)).top;
    await openPanel(t, 'quick-furniture');
    // Not a route over the page: the same sheet, risen, the plan live.
    expect(find.byType(BottomSheet), findsNothing);
    expect(t.getRect(find.byType(DockSheet)).top, lessThan(rest - 100));
    await t.tap(find.byKey(const ValueKey('furniture-sofa')));
    await t.pumpAndSettle();
    // The sheet is down again with the piece in hand.
    expect(t.getRect(find.byType(DockSheet)).top, closeTo(rest, 24));
    expect(find.byKey(const Key('tool-done')), findsOneWidget);
    await t.tap(find.byKey(const Key('tool-done')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('quick-furniture')), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('a panel follows the finger, and pulled down gives the bar back',
      (t) async {
    await mount(t, house());
    await openPanel(t, 'quick-furniture');
    final grip = find.byKey(const Key('dock-grip'));
    final open = t.getRect(grip).top;
    final g = await t.startGesture(t.getCenter(grip));
    await g.moveBy(const Offset(0, 20));
    await g.moveBy(const Offset(0, 60));
    await t.pump();
    expect(t.getRect(grip).top, closeTo(open + 60, 2));
    await t.pump(const Duration(seconds: 1));
    await g.up();
    await t.pumpAndSettle();
    // Let go slowly near its stop: back up.
    expect(t.getRect(grip).top, closeTo(open, 1));
    for (final panel in ['quick-furniture', 'quick-layers']) {
      if (panel != 'quick-furniture') await openPanel(t, panel);
      await t.fling(grip, const Offset(0, 120), 1200);
      await t.pumpAndSettle();
      expect(find.byKey(ValueKey(panel)), findsOneWidget, reason: panel);
    }
    expect(t.takeException(), isNull);
  });

  testWidgets("what the plan shows is switched in the bar's place",
      (t) async {
    await mount(t, house());
    expect(painter(t).showDimensions, isTrue);
    await openPanel(t, 'quick-layers');
    expect(find.byType(PillToggle), findsNWidgets(4));
    expect(find.textContaining('承重墙'), findsOneWidget);
    await t.tap(find.widgetWithText(PillToggle, '尺寸'));
    await t.pumpAndSettle();
    // The panel stays and the drawing changes behind it.
    expect(find.byType(PillToggle), findsNWidgets(4));
    expect(painter(t).showDimensions, isFalse);
    await t.tap(find.byKey(const Key('add-measure')));
    await t.pumpAndSettle();
    // The ruler is a tool with its own way out.
    expect(find.byType(PillToggle), findsNothing);
    await t.tap(find.byKey(const Key('tool-done')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('quick-layers')), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('the floor is named in the top bar and chosen from its sheet',
      (t) async {
    await mount(t, house(twoFloors: true));
    final pill = find.byKey(const Key('floor-pill'));
    expect(find.descendant(of: pill, matching: find.text('一楼')),
        findsOneWidget);
    await t.tap(pill);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('floor-1')));
    await t.pumpAndSettle();
    expect(find.descendant(of: pill, matching: find.text('二楼')),
        findsOneWidget);
    expect(painter(t).below, isNotNull, reason: 'the floor under shows');
    expect(t.takeException(), isNull);
  });

  testWidgets('the floor sheet lists the house from the roof to the yard',
      (t) async {
    await mount(t, house(twoFloors: true));
    await t.tap(find.byKey(const Key('floor-pill')));
    await t.pumpAndSettle();
    final keys = [
      'level-roof',
      'floor-1',
      'floor-0',
      'level-foundation',
      'level-yard',
      'add-floor'
    ];
    final tops = [
      for (final k in keys) t.getTopLeft(find.byKey(ValueKey(k))).dy
    ];
    expect(tops, orderedEquals([...tops]..sort()), reason: '$keys');
    // The yard is its own page.
    await t.tap(find.byKey(const ValueKey('level-yard')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('floor-pill')), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('the floor sheet names the foundation the house has', (t) async {
    for (final (type, said) in [
      (FoundationType.slab, '筏板基础'),
      (FoundationType.pile, '桩基础'),
      (FoundationType.strip, '条形基础')
    ]) {
      final doc = house();
      final done = executeCommand(extractDesignState(doc),
          DesignCommand('SetFoundation', {'type': type}), ctx) as Applied;
      await mount(t, composeDocument(doc.meta, done.newState));
      await t.tap(find.byKey(const Key('floor-pill')));
      await t.pumpAndSettle();
      expect(
          find.descendant(
              of: find.byKey(const ValueKey('level-foundation')),
              matching: find.text(said)),
          findsOneWidget);
      await t.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('with large text the wall tool still says how to draw',
      (t) async {
    addTearDown(() => appLang = AppLang.zh);
    appLang = AppLang.ru;
    t.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await mount(t, house(), size: const Size(360, 640));
    await t.tap(find.byKey(const ValueKey('quick-wall')));
    await t.pumpAndSettle();
    final said = find.text('Зажмите ＋ и вытяните стену');
    expect(t.renderObject<RenderParagraph>(find.descendant(
            of: said, matching: find.byType(RichText))).didExceedMaxLines,
        isFalse);
    expect(t.takeException(), isNull);
  });

  testWidgets('an upright tablet gets the same layout', (t) async {
    await mount(t, house(), size: const Size(820, 1180));
    expect(find.byKey(const Key('quick-wall')), findsOneWidget);
    expect(find.byKey(const ValueKey('group-build')), findsNothing);
    await openPanel(t, 'plan-add-room');
    expect(find.byKey(const Key('add-box')), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets(
      'on a wide screen the professional pages wait behind one switch',
      (t) async {
    await mount(t, house(), size: const Size(1280, 900));
    await t.tap(find.byKey(const ValueKey('group-build')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('tab-cost')), findsOneWidget);
    for (final key in ['qty', 'build', 'det', 'heat']) {
      expect(find.byKey(ValueKey('tab-$key')), findsNothing, reason: key);
    }
    // The issue list is not a page in the rows.
    await t.tap(find.byKey(const ValueKey('group-draw')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('tab-site')), findsOneWidget);
    expect(find.byKey(const ValueKey('tab-iss')), findsNothing);
    await t.tap(find.byKey(const ValueKey('group-build')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('pro-pages')));
    await t.pumpAndSettle();
    for (final key in ['qty', 'build', 'det', 'heat']) {
      expect(find.byKey(ValueKey('tab-$key')), findsOneWidget, reason: key);
    }
    await t.tap(find.byKey(const ValueKey('tab-heat')));
    await t.pumpAndSettle();
    // Turning them off from one of them returns to the estimate.
    await t.tap(find.byKey(const ValueKey('pro-pages')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('tab-heat')), findsNothing);
    expect(t.takeException(), isNull);
  });
}

// Every state of the phone's plan page, for visual review (not run in CI).
// SHOTS_OUT=/path flutter test test/ui_shots/plan_shots_test.dart
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/render2d/floor_plan_painter.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/editor/widgets/editor_kit.dart';
import 'package:yusal/features/shared/brand/yicons.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/storage/project_store.dart';

import '../storage_test.dart' show MemoryFiles;
import 'editor_shots_test.dart' show loadFont, shotKey;

void main() {
  final out = Platform.environment['SHOTS_OUT'];
  final lang =
      AppLang.values.byName(Platform.environment['SHOTS_LANG'] ?? 'zh');
  final sizeEnv = (Platform.environment['SHOTS_SIZE'] ?? '390x844').split('x');
  final size = Size(double.parse(sizeEnv[0]), double.parse(sizeEnv[1]));
  setUpAll(() async {
    await loadFont('Inter', [
      for (final w in [400, 500, 600, 700, 800]) 'assets/fonts/Inter-$w.otf'
    ]);
    await loadFont('InterDisplay', ['assets/fonts/InterDisplay-600.otf']);
    await loadFont('YusalIcons', ['assets/fonts/YusalIcons.ttf']);
    await loadFont('JetBrainsMono', [
      'assets/fonts/JetBrainsMono-Regular.ttf',
      'assets/fonts/JetBrainsMono-SemiBold.ttf'
    ]);
    final flutter = Platform.environment['FLUTTER_ROOT']!;
    await loadFont('MaterialIcons', [
      '$flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf'
    ]);
    const cjk = '/usr/share/fonts/truetype/wqy/wqy-zenhei.ttc';
    if (File(cjk).existsSync()) await loadFont('Noto Sans SC', [cjk]);
  });

  testWidgets(skip: out == null, 'plan', (t) async {
    Directory(out!).createSync(recursive: true);
    debugDisableShadows = false;
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    t.view.padding = const FakeViewPadding(top: 47, bottom: 34);
    t.view.viewPadding = const FakeViewPadding(top: 47, bottom: 34);
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({'voice-intro-seen': true});
    appLang = lang;
    addTearDown(() => appLang = AppLang.zh);
    var shot = 0;
    Future<void> snap(String name) async {
      await t.pump(const Duration(milliseconds: 400));
      final boundary =
          t.renderObject<RenderRepaintBoundary>(find.byKey(shotKey));
      await t.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 2);
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        File('$out/${(++shot).toString().padLeft(2, '0')}_$name.png')
            .writeAsBytesSync(data!.buffer.asUint8List());
      });
    }

    var n = 0;
    final store = ProjectStore(fileSystem: MemoryFiles());
    final doc = createKazakhTemplate('2026-11-17T00:00:00Z', () => 'id${n++}');
    final id = await store.createProject(doc);
    await t.pumpWidget(ProviderScope(
        child: RepaintBoundary(
            key: shotKey,
            child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: buildTheme(Tokens.light),
                home: HouseEditor(
                    entry: ProjectEntry(id, doc), store: store)))));
    await t.pumpAndSettle();
    await snap('plan');

    Future<void> tap(String key) async {
      await t.ensureVisible(find.byKey(ValueKey(key)));
      await t.pumpAndSettle();
      await t.tap(find.byKey(ValueKey(key)));
      await t.pumpAndSettle();
    }

    for (final (bar, close) in const [
      ('plan-add-room', 'plan-panel-close'),
      ('quick-wall', 'tool-done'),
      ('quick-opening', 'tool-done'),
      ('quick-furniture', 'plan-panel-close'),
      ('quick-layers', 'plan-panel-close'),
    ]) {
      await tap(bar);
      await snap(bar);
      await tap(close);
    }
    await tap('plan-add-room');
    await tap('room-kind-bathroom');
    await snap('stamp');
    await tap('stamp-cancel');

    final canvas = find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is FloorPlanPainter);
    FloorPlanPainter painter() =>
        t.widget<CustomPaint>(canvas.first).painter! as FloorPlanPainter;
    Offset at(double x, double y) =>
        t.getTopLeft(canvas.first) +
        painter().point(x, y, t.getSize(canvas.first));

    await t.tapAt(at(doc.footprint.width * 0.3, doc.footprint.depth * 0.3));
    await t.pumpAndSettle();
    await snap('room');
    await tap('room-use');
    await snap('room_use');
    await t.tap(find
        .byWidgetPredicate((w) =>
            w is Btn &&
            w.selected &&
            '${w.key}'.contains('room-use-'))
        .first);
    await t.pumpAndSettle();
    await tap('selection-more');
    await snap('room_more');
    await tap('selection-more');
    final line = painter().roomGrips.first.line;
    final middle = (line.from + line.to) / 2;
    Offset grip(double by) => line.side.horizontal
        ? at(line.pos + by, middle)
        : at(middle, line.pos + by);
    final out0 = line.side.high ? 1.0 : -1.0;
    final g = await t.startGesture(grip(0));
    await t.pump();
    await g.moveTo(grip(300 * out0));
    await t.pump();
    await g.moveTo(grip(600 * out0));
    await t.pump();
    await snap('room_drag');
    await g.up();
    await t.pump();
    await snap('room_dragged');
    await t.pumpAndSettle();
    await t.tap(find.widgetWithIcon(IconButton, YIcons.close).last);
    await t.pumpAndSettle();

    // A wall in the bar: an inner one, then an outer one with all it does.
    await t.tapAt(at(5900, 6000));
    await t.pumpAndSettle();
    await snap('wall_inner');
    await tap('selection-more');
    await snap('wall_inner_more');
    await tap('selection-more');
    await t.tap(find.widgetWithIcon(IconButton, YIcons.close).last);
    await t.pumpAndSettle();
    await t.tapAt(at(3500, 12850));
    await t.pumpAndSettle();
    await snap('wall_outer');
    await tap('selection-more');
    await snap('wall_outer_more');
    await t.tap(find.widgetWithIcon(IconButton, YIcons.close).last);
    await t.pumpAndSettle();

    // Furniture for the whole floor, then another way.
    final ctx = CommandContext(newId: () => 'id${n++}', now: () => '');
    final upper = executeCommand(
        extractDesignState(doc).withExtras(HouseExtras()),
        DesignCommand('AddFloor', {'floorId': doc.floors.first.id}),
        ctx) as Applied;
    final bare = composeDocument(doc.meta, upper.newState);
    final second = await store.createProject(bare);
    await t.pumpWidget(ProviderScope(
        child: RepaintBoundary(
            key: shotKey,
            child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: buildTheme(Tokens.light),
                home: HouseEditor(
                    key: const ValueKey('bare'),
                    entry: ProjectEntry(second, bare),
                    store: store)))));
    await t.pumpAndSettle();
    await snap('two_floors');
    await tap('quick-opening');
    await snap('openings');
    await tap('tool-done');
    await tap('quick-furniture');
    await snap('furnish');
    await tap('furnish');
    await snap('furnished');
    await tap('furnish-other');
    await snap('furnished_other');
    await tap('furnish-done');
    await tap('see-floor-1');
    await snap('upper_floor');
    debugDisableShadows = true;
  });
}

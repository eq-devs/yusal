// The phone's 3D page: one bar of four, each opening what belongs to it in
// the bar's place, and a tap on the house asking what the part costs.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/editor_parts.dart';
import 'package:yusal/features/editor/engine/core/analysis/sun_day.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/core/geometry/source_ref.dart';
import 'package:yusal/features/editor/engine/render3d/scene_model.dart';
import 'package:yusal/features/editor/engine/render3d/scene_view.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/editor/widgets/dock_sheet.dart';
import 'package:yusal/features/editor/widgets/editor_kit.dart';
import 'package:yusal/features/editor/repository/price_repository.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/storage/project_store.dart';

import 'storage_test.dart' show MemoryFiles;

void main() {
  setUp(() => appLang = AppLang.zh);

  Future<void> mount(WidgetTester t,
      {Size size = const Size(390, 844), bool dark = false}) async {
    var n = 0;
    final doc =
        createKazakhTemplate('2026-12-22T00:00:00Z', () => 'd${n++}');
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final store = ProjectStore(fileSystem: MemoryFiles());
    final id = await store.createProject(doc);
    await t.pumpWidget(ProviderScope(
        child: MaterialApp(
            theme: buildTheme(dark ? Tokens.night : Tokens.light),
            home: HouseEditor(entry: ProjectEntry(id, doc), store: store))));
    await t.pumpAndSettle();
    addTearDown(() async {
      await t.pumpWidget(const ProviderScope(child: SizedBox.shrink()));
      await t.pumpAndSettle();
    });
    await t.tap(find.byKey(const ValueKey('quick-3d')));
    await t.pumpAndSettle();
  }

  SceneView scene(WidgetTester t) => t.widget<SceneView>(find.byType(SceneView));
  Future<void> tap(WidgetTester t, String key) async {
    final f = find.byKey(ValueKey(key));
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  Future<void> pick(WidgetTester t, SourceRef? source) async {
    scene(t).onPick!(source);
    await t.pumpAndSettle();
  }

  const bar = [
    'quick-angle',
    'quick-show',
    'quick-cut',
    'quick-sun',
    'quick-walk'
  ];

  testWidgets('the house runs under everything; one bar, one round button',
      (t) async {
    await mount(t);
    final stage = t.getRect(find.byType(SceneView));
    expect(stage.bottom, greaterThanOrEqualTo(844));
    expect(stage.width, 390);
    for (final key in bar) {
      expect(find.byKey(ValueKey(key)), findsOneWidget, reason: key);
    }
    expect(find.byKey(const ValueKey('scene-fit')), findsOneWidget);
    // What the bar opens is not standing around before it is asked for.
    for (final key in ['scene-style', 'scene-more', 'scene-exterior', 'scene-still']) {
      expect(find.byKey(ValueKey(key)), findsNothing, reason: key);
    }
    expect(t.takeException(), isNull);
  });

  for (final size in const [Size(320, 568), Size(390, 844)]) {
    testWidgets('the bar stands evenly at $size', (t) async {
      await mount(t, size: size);
      Rect at(String key) => t.getRect(find.byKey(ValueKey(key)));
      final sheet = t.getRect(find
          .ancestor(
              of: find.byKey(const ValueKey('quick-angle')),
              matching: find.byType(DockSheet))
          .first);
      final first = at(bar.first);
      final last = at(bar.last);
      // The same room on all four sides, and the screen's own margin.
      expect(first.left - sheet.left, closeTo(8, 0.01));
      expect(sheet.right - last.right, closeTo(8, 0.01));
      expect(first.top - sheet.top, closeTo(8, 0.01));
      expect(sheet.bottom - first.bottom, closeTo(8, 0.01));
      expect(sheet.left, 16);
      for (final key in bar) {
        expect(at(key).height, greaterThanOrEqualTo(48), reason: key);
        expect(at(key).width, greaterThanOrEqualTo(44), reason: key);
      }
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('the night comes with the hour, in a light and a dark app',
      (t) async {
    for (final dark in [false, true]) {
      await mount(t, dark: dark);
      expect(scene(t).settings.night, dark, reason: 'before any choice');
      await tap(t, 'quick-sun');
      // The clock says what the picture shows.
      expect(find.textContaining('日落后'), dark ? findsOneWidget : findsNothing);
      final track = t.getRect(find.byKey(const ValueKey('scene-hour')));
      Future<void> at(double hour) async {
        await t.tapAt(
            Offset(track.left + track.width * hour / 24, track.center.dy));
        await t.pumpAndSettle();
      }

      await at(12);
      expect(scene(t).settings.night, isFalse, reason: 'noon, dark $dark');
      await at(23);
      expect(scene(t).settings.night, isTrue, reason: '23:00, dark $dark');
      expect(find.textContaining('日落后'), findsOneWidget);
      await tap(t, 'scene-now');
      final now = sunNow(null, DateTime.now());
      expect(scene(t).settings.hour, closeTo(now.hour, 0.1));
      // The panel goes, the hour stays.
      await tap(t, 'scene-panel-close');
      expect(find.byKey(const ValueKey('quick-sun')), findsOneWidget);
      expect(scene(t).settings.hour, closeTo(now.hour, 0.1));
      await t.pumpWidget(const SizedBox.shrink());
      await t.pumpAndSettle();
    }
  });

  testWidgets('a panel is pulled down to the bar', (t) async {
    await mount(t);
    await tap(t, 'quick-show');
    expect(find.byKey(const Key('scene-show')), findsOneWidget);
    expect(find.byKey(const ValueKey('quick-show')), findsNothing);
    await t.drag(find.byKey(const Key('dock-grip')), const Offset(0, 90));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('scene-show')), findsNothing);
    expect(find.byKey(const ValueKey('quick-show')), findsOneWidget);
  });

  testWidgets('a finger on the house finds the part, tap after tap', (t) async {
    await mount(t);
    final panel = find.byKey(const Key('scene-part'));
    Future<void> touch(Offset at) async {
      await t.tapAt(at);
      await t.pumpAndSettle();
    }

    for (var i = 0; i < 2; i++) {
      await touch(const Offset(170, 380));
      expect(panel, findsOneWidget);
      // Beside the house lets it go; there again changes nothing drawn.
      await touch(const Offset(30, 250));
      expect(panel, findsNothing);
      await touch(const Offset(30, 250));
    }
    expect(t.takeException(), isNull);
  });

  testWidgets('a tapped part says what it costs and changes its make',
      (t) async {
    await mount(t);
    await pick(t, const PartSource('outerWalls'));
    final panel = find.byKey(const Key('scene-part'));
    expect(find.descendant(of: panel, matching: find.textContaining('外墙')),
        findsOneWidget);
    String about() => t
        .widgetList<Text>(find.descendant(of: panel, matching: find.byType(Text)))
        .map((w) => w.textSpan?.toPlainText() ?? '')
        .firstWhere((s) => s.contains('%'));
    final before = about();
    expect(before, contains('≈'));
    // The rest goes faint, the part keeps its colours.
    expect(scene(t).cost?.focus, 'outerWalls');
    expect(scene(t).cost?.natural, isTrue);
    await tap(t, 'part-unit-brick');
    expect(about(), isNot(before));
    await pick(t, null);
    expect(panel, findsNothing);
    expect(find.byKey(const ValueKey('quick-show')), findsOneWidget);
    // The roof is asked for on the roof.
    await pick(t, const PartSource('roof'));
    expect(find.byKey(const Key('scene-roof-style')), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('nothing on the 3D page is offered in two places', (t) async {
    await mount(t);
    Set<String> keys() => {
          for (final e in find
              .byWidgetPredicate((w) =>
                  w is InkWell && w.onTap != null ||
                  w is IconButton && w.onPressed != null ||
                  w is Btn ||
                  w is PillToggle ||
                  w is ListTile)
              .evaluate())
            if (e.widget.key case final ValueKey<String> k) k.value
        };
    final top = keys();
    final seen = <String, String>{for (final k in top) k: 'page'};
    Future<void> look(String where, Set<String> always) async {
      for (final k in keys().difference(always)) {
        expect(seen, isNot(contains(k)),
            reason: '$k is in $where and in ${seen[k]}');
        seen[k] = where;
      }
    }

    final always = top.difference(bar.toSet())..add('scene-panel-close');
    for (final key in ['quick-angle', 'quick-show', 'quick-sun', 'quick-cut']) {
      await tap(t, key);
      await look(key, always);
      await tap(t, 'scene-panel-close');
    }
    for (final part in ['outerWalls', 'roof']) {
      await pick(t, PartSource(part));
      await look(part, always);
      await pick(t, null);
    }
    await tap(t, 'editor-more');
    expect(find.byKey(const ValueKey('tab-walk')), findsNothing);
    expect(find.byKey(const ValueKey('tab-cost')), findsNothing);
  });

  for (final size in const [Size(320, 568), Size(820, 1180)]) {
    testWidgets('every panel fits $size', (t) async {
      await mount(t, size: size);
      for (final key in ['quick-angle', 'quick-show', 'quick-sun', 'quick-cut']) {
        await tap(t, key);
        await tap(t, 'scene-panel-close');
      }
      await pick(t, const PartSource('outerWalls'));
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('the ground stays inside the view it is in', (t) async {
    await mount(t);
    final view = scene(t);
    final shot = GlobalKey();
    await t.pumpWidget(Directionality(
        textDirection: TextDirection.ltr,
        child: RepaintBoundary(
            key: shot,
            child: ColoredBox(
                color: const Color(0xffff0000),
                child: Center(
                    child: SizedBox(
                        width: 120,
                        height: 160,
                        child: SceneView(
                            doc: view.doc,
                            derived: view.derived,
                            roomName: view.roomName,
                            settings: view.settings,
                            walk: false)))))));
    await t.pump();
    await t.runAsync(() async {
      final image = await t
          .renderObject<RenderRepaintBoundary>(find.byKey(shot))
          .toImage();
      final data = (await image.toByteData())!;
      final (w, h) = (image.width, image.height);
      image.dispose();
      final at = t.getRect(find.byType(SceneView)).inflate(1);
      for (var y = 0; y < h; y += 6) {
        for (var x = 0; x < w; x += 6) {
          if (at.contains(Offset(x.toDouble(), y.toDouble()))) continue;
          expect(data.getUint32((y * w + x) * 4), 0xff0000ff,
              reason: 'painted over the page at $x, $y');
        }
      }
    });
  });

  testWidgets('opening a part of the cost, the house glides and never snaps',
      (t) async {
    await mount(t);
    await tap(t, 'quick-cost');
    // Two corners of the house on the screen, as this frame draws them.
    List<Offset> corners() {
      final e = find
          .byWidgetPredicate(
              (w) => w is CustomPaint && w.painter is ScenePainter)
          .evaluate()
          .single;
      final p = (e.widget as CustomPaint).painter! as ScenePainter;
      final box = e.renderObject! as RenderBox;
      final focal = box.size.height / 2 / math.tan(p.camera.fov / 2);
      return [
        for (final v in [
          const Vec3(0, 0, 0),
          Vec3(p.model.width, 3, p.model.depth)
        ])
          box.localToGlobal(
              p.project(p.camera.toCamera(v), box.size, focal)!)
      ];
    }

    Future<void> glides(String what) async {
      var was = corners();
      var step = 0.0;
      var way = 0.0;
      for (var i = 0; i < 60; i++) {
        await t.pump(const Duration(milliseconds: 16));
        final now = corners();
        final moved = math.max(
            (now[0] - was[0]).distance, (now[1] - was[1]).distance);
        // Setting off may be quick; from there it changes pace gently.
        if (i > 3) {
          expect(moved, lessThan(step + 4), reason: '$what, frame $i');
        }
        was = now;
        step = moved;
        way += moved;
      }
      expect(way, greaterThan(10), reason: what);
      await t.pumpAndSettle();
    }

    // It comes together for a stage, is gone round to for the inside of it,
    // and closed in on for one wall; each way there and back is a glide.
    final editor = t.state<HouseEditorState>(find.byType(HouseEditor))
      ..openCostPage('stage:roof');
    await glides('a stage');
    editor.openCostPage('stage:finish');
    await glides('inside');
    final wall = editor.derived.floors.first.base.wallSegments
        .firstWhere((w) => w.kind == 'exterior');
    editor.openCostPage(editor.wallPageOf(wall.ref));
    await glides('a wall');
    for (final what in ['inside again', 'the stage again', 'the house']) {
      await t.binding.handlePopRoute();
      await glides(what);
    }

    // Turned by hand, it is seen from where it was turned to until it is
    // put right.
    await t.dragFrom(t.getCenter(find.byType(SceneView)), const Offset(70, 0));
    await t.pumpAndSettle();
    final turned = corners();
    editor.openCostPage('stage:roof');
    await t.pumpAndSettle();
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    final again = corners();
    for (final (i, at) in turned.indexed) {
      expect((again[i] - at).distance, lessThan(1));
    }
    await t.tap(find.byKey(const ValueKey('quote-view-home')));
    await glides('put right');
  });

  test('every price region has a place under the sun', () {
    expect(regionPlaces.keys.toSet(), priceRegions.toSet());
    // Early January in Almaty and in Oral, on one clock.
    final day = DateTime.utc(2026, 1, 5, 12);
    final east = sunNow('almaty', day);
    final west = sunNow('oral', day);
    expect(east.hour, 17);
    expect(west.day.noon - east.day.noon, closeTo(25.55 / 15, 0.05));
    expect(SunDay.plain.noon, 12);
  });
}

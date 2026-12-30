import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/render3d/scene_cost.dart';
import 'package:yusal/features/editor/engine/render3d/scene_marks.dart';
import 'package:yusal/features/editor/engine/render3d/scene_model.dart';
import 'package:yusal/features/editor/engine/render3d/scene_tags.dart';
import 'package:yusal/features/editor/engine/render3d/scene_view.dart';

/// Numbers standing on the house, and the camera going close to a wall.
void main() {
  test('marks keep clear of each other and inside the view', () {
    const view = Size(300, 200);
    final boxes = placeMarks([
      for (var i = 0; i < 6; i++) const Offset(150, 100),
      const Offset(-5, 400),
    ], List.filled(7, const Size(28, 28)), view, avoid: [
      const Rect.fromLTWH(260, 150, 40, 50)
    ]);
    for (final (i, a) in boxes.indexed) {
      expect(a, isNotNull);
      expect((Offset.zero & view).contains(a!.topLeft), isTrue);
      expect((Offset.zero & view).contains(a.bottomRight), isTrue);
      for (final b in boxes.skip(i + 1)) {
        expect(a.overlaps(b!), isFalse);
      }
    }
  });

  testWidgets('the camera glides to a wall and back, and a turned house can '
      'be put back', (t) async {
    var n = 0;
    final doc = createKazakhTemplate('2026-12-30T00:00:00Z', () => 'm${n++}');
    final derived = deriveHouse(doc);
    final study = SceneStudy(
        id: 'wall',
        low: const Vec3(0, 0, 13),
        high: const Vec3(10, 3, 13),
        yaw: 0,
        pitch: 0.1,
        strokes: (open) => [
              (
                kind: StudyLine.dimension,
                a: const Vec3(0, 0, 13),
                b: const Vec3(10, 0, 13)
              )
            ]);
    final picked = <String>[];
    Widget at(SceneStudy? s) => MaterialApp(
        home: SizedBox(
            width: 390,
            height: 280,
            child: SceneView(
                doc: doc,
                derived: derived,
                roomName: (r) => '',
                settings: const SceneSettings(site: false, furniture: false),
                walk: false,
                cost: const CostLook(opaque: true, ghosts: true),
                study: s,
                onMark: picked.add,
                homeButton: (home) => IconButton(
                    key: const Key('home'),
                    onPressed: home,
                    icon: const SizedBox()),
                tagStyle: const SceneTagStyle(
                    panel: Colors.white,
                    ink: Colors.black,
                    muted: Colors.grey,
                    line: Colors.grey),
                marks: const [
                  SceneMark('roof', '4', part: 'roof', said: 'Roof'),
                  SceneMark('walls', '3', part: 'outerWalls'),
                ])));
    await t.pumpWidget(at(null));
    await t.pumpAndSettle();
    final state = t.state<SceneViewState>(find.byType(SceneView));
    final home = (state.yaw, state.distance);

    // A number is a button wide enough for a thumb.
    final four = find.byKey(const ValueKey('scene-mark-roof'));
    expect(t.getSize(four).shortestSide, greaterThanOrEqualTo(44));
    await t.tap(four);
    expect(picked, ['roof']);

    // A finger that sets down on it and moves turns the house all the same.
    await t.drag(four, const Offset(60, 0));
    await t.pumpAndSettle();
    expect(state.yaw, isNot(closeTo(home.$1, 0.05)));
    expect(picked, ['roof']);
    await t.tap(find.byKey(const Key('home')));
    await t.pumpAndSettle();
    expect(state.yaw, closeTo(home.$1, 0.001));

    var last = state.yaw;
    var biggest = 0.0;
    await t.pumpWidget(at(study));
    for (var i = 0; i < 60; i++) {
      await t.pump(const Duration(milliseconds: 16));
      biggest = biggest < (state.yaw - last).abs()
          ? (state.yaw - last).abs()
          : biggest;
      last = state.yaw;
    }
    expect(math.cos(state.yaw), closeTo(1, 0.001));
    expect(state.distance, lessThan(home.$2));
    expect(biggest, lessThan(0.12), reason: 'glides, never snaps');

    await t.pumpWidget(at(null));
    await t.pumpAndSettle();
    expect(state.distance, closeTo(home.$2, 0.05));

    expect(find.byKey(const Key('home')), findsNothing);
    await t.drag(find.byType(SceneView), const Offset(120, 0));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('home')), findsOneWidget);
    await t.tap(find.byKey(const Key('home')));
    await t.pumpAndSettle();
    expect(state.distance, closeTo(home.$2, 0.05));
    expect(find.byKey(const Key('home')), findsNothing);
  });
}

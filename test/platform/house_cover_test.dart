// The cover of a house's page: what stands on it reads at night too, and
// it shows the house standing as well as its plan.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/constant/theme.dart';
import 'package:yusal/features/editor/engine/render3d/scene_view.dart';
import 'package:yusal/features/editor/widgets/plan_viewer.dart';
import 'package:yusal/features/home/pages/post.dart';
import 'package:yusal/features/shared/ui/components.dart';

import '../support/mock/mock_backend.dart';
import '../support/mock/mock_seed.dart';
import '../support/test_scope.dart';

void main() {
  Future<void> open(WidgetTester t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final b = MockBackend(latency: Duration.zero)..signInAs(SeedIds.owner);
    await t.pumpWidget(TestScope(
        repos: b,
        child: MaterialApp(
            theme: buildPlatformTheme(YTokens.night),
            home: const PostPage(postId: 'post_erlan'))));
    await t.pumpAndSettle();
  }

  SystemUiOverlayStyle? status(WidgetTester t) =>
      t.widget<SliverAppBar>(find.byType(SliverAppBar)).systemOverlayStyle;
  bool light(WidgetTester t) => t
      .widgetList<IconAction>(find.byType(IconAction))
      .every((a) => a.onPaper);

  testWidgets("at night the bar is dark on the light drawing, then the page's",
      (t) async {
    await open(t);
    expect(status(t), SystemUiOverlayStyle.dark);
    expect(light(t), isTrue);
    await t.drag(
        find.byType(CustomScrollView).first, const Offset(0, -500));
    await t.pumpAndSettle();
    expect(status(t), isNull);
    expect(light(t), isFalse);
  });

  testWidgets('the cover shows the house standing and opens it so', (t) async {
    await open(t);
    expect(find.byType(SceneView), findsNothing);
    await t.tap(find.descendant(
        of: find.byKey(const Key('cover-view')), matching: find.text('立体')));
    await t.pumpAndSettle();
    expect(find.byType(SceneView), findsOneWidget);
    // A night sky under it: the status bar is light again.
    expect(status(t), isNull);
    await t.tapAt(const Offset(195, 200));
    await t.pumpAndSettle();
    expect(t.widget<PlanViewer>(find.byType(PlanViewer)).threeD, isTrue);
    // The ground is drawn past the view: it must not cover the bar.
    expect(
        find.ancestor(
            of: find.descendant(
                of: find.byType(PlanViewer), matching: find.byType(SceneView)),
            matching: find.byType(ClipRect)),
        findsWidgets);
    // The roof switch keeps the scene: the same house, not a new one.
    final before = t
        .widget<SceneView>(find.descendant(
            of: find.byType(PlanViewer), matching: find.byType(SceneView)))
        .derived;
    await t.tap(find.byKey(const Key('viewer-roof')));
    await t.pumpAndSettle();
    expect(
        t
            .widget<SceneView>(find.descendant(
                of: find.byType(PlanViewer), matching: find.byType(SceneView)))
            .derived,
        same(before));
  });
}

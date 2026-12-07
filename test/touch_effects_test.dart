import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/shared/motion/motion.dart';

// What a finger gets: a light under it on a held card, and rows that
// arrive as a scroll brings them in.
Widget _app(Widget child, {bool reduced = false}) => MaterialApp(
    home: Builder(
        builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
            child: Scaffold(body: child))));

Finder _light() => find.byWidgetPredicate((w) =>
    w is CustomPaint &&
    w.foregroundPainter.runtimeType.toString() == '_TouchLight');

double _opacityOf(WidgetTester tester, String text) => tester
    .widgetList<Opacity>(
        find.ancestor(of: find.text(text), matching: find.byType(Opacity)))
    .fold(1.0, (o, w) => o * w.opacity);

Widget _list() => StaggerScope(
    child: ListView.builder(
        itemCount: 60,
        itemExtent: 120,
        itemBuilder: (_, i) => Stagger(child: Text('row $i'))));

void main() {
  testWidgets('a held card is lit under the finger, and not after', (t) async {
    await t.pumpWidget(_app(const Center(
        child: Pressable(
            child: SizedBox(width: 200, height: 120, child: Text('card'))))));
    expect(_light(), findsNothing);
    final g = await t.startGesture(t.getCenter(find.text('card')));
    await t.pump(Motion.pressDelay);
    await t.pump();
    await t.pump(const Duration(milliseconds: 120));
    expect(_light(), findsOneWidget);
    await g.up();
    await t.pumpAndSettle();
    expect(_light(), findsNothing);
  });

  testWidgets('reduce motion: a held card neither moves nor lights',
      (t) async {
    await t.pumpWidget(_app(
        const Center(
            child: Pressable(
                child:
                    SizedBox(width: 200, height: 120, child: Text('card')))),
        reduced: true));
    final g = await t.startGesture(t.getCenter(find.text('card')));
    await t.pump(const Duration(milliseconds: 300));
    expect(_light(), findsNothing);
    await g.up();
    await t.pumpAndSettle();
  });

  testWidgets('a row scrolled into view fades in and settles', (t) async {
    await t.pumpWidget(_app(_list()));
    await t.pumpAndSettle();
    // Past the first burst, which is measured on the wall clock.
    await t.runAsync(() => Future<void>.delayed(Motion.burst));
    final g = await t.startGesture(const Offset(200, 500));
    await g.moveBy(const Offset(0, -40));
    await g.moveBy(const Offset(0, -400));
    await t.pump();
    final arriving = [
      for (var i = 6; i < 14; i++)
        if (find.text('row $i').evaluate().isNotEmpty)
          _opacityOf(t, 'row $i')
    ];
    expect(arriving.any((o) => o < 1), isTrue);
    await g.up();
    await t.pumpAndSettle();
    for (var i = 0; i < 60; i++) {
      if (find.text('row $i').evaluate().isNotEmpty) {
        expect(_opacityOf(t, 'row $i'), 1);
      }
    }
  });

  testWidgets('reduce motion: scrolled rows are simply there', (t) async {
    await t.pumpWidget(_app(_list(), reduced: true));
    await t.pumpAndSettle();
    await t.runAsync(() => Future<void>.delayed(Motion.burst));
    final g = await t.startGesture(const Offset(200, 500));
    await g.moveBy(const Offset(0, -40));
    await g.moveBy(const Offset(0, -400));
    await t.pump();
    for (var i = 0; i < 60; i++) {
      if (find.text('row $i').evaluate().isNotEmpty) {
        expect(_opacityOf(t, 'row $i'), 1);
      }
    }
    await g.up();
    await t.pumpAndSettle();
  });
}

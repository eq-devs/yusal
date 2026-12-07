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
  swipeTests();
  magneticTests();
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

// SwipeActions: a row's quick actions behind it.
Widget _row(List<String> log, {TextDirection dir = TextDirection.ltr}) =>
    Directionality(
        textDirection: dir,
        child: SizedBox(
            width: 360,
            height: 72,
            child: SwipeActions(
                actions: () => [
                      PeekAction(
                          label: 'Publish',
                          icon: Icons.share,
                          onTap: () => log.add('publish')),
                      PeekAction(
                          label: 'Delete',
                          icon: Icons.delete,
                          danger: true,
                          onTap: () => log.add('delete')),
                    ],
                child: const ColoredBox(
                    color: Colors.white, child: Center(child: Text('row'))))));

void swipeTests() {
  testWidgets('a swipe uncovers the actions; a tap on one runs it',
      (t) async {
    final log = <String>[];
    await t.pumpWidget(_app(Center(child: _row(log))));
    expect(find.byTooltip('Delete'), findsNothing);
    await t.drag(find.text('row'), const Offset(-110, 0));
    await t.pumpAndSettle();
    expect(find.byTooltip('Delete'), findsOneWidget);
    expect(find.byTooltip('Publish'), findsOneWidget);
    await t.tap(find.byTooltip('Delete'));
    await t.pumpAndSettle();
    expect(log, ['delete']);
    expect(find.byTooltip('Delete'), findsNothing);
  });

  testWidgets('a tap on the open row shuts it and runs nothing', (t) async {
    final log = <String>[];
    await t.pumpWidget(_app(Center(child: _row(log))));
    await t.drag(find.text('row'), const Offset(-110, 0));
    await t.pumpAndSettle();
    await t.tap(find.text('row'));
    await t.pumpAndSettle();
    expect(log, isEmpty);
    expect(find.byTooltip('Delete'), findsNothing);
  });

  testWidgets('a short swipe springs back', (t) async {
    final log = <String>[];
    await t.pumpWidget(_app(Center(child: _row(log))));
    await t.drag(find.text('row'), const Offset(-30, 0));
    await t.pumpAndSettle();
    expect(find.byTooltip('Delete'), findsNothing);
  });

  testWidgets('pulled far past the actions, the first one runs', (t) async {
    final log = <String>[];
    await t.pumpWidget(_app(Center(child: _row(log))));
    await t.drag(find.text('row'), const Offset(-340, 0));
    await t.pumpAndSettle();
    expect(log, ['publish']);
    expect(find.byTooltip('Delete'), findsNothing);
  });

  testWidgets('right to left: the swipe goes the other way', (t) async {
    final log = <String>[];
    await t.pumpWidget(
        _app(Center(child: _row(log, dir: TextDirection.rtl))));
    await t.drag(find.text('row'), const Offset(110, 0));
    await t.pumpAndSettle();
    expect(find.byTooltip('Delete'), findsOneWidget);
  });
}

void magneticTests() {
  testWidgets('a finger on a magnetic button draws it, and it comes home',
      (t) async {
    await t.pumpWidget(_app(const Center(
        child: Magnetic(
            child: SizedBox(width: 160, height: 56, child: Text('go'))))));
    final home = t.getTopLeft(find.text('go'));
    final g = await t.startGesture(home + const Offset(150, 50));
    await t.pump();
    await t.pump(const Duration(milliseconds: 200));
    final pulled = t.getTopLeft(find.text('go'));
    expect(pulled.dx, greaterThan(home.dx + 2));
    expect(pulled.dy, greaterThan(home.dy + 2));
    await g.up();
    await t.pumpAndSettle();
    expect((t.getTopLeft(find.text('go')) - home).distance, lessThan(0.5));
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/widgets/dock_sheet.dart';
import 'package:yusal/features/shared/motion/motion.dart';

/// A sheet is held by any part of it, not just its grip and header: a drag
/// on the body moves the sheet until it is all the way up, then scrolls.
void main() {
  const room = 560.0;

  Future<ValueNotifier<DockDetent>> pump(WidgetTester tester,
      {int rows = 40}) async {
    final detent = ValueNotifier(DockDetent.medium);
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Align(
                alignment: Alignment.bottomCenter,
                child: ValueListenableBuilder<DockDetent>(
                    valueListenable: detent,
                    builder: (context, d, _) => DockSheet(
                        key: const Key('sheet'),
                        header: const SizedBox(height: 50, child: Text('head')),
                        body: Column(children: [
                          for (var i = 0; i < rows; i++)
                            SizedBox(
                                height: 40,
                                child: Text('row $i', key: Key('row-$i'))),
                        ]),
                        detent: d,
                        onDetent: (v) => detent.value = v,
                        maxHeight: room,
                        color: Colors.white,
                        gripColor: Colors.grey))))));
    await tester.pumpAndSettle();
    return detent;
  }

  double heightOf(WidgetTester tester) =>
      tester.getSize(find.byKey(const Key('sheet'))).height;

  testWidgets('pulling the body up raises the sheet to its top stop',
      (tester) async {
    final detent = await pump(tester);
    final before = heightOf(tester);
    expect(before, closeTo(room * 0.46, 1));
    final row = tester.getTopLeft(find.byKey(const Key('row-1')));

    final g = await tester.startGesture(row + const Offset(20, 10));
    await g.moveBy(const Offset(0, -40));
    await g.moveBy(const Offset(0, -60));
    await tester.pump();
    // It follows the finger, and the rows have not scrolled under it.
    expect(heightOf(tester), greaterThan(before + 60));
    expect(tester.getTopLeft(find.byKey(const Key('row-1'))).dy,
        closeTo(row.dy - 100, 2));
    // Let go past halfway: it settles on the top stop.
    await g.moveBy(const Offset(0, -200));
    await g.up();
    await tester.pumpAndSettle();
    expect(detent.value, DockDetent.large);
    expect(heightOf(tester), closeTo(room * 0.88, 1));
  });

  testWidgets('at the top stop the body scrolls, and pushes the sheet down '
      'once back at its top', (tester) async {
    final detent = await pump(tester);
    detent.value = DockDetent.large;
    await tester.pumpAndSettle();
    final top = heightOf(tester);

    // Pull up: the sheet is as tall as it goes, so the rows scroll.
    await tester.drag(find.byKey(const Key('row-3')), const Offset(0, -200));
    await tester.pumpAndSettle();
    expect(heightOf(tester), closeTo(top, 1));
    expect(find.byKey(const Key('row-0')).hitTestable(), findsNothing);

    // Push down: first the rows come back to their top...
    await tester.drag(find.byKey(const Key('row-8')), const Offset(0, 100));
    await tester.pumpAndSettle();
    expect(heightOf(tester), closeTo(top, 1));

    // ...then, at their top, the same push lowers the sheet.
    await tester.timedDrag(find.byKey(const Key('row-3')),
        const Offset(0, 260), const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(detent.value, isNot(DockDetent.large));
    expect(heightOf(tester), lessThan(top - 100));
  });

  testWidgets('a short body still moves the sheet', (tester) async {
    final detent = await pump(tester, rows: 3);
    await tester.timedDrag(find.byKey(const Key('row-1')),
        const Offset(0, 200), const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(detent.value, DockDetent.small);
  });

  testWidgets('a modal sheet closes when its list is pulled down',
      (tester) async {
    late BuildContext page;
    await tester.pumpWidget(MaterialApp(
        theme: ThemeData(platform: TargetPlatform.iOS),
        home: Builder(builder: (c) {
          page = c;
          return const Scaffold();
        })));
    var closed = false;
    showMotionSheet<void>(
            context: page,
            haptic: false,
            builder: (_) => ListView(shrinkWrap: true, children: [
                  for (var i = 0; i < 6; i++)
                    SizedBox(height: 50, child: Text('item $i')),
                ])).then((_) => closed = true);
    await tester.pumpAndSettle();
    expect(find.text('item 2'), findsOneWidget);
    final top = tester.getTopLeft(find.text('item 0')).dy;

    // A short pull follows the finger and springs back.
    final g = await tester.startGesture(tester.getCenter(find.text('item 2')));
    await g.moveBy(const Offset(0, 20));
    await g.moveBy(const Offset(0, 40));
    await tester.pump();
    expect(tester.getTopLeft(find.text('item 0')).dy, greaterThan(top + 30));
    await g.up();
    await tester.pumpAndSettle();
    expect(closed, isFalse);
    expect(tester.getTopLeft(find.text('item 0')).dy, closeTo(top, 1));

    // A flick down closes it.
    await tester.fling(find.text('item 2'), const Offset(0, 200), 1500);
    await tester.pumpAndSettle();
    expect(closed, isTrue);
  });
}

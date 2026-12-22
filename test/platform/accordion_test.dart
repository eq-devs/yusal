import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/shared/motion/motion.dart';

/// ANT's default list effect: pulled past an end, the seams between the
/// rows open, and they close again on release.
void main() {
  Widget list({bool shrinkWrapped = false, bool reduced = false}) {
    final rows = [
      for (var i = 0; i < 30; i++)
        AccordionItem(
            trails: true,
            child: SizedBox(height: 60, child: Text('row $i', key: Key('$i')))),
    ];
    return MaterialApp(
        scrollBehavior: const AppScrollBehavior(),
        home: MediaQuery(
            data: MediaQueryData(
                size: const Size(400, 800), disableAnimations: reduced),
            child: shrinkWrapped
                // A page holding a list that does not scroll by itself.
                ? ListView(children: [
                    ListView(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        children: rows),
                  ])
                : ListView(children: rows)));
  }

  double topOf(WidgetTester t, String key) =>
      t.getTopLeft(find.byKey(Key(key))).dy;

  testWidgets('pulling past the top opens the seams, and they close',
      (t) async {
    await t.pumpWidget(list());
    final before = [topOf(t, '0'), topOf(t, '5')];
    final g = await t.startGesture(const Offset(200, 300));
    for (var i = 0; i < 10; i++) {
      await g.moveBy(const Offset(0, 20));
      await t.pump();
    }
    // The pulled end stays; rows farther in move away from it.
    final d0 = topOf(t, '0') - before[0];
    final d5 = topOf(t, '5') - before[1];
    expect(d5, greaterThan(d0));
    expect(d5, greaterThan(10));
    // The list itself stopped at its top.
    expect(
        t.state<ScrollableState>(find.byType(Scrollable)).position.pixels, 0);
    await g.up();
    await t.pumpAndSettle();
    expect(topOf(t, '5'), moreOrLessEquals(before[1], epsilon: 0.5));
  });

  testWidgets('a list on its way opens the seams behind it and closes them',
      (t) async {
    await t.pumpWidget(list());
    final g = await t.startGesture(const Offset(200, 300));
    for (var i = 0; i < 12; i++) {
      await g.moveBy(const Offset(0, -30));
      await t.pump(const Duration(milliseconds: 16));
    }
    // Below the finger the rows trail; above it they keep their places.
    expect(topOf(t, '13') - topOf(t, '12'), greaterThan(61));
    expect(topOf(t, '7') - topOf(t, '6'), moreOrLessEquals(60, epsilon: 0.1));
    // Held still, the seams close under the finger.
    for (var i = 0; i < 60; i++) {
      await t.pump(const Duration(milliseconds: 16));
    }
    expect(topOf(t, '13') - topOf(t, '12'), moreOrLessEquals(60, epsilon: 0.1));
    await g.up();
    await t.pumpAndSettle();
  });

  testWidgets('a list inside a page folds with the page', (t) async {
    await t.pumpWidget(list(shrinkWrapped: true));
    final before = topOf(t, '5');
    final g = await t.startGesture(const Offset(200, 300));
    for (var i = 0; i < 10; i++) {
      await g.moveBy(const Offset(0, 20));
      await t.pump();
    }
    expect(topOf(t, '5') - before, greaterThan(10));
    await g.up();
    await t.pumpAndSettle();
    expect(topOf(t, '5'), moreOrLessEquals(before, epsilon: 0.5));
  });

  testWidgets('with reduce motion the list keeps its rubber band', (t) async {
    await t.pumpWidget(list(reduced: true));
    final g = await t.startGesture(const Offset(200, 300));
    for (var i = 0; i < 10; i++) {
      await g.moveBy(const Offset(0, 20));
      await t.pump();
    }
    // The whole list moves down together; nothing folds.
    expect(t.state<ScrollableState>(find.byType(Scrollable)).position.pixels,
        lessThan(0));
    expect(topOf(t, '5') - topOf(t, '0'), 300);
    await g.up();
    await t.pumpAndSettle();
  });

  // The home feed: a pull to refresh opens the folds, and the reload
  // rebuilds the rows while they are open or closing. The rows' [Flip]
  // took the folds' drawing for a move and sent every card up and down.
  testWidgets('a rebuild while the folds are open moves no row', (t) async {
    Widget feed(int version) => MaterialApp(
        scrollBehavior: const AppScrollBehavior(),
        home: MediaQuery(
            data: const MediaQueryData(size: Size(400, 800)),
            child: FlipScope(
                child: ListView(children: [
              for (var i = 0; i < 30; i++)
                AccordionItem(
                    child: Flip(
                        id: 'house $i',
                        child: SizedBox(
                            height: 60,
                            child: Text('row $i v$version',
                                key: Key('$i'))))),
            ]))));
    await t.pumpWidget(feed(0));
    await t.pumpAndSettle();
    final rest = topOf(t, '5');

    final g = await t.startGesture(const Offset(200, 300));
    for (var i = 0; i < 10; i++) {
      await g.moveBy(const Offset(0, 20));
      await t.pump();
    }
    final open = topOf(t, '5');
    expect(open - rest, greaterThan(10));
    // The reload starts: the rows rebuild under the open folds.
    await t.pumpWidget(feed(1));
    await t.pump();
    await t.pump(const Duration(milliseconds: 16));
    expect(topOf(t, '5'), moreOrLessEquals(open, epsilon: 0.5));

    await g.up();
    await t.pumpAndSettle();
    expect(topOf(t, '5'), moreOrLessEquals(rest, epsilon: 0.5));
    // The new houses come in once the folds are shut: nothing travels.
    await t.pumpWidget(feed(2));
    await t.pump();
    await t.pump(const Duration(milliseconds: 16));
    expect(topOf(t, '5'), moreOrLessEquals(rest, epsilon: 0.5));
  });
}

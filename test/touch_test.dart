import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taptic_dev/taptic_dev.dart';
import 'package:yusal/constant/theme.dart';
import 'package:yusal/features/shared/motion/motion.dart';

Widget _app(Widget child, {bool reduced = false}) => MaterialApp(
    theme: buildPlatformTheme(YTokens.light),
    home: Builder(
        builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
            child: Scaffold(body: child))));

/// Haptics the app asked for, by their preset's name.
List<String> _haptics(WidgetTester tester) {
  const channel = MethodChannel('taptic_dev');
  final log = <String>[];
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel,
      (call) async {
    if (call.method == 'preset') {
      log.add(HapticPreset.values[call.arguments as int].name);
    }
    return null;
  });
  addTearDown(() => tester.binding.defaultBinaryMessenger
      .setMockMethodCallHandler(channel, null));
  return log;
}

void main() {
  testWidgets('RollingNumber rolls to the new value and settles on it alone',
      (tester) async {
    var n = 4;
    late StateSetter set;
    await tester.pumpWidget(_app(StatefulBuilder(builder: (context, s) {
      set = s;
      return Center(child: RollingNumber(n));
    })));
    expect(find.text('4'), findsOneWidget);
    set(() => n = 5);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    // Mid-roll both figures are on screen.
    expect(find.text('4'), findsOneWidget);
    expect(find.text('5'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('4'), findsNothing);
    expect(find.text('5'), findsOneWidget);
  });

  testWidgets('RollingNumber just changes under reduce motion', (tester) async {
    var n = 4;
    late StateSetter set;
    await tester.pumpWidget(_app(StatefulBuilder(builder: (context, s) {
      set = s;
      return Center(child: RollingNumber(n));
    }), reduced: true));
    set(() => n = 5);
    await tester.pump();
    expect(find.text('4'), findsNothing);
    expect(find.text('5'), findsOneWidget);
  });

  testWidgets('Peekable opens its actions on a long press and runs one',
      (tester) async {
    final haptics = _haptics(tester);
    var opened = 0;
    var removed = 0;
    await tester.pumpWidget(_app(Center(
        child: Peekable(
            actions: () => [
                  PeekAction(
                      label: 'Open',
                      icon: Icons.open_in_new,
                      onTap: () => opened++),
                  PeekAction(
                      label: 'Delete',
                      icon: Icons.delete,
                      danger: true,
                      onTap: () => removed++),
                ],
            child: const SizedBox(
                width: 200, height: 120, child: Text('card'))))));
    await tester.longPress(find.text('card'));
    await tester.pumpAndSettle();
    expect(find.text('Open'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);
    // The card is lifted as a copy; the original is still under it.
    expect(find.text('card'), findsNWidgets(2));
    expect(haptics, contains('medium'));

    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(removed, 1);
    expect(opened, 0);
    expect(find.text('Delete'), findsNothing);
    expect(find.text('card'), findsOneWidget);
  });

  testWidgets('Peekable closes on a tap outside and keeps a plain tap',
      (tester) async {
    var taps = 0;
    await tester.pumpWidget(_app(Center(
        child: Peekable(
            actions: () => [
                  PeekAction(label: 'Open', icon: Icons.add, onTap: () {}),
                ],
            child: InkWell(
                onTap: () => taps++,
                child: const SizedBox(
                    width: 200, height: 120, child: Text('card')))))));
    await tester.tap(find.text('card'));
    await tester.pumpAndSettle();
    expect(taps, 1);
    expect(find.text('Open'), findsNothing);

    await tester.longPress(find.text('card').first);
    await tester.pumpAndSettle();
    expect(find.text('Open'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.text('Open'), findsNothing);
    expect(taps, 1);
  });

  testWidgets('Peekable keeps the card and its menu on screen at the bottom',
      (tester) async {
    await tester.pumpWidget(_app(Align(
        alignment: Alignment.bottomCenter,
        child: Peekable(
            actions: () => [
                  for (var i = 0; i < 4; i++)
                    PeekAction(label: 'A$i', icon: Icons.add, onTap: () {}),
                ],
            child: const SizedBox(
                width: 200, height: 120, child: Text('card'))))));
    await tester.longPress(find.text('card'));
    await tester.pumpAndSettle();
    final screen = tester.getRect(find.byType(Scaffold));
    for (var i = 0; i < 4; i++) {
      final r = tester.getRect(find.text('A$i'));
      expect(r.top, greaterThanOrEqualTo(screen.top));
      expect(r.bottom, lessThanOrEqualTo(screen.bottom));
    }
  });

  testWidgets('BrandRefresh reloads past the trigger and not short of it',
      (tester) async {
    final haptics = _haptics(tester);
    var runs = 0;
    var done = Completer<void>();
    await tester.pumpWidget(_app(BrandRefresh(
        onRefresh: () {
          runs++;
          return done.future;
        },
        child: ListView(
            physics: const AlwaysScrollableScrollPhysics(
                parent: ClampingScrollPhysics()),
            children: [
              for (var i = 0; i < 30; i++)
                SizedBox(height: 60, child: Text('row $i')),
            ]))));
    // A short pull lets go without reloading.
    await tester.drag(find.text('row 1'), const Offset(0, 60));
    await tester.pumpAndSettle();
    expect(runs, 0);
    expect(haptics, isEmpty);

    // A long one arms, with one thud, and reloads on release.
    final g = await tester.startGesture(tester.getCenter(find.text('row 1')));
    for (var i = 0; i < 12; i++) {
      await g.moveBy(const Offset(0, 30));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(
        haptics.where((h) => h == 'medium').length, 1);
    expect(runs, 0);
    await g.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(runs, 1);
    final state = tester.state<BrandRefreshState>(find.byType(BrandRefresh));
    expect(state.refreshing, isTrue);

    done.complete();
    await tester.pumpAndSettle();
    expect(state.refreshing, isFalse);

    // And it can be pulled again.
    done = Completer<void>()..complete();
    final g2 = await tester.startGesture(tester.getCenter(find.text('row 1')));
    for (var i = 0; i < 12; i++) {
      await g2.moveBy(const Offset(0, 30));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await g2.up();
    await tester.pumpAndSettle();
    expect(runs, 2);
  });

  testWidgets('BrandRefresh works with bouncing physics too', (tester) async {
    var runs = 0;
    await tester.pumpWidget(_app(BrandRefresh(
        onRefresh: () async => runs++,
        child: ListView(
            physics: const AlwaysScrollableScrollPhysics(
                parent: BouncingScrollPhysics()),
            children: [
              for (var i = 0; i < 30; i++)
                SizedBox(height: 60, child: Text('row $i')),
            ]))));
    final g = await tester.startGesture(tester.getCenter(find.text('row 1')));
    for (var i = 0; i < 20; i++) {
      await g.moveBy(const Offset(0, 30));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await g.up();
    await tester.pumpAndSettle();
    expect(runs, 1);
  });

  testWidgets('ThumbRow slides its thumb to the new choice', (tester) async {
    var at = 0;
    late StateSetter set;
    await tester.pumpWidget(_app(StatefulBuilder(builder: (context, s) {
      set = s;
      return Center(
          child: ThumbRow(
              selected: at,
              color: Colors.white,
              radius: 9,
              children: const [
            SizedBox(width: 40, height: 30, child: Text('a')),
            SizedBox(width: 90, height: 30, child: Text('b')),
          ]));
    })));
    expect(tester.takeException(), isNull);
    set(() => at = 1);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    expect(tester.hasRunningAnimations, isTrue);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  group('Reach', () {
    // A finger's room, 44 square, where the layout gives 40.
    Widget target(VoidCallback onTap) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: const SizedBox(key: Key('target'), width: 44, height: 44));

    testWidgets('takes less room than it is pressed over', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
          _app(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const SizedBox(key: Key('above'), width: 200, height: 50),
        Reach(over: const EdgeInsets.only(top: 4), child: target(() => taps++)),
        const SizedBox(key: Key('below'), width: 200, height: 50),
      ])));
      // Nothing around it moves: it is 40 tall to the column.
      expect(tester.getSize(find.byType(Reach)), const Size(44, 40));
      expect(tester.getTopLeft(find.byKey(const Key('below'))).dy, 90);
      // It is pressed over all of its 44: the 4 it reaches over what is
      // above belong to it.
      expect(tester.getRect(find.byKey(const Key('target'))),
          const Rect.fromLTWH(0, 46, 44, 44));
      await tester.tapAt(const Offset(10, 47));
      expect(taps, 1);
      await tester.tapAt(const Offset(10, 89));
      expect(taps, 2);
      // And no further.
      await tester.tapAt(const Offset(10, 45));
      await tester.tapAt(const Offset(10, 91));
      expect(taps, 2);
    });

    for (final direction in TextDirection.values) {
      testWidgets('reaches toward the start of the line, read $direction',
          (tester) async {
        var taps = 0;
        await tester.pumpWidget(_app(Directionality(
            textDirection: direction,
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Expanded(child: SizedBox(height: 60)),
              Reach(
                  over: const EdgeInsetsDirectional.only(start: 4, bottom: 4),
                  child: target(() => taps++)),
            ]))));
        expect(tester.getSize(find.byType(Reach)), const Size(40, 40));
        final all = tester.getRect(find.byType(Row));
        final box = tester.getRect(find.byKey(const Key('target')));
        expect(box.size, const Size(44, 44));
        expect(box.top, all.top);
        // Its far edge is the row's; the other reaches 4 over the words.
        if (direction == TextDirection.ltr) {
          expect(box.right, all.right);
          await tester.tapAt(box.centerLeft + const Offset(1, 0));
        } else {
          expect(box.left, all.left);
          await tester.tapAt(box.centerRight - const Offset(1, 0));
        }
        expect(taps, 1);
        await tester.tapAt(box.bottomCenter - const Offset(0, 1));
        expect(taps, 2);
      });
    }

    testWidgets('to a screen reader the button is its whole size',
        (tester) async {
      final semantics = tester.ensureSemantics();
      // Off the screen's edge, where the guideline does not look.
      await tester.pumpWidget(_app(Padding(
          padding: const EdgeInsets.all(20),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const SizedBox(width: 200, height: 50),
            Reach(
                over: const EdgeInsets.only(top: 4),
                child: TextButton(
                    style: TextButton.styleFrom(
                        minimumSize: const Size(44, 44),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                    onPressed: () {},
                    child: const Text('Reply'))),
          ]))));
      final node = tester.getSemantics(find.text('Reply'));
      expect(node.rect.height, 44);
      await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
      semantics.dispose();
    });
  });

  testWidgets('a tilting Pressable returns flat', (tester) async {
    await tester.pumpWidget(_app(const Center(
        child: Pressable(
            child: SizedBox(width: 200, height: 200, child: Text('card'))))));
    final g = await tester.startGesture(
        tester.getTopLeft(find.text('card')) + const Offset(10, 10));
    await tester.pump(const Duration(milliseconds: 100));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    final leaning = tester
        .widget<Transform>(find
            .ancestor(of: find.text('card'), matching: find.byType(Transform))
            .first)
        .transform;
    expect(leaning.entry(3, 2), isNot(0));
    await g.up();
    await tester.pumpAndSettle();
    final flat = tester
        .widget<Transform>(find
            .ancestor(of: find.text('card'), matching: find.byType(Transform))
            .first)
        .transform;
    expect(flat.entry(0, 0), closeTo(1, 1e-3));
    expect(flat.entry(3, 2), 0);
  });
}

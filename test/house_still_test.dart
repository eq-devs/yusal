import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/render3d/house_still.dart';

void main() {
  testWidgets(
      'a house is worked out on an isolate of its own and then shown, '
      'the frame never waiting for it', (t) async {
    HouseStill.apart = true;
    addTearDown(() => HouseStill.apart = false);
    var n = 0;
    final doc = createKazakhTemplate('2026-10-14T00:00:00Z', () => 'p${n++}');
    await t.pumpWidget(Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
            child: SizedBox(
                width: 360, height: 400, child: HouseStill(doc: doc)))));
    // The first frame is drawn at once, without the house.
    expect(find.byType(RawImage), findsNothing);
    for (var i = 0; i < 50 && find.byType(RawImage).evaluate().isEmpty; i++) {
      await t.runAsync(() => Future<void>.delayed(
          const Duration(milliseconds: 100)));
      await t.pump();
      await t.pump();
      await t.pump();
    }
    expect(find.byType(RawImage), findsOneWidget);
    expect(t.widget<RawImage>(find.byType(RawImage)).image, isNotNull);
  });

  testWidgets('a picture is not drawn while its list moves, but once it rests',
      (t) async {
    var n = 0;
    final doc = createKazakhTemplate('2026-10-14T00:00:00Z', () => 'q${n++}');
    await t.pumpWidget(Directionality(
        textDirection: TextDirection.ltr,
        child: PageView(children: [
          const SizedBox.expand(),
          HouseStill(doc: doc),
        ])));
    final g = await t.startGesture(const Offset(700, 300));
    for (var i = 0; i < 10; i++) {
      await g.moveBy(const Offset(-50, 0));
      await t.pump(const Duration(milliseconds: 16));
    }
    await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)));
    await t.pump();
    expect(find.byType(RawImage, skipOffstage: false), findsNothing,
        reason: 'the finger is still on the list');
    await g.up();
    await t.pumpAndSettle();
    for (var i = 0; i < 20 && find.byType(RawImage).evaluate().isEmpty; i++) {
      await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)));
      await t.pump();
      await t.pump();
    }
    expect(find.byType(RawImage), findsOneWidget);
  });

  testWidgets(
      'a card changing height never stretches the house: it looks at once as '
      'it will once drawn again', (t) async {
    var n = 0;
    final doc = createKazakhTemplate('2026-10-14T00:00:00Z', () => 'r${n++}');
    final shot = GlobalKey();
    Future<void> show(double height) => t.pumpWidget(Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
            child: RepaintBoundary(
                key: shot,
                child: SizedBox(
                    width: 350, height: height, child: HouseStill(doc: doc))))));
    ui.Image? drawn() {
      final raw = find.byType(RawImage).evaluate();
      return raw.isEmpty ? null : (raw.single.widget as RawImage).image;
    }

    Future<void> drawnAfter(ui.Image? before) async {
      for (var i = 0; i < 50 && identical(drawn(), before); i++) {
        await t.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)));
        await t.pump();
      }
      expect(identical(drawn(), before), isFalse, reason: 'drawn again');
    }

    Future<List<int>> pixels() async => (await t.runAsync(() async {
          final image = await t
              .renderObject<RenderRepaintBoundary>(find.byKey(shot))
              .toImage();
          final data = await image.toByteData();
          image.dispose();
          return data!.buffer.asUint8List();
        }))!;

    await show(267);
    await drawnAfter(null);
    // Without a next step under it, with a longer one, and back.
    for (final height in [420.0, 288.0, 267.0, 340.0]) {
      final before = drawn();
      await show(height);
      final resized = await pixels();
      await drawnAfter(before);
      final rested = await pixels();
      var off = 0;
      for (var i = 0; i < rested.length; i += 4) {
        final d = (rested[i] - resized[i]).abs() +
            (rested[i + 1] - resized[i + 1]).abs() +
            (rested[i + 2] - resized[i + 2]).abs();
        if (d > 90) off++;
      }
      expect(off / (rested.length / 4), lessThan(0.01), reason: '$height');
    }
  });
}

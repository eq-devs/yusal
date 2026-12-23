import 'package:flutter/material.dart';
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
}

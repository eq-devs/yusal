// One of a few choices side by side (Segments). A choice is pressed over
// the whole height of the track, a finger's room; the pill that marks the
// chosen one is drawn inside the track, the size it always was.
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/constant/theme.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/shared/motion/touch.dart';
import 'package:yusal/features/shared/ui/components.dart';

void main() {
  String? picked;
  setUp(() => picked = null);

  Future<void> pump(WidgetTester t, {bool fill = false}) =>
      t.pumpWidget(MaterialApp(
          theme: buildTheme(Tokens.light),
          // In a column, as on a page: the row is as tall as it needs.
          home: Scaffold(
              body: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                SizedBox(
                    width: fill ? 300 : null,
                    child: Segments<String>(
                        value: 'plan',
                        fill: fill,
                        items: const [('plan', 'Plan'), ('model', 'Model')],
                        onChanged: (v) => picked = v))
              ]))));

  final track = find.byType(Segments<String>);

  for (final fill in [false, true]) {
    final how = fill ? 'filling its row' : 'as wide as its words';

    testWidgets('$how: a tap on the rim of the track is a tap on the choice',
        (t) async {
      await pump(t, fill: fill);
      final all = t.getRect(track);
      expect(all.height, yTouch);
      final x = t.getCenter(find.text('Model')).dx;
      // Above the pill, and below it.
      await t.tapAt(Offset(x, all.top + 1));
      expect(picked, 'model');
      picked = null;
      await t.tapAt(Offset(x, all.bottom - 1));
      expect(picked, 'model');
    });

    testWidgets('$how: to a screen reader a choice is as tall as the track',
        (t) async {
      final semantics = t.ensureSemantics();
      await pump(t, fill: fill);
      for (final choice in ['Plan', 'Model']) {
        final node = t.getSemantics(find.text(choice));
        expect(node.rect.height, yTouch, reason: choice);
        expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
      }
      semantics.dispose();
    });

    testWidgets('$how: the pill keeps off the rim of the track', (t) async {
      await pump(t, fill: fill);
      final all = t.getRect(track);
      final chosen = t.getRect(
          find.ancestor(of: find.text('Plan'), matching: find.byType(InkWell)));
      // Where the pill is on the screen, in the painter's own terms.
      final pill =
          Rect.fromLTRB(chosen.left, all.top + 3, chosen.right, all.bottom - 3)
              .shift(-t.getTopLeft(find.byType(ThumbRow)));
      expect(pill.height, yTouch - 6);
      expect(
          find.byType(ThumbRow),
          paints
            ..rrect()
            ..rrect(
                rrect: RRect.fromRectAndRadius(
                    pill, Radius.circular(pill.height / 2))));
    });
  }
}

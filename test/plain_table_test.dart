import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/widgets/editor_kit.dart';
import 'package:yusal/service/settings/settings.dart';

import 'ui_shots/editor_shots_test.dart' show loadFont;

/// A name beside long figures: the figures took the width and left the name
/// some 30 pixels, so its words were cut into pieces.
void main() {
  // The letters as wide as on a phone.
  setUpAll(() => loadFont('Inter', [
        for (final w in [400, 500, 600, 700]) 'assets/fonts/Inter-$w.otf'
      ]));

  const names = ['Гидроизоляция фундамента', 'Арматура', 'Прочие работы'];

  Future<void> pump(WidgetTester t, double width, double text) async {
    t.view.physicalSize = Size(width, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
        theme: buildTheme(Tokens.light),
        home: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(text)),
            child: Scaffold(
                body: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: PlainTable(header: const [
                      'Наименование',
                      'Количество',
                      'Цена',
                      'Сумма'
                    ], rows: [
                      for (final n in names)
                        [
                          TableCellData(n),
                          const TableCellData('1 250,5\u00a0м³', numeric: true),
                          TableCellData(groupDigits(25500),
                              numeric: true, onTap: () {}),
                          TableCellData(groupDigits(25088000), numeric: true),
                        ]
                    ]))))));
    expect(t.takeException(), isNull);
  }

  /// Whether every word of [text] stands whole on one line.
  void whole(WidgetTester t, String text) {
    for (final e in find.text(text).evaluate()) {
      final p = t.renderObject<RenderParagraph>(find.descendant(
          of: find.byWidget(e.widget), matching: find.byType(RichText)));
      for (final w in RegExp('[^ ]+').allMatches(text)) {
        final lines = p
            .getBoxesForSelection(TextSelection(
                baseOffset: w.start, extentOffset: w.end))
            .map((b) => b.top.round())
            .toSet();
        expect(lines, hasLength(1), reason: '"${w[0]}" of "$text"');
      }
    }
  }

  for (final (width, text) in [
    (320.0, 1.0),
    (320.0, 1.6),
    (390.0, 1.0),
    (390.0, 1.6),
  ]) {
    testWidgets('names and figures are whole at $width and ${text}x',
        (t) async {
      await pump(t, width, text);
      for (final n in names) {
        whole(t, n);
        final r = t.getRect(find.text(n));
        expect(r.left, greaterThanOrEqualTo(0));
        expect(r.right, lessThanOrEqualTo(width));
      }
      whole(t, groupDigits(25088000));
      for (final e in find.text(groupDigits(25088000)).evaluate()) {
        final r = t.getRect(find.byWidget(e.widget));
        expect(r.right, lessThanOrEqualTo(width));
      }
    });
  }

  testWidgets('with room it stays a table, the name on the line of its figures',
      (t) async {
    await pump(t, 820, 1);
    expect(find.byType(Table), findsOneWidget);
    expect(find.text('Количество'), findsOneWidget);
  });
}

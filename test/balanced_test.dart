// A few lines of text wrapped evenly (Balanced): the last line is never
// one word, or one character, left on its own. The text is no taller for
// it, one line is left alone, and so is text that is cut short.
//
// The test font draws every character, a space too, as a square of the
// font's size: at 10, "aaaa aa" is 70 wide.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/shared/motion/morph_confirm.dart';
import 'package:yusal/features/shared/ui/balanced.dart';
import 'package:yusal/features/shared/ui/scope.dart';
import 'package:yusal/features/shared/ui/widgets.dart';
import 'package:yusal/service/api/api_failure.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/storage/project_store.dart';

import 'storage_test.dart' show MemoryFiles;
import 'support/mock/mock_backend.dart';
import 'support/test_scope.dart';

const _style = TextStyle(fontSize: 10, height: 1, letterSpacing: 0);

/// How wide each line of [text] is, top to bottom: as it is laid out, or
/// as it would be with [width] to itself.
List<double> _lines(WidgetTester t, Finder text, {double? width}) {
  final p = t.renderObject<RenderParagraph>(
      find.descendant(of: text, matching: find.byType(RichText)));
  final painter = TextPainter(
      text: p.text,
      textDirection: p.textDirection,
      textAlign: p.textAlign,
      textScaler: p.textScaler,
      maxLines: p.maxLines,
      ellipsis: p.overflow == TextOverflow.ellipsis ? '\u2026' : null)
    ..layout(maxWidth: width ?? p.constraints.maxWidth);
  final widths = [for (final line in painter.computeLineMetrics()) line.width];
  painter.dispose();
  return widths;
}

/// [text] would end in a word alone with [width] to itself, and does not
/// as it is laid out: the same number of lines, the last a good part of
/// the longest.
void _expectEven(WidgetTester t, Finder text, {required double width}) {
  final plain = _lines(t, text, width: width);
  expect(plain.length, greaterThan(1), reason: 'the words fit one line');
  expect(plain.last, lessThan(plain.first / 3),
      reason: 'the words end well as they come: $plain');
  final even = _lines(t, text);
  expect(even, hasLength(plain.length));
  expect(even.last, greaterThan(even.first / 2), reason: '$plain to $even');
}

void main() {
  /// [children] one under the other in a column [width] wide.
  Future<void> pump(WidgetTester t, List<Widget> children,
          {double width = 150,
          CrossAxisAlignment across = CrossAxisAlignment.center,
          double scale = 1}) =>
      t.pumpWidget(MaterialApp(
          home: MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(scale)),
              child: Scaffold(
                  body: Align(
                      alignment: Alignment.topLeft,
                      child: SizedBox(
                          width: width,
                          child: Column(
                              crossAxisAlignment: across,
                              children: children)))))));

  const orphan = 'aaaa aaaa aaaa aa';

  testWidgets('a last line of one word is shared out with the line above',
      (t) async {
    await pump(t, const [
      Text(orphan, key: Key('plain'), style: _style),
      Balanced(child: Text(orphan, key: Key('even'), style: _style)),
    ]);
    // As it comes: three words, then one alone.
    expect(_lines(t, find.byKey(const Key('plain'))), [140, 20]);
    // Evenly: two and two.
    expect(_lines(t, find.byKey(const Key('even'))), [90, 70]);
    // In the room the words would have taken, no taller and no
    // narrower: nothing around them moves.
    expect(t.getSize(find.byType(Balanced)),
        t.getSize(find.byKey(const Key('plain'))));
  });

  testWidgets('a last line of one character, where words are characters',
      (t) async {
    const text = '一二三四五六七八九十一二三';
    await pump(
        t,
        const [
          Text(text, key: Key('plain'), style: _style),
          Balanced(child: Text(text, key: Key('even'), style: _style)),
        ],
        width: 120);
    expect(_lines(t, find.byKey(const Key('plain'))), [120, 10]);
    expect(_lines(t, find.byKey(const Key('even'))), [70, 60]);
  });

  testWidgets('three lines stay three, each about as long', (t) async {
    const text = 'aaaa aaaa aaaa aaaa aaaa aaaa aa';
    await pump(t, const [
      Text(text, key: Key('plain'), style: _style),
      Balanced(child: Text(text, key: Key('even'), style: _style)),
    ]);
    expect(_lines(t, find.byKey(const Key('plain'))), [140, 140, 20]);
    final even = _lines(t, find.byKey(const Key('even')));
    expect(even, hasLength(3));
    expect(even.last, greaterThanOrEqualTo(70));
  });

  testWidgets('one line is left as it is', (t) async {
    await pump(t, const [
      Balanced(child: Text('aaaa aaaa', key: Key('even'), style: _style)),
    ]);
    expect(t.getSize(find.byKey(const Key('even'))), const Size(90, 10));
  });

  testWidgets('text that is cut short is left as it is', (t) async {
    const text = 'aaaa aaaa aaaa aaaa aaaa aaaa aaaa aaaa aaaa';
    Widget cut(Key key) => Text(text,
        key: key, style: _style, maxLines: 2, overflow: TextOverflow.ellipsis);
    await pump(t, [
      cut(const Key('plain')),
      Balanced(child: cut(const Key('even'))),
    ]);
    expect(_lines(t, find.byKey(const Key('even'))),
        _lines(t, find.byKey(const Key('plain'))));
    expect(t.getSize(find.byKey(const Key('even'))),
        t.getSize(find.byKey(const Key('plain'))));
  });

  testWidgets('the lines stand in the middle, or where they are told to',
      (t) async {
    await pump(t, const [
      Balanced(
          child: Text(orphan,
              key: Key('middle'), style: _style, textAlign: TextAlign.center)),
    ]);
    // 90 wide in 150, to the whole point above: 30 at each side.
    final middle = t.getRect(find.byKey(const Key('middle')));
    expect(middle.width, inInclusiveRange(90, 91));
    expect(middle.center.dx, 75);
    expect(middle.height, 20);
    // In a column that stretches what is in it, the text is still as
    // narrow, and at the start when asked.
    await pump(
        t,
        const [
          Balanced(
              alignment: AlignmentDirectional.centerStart,
              child: Text(orphan, key: Key('start'), style: _style)),
        ],
        across: CrossAxisAlignment.stretch);
    expect(t.getSize(find.byType(Balanced)).width, 150);
    final start = t.getRect(find.byKey(const Key('start')));
    expect(start.left, 0);
    expect(start.width, inInclusiveRange(90, 91));
  });

  testWidgets('larger type is shared out as evenly', (t) async {
    await pump(
        t,
        const [
          Balanced(child: Text(orphan, key: Key('even'), style: _style)),
        ],
        width: 300,
        scale: 2);
    expect(_lines(t, find.byKey(const Key('even'))), [180, 140]);
  });

  group('where a few lines are read at a glance', () {
    setUp(() => appLang = AppLang.en);
    tearDown(() => appLang = AppLang.zh);

    // Twelve words and a short one: in the test font, as wide as a
    // question's card, four fill a line and the short one falls alone.
    final words = '${'aaaa ' * 12}aaa';

    testWidgets('an empty page', (t) async {
      // On a phone the title takes three such words a line and the
      // words under it four.
      final title = '${'aaaa ' * 6}aa';
      final body = '${'aaaa ' * 8}aa';
      await t.pumpWidget(MaterialApp(
          theme: buildTheme(Tokens.light),
          home: Scaffold(
              body: Center(
                  child: SizedBox(
                      width: 340,
                      child: EmptyState(
                          icon: Icons.home_outlined,
                          title: title,
                          body: body))))));
      await t.pumpAndSettle();
      // The page's own margin at each side.
      const width = 340.0 - 48;
      _expectEven(t, find.text(title), width: width);
      _expectEven(t, find.text(body), width: width);
    });

    testWidgets('a question that grows out of a button', (t) async {
      await t.pumpWidget(MaterialApp(
          theme: buildTheme(Tokens.light),
          home: Scaffold(
              body: Center(
                  child: Builder(
                      builder: (context) => TextButton(
                          onPressed: () => confirmFrom(context, words,
                              body: words,
                              ok: 'Delete',
                              icon: Icons.delete_outline),
                          child: const Text('Ask')))))));
      await t.tap(find.text('Ask'));
      await t.pumpAndSettle();
      // The card is 340 at most, with 12 inside each edge.
      const width = 340.0 - 24;
      _expectEven(t, find.text(words).first, width: width);
      _expectEven(t, find.text(words).last, width: width);
    });

    testWidgets('a page that could not load', (t) async {
      final load = FutureProvider.autoDispose<String>(
          (_) => Future.error(const ApiFailure(ApiCodes.invalidState)));
      await t.pumpWidget(MaterialApp(
          theme: buildTheme(Tokens.light),
          home: TestScope(
              repos: MockBackend(latency: Duration.zero),
              store: ProjectStore(fileSystem: MemoryFiles()),
              child: Scaffold(
                  body: Center(
                      child: SizedBox(
                          width: 300,
                          child: Live<String>(
                              provider: load,
                              builder: (_, data) => Text(data))))))));
      await t.pumpAndSettle();
      _expectEven(t, find.text("This action isn't available right now"),
          width: 300 - 48);
    });
  });

  testWidgets('a word too long to share stays where it falls', (t) async {
    const text = 'aaaaaaaaaaaaaa a';
    await pump(t, const [
      Balanced(child: Text(text, key: Key('even'), style: _style)),
    ]);
    expect(_lines(t, find.byKey(const Key('even'))), [140, 10]);
    expect(t.takeException(), isNull);
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/shared/brand/yicons.dart';
import 'package:yusal/features/shared/ui/failed_part.dart';
import 'package:yusal/localization/l10n.dart';
import 'package:yusal/service/settings/settings.dart';

/// Throws in build while [broken] is true.
class _Part extends StatelessWidget {
  const _Part();
  static bool broken = true;
  @override
  Widget build(BuildContext context) {
    if (broken) throw StateError('part');
    return const Text('recovered', textDirection: TextDirection.ltr);
  }
}

Widget _app(Widget home) =>
    MaterialApp(theme: buildTheme(Tokens.light), home: home);

void main() {
  late ErrorWidgetBuilder flutters;
  setUp(() {
    flutters = ErrorWidget.builder;
    FailedPart.install(details: false);
    _Part.broken = true;
    appLang = AppLang.en;
  });
  tearDown(() {
    ErrorWidget.builder = flutters;
    appLang = AppLang.zh;
  });

  /// The part's one exception, and no other.
  void failedOnce(WidgetTester t) {
    expect(t.takeException(), isStateError);
    expect(find.byType(FailedPart), findsOneWidget);
  }

  test("debug builds keep Flutter's red box", () {
    ErrorWidget.builder = flutters;
    FailedPart.install();
    expect(ErrorWidget.builder, same(flutters));
  });

  testWidgets('a small box: a grey block and an icon, no words', (t) async {
    await t.pumpWidget(_app(const Scaffold(
        body:
            Center(child: SizedBox(width: 160, height: 90, child: _Part())))));
    failedOnce(t);
    expect(t.getSize(find.byType(FailedPart)), const Size(160, 90));
    expect(find.byIcon(YIcons.imageOff), findsOneWidget);
    expect(find.byType(Text), findsNothing);
    expect(find.byType(OutlinedButton), findsNothing);
  });

  testWidgets('too small for the icon, or nothing at all', (t) async {
    for (final side in [24.0, 0.0]) {
      await t.pumpWidget(_app(Scaffold(
          body: Center(
              child:
                  SizedBox(width: side, height: side, child: const _Part())))));
      failedOnce(t);
      expect(t.getSize(find.byType(FailedPart)), Size(side, side));
      expect(find.byIcon(YIcons.imageOff), findsNothing);
      await t.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a whole page: one line and retry, which builds it again',
      (t) async {
    await t.pumpWidget(_app(const _Part()));
    failedOnce(t);
    expect(find.text(failedText), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Retry'), findsOneWidget);

    // Still failing: it tries, fails again, and stays.
    await t.tap(find.text('Retry'));
    await t.pumpAndSettle();
    failedOnce(t);

    _Part.broken = false;
    await t.tap(find.text('Retry'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.byType(FailedPart), findsNothing);
    expect(find.text('recovered'), findsOneWidget);
  });

  testWidgets('a pushed page that failed goes back', (t) async {
    await t.pumpWidget(_app(Builder(
        builder: (context) => Scaffold(
            body: TextButton(
                onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => const _Part())),
                child: const Text('open'))))));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    failedOnce(t);
    expect(find.text('Retry'), findsNothing);
    await t.tap(find.widgetWithText(OutlinedButton, 'Back'));
    await t.pumpAndSettle();
    expect(find.byType(FailedPart), findsNothing);
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('above the app: no Theme or Directionality', (t) async {
    await t.pumpWidget(const _Part());
    failedOnce(t);
    expect(find.text(failedText), findsOneWidget);
    _Part.broken = false;
    await t.tap(find.text('Retry'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.text('recovered'), findsOneWidget);

    _Part.broken = true;
    await t.pumpWidget(
        const Center(child: SizedBox(width: 100, height: 60, child: _Part())));
    failedOnce(t);
    expect(find.byIcon(YIcons.imageOff), findsOneWidget);
  });

  testWidgets('unbounded: in a column, a list and a row', (t) async {
    for (final parent in <Widget Function(Widget)>[
      (part) => Column(children: [part]),
      (part) => ListView(children: [part]),
      (part) => Row(children: [part]),
    ]) {
      await t.pumpWidget(_app(Scaffold(body: parent(const _Part()))));
      failedOnce(t);
      final size = t.getSize(find.byType(FailedPart));
      expect(size.isFinite, isTrue);
      expect(size.shortestSide, 56);
      expect(find.byType(Text), findsNothing);
      await t.pumpWidget(const SizedBox());
    }
  });
}

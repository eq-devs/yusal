import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/constant/theme.dart';
import 'package:yusal/features/me/pages/intro.dart';
import 'package:yusal/features/shared/ui/scope.dart';
import 'package:yusal/service/settings/settings.dart';

final _shot = GlobalKey();

Widget _host({bool reduced = false}) => MaterialApp(
    theme: buildPlatformTheme(YTokens.light),
    builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
        child: RepaintBoundary(key: _shot, child: child)),
    home: Builder(
        builder: (context) => Scaffold(
            body: TextButton(
                onPressed: () =>
                    pushPage<void>(context, (_) => const IntroPage()),
                child: const Text('open')))));

Offset _badge(WidgetTester t) =>
    t.getCenter(find.byKey(const Key('intro-badge')));

/// Opacity of the card that stands for the app.
double _cardShown(WidgetTester t) => t
    .widget<Opacity>(find
        .ancestor(
            of: find.byKey(const Key('intro-card')),
            matching: find.byType(Opacity))
        .first)
    .opacity;

Future<void> _open(WidgetTester t, {bool reduced = false}) async {
  t.view.physicalSize = const Size(390, 844);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(_host(reduced: reduced));
  await t.tap(find.text('open'));
  await t.pumpAndSettle();
}

Future<void> _save(WidgetTester t, String name) async {
  final out = Platform.environment['SHOTS_OUT'];
  if (out == null) return;
  await t.runAsync(() async {
    final boundary =
        _shot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 2);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$out/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
  });
}

Future<void> _font(String family, List<String> files) async {
  final l = FontLoader(family);
  for (final f in files) {
    l.addFont(Future.value(ByteData.sublistView(File(f).readAsBytesSync())));
  }
  await l.load();
}

void main() {
  setUpAll(() async {
    if (Platform.environment['SHOTS_OUT'] == null) return;
    await _font('Inter', [
      for (final w in [400, 500, 600, 700, 800]) 'assets/fonts/Inter-$w.otf'
    ]);
    await _font('YusalIcons', ['assets/fonts/YusalIcons.ttf']);
    const serif = '/usr/share/fonts/truetype/liberation/LiberationSerif-Italic.ttf';
    if (File(serif).existsSync()) await _font('Georgia', [serif]);
  });
  setUp(() => appLang = AppLang.en);
  tearDown(() => appLang = AppLang.zh);

  testWidgets('a tap scatters the cloud and docks the badge on the card',
      (t) async {
    await _open(t);
    expect(find.text('This can\nget messy'), findsOneWidget);
    expect(find.text('Hi, how much for the roof?'), findsOneWidget);
    await _save(t, '1-messy');
    final home = _badge(t);
    expect(_cardShown(t), 0);

    await t.tapAt(const Offset(40, 500));
    await t.pumpAndSettle();
    await _save(t, '2-exploded');
    final card = t.getTopLeft(find.byKey(const Key('intro-card')));
    expect((_badge(t) - card).distance, lessThan(1));
    expect(_cardShown(t), closeTo(1, .01));
    // The gray bubble has left the screen.
    final bubble = t.getRect(find.text('Hi, how much for the roof?'));
    expect(bubble.overlaps(Offset.zero & const Size(390, 844)), isFalse);

    await t.tapAt(const Offset(40, 500));
    await t.pumpAndSettle();
    expect((_badge(t) - home).distance, lessThan(1));
    expect(_cardShown(t), 0);
    expect(t.takeException(), isNull);
  });

  testWidgets('the arrow goes to the second step, then closes', (t) async {
    await _open(t);
    await t.tap(find.byKey(const Key('intro-next')));
    await t.pump(const Duration(milliseconds: 150));
    // Both headlines are on screen while they cross.
    expect(find.text('This can\nget messy'), findsOneWidget);
    await t.pumpAndSettle();
    await _save(t, '3-step2');
    expect(find.text('This can\nget messy'), findsNothing);
    expect(find.text('What if you had\neverything you need\nin one app'),
        findsOneWidget);
    expect(_cardShown(t), closeTo(1, .01));
    // On the second step a tap keeps the cloud scattered.
    final docked = _badge(t);
    await t.tapAt(const Offset(40, 500));
    await t.pumpAndSettle();
    expect(_badge(t), docked);

    await t.tap(find.byKey(const Key('intro-next')));
    await t.pumpAndSettle();
    expect(find.byType(IntroPage), findsNothing);
  });

  testWidgets('under reduce motion the pieces fade, not fly', (t) async {
    await _open(t, reduced: true);
    await t.tapAt(const Offset(40, 500));
    await t.pump(const Duration(milliseconds: 100));
    // Mid-fade the badge has not moved.
    final card = t.getTopLeft(find.byKey(const Key('intro-card')));
    expect((_badge(t) - card).distance, greaterThan(50));
    await t.pumpAndSettle();
    expect((_badge(t) - card).distance, lessThan(1));
  });

  for (final lang in AppLang.values) {
    testWidgets('fits a small phone at large text, $lang', (t) async {
      appLang = lang;
      t.view.physicalSize = const Size(320, 568);
      t.view.devicePixelRatio = 1;
      t.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(() {
        t.view.reset();
        t.platformDispatcher.clearTextScaleFactorTestValue();
      });
      await t.pumpWidget(_host());
      await t.tap(find.text('open'));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('intro-next')));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    });
  }
}

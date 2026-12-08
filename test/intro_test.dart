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

Widget _host({bool reduced = false, TiltSource? tilt}) => MaterialApp(
    theme: buildPlatformTheme(YTokens.light),
    builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
        child: RepaintBoundary(key: _shot, child: child)),
    home: Builder(
        builder: (context) => Scaffold(
            body: TextButton(
                onPressed: () =>
                    pushPage<void>(context, (_) => IntroPage(tilt: tilt)),
                child: const Text('open')))));

Future<FakeTiltSource> _open(WidgetTester t,
    {bool reduced = false,
    Size size = const Size(390, 844),
    bool settle = true}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final fake = FakeTiltSource();
  await t.pumpWidget(_host(reduced: reduced, tilt: fake));
  await t.tap(find.text('open'));
  if (settle) {
    await t.pumpAndSettle();
  } else {
    await t.pump();
  }
  return fake;
}

Future<void> _next(WidgetTester t) async {
  await t.tap(find.byKey(const Key('intro-next')));
  await t.pumpAndSettle();
}

Future<void> _save(WidgetTester t, String name) async {
  final out = Platform.environment['SHOTS_OUT'];
  if (out == null) return;
  // Shadows as a phone draws them, soft, for the picture only.
  void repaint(RenderObject r) {
    r
      ..markNeedsPaint()
      ..visitChildren(repaint);
  }

  debugDisableShadows = false;
  repaint(_shot.currentContext!.findRenderObject()!);
  await t.pump();
  await t.runAsync(() async {
    final boundary =
        _shot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 2);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$out/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
  });
  debugDisableShadows = true;
  repaint(_shot.currentContext!.findRenderObject()!);
  await t.pump();
}

Future<void> _font(String family, List<String> files) async {
  final l = FontLoader(family);
  for (final f in files) {
    l.addFont(Future.value(ByteData.sublistView(File(f).readAsBytesSync())));
  }
  await l.load();
}

String _price(WidgetTester t) {
  final row = find.byKey(const Key('intro-price'));
  return t
      .widget<Semantics>(
          find.descendant(of: row, matching: find.byType(Semantics)).first)
      .properties
      .label!;
}

Future<void> _wait(WidgetTester t, double seconds) async {
  for (var i = 0; i < seconds * 20; i++) {
    await t.pump(const Duration(milliseconds: 50));
  }
}

/// Turns the phone about its vertical axis for [frames] gyroscope readings.
Future<void> _turn(WidgetTester t, FakeTiltSource fake, double rate,
    {int frames = 25}) async {
  for (var i = 0; i < frames; i++) {
    fake.rate(0, rate);
    await t.pump(const Duration(milliseconds: 20));
  }
}

void main() {
  setUpAll(() async {
    if (Platform.environment['SHOTS_OUT'] == null) return;
    await _font('Inter', [
      for (final w in [400, 500, 600, 700, 800]) 'assets/fonts/Inter-$w.otf'
    ]);
    await _font('InterDisplay', ['assets/fonts/InterDisplay-600.otf']);
    await _font('InterVariable', ['assets/fonts/InterVariable.ttf']);
    await _font('YusalIcons', ['assets/fonts/YusalIcons.ttf']);
  });
  setUp(() => appLang = AppLang.en);
  tearDown(() => appLang = AppLang.zh);

  testWidgets('Skip is there from the first frame and closes', (t) async {
    await _open(t);
    expect(find.byType(IntroPage), findsOneWidget);
    expect(find.text('BEFORE'), findsOneWidget);
    await t.tap(find.byKey(const Key('intro-skip')));
    await t.pumpAndSettle();
    expect(find.byType(IntroPage), findsNothing);
  });

  testWidgets('walks six chapters; the last button starts designing',
      (t) async {
    final fake = await _open(t);
    expect(fake.listeners, 1);
    // Chapter 1 has tidied itself up by now; a tap brings the mess back.
    expect(find.byKey(const Key('intro-tidy')), findsOneWidget);
    await t.tapAt(const Offset(200, 500));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('intro-tidy')), findsNothing);
    expect(find.byKey(const Key('intro-badge')), findsOneWidget);
    for (final (eyebrow, shot) in [
      ('DESIGN', '2-draw'),
      ('3D', '3-stand-up'),
      ('VOICE', '4-say-it'),
      ('BUILDERS AND COMMUNITY', '5-people'),
      ('YUSAL', '6-together'),
    ]) {
      await _next(t);
      expect(find.text(eyebrow), findsOneWidget);
      await _save(t, shot);
    }
    expect(find.bySemanticsLabel('Start designing'), findsOneWidget);
    await _next(t);
    expect(find.byType(IntroPage), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('chapter 1: loose things at six depths, then one card',
      (t) async {
    final fake = await _open(t, settle: false);
    await _wait(t, 3.5);
    // Six quiet things, one badge: no wall of alerts.
    expect(find.text('12'), findsOneWidget);
    expect(find.text('Hi, how much for the roof?'), findsOneWidget);
    for (var i = 0; i < 6; i++) {
      expect(find.byKey(Key('intro-thing-$i')), findsOneWidget);
    }
    expect(find.byKey(const Key('intro-tidy')), findsNothing);
    await _save(t, '1-mess');
    if (Platform.environment['SHOTS_OUT'] != null) {
      // The same moment with the phone turned: near and far part.
      await _turn(t, fake, .6, frames: 15);
      await _save(t, '1-mess-tilted');
      for (var i = 0; i < 20; i++) {
        fake.rate(0, -.45);
        await t.pump(const Duration(milliseconds: 20));
      }
    }
    // It tidies up by itself.
    await _wait(t, 1.3);
    await _save(t, '1a-tidying');
    await _wait(t, 2);
    expect(find.text('WITH YUSAL'), findsOneWidget);
    expect(find.byKey(const Key('intro-badge')), findsNothing);
    expect(find.byKey(const Key('intro-tidy')), findsOneWidget);
    final head = t.widget<Semantics>(find
        .ancestor(
            of: find.byKey(const Key('intro-headline')),
            matching: find.byType(Semantics))
        .first);
    expect(head.properties.label, 'Building a house is simple.');
    await _save(t, '1b-tidy');
    await t.pumpAndSettle();
  });

  testWidgets('drawing adds up the walls; the voice adds a room', (t) async {
    await _open(t);
    await _next(t);
    expect(_price(t), '5 644 000 ₸');
    await _next(t);
    // A tap lifts the roof off to show the rooms.
    await t.tapAt(const Offset(200, 500));
    await _wait(t, 1.2);
    await _save(t, '3b-roof-off');
    await t.tapAt(const Offset(200, 500));
    await t.pumpAndSettle();
    await _next(t);
    expect(_price(t), '7 170 000 ₸');
    await _save(t, '4b-voice-done');
  });

  testWidgets('a tap in chapter 2 draws the next wall at once', (t) async {
    await _open(t);
    await t.tap(find.byKey(const Key('intro-next')));
    await _wait(t, 2);
    // Two walls are drawn by themselves; a tap draws the third.
    expect(_price(t), '644 000 ₸');
    await t.tapAt(const Offset(200, 500));
    await _wait(t, .6);
    expect(_price(t), '1 012 000 ₸');
    await _save(t, '2b-drawing');
    await t.pumpAndSettle();
  });

  testWidgets('tilt moves the near layers, never the chrome, then re-centres',
      (t) async {
    final fake = await _open(t);
    final chip = find.byKey(const Key('intro-yusal'));
    final rest = t.getCenter(chip);
    final skip = t.getRect(find.byKey(const Key('intro-skip')));
    final next = t.getRect(find.byKey(const Key('intro-next')));
    final head = t.getCenter(find.byKey(const Key('intro-headline')));
    await _turn(t, fake, .6);
    final tilted = t.getCenter(chip);
    expect(tilted.dx, greaterThan(rest.dx + 8));
    expect(t.getRect(find.byKey(const Key('intro-skip'))), skip);
    expect(t.getRect(find.byKey(const Key('intro-next'))), next);
    final moved = t.getCenter(find.byKey(const Key('intro-headline'))) - head;
    expect(moved.distance, lessThanOrEqualTo(5.5));
    await _save(t, '1c-tilted');
    // Real depth: the card behind the icon goes the other way.
    final card = find.byKey(const Key('intro-tidy'));
    expect(t.getCenter(card).dx, lessThan(195));
    // Held still, it drifts back to centre.
    for (var i = 0; i < 9 * 50; i++) {
      fake.rate(0, 0);
      await t.pump(const Duration(milliseconds: 20));
    }
    expect((t.getCenter(chip) - rest).distance, lessThan(3));
    await t.pumpAndSettle();
  });

  testWidgets('the spirit level follows gravity in chapter 2', (t) async {
    final fake = await _open(t);
    await _next(t);
    final level = find.byKey(const Key('intro-level'));
    final mid = t.getCenter(level);
    for (var i = 0; i < 20; i++) {
      // Right edge down: gravity along +x.
      fake.gravity(2.5, 9.4, 1.0);
      await t.pump(const Duration(milliseconds: 20));
    }
    expect(t.getCenter(level).dx, lessThan(mid.dx - 4));
    await t.pumpAndSettle();
  });

  testWidgets('reduce motion: no sensors, every chapter still reads',
      (t) async {
    final fake = await _open(t, reduced: true);
    expect(fake.listeners, 0);
    for (var i = 0; i < 5; i++) {
      await _next(t);
    }
    expect(find.text('YUSAL'), findsOneWidget);
    expect(find.bySemanticsLabel('Start designing'), findsOneWidget);
  });

  testWidgets('flat like the rest of the app: no blur on any chapter',
      (t) async {
    await _open(t);
    for (var i = 0; i < 6; i++) {
      expect(find.byType(BackdropFilter), findsNothing, reason: 'chapter $i');
      expect(find.byType(ImageFiltered), findsNothing, reason: 'chapter $i');
      expect(find.byType(ShaderMask), findsNothing, reason: 'chapter $i');
      if (i < 5) await _next(t);
    }
  });

  testWidgets('takes the night theme like every other page', (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
        theme: buildPlatformTheme(YTokens.night),
        builder: (context, child) => RepaintBoundary(key: _shot, child: child),
        home: IntroPage(tilt: FakeTiltSource())));
    await t.pumpAndSettle();
    final scaffold = t.widget<Scaffold>(find.byType(Scaffold));
    expect(scaffold.backgroundColor, YTokens.night.bg);
    await _save(t, 'night-1');
    for (var i = 0; i < 2; i++) {
      await _next(t);
    }
    await _save(t, 'night-3');
  });

  for (final lang in AppLang.values) {
    testWidgets('fits a small phone at large text, $lang', (t) async {
      appLang = lang;
      t.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      await _open(t, size: const Size(320, 568));
      for (var i = 0; i < 5; i++) {
        await _next(t);
      }
      expect(t.takeException(), isNull);
    });
  }
}

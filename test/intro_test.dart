import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/constant/theme.dart';
import 'package:yusal/features/me/pages/intro.dart';
import 'package:yusal/features/me/pages/intro/copy.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/shared/ui/scope.dart';
import 'package:yusal/service/firebase_setup.dart';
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
    // The route's own transition, then the opening's first frame.
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
  }
  return fake;
}

/// Which of the opening's three views is filled: 0 the plan, 1 3D,
/// 2 cost, -1 none.
int _view(WidgetTester t) {
  for (var k = 0; k < 3; k++) {
    final node = t.getSemantics(find.byKey(Key('intro-view-$k')));
    if (node.getSemanticsData().flagsCollection.isSelected ==
        ui.Tristate.isTrue) {
      return k;
    }
  }
  return -1;
}

/// The page as pixels, at a quarter of its size.
Future<List<int>> _pixels(WidgetTester t) async {
  late List<int> out;
  await t.runAsync(() async {
    final boundary =
        _shot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: .25);
    final data = await image.toByteData();
    out = data!.buffer.asUint8List();
  });
  return out;
}

/// Over [seconds] at 60 frames a second, the largest share of the page
/// that changed sharply from one frame to the next. An animation or a
/// fade moves each pixel a little per frame; a cut from one view to
/// another changes about 8% of the page at once.
Future<double> _largestStep(WidgetTester t, double seconds) async {
  var last = await _pixels(t);
  var most = 0.0;
  for (var i = 0; i < seconds * 60; i++) {
    await t.pump(const Duration(microseconds: 16667));
    final now = await _pixels(t);
    var changed = 0;
    for (var k = 0; k < now.length; k += 4) {
      if ((now[k] - last[k]).abs() > 64 ||
          (now[k + 1] - last[k + 1]).abs() > 64 ||
          (now[k + 2] - last[k + 2]).abs() > 64) {
        changed++;
      }
    }
    most = math.max(most, changed / (now.length / 4));
    last = now;
  }
  return most;
}

/// Every Analytics event the intro logs while [body] runs.
/// Each as its name and parameters, `intro_page page=1`.
Future<List<String>> _events(Future<void> Function() body) async {
  final seen = <String>[];
  FirebaseSetup.onEvent = (n, p) {
    if (!n.startsWith('intro_')) return;
    seen.add([n, for (final e in p.entries) '${e.key}=${e.value}'].join(' '));
  };
  try {
    await body();
  } finally {
    FirebaseSetup.onEvent = null;
  }
  return seen;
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
    expect(find.text('ÜISAL'), findsOneWidget);
    await t.tap(find.byKey(const Key('intro-skip')));
    await t.pumpAndSettle();
    expect(find.byType(IntroPage), findsNothing);
  });

  testWidgets('the welcome promises only what the app does', (t) async {
    const promised = [
      '合同', '有经验', 'договор', 'пытные', 'contract', 'xperienced', //
      'елісімшарт', 'әжірибелі', 'елишим', 'ажрыйбалуу', 'shartnoma',
      'ajribali',
    ];
    for (final lang in AppLang.values) {
      appLang = lang;
      for (var i = 0; i < chapterCount; i++) {
        final c = introCopy(i);
        for (final w in promised) {
          expect('${c.before}${c.word}${c.after} ${c.support}',
              isNot(contains(w)),
              reason: '$lang, chapter ${i + 1}');
        }
      }
    }
    appLang = AppLang.en;
    await _open(t);
    for (var i = 0; i < 5; i++) {
      await _next(t);
    }
    // No builder with a rating: nobody is rated in the app.
    expect(find.text('4.9'), findsNothing);
    expect(find.byIcon(YIcons.starFill), findsNothing);
    // The house is sent by a link, and prices come back.
    expect(find.text('Link to your house'), findsOneWidget);
    expect(find.text('3\u00a0260\u00a0000\u00a0₸'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('walks seven chapters; the last button starts designing',
      (t) async {
    final fake = await _open(t);
    expect(fake.listeners, 1);
    await _save(t, '1-house');
    for (final (eyebrow, shot) in [
      ('DESIGN', '2-draw'),
      ('3D', '3-stand-up'),
      ('VOICE', '4-say-it'),
      ('COST', '5-cost'),
      ('BUILDERS AND COMMUNITY', '6-people'),
      ('ÜISAL', '7-together'),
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

  testWidgets('drawing adds up the walls; the voice adds a room', (t) async {
    await _open(t);
    await _next(t);
    expect(_price(t), '11\u00a0940\u00a0000\u00a0₸');
    await _next(t);
    // A tap lifts the roof off to show the rooms.
    await t.tapAt(const Offset(200, 500));
    await _wait(t, 1.2);
    await _save(t, '3b-roof-off');
    await t.tapAt(const Offset(200, 500));
    await t.pumpAndSettle();
    await _next(t);
    expect(_price(t), '15\u00a0150\u00a0000\u00a0₸');
    await _save(t, '4b-voice-done');
  });

  testWidgets('the bill adds up to the estimate; a tap changes the material',
      (t) async {
    final fake = await _open(t);
    for (var i = 0; i < 4; i++) {
      await _next(t);
    }
    String total() => t
        .widget<Semantics>(find
            .descendant(
                of: find.byKey(const Key('intro-total')),
                matching: find.byType(Semantics))
            .first)
        .properties
        .label!;
    // The same figure the house reached by voice.
    expect(total(), '15\u00a0150\u00a0000\u00a0₸');
    expect(find.textContaining('brick'), findsOneWidget);
    // Five parts, each with its price, adding up to the total.
    for (final price in [
      '4\u00a0180\u00a0000\u00a0₸',
      '1\u00a0960\u00a0000\u00a0₸',
      '1\u00a0700\u00a0000\u00a0₸',
      '4\u00a0050\u00a0000\u00a0₸',
      '3\u00a0260\u00a0000\u00a0₸'
    ]) {
      expect(
          find.byWidgetPredicate(
              (w) => w is Semantics && w.properties.label == price),
          findsOneWidget);
    }
    // Leaning toward a part brings its price forward.
    final walls = find.byKey(const Key('intro-part-3'));
    Color edge() =>
        ((t.widget<DecoratedBox>(walls).decoration as BoxDecoration).border!
                as Border)
            .top
            .color;
    final plain = edge();
    await _turn(t, fake, -.7);
    for (var i = 0; i < 12; i++) {
      fake.rate(.5, 0);
      await t.pump(const Duration(milliseconds: 20));
    }
    await _save(t, '5c-cost-tilted');
    expect(edge(), isNot(plain));
    await t.pumpAndSettle();
    await t.tapAt(const Offset(200, 500));
    await _wait(t, .5);
    await _save(t, '5b-cost-rolling');
    await t.pumpAndSettle();
    expect(total(), '14\u00a0430\u00a0000\u00a0₸');
    expect(find.textContaining('gas block'), findsOneWidget);
    await t.tapAt(const Offset(200, 500));
    await t.pumpAndSettle();
    expect(total(), '15\u00a0150\u00a0000\u00a0₸');
  });

  testWidgets('a tap in chapter 2 draws the next wall at once', (t) async {
    await _open(t);
    await t.tap(find.byKey(const Key('intro-next')));
    await _wait(t, 2);
    // Two walls are drawn by themselves; a tap draws the third.
    expect(_price(t), '1\u00a0260\u00a0000\u00a0₸');
    await t.tapAt(const Offset(200, 500));
    await _wait(t, .6);
    expect(_price(t), '1\u00a0980\u00a0000\u00a0₸');
    await _save(t, '2b-drawing');
    await t.pumpAndSettle();
  });

  testWidgets('tilt moves the near layers, never the chrome, then re-centres',
      (t) async {
    final fake = await _open(t);
    final chip = find.byKey(const Key('intro-price'));
    final rest = t.getCenter(chip);
    final skip = t.getRect(find.byKey(const Key('intro-skip')));
    final next = t.getRect(find.byKey(const Key('intro-next')));
    final head = t.getCenter(find.byKey(const Key('intro-headline')));
    await _turn(t, fake, .6);
    final tilted = t.getCenter(chip);
    expect(tilted.dx, greaterThan(rest.dx + 4));
    expect(t.getRect(find.byKey(const Key('intro-skip'))), skip);
    expect(t.getRect(find.byKey(const Key('intro-next'))), next);
    final moved = t.getCenter(find.byKey(const Key('intro-headline'))) - head;
    expect(moved.distance, lessThanOrEqualTo(5.5));
    await _save(t, '1c-tilted');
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
    for (var i = 0; i < 6; i++) {
      await _next(t);
    }
    expect(find.text('ÜISAL'), findsOneWidget);
    expect(find.bySemanticsLabel('Start designing'), findsOneWidget);
  });

  testWidgets('reduce motion: the opening does not play; the house is there',
      (t) async {
    final s = t.ensureSemantics();
    final events = await _events(() async {
      await _open(t, reduced: true, settle: false);
      expect(_view(t), 1);
      expect(_price(t), '11\u00a0940\u00a0000\u00a0₸');
      await _wait(t, 4);
      expect(_view(t), 1);
      // A view fades over to the next.
      await t.tap(find.byKey(const Key('intro-view-2')));
      await _wait(t, .3);
      expect(_view(t), 2);
      expect(find.byKey(const Key('intro-part-0')), findsOneWidget);
      await t.pumpAndSettle();
    });
    expect(events.where((e) => e.startsWith('intro_opening')), isEmpty);
    s.dispose();
  });

  group('the opening', () {
    testWidgets('plays the plan, the house and its price, then rests built',
        (t) async {
      final s = t.ensureSemantics();
      final events = await _events(() async {
        await _open(t, settle: false);
        // Nothing to tap: the walls draw themselves and the price rolls.
        await _wait(t, .6);
        expect(_view(t), 0);
        expect(_price(t), isNot('0\u00a0₸'));
        await _save(t, '1a-plan');
        await _wait(t, .9);
        expect(_view(t), 1);
        await _save(t, '1b-house');
        await _wait(t, 1.0);
        expect(_view(t), 2);
        // Chapter 5's tags, adding up to the price on the one pill.
        expect(find.byKey(const Key('intro-part-0')), findsOneWidget);
        expect(find.byKey(const Key('intro-total')), findsNothing);
        await _save(t, '1c-cost');
        // By 3.5 s all three have been seen; it closes up and rests.
        await _wait(t, 1.5);
        expect(_view(t), 1);
        expect(find.byKey(const Key('intro-part-0')), findsNothing);
        expect(_price(t), '11\u00a0940\u00a0000\u00a0₸');
        await t.pumpAndSettle();
      });
      expect(events, [
        'intro_page page=1',
        'intro_opening by=played',
      ]);
      s.dispose();
    });

    testWidgets('the cost view adds up to the price', (t) async {
      final s = t.ensureSemantics();
      await _open(t);
      await t.tap(find.byKey(const Key('intro-view-2')));
      await t.pumpAndSettle();
      expect(_view(t), 2);
      for (final price in [
        '3\u00a0344\u00a0000\u00a0₸',
        '1\u00a0568\u00a0000\u00a0₸',
        '1\u00a0360\u00a0000\u00a0₸',
        '3\u00a0060\u00a0000\u00a0₸',
        '2\u00a0608\u00a0000\u00a0₸'
      ]) {
        expect(
            find.byWidgetPredicate(
                (w) => w is Semantics && w.properties.label == price),
            findsOneWidget);
      }
      expect(_price(t), '11\u00a0940\u00a0000\u00a0₸');
      s.dispose();
    });

    for (final at in [.5, 1.0, 1.6, 2.4, 3.0]) {
      testWidgets('a view taken at ${at}s goes there without a jump',
          (t) async {
        final s = t.ensureSemantics();
        final events = await _events(() async {
          await _open(t, settle: false);
          await _wait(t, at);
          final to = at < 2 ? 2 : 0;
          await t.tap(find.byKey(Key('intro-view-$to')));
          expect(await _largestStep(t, .8), lessThan(.04));
          expect(_view(t), to);
          // It stays there: the opening does not come back.
          await _wait(t, 4);
          expect(_view(t), to);
          await t.pumpAndSettle();
        });
        expect(events.sublist(1), [
          'intro_opening by=tap',
          'intro_view view=${at < 2 ? 'cost' : 'plan'}',
        ]);
        s.dispose();
      });
    }

    testWidgets('the opening by itself never jumps either', (t) async {
      await _open(t, settle: false);
      expect(await _largestStep(t, 4.4), lessThan(.04));
      await t.pumpAndSettle();
    });

    testWidgets('a tap on the stage goes to the next view', (t) async {
      final s = t.ensureSemantics();
      await _open(t);
      expect(_view(t), 1);
      await t.tapAt(const Offset(200, 500));
      await t.pumpAndSettle();
      expect(_view(t), 2);
      await t.tapAt(const Offset(200, 500));
      await t.pumpAndSettle();
      expect(_view(t), 0);
      s.dispose();
    });

    testWidgets('a tilt takes over: the house stands and turns', (t) async {
      final s = t.ensureSemantics();
      final events = await _events(() async {
        final fake = await _open(t, settle: false);
        await _wait(t, .5);
        await _turn(t, fake, .8);
        await _wait(t, 1);
        expect(_view(t), 1);
        await _wait(t, 4);
        expect(_view(t), 1);
        await t.pumpAndSettle();
      });
      expect(events.sublist(1), [
        'intro_opening by=tilt',
      ]);
      s.dispose();
    });

    testWidgets('pulled toward chapter 2 the house comes apart with the finger',
        (t) async {
      final s = t.ensureSemantics();
      await _open(t);
      final g = await t.startGesture(const Offset(300, 600));
      await g.moveBy(const Offset(-20, 0));
      await t.pump();
      for (final k in [25, 50, 75]) {
        await g.moveBy(const Offset(-97.5, 0));
        await t.pump();
        await _save(t, '1-pull-$k');
      }
      // Let go short of the page: it springs back to the built house.
      await g.moveBy(const Offset(292.5, 0));
      await g.up();
      await t.pumpAndSettle();
      expect(find.text('ÜISAL'), findsOneWidget);
      expect(_view(t), 1);
      expect(_price(t), '11\u00a0940\u00a0000\u00a0₸');
      // The price stays where it is all the way into chapter 2.
      final pill = t.getCenter(find.byKey(const Key('intro-price')));
      await t.tap(find.byKey(const Key('intro-next')));
      await t.pump();
      for (var i = 0; i < 11; i++) {
        await t.pump(const Duration(milliseconds: 50));
        final now = t.getCenter(find.byKey(const Key('intro-price')));
        expect((now.dy - pill.dy).abs(), lessThan(.5));
      }
      await t.pump(const Duration(milliseconds: 1));
      // Chapter 2 starts as it always has: a blank sheet, nothing to pay.
      expect(find.text('DESIGN'), findsOneWidget);
      expect(_price(t), '0\u00a0₸');
      await t.pumpAndSettle();
      s.dispose();
    });

    testWidgets('back from chapter 2 the house builds again and stays built',
        (t) async {
      final s = t.ensureSemantics();
      final events = await _events(() async {
        await _open(t);
        await t.tap(find.byKey(const Key('intro-view-0')));
        await t.pumpAndSettle();
        await _next(t);
        await t.fling(find.byKey(const Key('intro-chapters')),
            const Offset(300, 0), 1000);
        await t.pumpAndSettle();
        expect(find.text('ÜISAL'), findsOneWidget);
        expect(_view(t), 1);
        expect(find.byKey(const Key('intro-part-0')), findsNothing);
      });
      expect(events, [
        'intro_page page=1',
        'intro_opening by=played',
        'intro_view view=plan',
        'intro_page page=2',
      ]);
      s.dispose();
    });

    testWidgets('logs each page once and where Skip was pressed', (t) async {
      final events = await _events(() async {
        await _open(t);
        await _next(t);
        await _next(t);
        await t.tap(find.byKey(const Key('intro-skip')));
        await t.pumpAndSettle();
      });
      expect(events, [
        'intro_page page=1',
        'intro_opening by=played',
        'intro_page page=2',
        'intro_page page=3',
        'intro_skip page=3',
      ]);
    });
  });

  testWidgets('flat like the rest of the app: no blur on any chapter',
      (t) async {
    await _open(t);
    for (var i = 0; i < 7; i++) {
      expect(find.byType(BackdropFilter), findsNothing, reason: 'chapter $i');
      expect(find.byType(ImageFiltered), findsNothing, reason: 'chapter $i');
      expect(find.byType(ShaderMask), findsNothing, reason: 'chapter $i');
      if (i < 6) await _next(t);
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
      for (var i = 0; i < 6; i++) {
        await _next(t);
      }
      expect(t.takeException(), isNull);
    });
  }
}

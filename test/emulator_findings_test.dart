import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/editor_parts.dart';
import 'package:yusal/features/editor/engine/core/commands/house_templates.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/editor/util/undo_note.dart';
import 'package:yusal/features/editor/widgets/editor_kit.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/storage/project_store.dart';

import 'storage_test.dart' show MemoryFiles;
import 'ui_shots/editor_shots_test.dart' show loadFont, shotKey;

/// Android 14 and later enlarge small text more than large.
class PhoneScaler extends TextScaler {
  const PhoneScaler();
  @override
  double scale(double size) =>
      size <= 12 ? size * 2 : size * math.max(1.2, 2 - (size - 12) * 0.05);
  @override
  double get textScaleFactor => 2;
}

/// What trying the app on an Android emulator on 2026-12-29 found.
void main() {
  final out = Platform.environment['SHOTS_OUT'];
  if (out != null) {
    setUpAll(() => loadFont('Inter', ['assets/fonts/Inter-500.otf']));
  }
  late HouseEditorState editor;
  Future<void> open(WidgetTester t,
      {Size size = const Size(390, 844),
      AppLang lang = AppLang.en,
      TextScaler? scaler,
      HouseDocument? house,
      String tab = 'plan'}) async {
    SharedPreferences.setMockInitialValues({'voice-intro-seen': true});
    appLang = lang;
    addTearDown(() => appLang = AppLang.zh);
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    var n = 0;
    final doc = house ??
        createKazakhTemplate('2026-12-29T00:00:00Z', () => 'id${n++}');
    await t.pumpWidget(ProviderScope(
        child: RepaintBoundary(
            key: shotKey,
            child: MaterialApp(
                theme: buildTheme(Tokens.light),
                builder: (context, child) => scaler == null
                    ? child!
                    : MediaQuery(
                        data: MediaQuery.of(context)
                            .copyWith(textScaler: scaler),
                        child: child!),
                home: HouseEditor(
                    entry: ProjectEntry('project', doc),
                    store: ProjectStore(fileSystem: MemoryFiles()),
                    initialTab: tab)))));
    await t.pumpAndSettle();
    editor = t.state<HouseEditorState>(find.byType(HouseEditor));
  }

  Future<void> end(WidgetTester t) async {
    await t.pumpWidget(const SizedBox.shrink());
    await t.pumpAndSettle();
  }

  testWidgets('sideways, what the colours mean never covers the total',
      (t) async {
    await open(t, size: const Size(844, 390), tab: 'ext');
    editor.update(() => editor
      ..costView = true
      ..costHeatOn = true);
    await t.pumpAndSettle();
    final hud = find.byKey(const ValueKey('cost-hud'));
    final legend = find.byKey(const Key('heat-legend'));
    void apart() =>
        expect(t.getRect(hud).overlaps(t.getRect(legend)), isFalse);
    apart();
    for (final lens in ['Parts', 'Build', 'Plans']) {
      expect(t.getRect(find.text(lens)).overlaps(t.getRect(legend)), isFalse,
          reason: lens);
    }
    // Turned upright with the same view open.
    t.view.physicalSize = const Size(390, 844);
    await t.pumpAndSettle();
    apart();
    await end(t);
  });

  testWidgets('a strip opened on a far tab shows that tab', (t) async {
    await t.pumpWidget(MaterialApp(
        theme: buildTheme(Tokens.light),
        home: Scaffold(
            body: SizedBox(
                width: 300,
                child: TabStrip(tabs: [
                  for (var i = 0; i < 12; i++) ('$i', 'A tab number $i')
                ], current: '9', onSelect: (_) {})))));
    await t.pumpAndSettle();
    final r = t.getRect(find.text('A tab number 9'));
    expect(r.left, greaterThanOrEqualTo(0));
    expect(r.right, lessThanOrEqualTo(300));
  });

  testWidgets("the name and the floor fit the bar with a phone's large text",
      (t) async {
    await open(t, lang: AppLang.ru, scaler: const PhoneScaler());
    expect(t.takeException(), isNull);
    await end(t);
  });

  testWidgets('a choice is written smaller, never broken inside a word',
      (t) async {
    await t.pumpWidget(MaterialApp(
        theme: buildTheme(Tokens.light),
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const PhoneScaler()),
            child: child!),
        home: Scaffold(
            body: SizedBox(
                width: 320,
                child: Seg<int>(
                    fill: true,
                    value: 0,
                    items: const [
                      (0, 'Коробка'),
                      (1, 'Без отделки'),
                      (2, 'С отделкой')
                    ],
                    onChanged: (_) {})))));
    for (final word in ['Коробка', 'Без отделки', 'С отделкой']) {
      final text = t.renderObject<RenderParagraph>(find.text(word));
      expect(text.getMinIntrinsicWidth(double.infinity),
          lessThanOrEqualTo(text.constraints.maxWidth),
          reason: word);
    }
  });

  testWidgets("a screen reader hears the saved state in the app's language",
      (t) async {
    final handle = t.ensureSemantics();
    for (final (lang, word) in [
      (AppLang.en, 'Saved'),
      (AppLang.ru, 'Сохранено')
    ]) {
      await open(t, lang: lang);
      expect(find.bySemanticsLabel(word), findsWidgets);
      expect(find.bySemanticsLabel(RegExp('已保存')), findsNothing);
      await end(t);
    }
    handle.dispose();
  });

  testWidgets('a share of the money is one figure on every page', (t) async {
    await open(t, lang: AppLang.zh, tab: 'cost');
    final split = editor.costParts();
    final finish = split.of('finish')!;
    final share = (finish.budget / split.estimate.total * 100).round();
    editor.update(() => editor.costOpen = 'heat');
    await t.pumpAndSettle();
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('heat-finish')),
            matching: find.textContaining('· $share%')),
        findsOneWidget);
    await end(t);
  });

  test('undoing a room fitted out speaks of the furniture, not of a room', () {
    var n = 0;
    final ctx = CommandContext(newId: () => 'u${n++}', now: () => 't');
    final was = createKazakhTemplate('t', ctx.newId);
    final rooms = [
      for (final r in was.floors.first.rooms)
        if (r.type == RoomType.bedroom) r.id
    ];
    final r = executeCommand(
        extractDesignState(was),
        DesignCommand('CopyRoom', {
          'roomId': rooms[0],
          'toRoomId': rooms[1],
          'replace': true,
          'mirror': 'horizontal'
        }),
        ctx);
    expect(r, isA<Applied>(), reason: r is Rejected ? r.message : '');
    final now = composeDocument(was.meta, (r as Applied).newState);
    expect(stepNote(now, was, kind: 'CopyRoom')!.text, contains('家具'));
  });

  testWidgets('a room with nothing in it to copy says so', (t) async {
    var n = 0;
    final house = createTemplate('two', 't', () => 'e${n++}');
    await open(t, house: house, lang: AppLang.zh);
    editor.selectFloor(1);
    final [a, b, ...] = [
      for (final r in house.floors[1].rooms)
        if (r.type == RoomType.bedroom) r
    ];
    final done = editor.copyRoomTo(a);
    await t.pumpAndSettle();
    await t.tap(find.byKey(ValueKey('copy-to-${b.id}')));
    await t.pumpAndSettle();
    await done;
    expect(find.text('这间房里没有东西可以照搬'), findsOneWidget);
    await end(t);
  });

  test('vertices are flushed with their length: without it OpenGL ES draws none',
      () {
    final code = File(
            'lib/features/editor/engine/render3d/scene_gpu_impeller.dart')
        .readAsStringSync();
    final calls = RegExp(r'\.flush\(([^)]*)').allMatches(code);
    expect(calls, isNotEmpty);
    for (final c in calls) {
      expect(c.group(1), contains('lengthInBytes:'));
    }
  });

  testWidgets('upstairs, for a look', (t) async {
    var n = 0;
    await open(t,
        house: createTemplate('two', '2026-12-29T00:00:00Z', () => 'id${n++}'));
    editor.selectFloor(1);
    await t.pumpAndSettle();
    await t.runAsync(() async {
      final image = await t
          .renderObject<RenderRepaintBoundary>(find.byKey(shotKey))
          .toImage(pixelRatio: 2);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$out/upstairs.png')
        ..createSync(recursive: true)
        ..writeAsBytesSync(png!.buffer.asUint8List());
    });
    await end(t);
  }, skip: out == null);
}

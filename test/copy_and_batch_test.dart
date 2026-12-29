import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/editor_parts.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/core/geometry/furniture_rules.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/storage/project_store.dart';

import 'storage_test.dart' show MemoryFiles;
import 'ui_shots/editor_shots_test.dart' show loadFont, shotKey;

/// Fitting out a room as another and sizing several openings, from the
/// cards of the plan. With SHOTS_OUT set each step is drawn for a look.
void main() {
  final out = Platform.environment['SHOTS_OUT'];
  final lang =
      AppLang.values.byName(Platform.environment['SHOTS_LANG'] ?? 'zh');
  final width = double.parse(Platform.environment['SHOTS_WIDTH'] ?? '390');
  final text = double.parse(Platform.environment['SHOTS_TEXT'] ?? '1');
  final dark = Platform.environment['SHOTS_DARK'] != null;

  if (out != null) {
    setUpAll(() async {
      await loadFont('Inter', [
        for (final w in [400, 500, 600, 700, 800]) 'assets/fonts/Inter-$w.otf'
      ]);
      await loadFont('YusalIcons', ['assets/fonts/YusalIcons.ttf']);
      const cjk = '/usr/share/fonts/truetype/wqy/wqy-zenhei.ttc';
      if (File(cjk).existsSync()) await loadFont('Noto Sans SC', [cjk]);
    });
  }

  late HouseEditorState editor;
  Future<void> open(WidgetTester t,
      {Size? size}) async {
    SharedPreferences.setMockInitialValues({'voice-intro-seen': true});
    appLang = lang;
    addTearDown(() => appLang = AppLang.zh);
    t.view.physicalSize = size ?? Size(width, 844);
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(t.view.reset);
    var n = 0;
    final doc = createKazakhTemplate('2026-11-17T00:00:00Z', () => 'id${n++}');
    await t.pumpWidget(ProviderScope(
        child: RepaintBoundary(
            key: shotKey,
            child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: buildTheme(dark ? Tokens.night : Tokens.light),
                home: HouseEditor(
                    entry: ProjectEntry('project', doc),
                    store: ProjectStore(fileSystem: MemoryFiles()))))));
    await t.pumpAndSettle();
    editor = t.state<HouseEditorState>(find.byType(HouseEditor));
  }

  Future<void> snap(WidgetTester t, String name) async {
    await t.pumpAndSettle();
    final wrong = t.takeException();
    if (wrong is FlutterError) debugPrint(wrong.toStringDeep());
    expect(wrong, isNull);
    if (out == null) return;
    Directory(out).createSync(recursive: true);
    final boundary = t.renderObject<RenderRepaintBoundary>(find.byKey(shotKey));
    await t.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 2);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$out/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
    });
  }

  Finder at(String k) => find.byKey(Key(k));
  Future<void> tap(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  Future<void> end(WidgetTester t) async {
    await t.pumpWidget(const SizedBox.shrink());
    await t.pumpAndSettle();
  }

  testWidgets('a bedroom fitted out as another, and taken back in one step',
      (t) async {
    await open(t, size: Size(width < 900 ? 1280 : width, 900));
    final rooms = [
      for (final r in editor.floor.rooms)
        if (r.type == RoomType.bedroom) r
    ];
    final [from, to, ...] = rooms;
    editor.action('FurnishRooms', {
      'floorId': editor.floor.id,
      'roomIds': [from.id],
      'variant': 0,
      'replace': true
    });
    final start = editor.history.present;
    // ignore: invalid_use_of_protected_member
    editor.setState(() => editor.selectedRoomId = from.id);
    await t.pumpAndSettle();
    await snap(t, 'room-card');
    await tap(t, at('room-copy'));
    await snap(t, 'room-copy');
    await tap(t, find.byKey(ValueKey('copy-to-${to.id}')));
    // The other bedroom has a bed already: asked before it goes.
    await tap(t, find.text(tr3('换掉', 'Ауыстыру', 'Заменить', 'Replace')));
    final after = editor.history.present;
    int pieces(String id) =>
        furnitureInRoom(after, editor.floor.id, id).length;
    expect(pieces(to.id), pieces(from.id));
    expect(editor.selectedRoomId, to.id);
    await snap(t, 'room-copied');
    editor.undo();
    await t.pumpAndSettle();
    expect(furnitureInRoom(editor.history.present, editor.floor.id, to.id),
        furnitureInRoom(start, editor.floor.id, to.id));
    await end(t);
  });

  testWidgets('all the windows made one size at once, and back', (t) async {
    await open(t, size: Size(width < 900 ? 1280 : width, 900));
    final windows = [
      for (final o in editor.floor.openings)
        if (o is WindowOpening) o
    ];
    editor.selectOpening(windows.first);
    await t.pumpAndSettle();
    await tap(t, at('opening-pick-several'));
    expect(editor.pickedOpenings, {windows.first.id});
    await tap(t, at('picked-all'));
    expect(editor.pickedOpenings, {for (final o in windows) o.id});
    await snap(t, 'openings-picked');
    editor.action('ResizeOpenings', {
      'openingIds': [...editor.pickedOpenings],
      'height': 1300,
    });
    await t.pumpAndSettle();
    expect(find.text('1300'), findsWidgets);
    expect(
        {for (final o in editor.floor.openings) if (o is WindowOpening) o.height},
        {1300});
    editor.undo();
    await t.pumpAndSettle();
    expect([
      for (final o in editor.floor.openings)
        if (o is WindowOpening) o.height
    ], [
      for (final o in windows) o.height
    ]);
    // Undoing lets go of what was picked, as it does everywhere.
    expect(editor.pickedOpenings, isEmpty);
    await end(t);
  });
}

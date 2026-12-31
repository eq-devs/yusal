import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/storage/project_store.dart';

import 'storage_test.dart' show MemoryFiles;

/// The names under the tools of the plan, in the app's own font: in the
/// font of the other tests every letter is a wide square.
void main() {
  setUpAll(() async {
    final font = FontLoader('Inter');
    for (final f in ['InterVariable.ttf', 'Inter-600.otf']) {
      final file = File('assets/fonts/$f');
      if (file.existsSync()) {
        font.addFont(
            Future.value(ByteData.sublistView(file.readAsBytesSync())));
      }
    }
    await font.load();
  });

  for (final lang in AppLang.values) {
    testWidgets('the names of the tools are 11 pt or more: ${lang.name}',
        (t) async {
      appLang = lang;
      addTearDown(() => appLang = AppLang.zh);
      t.view.physicalSize = const Size(360, 640);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      var n = 0;
      final doc =
          createKazakhTemplate('2026-12-31T00:00:00Z', () => 'k${n++}');
      final store = ProjectStore(fileSystem: MemoryFiles());
      final id = await store.createProject(doc);
      await t.pumpWidget(ProviderScope(
          child: MaterialApp(
              theme: buildTheme(Tokens.light),
              home: HouseEditor(entry: ProjectEntry(id, doc), store: store))));
      await t.pumpAndSettle();
      for (final key in [
        'plan-add-room',
        'quick-wall',
        'quick-opening',
        'quick-furniture',
        'quick-layers'
      ]) {
        final text = find.descendant(
            of: find.byKey(ValueKey(key)), matching: find.byType(Text));
        final box = t.renderObject<RenderBox>(text);
        final shrunk = (box.localToGlobal(Offset(box.size.width, 0)).dx -
                box.localToGlobal(Offset.zero).dx) /
            box.size.width;
        expect(12 * shrunk, greaterThanOrEqualTo(11), reason: key);
      }
      // The plan ends where the tools begin.
      final editor = t.state<HouseEditorState>(find.byType(HouseEditor));
      expect(
          t.getRect(find.byKey(editor.canvasKey)).bottom,
          lessThanOrEqualTo(
              t.getRect(find.byKey(const ValueKey('quick-opening'))).top - 8));
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox.shrink());
    });
  }
}

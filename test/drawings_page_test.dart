import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/commands/house_templates.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/editor/widgets/drawings_page.dart';
import 'package:yusal/service/storage/project_store.dart';

import 'storage_test.dart' show MemoryFiles;

/// On a phone the drawings are looked at sheet by sheet before the PDF
/// is made.
void main() {
  testWidgets('the drawings open as sheets to look through', (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    var n = 0;
    final doc =
        createTemplate('three', '2026-11-15T00:00:00Z', () => 'id${n++}');
    await t.pumpWidget(ProviderScope(
        child: MaterialApp(
            home: HouseEditor(
                entry: ProjectEntry('project', doc),
                store: ProjectStore(fileSystem: MemoryFiles())))));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('editor-send')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('more-pdf')));
    await t.pumpAndSettle();
    expect(find.byType(DrawingsPage), findsOneWidget);
    final page = t.widget<DrawingsPage>(find.byType(DrawingsPage));
    expect(page.sheets(false).length, greaterThan(2));
    expect(find.byKey(const Key('drawings-export')), findsOneWidget);
    // The first sheet is shown; a tap on another's thumbnail shows that.
    String shown() =>
        t.widget<Text>(find.byKey(const Key('drawings-shown'))).data!;
    expect(shown(), contains(page.sheets(false)[0].title));
    await t.tap(find.byKey(const Key('sheet-1')));
    await t.pumpAndSettle();
    expect(shown(), contains(page.sheets(false)[1].title));
    expect(shown(), contains('2 / ${page.sheets(false).length}'));
    expect(t.takeException(), isNull);
    await t.pumpWidget(const ProviderScope(child: SizedBox.shrink()));
    await t.pumpAndSettle();
  });
}

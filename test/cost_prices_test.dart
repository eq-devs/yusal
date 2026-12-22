import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/commands/house_templates.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/service/storage/project_store.dart';

import 'storage_test.dart' show MemoryFiles;

/// A phone's cost page lists each price beside the one it would be
/// without mine; a tap sets mine.
void main() {
  testWidgets('my price stands beside the reference price', (t) async {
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
                store: ProjectStore(fileSystem: MemoryFiles()),
                initialTab: 'cost'))));
    await t.pumpAndSettle();
    final prices = find.byKey(const ValueKey('cost-section-prices'));
    await t.ensureVisible(prices);
    await t.tap(prices);
    await t.pumpAndSettle();
    final row = find.byKey(const ValueKey('price-concrete'));
    await t.scrollUntilVisible(row, 200,
        scrollable: find
            .ancestor(
                of: find.byKey(const Key('cost-overview')),
                matching: find.byType(Scrollable))
            .first);
    final mine = find.byKey(const ValueKey('price-mine-concrete'));
    final reference = find.byKey(const ValueKey('price-ref-concrete'));
    // Nothing of mine yet: the reference alone.
    expect(t.widget<Text>(mine).data, '');
    final before = t.widget<Text>(reference).data!;
    expect(before, matches(r'\d'));
    await t.ensureVisible(row);
    await t.pumpAndSettle();
    await t.tap(row);
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).last, '12345');
    await t.tap(find.text('确定'));
    await t.pumpAndSettle();
    expect(t.widget<Text>(mine).data, '12 345');
    // The reference stays what it was.
    expect(t.widget<Text>(reference).data, before);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const ProviderScope(child: SizedBox.shrink()));
    await t.pumpAndSettle();
  });

  testWidgets('each view of the cost takes the place of the one before',
      (t) async {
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
                store: ProjectStore(fileSystem: MemoryFiles()),
                initialTab: 'cost'))));
    await t.pumpAndSettle();
    final part = find.byKey(const ValueKey('cost-part-roof'));
    final switcher = find.byKey(const Key('cost-sections'));
    // It opens on where the money goes, part by part.
    expect(part, findsOneWidget);
    await t.ensureVisible(switcher);
    await t.tap(find.byKey(const ValueKey('cost-section-materials')));
    await t.pumpAndSettle();
    // The materials stand right under the switch, not after the parts.
    expect(part, findsNothing);
    await t.tap(find.byKey(const ValueKey('cost-section-prices')));
    await t.pumpAndSettle();
    expect(part, findsNothing);
    expect(find.byKey(const Key('cost-prices')), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('cost-section-parts')));
    await t.pumpAndSettle();
    expect(part, findsOneWidget);
    expect(find.byKey(const Key('cost-prices')), findsNothing);
    await t.pumpWidget(const SizedBox.shrink());
    await t.pumpAndSettle();
  });
}

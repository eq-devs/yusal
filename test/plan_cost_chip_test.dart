import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/commands/house_templates.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/service/storage/project_store.dart';

import 'storage_test.dart' show MemoryFiles;

void main() {
  for (final size in [const Size(390, 844), const Size(1280, 800)]) {
    testWidgets('the plan shows what the house would cost at $size', (t) async {
      t.view.physicalSize = size;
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
      // On a phone the cost is the view switch's third segment.
      final phone = size.width < 600;
      final chip = find.byKey(
          phone ? const ValueKey<String>('quick-cost') : const Key('plan-cost'));
      expect(chip, findsOneWidget);
      expect(
          t
              .widget<Text>(
                  find.descendant(of: chip, matching: find.byType(Text)))
              .data,
          matches(r'^≈\s\d[\d\s]*(\s万)?\s\S+$'));
      expect(t.takeException(), isNull);
      // It leads to the budget page.
      await t.tap(chip);
      await t.pumpAndSettle();
      expect(chip, findsNothing);
      if (phone) {
        // The price has the whole screen, with a way back to the plan.
        expect(find.byKey(const Key('cost-total')), findsOneWidget);
        await t.tap(find.byKey(const Key('price-back')));
        await t.pumpAndSettle();
        expect(chip, findsOneWidget);
      }
      expect(t.takeException(), isNull);
      await t.pumpWidget(const ProviderScope(child: SizedBox.shrink()));
      await t.pumpAndSettle();
    });
  }
}

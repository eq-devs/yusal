import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/commands/house_templates.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/voice/state/screen.dart';
import 'package:yusal/service/storage/project_store.dart';

import '../storage_test.dart' show MemoryFiles;

void main() {
  for (final changed in [false, true]) {
    testWidgets(
        'a design put back from the second floor shows the first, '
        '${changed ? 'after a change' : 'unchanged'}', (t) async {
      var n = 0;
      final doc =
          createTemplate('two', '2026-12-31T00:00:00Z', () => 'id${n++}');
      await t.pumpWidget(ProviderScope(
          child: MaterialApp(
              home: HouseEditor(
                  entry: ProjectEntry('p', doc),
                  store: ProjectStore(fileSystem: MemoryFiles())))));
      await t.pumpAndSettle();
      final host = VoiceScreens.current! as DesignHost;
      expect(host.showFloor(doc.floors[1].id), isTrue);
      await t.pump(const Duration(milliseconds: 400));
      if (changed) {
        expect(
            host.runDesign('SetFloorHeight',
                {'floorId': doc.floors[1].id, 'value': 2700}),
            isA<Applied>());
        await t.pump(const Duration(milliseconds: 400));
      }

      host.replaceDesign(doc);
      await t.pump(const Duration(milliseconds: 400));

      expect(t.takeException(), isNull);
      expect(host.currentFloorId, doc.floors[0].id);
      await t.pumpWidget(const SizedBox.shrink());
      await t.pumpAndSettle();
    });
  }
}

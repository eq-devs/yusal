import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/voice/state/screen.dart';
import 'package:yusal/service/storage/project_store.dart';
import '../storage_test.dart' show MemoryFiles;
import 'exam.dart';
void main() {
  for (final k in ['kz', 'two', 'five', 'three', 'blank']) {
    testWidgets(k, (t) async {
      await t.pumpWidget(ProviderScope(child: MaterialApp(home: HouseEditor(entry: ProjectEntry('p', examHouse(k)), store: ProjectStore(fileSystem: MemoryFiles())))));
      await t.pumpAndSettle();
      debugPrint('== $k\n${VoiceScreens.current!.scene}');
    });
  }
}

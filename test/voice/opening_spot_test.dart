import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/voice/actions/actions.dart';
import 'package:yusal/features/voice/model/action.dart';
import 'package:yusal/features/voice/state/executor.dart';
import 'package:yusal/features/voice/state/screen.dart';
import 'package:yusal/service/storage/project_store.dart';

import '../storage_test.dart' show MemoryFiles;
import '../support/mock/backend.dart';
import '../support/mock/mock_backend.dart';

/// T34: a door or window asked for on a wall whose middle is taken goes in
/// the nearest free place on that wall, and the answer says where.
void main() {
  final executor = ActionExecutor(appActions, confirm: (_, __) async => true);
  final repos = MockBackend(latency: Duration.zero, seed: false);

  Future<ActionResult> say(String id, Map<String, Object?> args) =>
      executor.run(
          id, args, VoiceScreens.context(voiceRepos(repos), loggedIn: true),
          source: Source.voice);

  Future<DesignHost> open(WidgetTester t) async {
    t.view.physicalSize = const Size(844, 390);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    var n = 0;
    final doc = createKazakhTemplate('2026-12-25T00:00:00Z', () => 'kz${n++}');
    await t.pumpWidget(ProviderScope(
        child: MaterialApp(
            home: HouseEditor(
                entry: ProjectEntry('project', doc),
                store: ProjectStore(fileSystem: MemoryFiles())))));
    await t.pumpAndSettle();
    return VoiceScreens.current! as DesignHost;
  }

  String room(String type) => VoiceScreens.current!.entities
      .firstWhere((e) => e.kind == 'room' && e.type == type)
      .alias;

  int openings(DesignHost host) =>
      host.document.floors.fold<int>(0, (n, f) => n + f.openings.length);

  testWidgets('a door goes beside what holds the middle of the wall',
      (t) async {
    final host = await open(t);
    for (final (type, side) in [('bathroom', 'south'), ('kitchen', 'east')]) {
      final before = openings(host);
      final result = await say('design.add_opening',
          {'room': room(type), 'side': side, 'kind': 'door'});
      expect(result.ok, isTrue,
          reason: '$type $side: ${result.code} ${result.say}');
      expect(openings(host), before + 1);
      expect(result.changed, hasLength(1));
      // Where it went, for the reply.
      expect(result.say['shifted_mm'], isA<int>(), reason: '$type $side');
      expect(result.say['toward'], isA<String>(), reason: '$type $side');
    }
  });

  testWidgets('a free middle is used as it was, and a full wall refuses',
      (t) async {
    final host = await open(t);
    final first = await say('design.add_opening',
        {'room': room('bedroom'), 'side': 'north', 'kind': 'window'});
    expect(first.ok, isTrue, reason: '${first.code} ${first.say}');
    expect(first.say.containsKey('shifted_mm'), isFalse);
    // Fill the wall until nothing fits.
    ActionResult last = first;
    for (var i = 0; i < 30 && last.ok; i++) {
      last = await say('design.add_opening',
          {'room': room('bedroom'), 'side': 'north', 'kind': 'window'});
    }
    expect(last.ok, isFalse);
    expect(last.code, 'OVERLAP');
    expect(openings(host), greaterThan(1));
  });
}

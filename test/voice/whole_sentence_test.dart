import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/voice/actions/actions.dart';
import 'package:yusal/features/voice/model/action.dart';
import 'package:yusal/features/voice/repository/voice_repository.dart';
import 'package:yusal/features/voice/state/executor.dart';
import 'package:yusal/features/voice/state/screen.dart';
import 'package:yusal/features/voice/state/session.dart';
import 'package:yusal/service/storage/project_store.dart';

import '../storage_test.dart' show MemoryFiles;
import '../support/mock/backend.dart';
import '../support/mock/mock_backend.dart';
import 'session_test.dart' show ScriptedBackend, act;

/// The short names the assistant uses (r1, o3, u2) stand for one thing for
/// the whole conversation: they never move to another thing.
void main() {
  final repos = MockBackend(latency: Duration.zero, seed: false);
  late VoiceSession session;
  late ScriptedBackend backend;

  setUp(() {
    backend = ScriptedBackend([]);
    session = VoiceSession(
        backend: backend,
        executor: ActionExecutor(appActions, confirm: (_, __) async => true),
        repos: voiceRepos(repos),
        loggedIn: () => true,
        sessionId: 's1');
    VoiceSession.current = session;
  });
  tearDown(() => VoiceSession.current = null);

  Future<DesignHost> open(WidgetTester t, {String project = 'p'}) async {
    t.view.physicalSize = const Size(844, 390);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    var n = 0;
    final doc =
        createKazakhTemplate('2026-12-31T00:00:00Z', () => '$project${n++}');
    await t.pumpWidget(ProviderScope(
        child: MaterialApp(
            home: HouseEditor(
                key: ValueKey(project),
                entry: ProjectEntry(project, doc),
                store: ProjectStore(fileSystem: MemoryFiles())))));
    await t.pumpAndSettle();
    return VoiceScreens.current! as DesignHost;
  }

  List<Entity> all(String kind) => [
        for (final e in VoiceScreens.current!.entities)
          if (e.kind == kind) e
      ];

  /// One sentence whose batches of calls are [batches].
  Future<void> say(WidgetTester t,
      List<List<(String, Map<String, Object?>)>> batches) async {
    backend.script.addAll([
      for (final (i, b) in batches.indexed) act('t$i', b),
      const VoiceTurn(reply: 'ok'),
    ]);
    await session.say('x', spoken: false);
    await t.pumpAndSettle();
  }

  Room room(DesignHost h, String id) =>
      h.document.floors.expand((f) => f.rooms).firstWhere((r) => r.id == id);

  testWidgets('undo then change: one undo takes back the whole sentence',
      (t) async {
    final h = await open(t);
    final start = extractDesignState(h.document);
    final [a, b, ...] = all('room');
    await say(t, [
      [
        ('design.rename_room', {'room': a.alias, 'name': 'Бірінші'})
      ]
    ]);
    final before = extractDesignState(h.document);
    await say(t, [
      [
        ('editor.undo', {}),
        ('design.rename_room', {'room': b.alias, 'name': 'Екінші'}),
      ],
      [
        ('design.rename_room', {'room': a.alias, 'name': 'Үшінші'}),
      ]
    ]);
    expect((room(h, a.id).name, room(h, b.id).name), ('Үшінші', 'Екінші'));
    h.undoDesign();
    await t.pumpAndSettle();
    expect(extractDesignState(h.document), before);
    h.undoDesign();
    await t.pumpAndSettle();
    expect(extractDesignState(h.document), start);
  });
}

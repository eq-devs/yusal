import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/voice/actions/actions.dart';
import 'package:yusal/features/voice/actions/desk.dart';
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

/// What the assistant knows of the screen beyond the plan, what it hears
/// back of a change, and the tools for materials and builders.
void main() {
  final repos = voiceRepos(MockBackend(latency: Duration.zero, seed: false));
  final executor =
      ActionExecutor(appActions, confirm: (_, __) async => true);

  Future<DesignHost> open(WidgetTester t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    var n = 0;
    await t.pumpWidget(ProviderScope(
        child: MaterialApp(
            home: HouseEditor(
                entry: ProjectEntry('p',
                    createKazakhTemplate('2026-12-31T00:00:00Z', () => 'k${n++}')),
                store: ProjectStore(fileSystem: MemoryFiles())))));
    await t.pumpAndSettle();
    return VoiceScreens.current! as DesignHost;
  }

  Future<ActionResult> run(WidgetTester t, String id,
      [Map<String, Object?> args = const {}]) async {
    final r = await executor.run(
        id, args, VoiceScreens.context(repos, loggedIn: true),
        source: Source.voice);
    await t.pump(const Duration(milliseconds: 400));
    return r;
  }

  Map<String, Object?> focus() => voiceContext()['focus']! as Map<String, Object?>;

  Future<void> close(WidgetTester t) async {
    await t.pumpWidget(const SizedBox.shrink());
    await t.pumpAndSettle();
  }

  testWidgets('a wall in hand is told by what it stands between', (t) async {
    await open(t);
    expect(focus()['selected_wall'], isNull);
    await run(t, 'design.locate_shared_wall', {'a': 'r6', 'b': 'r7'});
    expect(focus()['selected_wall'], {
      'between': ['r6', 'r7'],
      'second_is': 'north',
      'length_mm': 4200,
      'thickness_mm': isPositive,
    });
    await run(t, 'editor.select', {'room': 'r4'});
    expect(focus(), containsPair('selected', 'r4'));
    expect(focus()['selected_wall'], isNull);
    await close(t);
  });

  testWidgets('the open cost part is told', (t) async {
    await open(t);
    await run(t, 'cost.show', {'part': 'roof'});
    expect(focus(), containsPair('page', 'cost'));
    expect(focus()['cost_page'], 'roof');
    await close(t);
  });

  testWidgets('a result says what else the change did', (t) async {
    final host = await open(t);
    final backend = ScriptedBackend([]);
    final session = VoiceSession(
        backend: backend,
        executor: executor,
        repos: repos,
        loggedIn: () => true,
        sessionId: 's');
    VoiceSession.current = session;
    addTearDown(() => VoiceSession.current = null);
    await t.pump();
    final kitchen = host.document.floors.single.rooms[3].id;
    expect(VoiceScreens.current!.entities.firstWhere((e) => e.id == kitchen).alias,
        'r4');
    backend.script.addAll([
      act('t1', [
        const ('design.resize_room',
            {'room': 'r6', 'side': 'north', 'by_mm': 500}),
        const ('design.delete_furniture', {'furniture': 'u34'}),
        const ('editor.select', {'room': 'r4'}),
      ]),
      const VoiceTurn(reply: 'ok'),
    ]);
    await session.say('x', spoken: false);
    final [first, second, third] = backend.reported.single.results;
    expect(first['effects'], contains('r6 area 21.0 → 23.1 m2'));
    expect(first['effects'], contains('r7 area 22.3 → 20.2 m2'));
    expect(second['effects'], ['u34 gone']);
    expect(third.containsKey('effects'), isFalse);
    await close(t);
  });

  testWidgets('a list of names in an engine command stands for its things',
      (t) async {
    final host = await open(t);
    final r = await run(t, 'design.command', {
      'kind': 'DeleteFurnitureGroup',
      'arguments': {
        'furnitureIds': ['u5', 'u6']
      }
    });
    expect(r.ok, isTrue, reason: '${r.code} ${r.say}');
    expect(host.document.extras.furniture, hasLength(34));
    await close(t);
  });

  testWidgets('a material is compared first, then chosen, then undone',
      (t) async {
    final host = await open(t);
    final was = host.document;
    final options = await run(t, 'cost.options', {'part': 'outerWalls'});
    expect(host.document, same(was));
    final other = (options.say['options']! as List)
        .cast<Map<String, Object?>>()
        .firstWhere((o) => o['of'] == 'outerUnit' && o['now'] != true);

    final done = await run(
        t, 'cost.choose', {'of': 'outerUnit', 'material': other['material']});
    expect(done.ok, isTrue, reason: '${done.code} ${done.say}');
    expect(host.document.extras.cost.outerUnit.name, other['material']);
    expect(
        (done.say['total_after']! as int) - (done.say['total_before']! as int),
        closeTo(other['changes_total_by']! as int, 2));

    final none = await run(
        t, 'cost.choose', {'of': 'outerUnit', 'material': 'gold'});
    expect(none.code, noSuchMaterial);
    expect(none.say['materials'], contains(other['material']));
    await run(t, 'editor.undo');
    expect(host.document.extras.cost.outerUnit, was.extras.cost.outerUnit);
    await close(t);
  });

  testWidgets('a command is read about, and the plan is checked', (t) async {
    await open(t);
    final help = await run(t, 'design.command_help', {'kind': 'AddUtility'});
    expect((help.say['parameters']! as Map)['required'], contains('floorId'));
    final problems = await run(t, 'design.problems');
    expect(problems.say['count'], isA<int>());
    await close(t);
  });
}

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/commands/room_commands.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/voice/actions/actions.dart';
import 'package:yusal/features/voice/repository/voice_repository.dart';
import 'package:yusal/features/voice/state/executor.dart';
import 'package:yusal/features/voice/state/screen.dart';
import 'package:yusal/features/voice/state/session.dart';
import 'package:yusal/service/storage/project_store.dart';

import '../storage_test.dart' show MemoryFiles;
import '../support/mock/backend.dart';
import '../support/mock/mock_backend.dart';
import 'session_test.dart' show ScriptedBackend, SlowBackend, act;

/// A call may act on what the user spoke of and nothing else: not on another
/// design or floor opened meanwhile, not after a stop, not on one of several.
void main() {
  final repos = MockBackend(latency: Duration.zero, seed: false);

  HouseDocument house() {
    var n = 0;
    return createHouse(
        name: 'names',
        width: 12000,
        depth: 9000,
        columns: 1,
        rows: 1,
        initialRoom: true,
        timestamp: '2026-12-31T00:00:00Z',
        newId: () => 'id${n++}');
  }

  Future<DesignHost> open(WidgetTester t,
      {String project = 'project', HouseDocument? doc}) async {
    t.view.physicalSize = const Size(844, 390);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(ProviderScope(
        child: MaterialApp(
            home: HouseEditor(
                key: ValueKey(project),
                entry: ProjectEntry(project, doc ?? house()),
                store: ProjectStore(fileSystem: MemoryFiles())))));
    await t.pumpAndSettle();
    return VoiceScreens.current! as DesignHost;
  }

  Future<void> close(WidgetTester t) async {
    await t.pumpWidget(const ProviderScope(child: SizedBox.shrink()));
    await t.pumpAndSettle();
  }

  VoiceSession session(VoiceBackend b, {Confirm? confirm}) => VoiceSession(
      backend: b,
      executor: ActionExecutor(appActions,
          confirm: confirm ?? (_, __) async => true,
          askBeforeChanges: confirm == null ? null : () => true),
      repos: voiceRepos(repos),
      loggedIn: () => true,
      sessionId: 's');

  Future<List<List<Map<String, Object?>>>> talk(WidgetTester t,
      List<List<(String, Map<String, Object?>)>> turns) async {
    final b = ScriptedBackend([
      for (final (i, calls) in turns.indexed) act('t$i', calls),
      const VoiceTurn(reply: 'ok'),
    ]);
    await session(b).say('x', spoken: false);
    await t.pump();
    return [for (final r in b.reported) r.results];
  }

  Map<String, String> names(String kind) => {
        for (final e in VoiceScreens.current!.entities)
          if (e.kind == kind) e.alias: e.id
      };

  testWidgets('yes after cancel does not run the cancelled action',
      (t) async {
    final host = await open(t);
    final before = host.document;
    final ask = Completer<bool>();
    final b = SlowBackend();
    final s = session(b, confirm: (_, __) => ask.future);
    final done = s.say('one', spoken: false);
    b.pending[0].complete(act('t', [
      ('design.set_size', {'width_mm': 15000}),
    ]));
    await t.pump();
    s.cancel();
    ask.complete(true);
    await done;
    await t.pump();
    expect(host.document.footprint.width, before.footprint.width);
    await close(t);
  });

  testWidgets('a cancelled batch stays stopped when a new sentence starts',
      (t) async {
    final host = await open(t);
    final ask = Completer<bool>();
    var asked = 0;
    final b = SlowBackend();
    final s = session(b,
        confirm: (_, __) => asked++ == 0 ? ask.future : Future.value(true));
    final room = names('room').keys.single;
    final one = s.say('one', spoken: false);
    b.pending[0].complete(act('t', [
      ('design.set_size', {'width_mm': 15000}),
      ('design.rename_room', {'room': room, 'name': 'CANCELLED'}),
    ]));
    await t.pump();
    s.cancel();
    unawaited(s.say('two', spoken: false));
    await t.pump();
    ask.complete(true);
    await one;
    await t.pump();
    expect(host.document.floors.single.rooms.single.name, isNot('CANCELLED'));
    b.pending.last.complete(const VoiceTurn(reply: 'ok'));
    await t.pump();
    await close(t);
  });

  for (final (what, call) in <(String, (String, Map<String, Object?>))>[
    ('set_size', ('design.set_size', {'width_mm': 15000})),
    ('undo', ('editor.undo', {})),
    ('plan_house', ('design.plan_house', {'width_mm': 10000, 'depth_mm': 10000, 'bedrooms': 2})),
  ]) {
    testWidgets('$what said in one design never runs in the next', (t) async {
      await open(t, project: 'A');
      final b = SlowBackend();
      final s = session(b);
      final done = s.say('x', spoken: false);
      // The user opens another design while the model thinks.
      final host = await open(t, project: 'B');
      host.runDesign('SetFootprintSize', {'width': 13000});
      await t.pump();
      final before = host.document;
      b.pending[0].complete(act('t', [call]));
      await t.pump();
      b.pending.last.complete(const VoiceTurn(reply: 'ok'));
      await done;
      await t.pump();
      expect(extractDesignState(host.document) == extractDesignState(before),
          isTrue,
          reason: 'design B was changed; steps: '
              '${[for (final x in s.steps) x.result.code ?? 'ok']}');
      await close(t);
    });
  }

  /// Three floors, a stair on the first and on the second.
  Future<DesignHost> stairs(WidgetTester t, {bool two = false}) async {
    final host = await open(t);
    String f(int i) => host.document.floors[i].id;
    for (final i in [0, 1]) {
      host.runDesign('AddFloor', {'floorId': f(i)});
    }
    await t.pump();
    for (var i = 0; i < 2; i++) {
      if (host.document.floors[i].rooms.isEmpty) {
        final r = host.runDesign('CarveRoom', {
          'floorId': f(i), 'left': 0, 'bottom': 0, 'right': 12000, 'top': 9000,
        });
        expect(r, isA<Applied>());
      }
      final r = host.runDesign('PlaceStair', {
        'floorId': f(i), 'left': 0, 'bottom': 0, 'right': 2400, 'top': 3600,
      });
      expect(r, isA<Applied>(), reason: '$i ${r is Rejected ? r.message : r}');
    }
    if (two) {
      final r = host.runDesign('PlaceStair', {
        'floorId': f(0), 'left': 9600, 'bottom': 0, 'right': 12000, 'top': 3600,
      });
      expect(r, isA<Applied>(), reason: '${r is Rejected ? r.message : r}');
    }
    host.showFloor(f(0));
    await t.pump();
    return host;
  }

  testWidgets('"remove the stairs" removes the ones that were on screen',
      (t) async {
    final host = await stairs(t);
    final b = SlowBackend();
    final s = session(b);
    final done = s.say('remove the stairs', spoken: false);
    // The user looks at the second floor while the model thinks.
    host.showFloor(host.document.floors[1].id);
    await t.pump();
    b.pending[0].complete(act('t', [('design.delete_stair', {})]));
    await t.pump();
    b.pending.last.complete(const VoiceTurn(reply: 'ok'));
    await done;
    await t.pump();
    expect(host.document.floors[1].stairs, hasLength(1),
        reason: 'the stair of the second floor is gone; first floor has '
            '${host.document.floors[0].stairs.length}');
    await close(t);
  });

  testWidgets('with two stairs, the one not named is asked about',
      (t) async {
    final host = await stairs(t, two: true);
    final results = await talk(t, [
      [('design.delete_stair', {})]
    ]);
    expect(results.single.single['ok'], isFalse,
        reason: 'one of two was deleted without asking: '
            '${host.document.floors[0].stairs.length} left');
    await close(t);
  });

  testWidgets('a room is added to the floor that was on screen', (t) async {
    final host = await stairs(t);
    final before = host.document.floors[2].rooms.length;
    final b = SlowBackend();
    final s = session(b);
    final done = s.say('add a bedroom', spoken: false);
    host.showFloor(host.document.floors[2].id);
    await t.pump();
    b.pending[0].complete(act('t', [
      ('design.add_room',
          {'type': 'bedroom', 'where': 'northeast', 'w_mm': 3000, 'd_mm': 3000})
    ]));
    await t.pump();
    b.pending.last.complete(const VoiceTurn(reply: 'ok'));
    await done;
    await t.pump();
    expect(host.document.floors[2].rooms.length, before,
        reason: 'steps ${[for (final x in s.steps) x.result.code ?? 'ok']}');
    await close(t);
  });

  testWidgets('a raw id of one design is no id in its copy', (t) async {
    final doc = house();
    await open(t, project: 'A', doc: doc);
    final b = ScriptedBackend([
      act('t', [('design.describe', {})]),
      const VoiceTurn(reply: 'ok'),
    ]);
    final s = session(b);
    await s.say('what is here', spoken: false);
    final said = b.reported.single.results.single['say']! as Map;
    final floor = (said['floors'] as List).first as Map;
    final raw = ((floor['rooms'] as List).first as Map)['id'] as String;
    // The same conversation goes on in a copy of the design.
    final host = await open(t, project: 'copy', doc: doc);
    final before = host.document;
    b.script.addAll([
      act('u', [
        (
          'design.command',
          {
            'kind': 'RenameRoom',
            'arguments': {'roomId': raw, 'value': 'WRONG'}
          }
        )
      ]),
      const VoiceTurn(reply: 'ok'),
    ]);
    await s.say('rename it', spoken: false);
    expect(host.document, before,
        reason: '${b.reported.last.results}');
    await close(t);
  });

  testWidgets('a raw id that is gone fails and changes nothing', (t) async {
    final host = await stairs(t);
    const gone = '00000000-0000-4000-8000-000000000000';
    final f = host.document.floors.first.id;
    final keep = host.document;
    for (final (kind, arguments) in <(String, Map<String, Object?>)>[
      ('RenameRoom', {'roomId': gone, 'value': 'x'}),
      ('SetRoomInfo', {'roomId': gone, 'note': 'x'}),
      ('DeleteRoom', {'floorId': f, 'roomId': gone, 'deleteHostedObjects': true}),
      ('MergeRooms', {'roomIdA': gone, 'roomIdB': gone}),
      ('DeleteFloor', {'floorId': gone, 'deleteStairs': true}),
      ('RenameFloor', {'floorId': gone, 'value': 'x'}),
      ('SetFloorHeight', {'floorId': gone, 'value': 3000}),
      ('AddFloor', {'floorId': gone}),
      ('CopyFloor', {'floorId': gone}),
      ('CutOutline', {'corner': 'tr', 'width': 1000, 'depth': 1000, 'floorIds': [gone]}),
      ('RemoveStair', {'stairId': gone}),
      ('DeleteStair', {'stairId': gone}),
      ('UpdateStair', {'stairId': gone, 'type': 'L'}),
      ('PlaceStair', {'floorId': f, 'stairId': gone, 'left': 6000, 'bottom': 0, 'right': 8400, 'top': 3600}),
      ('DeleteOpening', {'openingId': gone}),
      ('SetMainEntrance', {'openingId': gone}),
      ('SetOpeningLabel', {'openingId': gone, 'value': 'x'}),
      ('DeleteFurniture', {'furnitureId': gone}),
      ('DeleteFurnitureGroup', {'furnitureIds': [gone]}),
      ('MoveFurnitureGroup', {'furnitureIds': [gone], 'dx': 10, 'dy': 10}),
      ('MoveFurnitureIn', {'floorId': gone}),
      ('ClearUtilities', {'floorId': gone}),
      ('EnableWallDrawing', {'floorId': gone}),
      ('AddUtility', {'floorId': gone, 'kind': 'socket', 'x': 1000, 'y': 1000}),
      ('RestoreOutline', {'floorIds': [gone]}),
      ('AddIssue', {'title': 'x', 'floorId': gone}),
    ]) {
      final results = await talk(t, [
        [('design.command', {'kind': kind, 'arguments': arguments})]
      ]);
      final r = results.single.single;
      expect(r['ok'], isFalse, reason: '$kind $r');
      expect(host.document, same(keep), reason: kind);
    }
    await close(t);
  });

  testWidgets('undo in the same answer takes back only that answer',
      (t) async {
    final host = await open(t);
    final room = names('room').keys.single;
    host.runDesign('SetFootprintSize', {'width': 13000});
    await t.pump();
    final results = await talk(t, [
      [('design.rename_room', {'room': room, 'name': 'one'})],
      [('editor.undo', {})],
      [('design.rename_room', {'room': room, 'name': 'two'})],
      [('editor.undo', {})],
    ]);
    expect(results.every((r) => r.single['ok'] == true), isTrue);
    expect(host.document.footprint.width, 13000);
    await close(t);
  });

  testWidgets('names through mirror, copy floor, plan and undo', (t) async {
    final host = await open(t);
    final all = <String, String>{};
    void note() {
      for (final kind in ['room', 'opening', 'furniture', 'stair', 'floor']) {
        names(kind).forEach((alias, id) {
          expect(all.putIfAbsent(alias, () => id), id, reason: alias);
        });
      }
    }

    note();
    final room = names('room').keys.single;
    for (final calls in <List<(String, Map<String, Object?>)>>[
      [('design.split_room', {'room': room, 'wall': 'north_south'})],
      [('design.mirror', {'direction': 'left_right'})],
      [('design.copy_floor', {})],
      [('editor.show_floor', {'floor': 'f999'})],
      [('design.plan_house', {'width_mm': 10000, 'depth_mm': 10000, 'bedrooms': 3})],
      [('editor.undo', {})],
      [('editor.undo', {'steps': 2})],
      [('editor.redo', {'steps': 3})],
      [('design.plan_house', {'width_mm': 11000, 'depth_mm': 10000, 'bedrooms': 2})],
    ]) {
      await talk(t, [calls]);
      note();
      for (final f in host.document.floors) {
        host.showFloor(f.id);
        await t.pump();
        note();
      }
    }
    await close(t);
  });
}

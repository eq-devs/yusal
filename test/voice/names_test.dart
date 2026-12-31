import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/commands/room_commands.dart';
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

/// The short names the language model knows things by (r1, o1, u1, s1, f1):
/// one name is one thing for the whole conversation, whatever is deleted,
/// merged or undone in between.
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

  /// A conversation whose server answers with [turns], one batch each.
  Future<List<List<Map<String, Object?>>>> talk(
      WidgetTester t, List<List<(String, Map<String, Object?>)>> turns,
      {ScriptedBackend? backend, VoiceSession? on}) async {
    final b = backend ?? ScriptedBackend([]);
    b.script.addAll([
      for (final (i, calls) in turns.indexed) act('t$i', calls),
      const VoiceTurn(reply: 'ok'),
    ]);
    final before = b.reported.length;
    final s = on ??
        VoiceSession(
            backend: b,
            executor:
                ActionExecutor(appActions, confirm: (_, __) async => true),
            repos: voiceRepos(repos),
            loggedIn: () => true,
            sessionId: 's');
    await s.say('x', spoken: false);
    await t.pump();
    return [for (final r in b.reported.skip(before)) r.results];
  }

  /// What is on screen now: name to id, by kind.
  Map<String, String> names(String kind) => {
        for (final e in VoiceScreens.current!.entities)
          if (e.kind == kind) e.alias: e.id
      };

  const windows = [
    ('design.add_opening', {'room': 'living', 'side': 'north', 'kind': 'window'}),
    ('design.add_opening', {'room': 'living', 'side': 'east', 'kind': 'window'}),
    ('design.add_opening', {'room': 'living', 'side': 'south', 'kind': 'window'}),
    ('design.add_opening', {'room': 'living', 'side': 'west', 'kind': 'window'}),
  ];

  Future<void> addWindows(WidgetTester t) async {
    final type = VoiceScreens.current!.entities
        .firstWhere((e) => e.kind == 'room')
        .type;
    final results = await talk(t, [
      [
        for (final (id, args) in windows) (id, {...args, 'room': type})
      ]
    ]);
    expect(results.single.every((r) => r['ok'] == true), isTrue,
        reason: '$results');
  }

  testWidgets('"delete o1 and o2" deletes those two, not the third', (t) async {
    final host = await open(t);
    await addWindows(t);
    final all = names('opening');
    final [a, b, c, d] = all.keys.toList();

    final results = await talk(t, [
      [
        ('design.delete_opening', {'opening': a}),
        ('design.delete_opening', {'opening': b}),
      ]
    ]);
    expect(results.single.map((r) => r['ok']), [true, true]);
    expect([for (final o in host.document.floors.single.openings) o.id],
        [all[c], all[d]]);
    // The two that are left keep the names they had.
    expect(names('opening'), {c: all[c], d: all[d]});
    await close(t);
  });

  testWidgets('a name whose thing is gone fails and changes nothing',
      (t) async {
    final host = await open(t);
    await addWindows(t);
    final a = names('opening').keys.first;
    await talk(t, [
      [('design.delete_opening', {'opening': a})]
    ]);
    final after = host.document;
    for (final call in <(String, Map<String, Object?>)>[
      ('design.delete_opening', {'opening': a}),
      ('design.resize_opening', {'opening': a, 'width_mm': 900}),
      (
        'design.command',
        {
          'kind': 'DeleteOpening',
          'arguments': {'openingId': a}
        }
      ),
    ]) {
      final results = await talk(t, [
        [call]
      ]);
      expect(results.single.single['ok'], isFalse, reason: call.$1);
      expect(results.single.single['code'], ActionCodes.unknownEntity,
          reason: call.$1);
      expect(host.document, after, reason: call.$1);
    }
    await close(t);
  });

  testWidgets('a new thing never takes the name of a deleted one', (t) async {
    final host = await open(t);
    await addWindows(t);
    final before = names('opening');
    final last = before.keys.last;
    final room = names('room').keys.single;
    await talk(t, [
      [('design.delete_opening', {'opening': last})],
      [
        ('design.add_opening', {'room': room, 'side': 'west', 'kind': 'window'})
      ],
    ]);
    final now = names('opening');
    expect(host.document.floors.single.openings, hasLength(4));
    expect(now.keys, isNot(contains(last)));
    expect(now.keys.toSet().difference(before.keys.toSet()), hasLength(1));
    await close(t);
  });

  testWidgets('undo and redo bring a thing back under its own name', (t) async {
    await open(t);
    await addWindows(t);
    final all = names('opening');
    final [a, b, c, d] = all.keys.toList();
    final backend = ScriptedBackend([]);
    await talk(t, [
      [
        ('design.delete_opening', {'opening': a}),
        ('design.delete_opening', {'opening': c}),
      ]
    ], backend: backend);
    expect(names('opening'), {b: all[b], d: all[d]});
    await talk(t, [
      [('editor.undo', {})]
    ], backend: backend);
    expect(names('opening'), all);
    // One batch that undoes nothing it should not and then names what is
    // there: the names it was told still hold after the redo.
    final results = await talk(t, [
      [
        ('editor.redo', {}),
        ('design.resize_opening', {'opening': b, 'width_mm': 900}),
        ('design.resize_opening', {'opening': a, 'width_mm': 900}),
      ]
    ], backend: backend);
    expect(results.single.map((r) => r['ok']), [true, true, false]);
    expect(names('opening'), {b: all[b], d: all[d]});
    await close(t);
  });

  testWidgets('after a merge each name is the same room, or none', (t) async {
    final host = await open(t);
    final first = names('room').keys.single;
    await talk(t, [
      [('design.split_room', {'room': first, 'wall': 'north_south'})],
    ]);
    final two = names('room');
    final second = two.keys.last;
    await talk(t, [
      [('design.split_room', {'room': second, 'wall': 'north_south'})],
    ]);
    final three = names('room');
    expect(three, hasLength(3));
    final third = three.keys.last;

    // The third moves up in the list when the first two become one.
    final results = await talk(t, [
      [
        ('design.merge_rooms', {'a': first, 'b': second}),
        ('design.rename_room', {'room': third, 'name': 'third'}),
      ],
      [('design.rename_room', {'room': second, 'name': 'gone'})],
    ]);
    expect(results.first.map((r) => r['ok']), [true, true]);
    final rooms = host.document.floors.single.rooms;
    expect(rooms, hasLength(2));
    expect(rooms.firstWhere((r) => r.id == three[third]).name, 'third');
    expect(rooms.where((r) => r.name == 'gone'), isEmpty);
    expect(results.last.single['code'], ActionCodes.unknownEntity);

    host.undoDesign();
    await t.pump();
    expect(names('room'), three);
    await close(t);
  });

  testWidgets('the engine commands read names as the actions do', (t) async {
    final host = await open(t);
    final added = await talk(t, [
      [
        for (final (i, kind) in ['table', 'table', 'table'].indexed)
          (
            'design.command',
            {
              'kind': 'AddFurniture',
              'arguments': {
                'floorId': names('floor').keys.single,
                'kind': kind,
                'x': 1000 + i * 3000,
                'y': 2000,
                'width': 800,
                'depth': 800,
              }
            }
          )
      ]
    ]);
    final all = names('furniture');
    expect(all, hasLength(3), reason: '$added');
    final [a, b, c] = all.keys.toList();
    final results = await talk(t, [
      [
        (
          'design.command',
          {
            'kind': 'DeleteFurniture',
            'arguments': {'furnitureId': a}
          }
        ),
        (
          'design.command',
          {
            'kind': 'DeleteFurnitureGroup',
            'arguments': {
              'furnitureIds': [b]
            }
          }
        ),
      ]
    ]);
    expect(results.single.map((r) => r['ok']), [true, true],
        reason: '$results');
    expect([for (final f in host.document.extras.furniture) f.id], [all[c]]);

    // One gone name in a list stops the whole command.
    final after = host.document;
    final gone = await talk(t, [
      [
        (
          'design.command',
          {
            'kind': 'DeleteFurnitureGroup',
            'arguments': {
              'furnitureIds': [c, a]
            }
          }
        )
      ]
    ]);
    expect(gone.single.single['code'], ActionCodes.unknownEntity);
    expect(host.document, after);
    await close(t);
  });

  testWidgets('an id the model makes up cannot bring a name back', (t) async {
    final host = await open(t);
    final add = (
      'design.command',
      {
        'kind': 'AddFurniture',
        'arguments': {
          'floorId': names('floor').keys.single,
          'id': 'mine',
          'kind': 'table',
          'x': 1000,
          'y': 2000,
          'width': 800,
          'depth': 800,
        }
      }
    );
    await talk(t, [
      [add]
    ]);
    final first = names('furniture').keys.single;
    await talk(t, [
      [('design.delete_furniture', {'furniture': first})],
      [add],
    ]);
    expect(host.document.extras.furniture, hasLength(1));
    expect(names('furniture').keys.single, isNot(first));
    await close(t);
  });

  testWidgets('a name the model was never told is not a guess that works',
      (t) async {
    final host = await open(t);
    await addWindows(t);
    final next = 'o${int.parse(names('opening').keys.last.substring(1)) + 1}';
    final room = names('room').keys.single;
    final results = await talk(t, [
      [
        (
          'design.add_opening',
          {'room': room, 'side': 'north', 'kind': 'window'}
        ),
        ('design.delete_opening', {'opening': next}),
      ]
    ]);
    expect(results.single.map((r) => r['ok']), [true, false]);
    expect(host.document.floors.single.openings, hasLength(5));
    await close(t);
  });

  testWidgets('"the largest" is the one the model saw, not the next one',
      (t) async {
    final host = await open(t);
    final first = names('room').keys.single;
    await talk(t, [
      [('design.split_room', {'room': first, 'wall': 'north_south'})],
    ]);
    final [a, b] = VoiceScreens.current!.entities
        .where((e) => e.kind == 'room')
        .toList();
    await talk(t, [
      [
        ('design.set_room_type', {'room': a.alias, 'type': 'bedroom'}),
        ('design.set_room_type', {'room': b.alias, 'type': 'bedroom'}),
        ('design.resize_room', {'room': a.alias, 'side': 'east', 'by_mm': 1000}),
      ]
    ]);
    // Once the largest is gone, "the largest" is not the other bedroom.
    final results = await talk(t, [
      [
        ('design.delete_room', {'room': 'bedroom:largest'}),
        ('design.rename_room', {'room': 'bedroom:largest', 'name': 'wrong'}),
      ]
    ]);
    expect(results.single.map((r) => r['ok']), [true, false],
        reason: '$results');
    expect(host.document.floors.single.rooms.map((r) => r.name),
        isNot(contains('wrong')));
    await close(t);
  });

  testWidgets('a name of one design is no name in its copy', (t) async {
    final doc = house();
    await open(t, doc: doc);
    final room = names('room').keys.single;
    final host = await open(t, project: 'copy', doc: doc);
    expect(names('room').keys.single, isNot(room));
    final before = host.document;
    final results = await talk(t, [
      [('design.rename_room', {'room': room, 'name': 'x'})]
    ]);
    expect(results.single.single['code'], ActionCodes.unknownEntity);
    expect(host.document, before);
    await close(t);
  });

  testWidgets('what the server remembers as changed keeps its name', (t) async {
    await open(t);
    await addWindows(t);
    final all = names('opening');
    final [a, b, ...] = all.keys.toList();
    final backend = ScriptedBackend([]);
    // "earlier:" on the server is made of these names and the arguments.
    final done = await talk(t, [
      [('design.resize_opening', {'opening': b, 'width_mm': 900})],
      [('design.delete_opening', {'opening': a})],
    ], backend: backend);
    expect(done.first.single['changed'], [b]);
    await talk(t, [
      [('design.resize_opening', {'opening': b, 'width_mm': 1000})]
    ], backend: backend);
    expect(names('opening')[b], all[b]);
    expect(backend.said.last.context['scene'], contains('$b '));
    expect(backend.said.last.context['scene'], isNot(contains('$a ')));
    await close(t);
  });
}

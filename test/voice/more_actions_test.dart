import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/core/geometry/furniture_rules.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/voice/actions/actions.dart';
import 'package:yusal/features/voice/model/action.dart';
import 'package:yusal/features/voice/state/executor.dart';
import 'package:yusal/features/voice/state/screen.dart';
import 'package:yusal/service/storage/project_store.dart';

import '../storage_test.dart' show MemoryFiles;
import '../support/mock/backend.dart';
import '../support/mock/mock_backend.dart';

/// T24: redo, undo several steps, delete a room, a door or window's height
/// and a wall's thickness, each an action of its own.
void main() {
  final warned = <Caution>[];
  final executor = ActionExecutor(appActions,
      confirm: (_, __) async => true,
      warn: (_, __, caution) async {
        warned.add(caution);
        return Heed.proceed;
      });
  final repos = MockBackend(latency: Duration.zero, seed: false);

  Future<ActionResult> say(String id, [Map<String, Object?> args = const {}]) =>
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

  Entity first(String kind, [String? type]) => VoiceScreens.current!.entities
      .firstWhere((e) => e.kind == kind && (type == null || e.type == type));

  setUp(warned.clear);

  testWidgets('undo goes back several steps, and redo brings them back',
      (t) async {
    final host = await open(t);
    final start = host.document;
    expect((await say('design.add_floor')).ok, isTrue);
    expect((await say('design.add_floor')).ok, isTrue);
    expect(host.document.floors, hasLength(start.floors.length + 2));
    final undone = await say('editor.undo', {'steps': 2});
    expect(undone.say['undone'], 2);
    expect(host.document.floors, hasLength(start.floors.length));
    final redone = await say('editor.redo', {'steps': 5});
    expect(redone.say['redone'], 2, reason: 'only as many as there are');
    expect(host.document.floors, hasLength(start.floors.length + 2));
    expect((await say('editor.redo')).code, ActionCodes.notAvailable);
  });

  testWidgets('a room is deleted only once the user heard what goes',
      (t) async {
    final host = await open(t);
    final kitchen = first('room', 'kitchen');
    final floorId = host.document.floors
        .firstWhere((f) => f.rooms.any((r) => r.id == kitchen.id))
        .id;
    final inside = {
      for (final f in furnitureInRoom(host.document, floorId, kitchen.id)) f.id
    };
    expect(inside, isNotEmpty);
    final result = await say('design.delete_room', {'room': kitchen.alias});
    expect(result.ok, isTrue, reason: '${result.code} ${result.say}');
    expect(warned.single.lost, contains('厨房'));
    // What stood in the room goes with it, as deleting it by hand does.
    expect(warned.single.lost, contains('家具'));
    expect(
        host.document.extras.furniture.where((f) => inside.contains(f.id)),
        isEmpty);
    expect(
        host.document.floors
            .expand((f) => f.rooms)
            .any((r) => r.id == kitchen.id),
        isFalse);
  });

  testWidgets("a window's height and sill, and a wall's thickness",
      (t) async {
    final host = await open(t);
    final window = VoiceScreens.current!.entities.firstWhere((e) =>
        e.kind == 'opening' &&
        host.document.floors
            .expand((f) => f.openings)
            .any((o) => o.id == e.id && o is WindowOpening));
    final raised = await say('design.set_opening_height',
        {'opening': window.alias, 'height_mm': 1500, 'sill_mm': 900});
    expect(raised.ok, isTrue, reason: '${raised.code} ${raised.say}');
    final w = host.document.floors
        .expand((f) => f.openings)
        .firstWhere((o) => o.id == window.id);
    expect((w.height, w.sill), (1500, 900));
    expect((await say('design.set_opening_height', {'opening': window.alias}))
        .code, ActionCodes.badArgs);

    final living = first('room', 'living');
    final thick = await say('design.set_wall_thickness',
        {'room': living.alias, 'side': 'north', 'thickness_mm': 500});
    expect(thick.ok, isTrue, reason: '${thick.code} ${thick.say}');
    expect(host.document.floors.first.wallOverrides, isNotEmpty);
  });
}

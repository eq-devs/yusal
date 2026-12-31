import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/commands/room_commands.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/voice/actions/actions.dart';
import 'package:yusal/features/voice/actions/houses.dart';
import 'package:yusal/features/voice/model/action.dart';
import 'package:yusal/features/voice/state/executor.dart';
import 'package:yusal/features/voice/state/screen.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/storage/project_store.dart';

import '../storage_test.dart' show MemoryFiles;
import '../support/mock/backend.dart';
import '../support/mock/mock_backend.dart';
import 'whole_house_test.dart' show FakeLibrary;

/// T4: voice never takes something out of a design without saying what
/// goes, whatever the user's setting; a whole house over a design with
/// work in it offers to keep that design.
void main() {
  final repos = MockBackend(latency: Duration.zero, seed: false);
  final warned = <Caution>[];
  var heed = Heed.cancel;
  final executor = ActionExecutor(appActions,
      confirm: (_, __) async => true,
      // The user's setting says never ask.
      askBeforeChanges: () => false,
      warn: (_, __, caution) async {
        warned.add(caution);
        return heed;
      });

  Future<ActionResult> say(String id, Map<String, Object?> args,
          {Source source = Source.voice}) =>
      executor.run(
          id, args, VoiceScreens.context(voiceRepos(repos), loggedIn: true),
          source: source);

  setUp(() {
    warned.clear();
    heed = Heed.cancel;
    appLang = AppLang.zh;
  });

  /// A two-floor house with a bed upstairs.
  Future<DesignHost> open(WidgetTester t) async {
    t.view.physicalSize = const Size(844, 390);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    var sequence = 0;
    final doc = createHouse(
        name: 'Үй',
        width: 10000,
        depth: 8000,
        columns: 1,
        rows: 1,
        initialRoom: true,
        timestamp: '2026-11-14T00:00:00Z',
        newId: () => 'id${sequence++}');
    await t.pumpWidget(ProviderScope(
        child: MaterialApp(
            home: HouseEditor(
                entry: ProjectEntry('project', doc),
                store: ProjectStore(fileSystem: MemoryFiles())))));
    await t.pumpAndSettle();
    final host = VoiceScreens.current! as DesignHost;
    expect((await say('design.copy_floor', {})).ok, isTrue);
    final upstairs = host.document.floors.last;
    expect(host.showFloor(upstairs.id), isTrue);
    await t.pump();
    expect(
        host
            .runDesign('AddFurniture', {
              'floorId': upstairs.id,
              'kind': FurnitureKind.bed,
              'x': 1000,
              'y': 1000
            })
            .runtimeType,
        Applied);
    await t.pump();
    return host;
  }

  testWidgets('removing a floor says what goes with it, and waits',
      (t) async {
    final host = await open(t);
    final upstairs = host.document.floors.last;
    final before = host.document;

    final declined = await say('design.command', {
      'kind': 'DeleteFloor',
      'arguments': {'floorId': upstairs.id}
    });
    expect(declined.code, ActionCodes.declined);
    expect(identical(host.document, before), isTrue);
    final lost = warned.single.lost;
    expect(lost, contains(upstairs.name));
    expect(lost, contains('双人床'));

    heed = Heed.proceed;
    final removed = await say('design.command', {
      'kind': 'DeleteFloor',
      'arguments': {'floorId': upstairs.id}
    });
    expect(removed.ok, isTrue, reason: '${removed.code} ${removed.say}');
    expect(host.document.floors, hasLength(1));
  });

  testWidgets('a command that takes nothing away runs without a word',
      (t) async {
    final host = await open(t);
    final result = await say('design.command', {
      'kind': 'RenameRoom',
      'arguments': {
        'roomId': host.document.floors.first.rooms.first.id,
        'value': '客厅'
      }
    });
    expect(result.ok, isTrue);
    expect(warned, isEmpty);
  });

  testWidgets('money is never written without asking', (t) async {
    final host = await open(t);
    final before = host.document;
    final asked = <String?>[];
    final careful = ActionExecutor(appActions,
        askBeforeChanges: () => false, confirm: (action, args) async {
      asked.add(action.describe?.call(args));
      return false;
    });
    for (final (kind, arguments) in [
      ('SetCost', {'priceKey': 'brick', 'price': 120}),
      ('SetCost', {'resetPrices': true}),
      ('SetCost', {'currency': 'cny'}),
      ('AddCostItem', {'name': 'Кран', 'price': 50000}),
      ('SetStage', {'stageKey': 'foundation', 'spent': 1000000}),
    ]) {
      final result = await careful.run(
          'design.command',
          {'kind': kind, 'arguments': arguments},
          VoiceScreens.context(voiceRepos(repos), loggedIn: true),
          source: Source.voice);
      expect(result.code, ActionCodes.declined, reason: '$kind $arguments');
    }
    expect(identical(host.document, before), isTrue);
    expect(asked, hasLength(5));
    expect(asked.first, contains('120'));
    expect(asked, everyElement(isNotNull));
  });

  testWidgets('what is taken away without a name on the plan is asked too',
      (t) async {
    final host = await open(t);
    host.runDesign('AddCostItem', {'name': 'Кран', 'id': 'crane'});
    await t.pump();
    final result = await say('design.command', {
      'kind': 'DeleteCostItem',
      'arguments': {'itemId': 'crane'}
    });
    expect(result.code, ActionCodes.declined);
    expect(warned, hasLength(1));
    expect(host.document.extras.cost.items, hasLength(1));
  });

  testWidgets('deleting a piece of furniture names it first', (t) async {
    final host = await open(t);
    final bed = VoiceScreens.current!.entities
        .firstWhere((e) => e.kind == 'furniture');
    final result = await say('design.delete_furniture', {'furniture': bed.alias});
    expect(result.code, ActionCodes.declined);
    expect(warned.single.lost, '双人床');
    expect(host.document.extras.furniture, hasLength(1));
  });

  testWidgets('a tap is the user deciding: no question', (t) async {
    final host = await open(t);
    final bed = VoiceScreens.current!.entities
        .firstWhere((e) => e.kind == 'furniture');
    final result = await say('design.delete_furniture', {'furniture': bed.alias},
        source: Source.touch);
    expect(result.ok, isTrue);
    expect(warned, isEmpty);
    expect(host.document.extras.furniture, isEmpty);
  });

  testWidgets('a whole house over work keeps it as a new design by choice',
      (t) async {
    final library = HouseLibrary.instance = FakeLibrary();
    addTearDown(() => HouseLibrary.instance = null);
    final host = await open(t);
    final before = host.document;
    const wish = {'width_mm': 12000, 'depth_mm': 10000, 'bedrooms': 3};

    expect((await say('design.plan_house', wish)).code, ActionCodes.declined);
    expect(warned.single.instead, isNotNull);
    expect(identical(host.document, before), isTrue);

    heed = Heed.instead;
    final kept = await say('design.plan_house', wish);
    expect(kept.ok, isTrue, reason: '${kept.code} ${kept.say}');
    expect(kept.say['saved_as_new_design'], isTrue);
    expect(library.added, hasLength(1));
    expect(identical(host.document, before), isTrue);

    heed = Heed.proceed;
    expect((await say('design.plan_house', wish)).ok, isTrue);
    expect(library.added, hasLength(1));
    expect(host.document.floors.first.rooms.length, greaterThan(3));
  });
}

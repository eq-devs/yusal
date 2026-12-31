// The core funnel in Analytics (lib/service/funnel.dart): each event once
// per user action, after it succeeded, and never on a rebuild, a retry
// or a failure.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/commands/room_commands.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/projects/pages/house_home.dart';
import 'package:yusal/features/voice/actions/actions.dart';
import 'package:yusal/features/voice/actions/houses.dart';
import 'package:yusal/features/voice/repository/voice_repository.dart';
import 'package:yusal/features/voice/state/executor.dart';
import 'package:yusal/features/voice/state/screen.dart';
import 'package:yusal/features/voice/state/session.dart';
import 'package:yusal/service/api/api_failure.dart';
import 'package:yusal/service/firebase_setup.dart';
import 'package:yusal/service/funnel.dart';
import 'package:yusal/service/storage/project_store.dart';

import 'storage_test.dart' show MemoryFiles;
import 'support/mock/backend.dart';
import 'support/mock/mock_backend.dart';
import 'voice/session_test.dart' show ScriptedBackend, act;

/// Every event logged while the test runs: its name, then each
/// parameter as key=value.
List<String> recordEvents() {
  final seen = <String>[];
  FirebaseSetup.onEvent = (name, parameters) => seen.add([
        name,
        for (final MapEntry(:key, :value) in parameters.entries) '$key=$value'
      ].join(' '));
  addTearDown(() => FirebaseSetup.onEvent = null);
  return seen;
}

/// The names of [seen], in order.
List<String> names(List<String> seen) =>
    [for (final e in seen) e.split(' ').first];

HouseDocument house() {
  var sequence = 0;
  return createHouse(
      name: '漏斗',
      width: 10000,
      depth: 8000,
      columns: 1,
      rows: 1,
      initialRoom: true,
      timestamp: '2026-12-01T00:00:00Z',
      newId: () => 'id${sequence++}');
}

void main() {
  group('the definitions', () {
    final firebaseName = RegExp(r'^[a-z][a-z0-9_]{0,39}$');

    test('every event name, parameter key and value is a Firebase name', () {
      // Every string in the file is one of them; comments and imports
      // are left out.
      final code = File('lib/service/funnel.dart')
          .readAsLinesSync()
          .where((l) => !RegExp(r'^\s*(//|import )').hasMatch(l))
          .join('\n');
      final literals = [
        for (final m in RegExp("'([^']*)'").allMatches(code)) m.group(1)!
      ];
      expect(literals, containsAll(['design_created', 'voice_command']));
      final values = [
        ...literals,
        for (final v in DesignSource.values) v.name,
        for (final v in DrawingFormat.values) v.name,
        for (final v in SignInVia.values) v.name,
        for (final v in IntroView.values) v.name,
        for (final v in IntroOpeningEnd.values) v.name,
      ];
      expect([
        for (final v in values)
          if (!firebaseName.hasMatch(v)) v
      ], isEmpty);
    });

    test('each method logs its own event, even without Firebase', () {
      final seen = recordEvents();
      expect(FirebaseSetup.ready, isFalse);
      Funnel.designCreated(DesignSource.template);
      Funnel.designFirstSaved();
      Funnel.view3dOpened();
      Funnel.costOpened();
      Funnel.postPublished();
      Funnel.builderLinkCreated();
      Funnel.drawingExported(DrawingFormat.pdf);
      Funnel.builderPriceReceived();
      Funnel.builderPricesUsed();
      Funnel.firstPaymentRecorded();
      Funnel.signIn(SignInVia.google);
      Funnel.signIn(SignInVia.email, register: true);
      Funnel.commentPosted(reply: true);
      Funnel.voiceCommand(ok: false);
      Funnel.introPage(1);
      Funnel.introView(IntroView.house);
      Funnel.introOpening(IntroOpeningEnd.tilt);
      Funnel.introSkipped(3);
      expect(seen, [
        'design_created source=template',
        'design_first_saved',
        'view_3d_opened',
        'cost_opened',
        'post_published',
        'builder_link_created',
        'drawing_exported format=pdf',
        'builder_price_received',
        'builder_prices_used',
        'first_payment_recorded',
        'sign_in method=google',
        'sign_in method=email register=1',
        'comment_posted reply=1',
        'voice_command result=failed',
        'intro_page page=1',
        'intro_view view=house',
        'intro_opening by=tilt',
        'intro_skip page=3',
      ]);
    });
  });

  group('the design tool', () {
    Future<DesignHost> openEditor(
        WidgetTester t, ProjectStore store, String id, HouseDocument doc,
        {String? tab}) async {
      t.view.physicalSize = const Size(844, 390);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(ProviderScope(
          child: MaterialApp(
              home: HouseEditor(
                  entry: ProjectEntry(id, doc),
                  store: store,
                  initialTab: tab))));
      await t.pumpAndSettle();
      addTearDown(() async {
        await t.pumpWidget(const ProviderScope(child: SizedBox.shrink()));
        await t.pumpAndSettle();
      });
      return VoiceScreens.current! as DesignHost;
    }

    testWidgets('3D and the estimate count once per visit', (t) async {
      final seen = recordEvents();
      final host = await openEditor(
          t, ProjectStore(fileSystem: MemoryFiles()), 'p', house());
      expect(seen, isEmpty, reason: 'the plan opens first');

      host.showTab('ext');
      await t.pumpAndSettle();
      host.showTab('ext');
      for (var i = 0; i < 5; i++) {
        await t.pump(const Duration(milliseconds: 16));
      }
      // The walk-through is still the 3D view.
      host.showTab('walk');
      await t.pumpAndSettle();
      expect(names(seen), ['view_3d_opened']);

      host.showTab('cost');
      await t.pumpAndSettle();
      host.showTab('cost');
      await t.pumpAndSettle();
      expect(names(seen), ['view_3d_opened', 'cost_opened']);

      host.showTab('plan');
      await t.pumpAndSettle();
      host.showTab('ext');
      await t.pumpAndSettle();
      host.showTab('cost');
      await t.pumpAndSettle();
      expect(names(seen),
          ['view_3d_opened', 'cost_opened', 'view_3d_opened', 'cost_opened']);
    });

    testWidgets('a design opened on its estimate counts it once', (t) async {
      final seen = recordEvents();
      await openEditor(t, ProjectStore(fileSystem: MemoryFiles()), 'p', house(),
          tab: 'cost');
      await t.pump(const Duration(seconds: 1));
      expect(names(seen), ['cost_opened']);
    });

    testWidgets('the first save of a design counts once, after it worked',
        (t) async {
      final files = MemoryFiles();
      final store = ProjectStore(fileSystem: files);
      final doc = house();
      final id = await store.createProject(doc);
      final room = doc.floors.first.rooms.first.id;
      final seen = recordEvents();
      final host = await openEditor(t, store, id, doc);

      Future<void> rename(String name) async {
        host.runDesign('RenameRoom', {'roomId': room, 'value': name});
        await t.pump();
        await host.saveNow();
        await t.pump();
      }

      // A failed save is not a save; the next one is still the first.
      files.failWrites = true;
      await rename('客厅');
      expect(seen, isEmpty);
      files.failWrites = false;
      await rename('起居室');
      await rename('大厅');
      expect(names(seen), ['design_first_saved']);

      // Opened again later, from what is stored: saved before.
      final again = ProjectStore(fileSystem: files);
      final stored = (await again.listProjects()).single;
      await t.pumpWidget(const ProviderScope(child: SizedBox.shrink()));
      await t.pumpAndSettle();
      final reopened = await openEditor(t, again, id, stored.document);
      reopened.runDesign('RenameRoom', {'roomId': room, 'value': '堂屋'});
      await t.pump();
      await reopened.saveNow();
      await t.pump();
      expect(names(seen), ['design_first_saved']);
    });
  });

  group('a new design', () {
    Future<(ProjectStore, MemoryFiles)> mount(WidgetTester t) async {
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final files = MemoryFiles();
      final store = ProjectStore(fileSystem: files);
      await t.pumpWidget(
          ProviderScope(child: MaterialApp(home: HouseHome(store: store))));
      await t.pumpAndSettle();
      addTearDown(() async {
        await t.pumpWidget(const ProviderScope(child: SizedBox.shrink()));
        await t.pumpAndSettle();
      });
      return (store, files);
    }

    Future<void> leaveEditor(WidgetTester t) async {
      await t.pageBack();
      await t.pumpAndSettle();
    }

    testWidgets('counts once, with how it was made', (t) async {
      final seen = recordEvents();
      await mount(t);

      await t.tap(find.text('新建设计'));
      await t.pumpAndSettle();
      await t.tap(find.text('按长宽新建'));
      await t.pumpAndSettle();
      await t.tap(find.text('10×13'));
      await t.pump();
      await t.tap(find.text('开始设计'));
      await t.pumpAndSettle();
      expect(seen, ['design_created source=blank']);
      await leaveEditor(t);

      await t.tap(find.text('新建设计'));
      await t.pumpAndSettle();
      await t.tap(find.text('一层三间'));
      await t.pumpAndSettle();
      await leaveEditor(t);

      await HouseLibrary.instance!
          .addDesign(HouseLibrary.instance!.newDesign('blank'));
      await t.pumpAndSettle();
      expect([
        for (final e in seen)
          if (e.startsWith('design_created')) e
      ], [
        'design_created source=blank',
        'design_created source=template',
        'design_created source=voice',
      ]);
    });

    testWidgets('one that could not be stored is not counted', (t) async {
      final seen = recordEvents();
      final (_, files) = await mount(t);
      files.failWrites = true;
      await t.tap(find.text('新建设计'));
      await t.pumpAndSettle();
      await t.tap(find.text('一层三间'));
      await t.pumpAndSettle();
      expect(seen, isEmpty);
    });
  });

  group('a spoken sentence', () {
    final repos = MockBackend(latency: Duration.zero, seed: false);

    VoiceSession session(VoiceBackend backend) => VoiceSession(
        backend: backend,
        executor: ActionExecutor(appActions, confirm: (_, __) async => true),
        repos: voiceRepos(repos),
        loggedIn: () => true,
        sessionId: 's1');

    test('counts once when it is answered, with its result', () async {
      final seen = recordEvents();
      await session(ScriptedBackend([
        act('t1', [('editor.undo', {})]),
        const VoiceTurn(reply: '好了。'),
      ])).say('撤销', spoken: true);
      await session(ScriptedBackend([const ApiFailure(ApiCodes.network)]))
          .say('撤销', spoken: true);
      expect(seen, ['voice_command result=ok', 'voice_command result=failed']);
    });

    test('a sentence that never ends counts as failed once', () async {
      final seen = recordEvents();
      await session(ScriptedBackend([
        for (var i = 0; i <= VoiceSession.maxSteps; i++)
          act('t$i', [('editor.undo', {})]),
      ])).say('一直做', spoken: true);
      expect(seen, ['voice_command result=failed']);
    });

    test('a typed sentence is not a spoken one', () async {
      final seen = recordEvents();
      await session(ScriptedBackend([const VoiceTurn(reply: '你好。')]))
          .say('你好', spoken: false);
      expect(seen, isEmpty);
    });
  });
}

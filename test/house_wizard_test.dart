import 'package:flutter/material.dart';
import 'support/mock/backend.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/voice/repository/voice_repository.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/projects/pages/house_home.dart';
import 'package:yusal/service/storage/project_store.dart';
import 'package:yusal/features/voice/widgets/voice_overlay.dart';

import 'storage_test.dart' show MemoryFiles;
import 'voice/overlay_test.dart' show VoiceMock;
import 'voice/session_test.dart' show ScriptedBackend;

void main() {

  testWidgets('the start sheet asks a few questions and draws them even with the assistant on',
      (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final navigator = GlobalKey<NavigatorState>();
    final backend = ScriptedBackend([const VoiceTurn(reply: '画好了。')]);
    await t.pumpWidget(ProviderScope(
        child: MaterialApp(
            navigatorKey: navigator,
            builder: (context, child) => VoiceHost(
                navigator: navigator,
                repos: voiceRepos(VoiceMock(backend)),
                voice: backend,
                child: child!),
            home: HouseHome(store: ProjectStore(fileSystem: MemoryFiles())))));
    await t.pumpAndSettle();
    addTearDown(() async {
      await t.pumpWidget(const ProviderScope(child: SizedBox.shrink()));
      await t.pumpAndSettle();
    });

    await t.tap(find.text('也可以从示例开始'));
    await t.pumpAndSettle();
    await t.tap(find.text('回答几个问题，帮我出一套'));
    await t.pumpAndSettle();
    expect(find.text('你想要什么样的家'), findsOneWidget);

    // A size out of range is refused in place.
    await t.enterText(find.byType(TextField).first, '2');
    await t.ensureVisible(find.byKey(const Key('wizard-go')));
    await t.tap(find.byKey(const Key('wizard-go')));
    await t.pump();
    expect(find.text('长宽需在 4–30 米之间'), findsOneWidget);
    expect(backend.said, isEmpty);

    await t.enterText(find.byType(TextField).first, '9,5');
    await t.tap(find.byKey(const Key('wizard-floors-2')));
    await t.tap(find.byKey(const Key('wizard-bedrooms-4')));
    await t.tap(find.text('储藏间'));
    await t.tap(find.byKey(const Key('wizard-go')));
    await t.pumpAndSettle();

    // Drawn here, offline and at once: the assistant is not asked.
    expect(backend.said, isEmpty);
    expect(
        find.text('选一个方案').evaluate().isNotEmpty ||
            find.byType(HouseEditor).evaluate().isNotEmpty,
        isTrue);
    expect(t.takeException(), isNull);
  });

  testWidgets('without the assistant the answers are drawn on the spot',
      (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    // A phone with a status bar.
    t.view.padding = const FakeViewPadding(top: 47);
    t.view.viewPadding = const FakeViewPadding(top: 47);
    addTearDown(t.view.resetPadding);
    addTearDown(t.view.resetViewPadding);
    final store = ProjectStore(fileSystem: MemoryFiles());
    await t.pumpWidget(
        ProviderScope(child: MaterialApp(home: HouseHome(store: store))));
    await t.pumpAndSettle();
    addTearDown(() async {
      await t.pumpWidget(const ProviderScope(child: SizedBox.shrink()));
      await t.pumpAndSettle();
    });
    await t.tap(find.text('也可以从示例开始'));
    await t.pumpAndSettle();
    expect(find.text('按长宽新建'), findsOneWidget);
    await t.tap(find.text('回答几个问题，帮我出一套'));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('wish-preview')), findsOneWidget);

    // Five bedrooms do not go into six by six metres: said here.
    await t.enterText(find.byType(TextField).first, '6');
    await t.enterText(find.byType(TextField).last, '6');
    await t.tap(find.byKey(const Key('wizard-bedrooms-5')));
    await t.ensureVisible(find.byKey(const Key('wizard-go')));
    await t.tap(find.byKey(const Key('wizard-go')));
    await t.pump();
    expect(find.textContaining('放不下这么多房间'), findsOneWidget);

    await t.enterText(find.byType(TextField).first, '12');
    await t.enterText(find.byType(TextField).last, '10');
    await t.ensureVisible(find.byKey(const Key('wizard-floors-2')));
    await t.tap(find.byKey(const Key('wizard-floors-2')));
    await t.tap(find.byKey(const Key('wizard-bedrooms-4')));
    await t.ensureVisible(find.byKey(const Key('wizard-go')));
    await t.tap(find.byKey(const Key('wizard-go')));
    await t.pumpAndSettle();

    // The wish can be laid out more than one way: each is drawn, one is
    // picked.
    expect(find.text('选一个方案'), findsOneWidget);
    expect(t.getTopLeft(find.text('选一个方案')).dy, greaterThan(47));
    expect(find.byKey(const Key('plan-1')), findsOneWidget);
    // T18: each says what it would open with on the issue chip.
    final issues = t.widget<Text>(find.byKey(const Key('plan-0-issues')));
    expect(issues.data, anyOf('没有要改的问题', endsWith('个问题要改')));
    await t.tap(find.byKey(const Key('plan-0')));
    await t.pumpAndSettle();

    // The editor is open on a two-floor house with its rooms and stair.
    expect(find.byType(HouseEditor), findsOneWidget);
    final projects = await store.listProjects();
    final doc = await store.openProject(projects.single.id);
    expect(doc.floors, hasLength(2));
    expect(doc.floors.first.stairs, hasLength(1));
    expect([
      for (final f in doc.floors)
        for (final r in f.rooms)
          if (r.type == RoomType.bedroom) r
    ], hasLength(4));
    expect(doc.floors.first.rooms.map((r) => r.name), contains('门厅'));
    expect(t.takeException(), isNull);
  });
}

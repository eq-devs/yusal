import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/features/editor/engine/core/commands/room_commands.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/voice/repository/voice_repository.dart';
import 'package:yusal/features/voice/state/screen.dart';
import 'package:yusal/features/voice/state/session.dart';
import 'package:yusal/features/voice/widgets/voice_overlay.dart';
import 'package:yusal/service/storage/project_store.dart';
import 'package:yusal/service/voice/voice_settings.dart';

import '../storage_test.dart' show MemoryFiles;
import '../support/mock/backend.dart';
import 'overlay_test.dart' show VoiceMock;
import 'session_test.dart' show ScriptedBackend, SlowBackend, act;

void main() {
  final navigator = GlobalKey<NavigatorState>();

  Future<DesignHost> pump(WidgetTester t, ScriptedBackend b) async {
    SharedPreferences.setMockInitialValues(
        {'voice-intro-seen': true, 'voice-lang-seen': true});
    VoiceSettings.instance
      ..consented = true
      ..askChosen = true
      ..askBeforeChanges = true;
    t.view.physicalSize = const Size(844, 390);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    var n = 0;
    final doc = createHouse(
        name: 'x', width: 12000, depth: 9000, columns: 1, rows: 1,
        initialRoom: true, timestamp: '2026-12-31T00:00:00Z',
        newId: () => 'id${n++}');
    final mock = VoiceMock(b);
    await t.pumpWidget(ProviderScope(
        child: MaterialApp(
            navigatorKey: navigator,
            builder: (context, child) => VoiceHost(
                navigator: navigator, repos: voiceRepos(mock), voice: mock, child: child!),
            home: HouseEditor(
                entry: ProjectEntry('p', doc),
                store: ProjectStore(fileSystem: MemoryFiles())))));
    await t.pumpAndSettle();
    return VoiceScreens.current! as DesignHost;
  }

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 8; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('stop takes the question away, and nothing runs', (t) async {
    final host = await pump(t, ScriptedBackend([
      act('t', [('design.set_size', {'width_mm': 15000})]),
      const VoiceTurn(reply: 'ok'),
    ]));
    VoiceSession.current!.say('wider', spoken: false);
    await settle(t);
    expect(find.byKey(const Key('voice-confirm')), findsOneWidget);
    expect(find.byKey(const Key('voice-cancel')).hitTestable(), findsOneWidget);
    await t.tap(find.byKey(const Key('voice-cancel')));
    await settle(t);
    expect(VoiceSession.current!.error, VoiceCodes.cancelled);
    expect(find.byKey(const Key('voice-confirm')), findsNothing);
    expect(host.document.footprint.width, 12000);
  });

  testWidgets('after a stop the next sentence runs nothing of the stopped one',
      (t) async {
    final b = ScriptedBackend([
      act('t', [
        ('design.set_size', {'width_mm': 15000}),
        ('editor.view', {'view': 'budget'}),
      ]),
      act('u', [('nav.tab', {'tab': 'me'})]),
      const VoiceTurn(reply: 'ok'),
    ]);
    await pump(t, b);
    final s = VoiceSession.current!;
    unawaited(s.say('wider', spoken: false));
    await settle(t);
    await t.tap(find.byKey(const Key('voice-cancel')));
    await settle(t);
    s.say('two', spoken: false);
    await settle(t);
    // The first question went with its sentence.
    expect(find.byKey(const Key('voice-confirm-yes')), findsNothing);
    expect([for (final x in s.steps) if (x.result.ok) x.action?.id],
        isNot(contains('editor.view')));
  });

  testWidgets('undo said, then a change by hand: the hand change stays',
      (t) async {
    final host = await pump(t, ScriptedBackend([]));
    final b = SlowBackend();
    final s = VoiceSession(
        backend: b,
        executor: VoiceSession.current!.executor,
        repos: VoiceSession.current!.repos,
        loggedIn: () => true,
        sessionId: 's');
    VoiceSettings.instance.askBeforeChanges = false;
    host.runDesign('SetFootprintSize', {'width': 13000});
    final done = s.say('undo', spoken: false);
    host.runDesign('SetFootprintSize', {'depth': 10000});
    await t.pump();
    b.pending[0].complete(act('t', [('editor.undo', {})]));
    await settle(t);
    b.pending.last.complete(const VoiceTurn(reply: 'ok'));
    await done;
    await settle(t);
    expect(host.document.footprint.depth, 10000,
        reason: 'width ${host.document.footprint.width}');
  });
}

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/features/editor/engine/core/commands/room_commands.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/voice/repository/speech.dart';
import 'package:yusal/features/voice/repository/voice_repository.dart';
import 'package:yusal/features/voice/state/screen.dart';
import 'package:yusal/features/voice/widgets/voice_overlay.dart';
import 'package:yusal/service/api/api_failure.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/storage/project_store.dart';
import 'package:yusal/service/voice/voice_settings.dart';

import '../storage_test.dart' show MemoryFiles;
import '../support/mock/backend.dart';
import 'overlay_test.dart'
    show FakeAudio, SpeakingMock, VoiceMock, VoicePage;
import 'session_test.dart' show ScriptedBackend, SlowBackend, act;

/// A microphone another app holds: allowed, and still it will not start.
class BusyAudio extends FakeAudio {
  @override
  Future<bool> startRecording() async => throw StateError('in use');
}

/// A microphone that hears nothing but silence.
class SilentAudio extends FakeAudio {
  SilentAudio() : super(levels: const Stream<double>.empty());
}

/// The bubble beside the orb: what was heard, what came of it, and the
/// ways on (T5, T6, T15, T16, T17, T35).
void main() {
  final orb = find.byKey(const Key('voice-button'));
  final navigator = GlobalKey<NavigatorState>();

  setUp(() {
    // The user agreed to the assistant already (overlay_test asks).
    VoiceSettings.instance.consented = true;
    // A sheet a tap on the plan opened in the last test is not closed.
    VoiceSlot.hidden.value = 0;
    appLang = AppLang.zh;
    VoiceSettings.instance
      ..askBeforeChanges = false
      ..askChosen = true;
  });

  Future<void> pump(WidgetTester t, VoiceMock repos,
      {Widget home = const VoicePage(),
      AudioDevice? audio,
      Map<String, Object> prefs = const {}}) async {
    SharedPreferences.setMockInitialValues(
        {'voice-intro-seen': true, 'voice-lang-seen': true, ...prefs});
    await t.pumpWidget(ProviderScope(
        child: MaterialApp(
            navigatorKey: navigator,
            builder: (context, child) => VoiceHost(
                navigator: navigator,
                repos: voiceRepos(repos),
                voice: repos,
                audio: audio,
                child: child!),
            home: home)));
    await t.pumpAndSettle();
    addTearDown(() async {
      await t.pumpWidget(const ProviderScope(child: SizedBox.shrink()));
      await t.pumpAndSettle();
    });
  }

  Future<void> type(WidgetTester t, String text, {bool settle = true}) async {
    await t.tap(orb);
    await t.pump();
    await t.enterText(find.byKey(const Key('voice-input')), text);
    await t.testTextInput.receiveAction(TextInputAction.send);
    if (settle) {
      await t.pumpAndSettle();
      return;
    }
    // The bubble counts the seconds while a question waits: never settles.
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
  }

  /// The editor on a phone, with the orb over it.
  Future<DesignHost> editor(WidgetTester t, VoiceMock repos) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    var n = 0;
    final doc = createHouse(
        name: 'Үй',
        width: 10000,
        depth: 8000,
        columns: 1,
        rows: 1,
        initialRoom: true,
        timestamp: '2026-12-25T00:00:00Z',
        newId: () => 'b${n++}');
    final store = ProjectStore(fileSystem: MemoryFiles());
    final id = await store.createProject(doc);
    await pump(t, repos,
        home: HouseEditor(entry: ProjectEntry(id, doc), store: store));
    return VoiceScreens.current! as DesignHost;
  }

  testWidgets('W8: typing in the editor suggests things about this house',
      (t) async {
    await editor(t, VoiceMock(ScriptedBackend([])));
    await t.tap(orb);
    await t.pumpAndSettle();
    // The one room of this house is named, and no master bedroom it lacks.
    expect(find.textContaining('设计一个三室一厅'), findsNothing);
    expect(find.text('再加一层'), findsOneWidget);
    expect(find.textContaining('加宽半米'), findsOneWidget);
  });

  testWidgets('T5: what was heard stays with the answer', (t) async {
    await pump(t, VoiceMock(ScriptedBackend([const VoiceTurn(reply: '好的。')])));
    await type(t, '客厅放张桌子');
    expect(find.text('“客厅放张桌子”'), findsOneWidget);
    expect(find.text('好的。'), findsOneWidget);
  });

  testWidgets('T5, T35: a lost connection says so, and tries again unasked',
      (t) async {
    final backend = ScriptedBackend([
      const ApiFailure(ApiCodes.network),
      const VoiceTurn(reply: '好的。'),
    ]);
    await pump(t, VoiceMock(backend));
    await type(t, '加一层');
    expect(find.text('现在连不上服务器，请再试一次'), findsWidgets);
    expect(find.text('“加一层”'), findsOneWidget);
    await t.tap(find.byKey(const Key('voice-retry')));
    await t.pumpAndSettle();
    expect(backend.said.map((s) => s.text), ['加一层', '加一层']);
    expect(find.text('好的。'), findsOneWidget);
  });

  testWidgets('T17: thinking can be cancelled, and its answer is dropped',
      (t) async {
    final backend = SlowBackend();
    final repos = _SlowMock(backend);
    await pump(t, repos);
    await t.tap(orb);
    await t.pump();
    await t.enterText(find.byKey(const Key('voice-input')), '设计整栋房子');
    await t.testTextInput.receiveAction(TextInputAction.send);
    await t.pump();
    expect(find.byKey(const Key('voice-progress')), findsOneWidget);
    await t.pump(const Duration(seconds: 12));
    expect(
        t.widget<Text>(find.byKey(const Key('voice-progress'))).data,
        contains('12 秒'));
    await t.tap(find.byKey(const Key('voice-cancel')));
    await t.pump();
    expect(find.text('停下了'), findsWidgets);
    backend.pending.single.complete(const VoiceTurn(reply: '设计好了。'));
    await t.pumpAndSettle();
    expect(find.text('设计好了。'), findsNothing);
  });

  testWidgets(
      'T17, T15: a batch cut off half way can be undone, and a change stays '
      'until the next touch', (t) async {
    final backend = ScriptedBackend([
      act('t1', [
        ('design.add_floor', <String, Object?>{}),
      ]),
      const ApiFailure(ApiCodes.network),
    ]);
    final host = await editor(t, VoiceMock(backend));
    await type(t, '加一层再加个房间');
    expect(host.document.floors, hasLength(2));
    expect(find.text('现在连不上服务器，请再试一次'), findsWidgets);
    // It stays: a change is not put away by a timer.
    await t.pump(const Duration(seconds: 10));
    expect(find.byKey(const Key('voice-undo')), findsOneWidget);
    await t.tap(find.byKey(const Key('voice-undo')));
    await t.pumpAndSettle();
    expect(host.document.floors, hasLength(1));
  });

  testWidgets('T15: a change stays until the user does the next thing',
      (t) async {
    final backend = ScriptedBackend([
      act('t1', [
        ('design.add_floor', <String, Object?>{}),
      ]),
      const VoiceTurn(reply: '加好了。'),
    ]);
    await editor(t, VoiceMock(backend));
    await type(t, '加一层');
    await t.pump(const Duration(seconds: 20));
    expect(find.text('加好了。'), findsOneWidget);
    expect(find.byKey(const Key('voice-undo')), findsOneWidget);
    // A touch on the page is the next thing.
    await t.tapAt(const Offset(100, 300));
    await t.pumpAndSettle();
    expect(find.text('加好了。'), findsNothing);
  });

  testWidgets('W6: only asking changes nothing, so there is no undo',
      (t) async {
    final backend = ScriptedBackend([
      act('t1', [
        ('design.describe', <String, Object?>{}),
      ]),
      const VoiceTurn(reply: '一层。'),
    ]);
    await editor(t, VoiceMock(backend));
    await type(t, '有几层');
    expect(find.text('一层。'), findsOneWidget);
    expect(find.byKey(const Key('voice-undo')), findsNothing);
  });

  testWidgets('T16: asking first names the room and the size; the first time '
      'it offers the choice', (t) async {
    VoiceSettings.instance.askChosen = false;
    final backend = ScriptedBackend([
      act('t1', [
        ('design.add_room',
            {'type': 'bedroom', 'where': 'southwest', 'w_mm': 3000, 'd_mm': 4000}),
      ]),
      const VoiceTurn(reply: '好了。'),
      act('t2', [
        ('design.add_room',
            {'type': 'kitchen', 'where': 'northeast', 'w_mm': 3000, 'd_mm': 3000}),
      ]),
      const VoiceTurn(reply: '好了。'),
    ]);
    await editor(t, VoiceMock(backend));
    await type(t, '西南角加一间三乘四的卧室', settle: false);
    expect(find.byKey(const Key('voice-confirm')), findsOneWidget);
    expect(find.text('卧室 · 3 米 × 4 米'), findsOneWidget);
    await t.tap(find.byKey(const Key('voice-ask-always')));
    await t.pumpAndSettle();
    expect(VoiceSettings.instance.askChosen, isTrue);
    expect(VoiceSettings.instance.askBeforeChanges, isTrue);
    // Chosen: from now on a plain confirm.
    await type(t, '东北角加个厨房', settle: false);
    expect(find.byKey(const Key('voice-ask-always')), findsNothing);
    expect(find.text('厨房 · 3 米 × 3 米'), findsOneWidget);
    await t.tap(find.byKey(const Key('voice-confirm-yes')));
    await t.pumpAndSettle();
    expect(find.text('好了。'), findsOneWidget);
  });

  group('listening', () {
    testWidgets('T35: a sentence being heard can be dropped', (t) async {
      final backend = ScriptedBackend([]);
      await pump(t, SpeakingMock(backend, '一层'), audio: FakeAudio());
      await t.tap(orb);
      await t.pump();
      await t.tap(find.byKey(const Key('voice-listen-cancel')));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('orb-listening')), findsNothing);
      expect(backend.said, isEmpty);
    });

    testWidgets('T35: silence gives up after a few seconds and says so',
        (t) async {
      final backend = ScriptedBackend([]);
      await pump(t, SpeakingMock(backend, '一层'), audio: SilentAudio());
      await t.tap(orb);
      await t.pump();
      await t.pump(const Duration(seconds: 7));
      expect(find.byKey(const Key('orb-listening')), findsNothing);
      expect(find.text('没听到声音'), findsOneWidget);
      expect(backend.said, isEmpty);
      // The note goes away by itself.
      await t.pump(const Duration(seconds: 5));
      expect(find.text('没听到声音'), findsNothing);
    });

    testWidgets('T35: "didn\'t catch that" goes away by itself', (t) async {
      await pump(t, SpeakingMock(ScriptedBackend([]), ''), audio: FakeAudio());
      await t.tap(orb);
      await t.pump();
      await t.tap(orb);
      await t.pump(const Duration(milliseconds: 300));
      expect(find.text('没听清，请再说一次'), findsOneWidget);
      await t.pump(const Duration(seconds: 5));
      expect(find.text('没听清，请再说一次'), findsNothing);
    });

    testWidgets('T35: a microphone in use says why', (t) async {
      await pump(t, SpeakingMock(ScriptedBackend([]), 'x'), audio: BusyAudio());
      await t.tap(orb);
      await t.pump();
      expect(find.text('麦克风正被别的应用或通话占用'), findsOneWidget);
      expect(find.byKey(const Key('orb-listening')), findsNothing);
    });

    testWidgets('W7: leaving the page drops what was being said', (t) async {
      final backend = ScriptedBackend([]);
      await pump(t, SpeakingMock(backend, '一层'), audio: FakeAudio());
      await t.tap(orb);
      await t.pump();
      navigator.currentState!.push(MaterialPageRoute<void>(
          builder: (_) => const VoicePage(child: Text('other'))));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('orb-listening')), findsNothing);
      expect(backend.said, isEmpty);
    });
  });

  group('T6: which languages voice hears', () {
    testWidgets('the first tap in Chinese says so, with typing a tap away',
        (t) async {
      final audio = FakeAudio();
      await pump(t, SpeakingMock(ScriptedBackend([]), 'x'),
          audio: audio, prefs: {'voice-lang-seen': false});
      await t.tap(orb);
      await t.pump();
      expect(find.text('语音现在只听得懂哈萨克语'), findsOneWidget);
      expect(audio.log, isEmpty, reason: 'not listening yet');
      await t.tap(find.byKey(const Key('voice-languages-type')));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('voice-input')), findsOneWidget);
      expect((await SharedPreferences.getInstance()).getBool('voice-lang-seen'),
          isTrue);
      // Said once: the next tap listens.
      await t.tap(orb);
      await t.pump();
      await t.tap(orb);
      await t.pump();
      expect(find.byKey(const Key('voice-languages')), findsNothing);
    });

    testWidgets('in Kazakh it just listens', (t) async {
      appLang = AppLang.kk;
      final audio = FakeAudio();
      await pump(t, SpeakingMock(ScriptedBackend([]), 'x'),
          audio: audio, prefs: {'voice-lang-seen': false});
      await t.tap(orb);
      await t.pump();
      expect(find.byKey(const Key('voice-languages')), findsNothing);
      expect(audio.log, ['record']);
    });
  });
}

class _SlowMock extends VoiceMock {
  _SlowMock(this.slow) : super(ScriptedBackend([]));
  final SlowBackend slow;

  @override
  Future<VoiceTurn> say(
          {required String sessionId,
          required String text,
          required bool spoken,
          required Map<String, Object?> context}) =>
      slow.say(
          sessionId: sessionId, text: text, spoken: spoken, context: context);
}

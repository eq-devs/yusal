import 'dart:async';
import 'package:flutter/foundation.dart';
import '../support/mock/backend.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/features/voice/repository/voice_repository.dart';
import 'package:yusal/features/shared/model/models.dart';
import '../support/mock/mock_backend.dart';
import 'package:yusal/features/voice/model/action.dart';
import 'package:yusal/features/voice/state/executor.dart';
import 'package:yusal/features/voice/state/registry.dart';
import 'package:yusal/features/voice/state/screen.dart';
import 'package:yusal/features/voice/repository/speech.dart';
import 'package:yusal/features/voice/state/session.dart' show VoiceSession;
import 'package:yusal/features/voice/widgets/voice_overlay.dart';

import 'package:yusal/service/api/api_failure.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/voice/offline_speech.dart';
import 'package:yusal/service/voice/voice_settings.dart';

import 'read_aloud_test.dart' show FakeSpeech;
import 'session_test.dart' show ScriptedBackend, act;
import 'package:yusal/features/shared/brand/yicon.dart';

/// A page the assistant can act on, so its orb shows.
class VoicePage extends StatefulWidget {
  const VoicePage({super.key, this.child = const Text('page')});
  final Widget child;
  @override
  State<VoicePage> createState() => _VoicePageState();
}

class _VoicePageState extends State<VoicePage> with VoiceScreen {
  @override
  String get screenId => 'test';
  @override
  Widget build(BuildContext context) => Scaffold(body: widget.child);
}

/// A backend that also serves voice, as the real one does.
class VoiceMock extends MockBackend implements VoiceBackend {
  /// Signed in, as the orb is only there for someone who is.
  VoiceMock(this.inner, {bool signedIn = true})
      : super(latency: Duration.zero, seed: false) {
    accounts['me'] = Account(
        id: 'me',
        phone: '',
        displayName: 'Me',
        createdAt: DateTime.utc(2026, 11));
    if (signedIn) signInAs('me');
  }
  final ScriptedBackend inner;

  @override
  Future<VoiceTurn> say(
          {required String sessionId,
          required String text,
          required bool spoken,
          required Map<String, Object?> context}) =>
      inner.say(
          sessionId: sessionId, text: text, spoken: spoken, context: context);

  @override
  Future<VoiceTurn> results(
          {required String turnId,
          required List<Map<String, Object?>> results,
          required Map<String, Object?> context}) =>
      inner.results(turnId: turnId, results: results, context: context);
}

/// A backend that also does speech: every recording says [text].
class SpeakingMock extends VoiceMock implements SpeechBackend {
  SpeakingMock(super.inner, this.text);
  final String text;

  @override
  Future<String> transcribe(Uint8List wav) async => text;
}

/// The speech service does not answer.
class DeafMock extends SpeakingMock {
  DeafMock(ScriptedBackend inner) : super(inner, '');
  @override
  Future<String> transcribe(Uint8List wav) async =>
      throw const ApiFailure(ApiCodes.voiceUpstream);
}

class FakeAudio implements AudioDevice {
  FakeAudio({this.allowed = true, Stream<double>? levels})
      : _levels = levels;
  final Stream<double>? _levels;
  final bool allowed;
  final log = <String>[];

  @override
  Future<bool> startRecording() async {
    log.add('record');
    return allowed;
  }

  @override
  Future<Uint8List?> stopRecording() async => Uint8List(4);

  @override
  Stream<double> get levels => _levels ?? Stream.value(0.8);

  @override
  Future<void> dispose() async => log.add('dispose');
}

void main() {
  final navigator = GlobalKey<NavigatorState>();
  // Agreed already; the tests below ask for it.
  setUp(() => VoiceSettings.instance.consented = true);

  Future<void> pump(WidgetTester t, VoiceMock repos,
          {bool enabled = true, AudioDevice? audio}) =>
      t.pumpWidget(ProviderScope(
          child: MaterialApp(
              navigatorKey: navigator,
              builder: (context, child) => VoiceHost(
                  navigator: navigator,
                  repos: voiceRepos(repos),
                  voice: repos,
                  enabled: enabled,
                  audio: audio,
                  child: child!),
              home: const VoicePage())));

  testWidgets('nothing is heard or sent before the user agrees, and once is enough',
      (t) async {
    SharedPreferences.setMockInitialValues(
        {'voice-intro-seen': true, 'voice-lang-seen': true});
    VoiceSettings.instance.consented = false;
    final backend = ScriptedBackend([const VoiceTurn(reply: 'ok')]);
    final audio = FakeAudio();
    await pump(t, SpeakingMock(backend, '加一扇窗'), audio: audio);
    await t.pump();

    // Not now: the microphone stays off.
    await t.tap(find.byKey(const Key('voice-button')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('voice-consent')), findsOneWidget);
    await t.tap(find.byKey(const Key('voice-consent-no')));
    await t.pumpAndSettle();
    expect(audio.log, isNot(contains('record')));
    expect(VoiceSettings.instance.consented, isFalse);

    // Agree: it listens, and does not ask again.
    await t.tap(find.byKey(const Key('voice-button')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('voice-consent-yes')));
    await t.pump(const Duration(milliseconds: 100));
    expect(audio.log, contains('record'));
    expect(VoiceSettings.instance.consented, isTrue);
    expect((await SharedPreferences.getInstance()).getBool('voice-consent'),
        isTrue);
    await t.tap(find.byKey(const Key('voice-button')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('voice-consent')), findsNothing);
    expect(backend.said.map((s) => s.text), ['加一扇窗']);
  });

  testWidgets('a page that asks the orb to listen waits for the yes too',
      (t) async {
    SharedPreferences.setMockInitialValues(
        {'voice-intro-seen': true, 'voice-lang-seen': true});
    VoiceSettings.instance.consented = false;
    final backend = ScriptedBackend([const VoiceTurn(reply: 'ok')]);
    final audio = FakeAudio();
    await pump(t, SpeakingMock(backend, '加一扇窗'), audio: audio);
    await t.pump();
    VoiceSession.current!.listen();
    await t.pumpAndSettle();
    expect(find.byKey(const Key('voice-consent')), findsOneWidget);
    // While it asks, and after a tap beside it: no sound, no words.
    expect(audio.log, isNot(contains('record')));
    await t.tapAt(const Offset(5, 5));
    await t.pumpAndSettle();
    expect(audio.log, isNot(contains('record')));
    expect(backend.said, isEmpty);
    expect(VoiceSettings.instance.consented, isFalse);
  });

  testWidgets('a typed request waits for the yes, and "no" keeps the words',
      (t) async {
    SharedPreferences.setMockInitialValues(
        {'voice-intro-seen': true, 'voice-lang-seen': true});
    VoiceSettings.instance.consented = false;
    final backend = ScriptedBackend(
        [const VoiceTurn(reply: 'ok'), const VoiceTurn(reply: 'ok')]);
    await pump(t, VoiceMock(backend));
    await t.pump();
    final input = find.byKey(const Key('voice-input'));
    await t.tap(find.byKey(const Key('voice-button')));
    await t.pump();
    await t.enterText(input, '加一扇窗');
    await t.testTextInput.receiveAction(TextInputAction.send);
    await t.pumpAndSettle();
    expect(find.byKey(const Key('voice-consent')), findsOneWidget);
    // The field lies over dialogs: it is away while this one asks.
    expect(input, findsNothing);
    // Put away by a tap beside it: no answer is not a yes.
    await t.tapAt(const Offset(5, 5));
    await t.pumpAndSettle();
    expect(backend.said, isEmpty);
    expect(VoiceSettings.instance.consented, isFalse);
    expect(t.widget<TextField>(input).controller!.text, '加一扇窗');

    Future<void> send() async {
      await t.showKeyboard(input);
      await t.testTextInput.receiveAction(TextInputAction.send);
      await t.pumpAndSettle();
    }

    await send();
    await t.tap(find.byKey(const Key('voice-consent-yes')));
    await t.pumpAndSettle();
    expect(backend.said.map((s) => s.text), ['加一扇窗']);

    await t.longPress(find.byKey(const Key('voice-button')));
    await t.pumpAndSettle();
    await t.enterText(input, '加一扇门');
    await send();
    expect(find.byKey(const Key('voice-consent')), findsNothing);
    expect(backend.said.map((s) => s.text), ['加一扇窗', '加一扇门']);
  });

  testWidgets('the question says what goes, to whom and where, in every language',
      (t) async {
    final before = appLang;
    addTearDown(() => appLang = before);
    VoiceSettings.instance.consented = false;
    for (final (lang, usa) in [
      (AppLang.zh, '美国'),
      (AppLang.kk, 'АҚШ'),
      (AppLang.ru, 'США'),
      (AppLang.en, 'USA'),
      (AppLang.ky, 'АКШ'),
      (AppLang.uz, 'AQSh'),
    ]) {
      appLang = lang;
      await pump(t, VoiceMock(ScriptedBackend([])));
      await t.pump();
      final asked = voiceConsent(navigator.currentContext!);
      await t.pumpAndSettle();
      final said = t
          .widget<Text>(find.byKey(const Key('voice-consent-text')))
          .data!;
      expect(said, allOf(contains(usa), contains('Anthropic')),
          reason: lang.name);
      expect(find.byKey(const Key('voice-consent-policy')), findsOneWidget);
      await t.tap(find.byKey(const Key('voice-consent-no')));
      await t.pumpAndSettle();
      expect(await asked, isFalse);
    }
  });

  testWidgets('a speech service that is down offers the phone', (t) async {
    final model = OfflineSpeech.standard = FakeSpeech('x');
    addTearDown(() {
      OfflineSpeech.standard = null;
      VoiceSettings.instance.stt = SttEngine.server;
    });
    await pump(t, DeafMock(ScriptedBackend([])), audio: FakeAudio());
    await t.pump();
    await t.tap(find.byKey(const Key('voice-button')));
    await t.pump(const Duration(milliseconds: 100));
    await t.tap(find.byKey(const Key('voice-button')));
    await t.pump(const Duration(milliseconds: 500));
    await t.tap(find.byKey(const Key('voice-pill')));
    await t.pump(const Duration(milliseconds: 500));
    expect(find.byKey(const Key('voice-download')), findsOneWidget);
    model.phase = const VoiceModelStatus(VoiceModelPhase.installed);
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    expect(find.byKey(const Key('voice-download')), findsNothing);
    expect(VoiceSettings.instance.stt, SttEngine.device);
    expect(find.byKey(const Key('voice-pill')), findsNothing);
  });

  testWidgets('typing a request shows what was done and the reply', (t) async {
    final backend = ScriptedBackend([
      act('t1', [
        ('nav.tab', {'tab': 'me'})
      ]),
      const VoiceTurn(
          reply: '这里没有主页面。',
          options: ['回到首页', '算了'],
          brief: {'width_m': 12, 'depth_m': 13.5, 'floors': 2}),
      const VoiceTurn(reply: '好的。'),
    ]);
    await pump(t, VoiceMock(backend));
    await t.pump();
    expect(find.byKey(const Key('voice-bar')), findsNothing);
    expect(find.byKey(const Key('voice-input')), findsNothing);

    // Without speech the orb opens a text field.
    await t.tap(find.byKey(const Key('voice-button')));
    await t.pump();
    await t.enterText(find.byKey(const Key('voice-input')), '打开我的');
    await t.testTextInput.receiveAction(TextInputAction.send);
    await t.pumpAndSettle();

    // The outcome is a bubble; tapping it shows the steps that ran.
    expect(find.text('这里没有主页面。'), findsOneWidget);
    await t.tap(find.text('这里没有主页面。'));
    await t.pumpAndSettle();
    // The step ran and failed (no shell here): it is listed with its name.
    expect(find.text('切换主页面'), findsOneWidget);
    expect(find.byIcon(YIcons.alert), findsOneWidget);
    // Nothing changed a design, so there is nothing to undo.
    expect(find.byKey(const Key('voice-undo')), findsNothing);

    // What is known of the house so far goes with the question, and
    // leaves with it.
    expect(t.widget<Text>(find.byKey(const Key('voice-brief'))).data,
        briefLine(const {'width_m': 12, 'depth_m': 13.5, 'floors': 2}));
    expect(briefLine(const {'width_m': 12, 'depth_m': 13.5, 'floors': 2}),
        startsWith('12 × 13.5 '));
    expect(briefLine(const {'notes': '老人房在一楼'}), '');

    // An offered answer is sent as the next sentence.
    await t.tap(find.text('算了'));
    await t.pumpAndSettle();
    expect(backend.said.map((s) => s.text), ['打开我的', '算了']);
    expect(find.text('好的。'), findsOneWidget);
    expect(find.byKey(const Key('voice-brief')), findsNothing);

    // A short outcome stands beside the orb.
    expect(find.text('好的。'), findsOneWidget);
    final orb = t.getRect(find.byKey(const Key('voice-button')));
    final bubble = t.getRect(find.byKey(const Key('voice-bar')));
    expect(bubble.right, lessThan(orb.left));
    expect(bubble.bottom, greaterThan(orb.top));
    // A short answer is a small bubble, not a bar across the screen.
    expect(bubble.width, lessThan(200));
    // It said what happened: it goes away by itself, no close to find.
    await t.pump(const Duration(seconds: 3));
    expect(find.byKey(const Key('voice-bar')), findsOneWidget);
    await t.pump(const Duration(seconds: 2));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('voice-bar')), findsNothing);
  });

  testWidgets('a question or a long answer stays until it is closed',
      (t) async {
    final backend = ScriptedBackend([
      const VoiceTurn(reply: '要几层？', options: ['一层', '两层']),
      const VoiceTurn(
          reply: '这面墙是承重墙，拆掉以前要先在两边立柱子，再在上面加一根梁，'
              '梁的高度按跨度的十二分之一算，最好请结构工程师看一眼。'),
    ]);
    await pump(t, VoiceMock(backend));
    await t.pump();
    await t.tap(find.byKey(const Key('voice-button')));
    await t.pump();
    await t.enterText(find.byKey(const Key('voice-input')), '盖个房子');
    await t.testTextInput.receiveAction(TextInputAction.send);
    await t.pumpAndSettle();
    // It asked: the answer is the user's to give, however long it takes.
    await t.pump(const Duration(seconds: 30));
    expect(find.text('要几层？'), findsOneWidget);
    await t.tap(find.text('两层'));
    await t.pumpAndSettle();
    // Something to read stays to be read.
    await t.pump(const Duration(seconds: 30));
    expect(find.byKey(const Key('voice-bar')), findsOneWidget);
    await t.tap(find.byKey(const Key('voice-close')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('voice-bar')), findsNothing);
  });

  testWidgets('a spoken request is sent as heard and its reply shown as text',
      (t) async {
    final backend = ScriptedBackend([const VoiceTurn(reply: 'Жарайды.')]);
    final repos = SpeakingMock(backend, ' бір қабат қос ');
    final audio = FakeAudio();
    await pump(t, repos, audio: audio);
    await t.pump();

    // One tap listens: the pill says so and the orb shows stop.
    await t.tap(find.byKey(const Key('voice-button')));
    await t.pump();
    expect(find.byKey(const Key('voice-pill')), findsOneWidget);
    expect(find.byKey(const Key('orb-listening')), findsOneWidget);
    expect(backend.said, isEmpty);
    // The next sends what was said.
    await t.tap(find.byKey(const Key('voice-button')));
    await t.pumpAndSettle();

    expect(
        backend.said.map((s) => (s.text, s.spoken)), [('бір қабат қос', true)]);
    expect(find.text('Жарайды.'), findsOneWidget);
    expect(find.byKey(const Key('orb-listening')), findsNothing);
    // Nothing is read aloud.
    expect(audio.log, ['record']);

    // A long press types instead, with the microphone a tap away.
    await t.longPress(find.byKey(const Key('voice-button')));
    await t.pump();
    expect(find.byKey(const Key('voice-input')), findsOneWidget);
    expect(find.byKey(const Key('voice-mic')), findsOneWidget);

    await t.pumpWidget(const ProviderScope(child: SizedBox()));
    expect(audio.log.last, 'dispose');
  });

  testWidgets('a pause after speaking sends the sentence', (t) async {
    final backend = ScriptedBackend([const VoiceTurn(reply: 'Жарайды.')]);
    final repos = SpeakingMock(backend, 'бір қабат қос');
    final mic = StreamController<double>();
    await pump(t, repos, audio: FakeAudio(levels: mic.stream));
    await t.pump();
    await t.tap(find.byKey(const Key('voice-button')));
    await t.pump();
    // Quiet before speaking does not send.
    mic.add(0.05);
    await t.pump(const Duration(seconds: 3));
    expect(find.byKey(const Key('orb-listening')), findsOneWidget);
    mic.add(0.7);
    await t.pump(const Duration(milliseconds: 500));
    mic.add(0.05);
    await t.pump(const Duration(milliseconds: 800));
    expect(backend.said, isEmpty);
    await t.pump(const Duration(seconds: 1));
    await t.pumpAndSettle();
    expect(backend.said.map((s) => s.text), ['бір қабат қос']);
    expect(find.text('Жарайды.'), findsOneWidget);
    unawaited(mic.close());
  });

  testWidgets('listening can turn into typing', (t) async {
    final backend = ScriptedBackend([]);
    await pump(t, SpeakingMock(backend, 'x'), audio: FakeAudio());
    await t.pump();
    await t.tap(find.byKey(const Key('voice-button')));
    await t.pump();
    await t.tap(find.byKey(const Key('voice-keyboard')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('voice-input')), findsOneWidget);
    expect(find.byKey(const Key('orb-listening')), findsNothing);
    expect(backend.said, isEmpty);
  });

  testWidgets('speech says why it cannot go on, and typing has no mic',
      (t) async {
    final backend = ScriptedBackend([]);
    await pump(t, SpeakingMock(backend, ''), audio: FakeAudio());
    await t.pump();
    await t.tap(find.byKey(const Key('voice-button')));
    await t.pump();
    await t.tap(find.byKey(const Key('voice-button')));
    await t.pumpAndSettle();
    expect(find.text('没听清，请再说一次'), findsOneWidget);
    expect(backend.said, isEmpty);

    await t.pumpWidget(const ProviderScope(child: SizedBox()));
    await pump(t, SpeakingMock(backend, 'x'), audio: FakeAudio(allowed: false));
    await t.pump();
    await t.tap(find.byKey(const Key('voice-button')));
    await t.pump();
    expect(find.text('请在系统设置里允许使用麦克风'), findsOneWidget);
    expect(find.byKey(const Key('orb-listening')), findsNothing);

    // No audio device, or a backend without speech: typed only.
    await t.pumpWidget(const ProviderScope(child: SizedBox()));
    await pump(t, SpeakingMock(backend, 'x'));
    await t.pump();
    await t.tap(find.byKey(const Key('voice-button')));
    await t.pump();
    expect(find.byKey(const Key('voice-input')), findsOneWidget);
    expect(find.byKey(const Key('voice-mic')), findsNothing);
  });

  testWidgets('a failure says what to do', (t) async {
    await pump(t, VoiceMock(ScriptedBackend([Exception('offline')])));
    await t.pump();
    await t.tap(find.byKey(const Key('voice-button')));
    await t.pump();
    await t.enterText(find.byKey(const Key('voice-input')), '你好');
    await t.testTextInput.receiveAction(TextInputAction.send);
    await t.pumpAndSettle();
    expect(find.text('现在连不上服务器，请再试一次'), findsOneWidget);
  });

  testWidgets('nothing shows when voice is off, on desktop, or unserved',
      (t) async {
    await pump(t, VoiceMock(ScriptedBackend([])), enabled: false);
    await t.pump();
    expect(find.byKey(const Key('voice-button')), findsNothing);

    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    await t.pumpWidget(const ProviderScope(child: SizedBox()));
    await pump(t, VoiceMock(ScriptedBackend([])));
    await t.pump();
    expect(find.byKey(const Key('voice-button')), findsNothing);
    debugDefaultTargetPlatformOverride = null;

    await t.pumpWidget(const ProviderScope(child: SizedBox()));
    await t.pumpWidget(ProviderScope(
        child: MaterialApp(
            navigatorKey: navigator,
            builder: (context, child) => VoiceHost(
                navigator: navigator,
                repos: voiceRepos(
                    MockBackend(latency: Duration.zero, seed: false)),
                voice: ScriptedBackend(const []),
                child: child!),
            home: const Scaffold())));
    await t.pump();
    expect(find.byKey(const Key('voice-button')), findsNothing);
  });

  testWidgets('the orb is there only for someone signed in', (t) async {
    final repos = VoiceMock(ScriptedBackend([]), signedIn: false);
    await pump(t, repos);
    await t.pump();
    expect(find.byKey(const Key('voice-button')), findsNothing);
    repos.signInAs('me');
    await t.pump();
    expect(find.byKey(const Key('voice-button')), findsOneWidget);
    // At rest the orb says what a tap does.
    expect(find.byKey(const Key('orb-rest')), findsOneWidget);
    repos.signInAs(null);
    await t.pump();
    expect(find.byKey(const Key('voice-button')), findsNothing);
  });

  testWidgets('the orb introduces itself until it is first used', (t) async {
    SharedPreferences.setMockInitialValues({});
    final backend = ScriptedBackend([const VoiceTurn(reply: '好的。')]);
    await pump(t, VoiceMock(backend));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('voice-intro')), findsOneWidget);
    expect(find.textContaining('点一下'), findsOneWidget);
    // An example on the card is sent as a sentence, and the card is gone
    // for good.
    final example = find.descendant(
        of: find.byKey(const Key('voice-intro')),
        matching: find.byType(ActionChip));
    expect(example, findsWidgets);
    await t.tap(example.first);
    await t.pumpAndSettle();
    expect(backend.said, hasLength(1));
    expect(find.byKey(const Key('voice-intro')), findsNothing);
    expect((await SharedPreferences.getInstance()).getBool('voice-intro-seen'),
        isTrue);

    await t.pumpWidget(const ProviderScope(child: SizedBox.shrink()));
    await pump(t, VoiceMock(ScriptedBackend([])));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('voice-button')), findsOneWidget);
    expect(find.byKey(const Key('voice-intro')), findsNothing);
  });

  testWidgets('the introduction waits while a page is open over the tabs',
      (t) async {
    SharedPreferences.setMockInitialValues({});
    await pump(t, VoiceMock(ScriptedBackend([])));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('voice-intro')), findsOneWidget);
    // A cooperation or a demand opened from a tab: its buttons stay clear.
    navigator.currentState!.push(MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('page'))));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('voice-intro')), findsNothing);
    navigator.currentState!.pop();
    await t.pumpAndSettle();
    expect(find.byKey(const Key('voice-intro')), findsOneWidget);
  });

  testWidgets('the sign-in page has no orb over its buttons', (t) async {
    await pump(t, VoiceMock(ScriptedBackend([])));
    await t.pump();
    expect(find.byKey(const Key('voice-button')), findsOneWidget);

    // What the sign-in page does while it is open.
    VoiceSlot.hidden.value++;
    await t.pump();
    expect(find.byKey(const Key('voice-button')), findsNothing);

    VoiceSlot.hidden.value--;
    await t.pump();
    expect(find.byKey(const Key('voice-button')), findsOneWidget);
  });

  testWidgets('an outbound action asks first and runs only on confirm',
      (t) async {
    var ran = 0;
    final registry = ActionRegistry([
      AppAction(
          id: 'test.send',
          title: const L3('发送消息', 'Хабар жіберу', 'Отправить сообщение', 'Send a message'),
          examples: const L3('发送', 'Жібер', 'Отправь', 'Send'),
          risk: Risk.outbound,
          run: (_, __) async {
            ran++;
            return const ActionResult.ok();
          })
    ]);
    await t.pumpWidget(ProviderScope(
        child: MaterialApp(navigatorKey: navigator, home: const Scaffold())));
    final executor = ActionExecutor(registry,
        confirm: (a, args) =>
            confirmAction(navigator.currentContext!, a, args));
    final ctx = ActionContext(
        repos: voiceRepos(MockBackend(latency: Duration.zero, seed: false)),
        loggedIn: true);

    for (final (button, code, count) in [
      ('取消', ActionCodes.declined, 0),
      ('确认', null, 1)
    ]) {
      final result = executor.run('test.send', {}, ctx, source: Source.voice);
      await t.pumpAndSettle();
      expect(find.text('发送消息'), findsOneWidget);
      expect(ran, count == 1 ? 0 : ran, reason: 'not before the answer');
      await t.tap(find.text(button));
      await t.pumpAndSettle();
      expect((await result).code, code);
      expect(ran, count);
    }
  });
}

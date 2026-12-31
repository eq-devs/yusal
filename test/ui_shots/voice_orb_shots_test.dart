// The voice button in each of its states, in the app, for visual review
// (not run in CI).
// SHOTS_OUT=/path flutter test test/ui_shots/voice_orb_shots_test.dart
import '../support/test_scope.dart';
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/service/voice/voice_settings.dart';
import 'package:yusal/app.dart' show voiceAudio;
import 'package:yusal/features/voice/repository/speech.dart';
import 'package:yusal/features/voice/repository/voice_repository.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/storage/project_store.dart';
import '../support/mock/mock_backend.dart';
import '../support/mock/mock_clock.dart';
import '../support/mock/mock_seed.dart';

import '../storage_test.dart' show MemoryFiles;
import 'editor_shots_test.dart' show loadFont;
import '../voice/read_aloud_test.dart' show FakeReader, FakeSpeech;
import 'package:yusal/service/voice/read_aloud.dart';
import 'package:yusal/service/voice/offline_speech.dart';

class _Voice extends MockBackend implements VoiceBackend, SpeechBackend {
  _Voice()
      : super(
            clock: MockClock(DateTime.utc(2026, 12, 16, 9)),
            latency: Duration.zero,
            autoReviewDelay: Duration.zero);
  Completer<VoiceTurn> next = Completer();
  @override
  Future<String> transcribe(Uint8List wav) async => '盖一栋 10×12 的两层房子';
  @override
  Future<VoiceTurn> say(
          {required String sessionId,
          required String text,
          required bool spoken,
          required Map<String, Object?> context}) =>
      next.future;
  @override
  Future<VoiceTurn> results(
          {required String turnId,
          required List<Map<String, Object?>> results,
          required Map<String, Object?> context}) =>
      next.future;
}

class _Mic implements AudioDevice {
  final level = StreamController<double>.broadcast();
  @override
  Future<bool> startRecording() async => true;
  @override
  Future<Uint8List?> stopRecording() async => Uint8List(4);
  @override
  Stream<double> get levels => level.stream;
  @override
  Future<void> dispose() => level.close();
}

void main() {
  final out = Platform.environment['SHOTS_OUT'];
  final intro = Platform.environment['SHOTS_INTRO'] == '1';
  setUpAll(() async {
    await loadFont('Inter', [
      for (final w in [400, 500, 600, 700, 800]) 'assets/fonts/Inter-$w.otf'
    ]);
    await loadFont('InterDisplay', ['assets/fonts/InterDisplay-600.otf']);
    await loadFont('YusalIcons', ['assets/fonts/YusalIcons.ttf']);
    final flutter = Platform.environment['FLUTTER_ROOT']!;
    await loadFont('MaterialIcons', [
      '$flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf'
    ]);
    const cjk = '/usr/share/fonts/truetype/wqy/wqy-zenhei.ttc';
    if (File(cjk).existsSync()) await loadFont('Noto Sans SC', [cjk]);
  });

  testWidgets(skip: out == null, 'voice orb', (t) async {
    Directory(out!).createSync(recursive: true);
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    t.view.padding = const FakeViewPadding(top: 47, bottom: 34);
    t.view.viewPadding = const FakeViewPadding(top: 47, bottom: 34);
    addTearDown(t.view.reset);
    VoiceSettings.instance.consented = true;
    SharedPreferences.setMockInitialValues(
        {if (!intro) 'voice-intro-seen': true});
    appLang = AppLang.values.byName(Platform.environment['SHOTS_LANG'] ?? 'zh');
    ReadAloud.instance = FakeReader();
    OfflineSpeech.standard = FakeSpeech('');
    OfflineSpeech.accurate = FakeSpeech('');
    final mic = _Mic();
    voiceAudio = mic;
    final repos = _Voice()..signInAs(SeedIds.owner);
    final key = GlobalKey();
    await t.pumpWidget(RepaintBoundary(
        key: key,
        child: testApp(repos, store: ProjectStore(fileSystem: MemoryFiles()))));
    await t.pumpAndSettle();
    var shot = 0;
    Future<void> snap(String name, {bool settle = true}) async {
      await t.pump(const Duration(milliseconds: 350));
      final boundary = t.renderObject<RenderRepaintBoundary>(find.byKey(key));
      await t.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 3);
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        File('$out/${(++shot).toString().padLeft(2, '0')}_$name.png')
            .writeAsBytesSync(data!.buffer.asUint8List());
      });
    }

    final orb = find.byKey(const Key('voice-button'));
    if (intro) {
      await snap('intro');
      debugDefaultTargetPlatformOverride = null;
      return;
    }
    await snap('rest');
    // Pressed.
    final g = await t.startGesture(t.getCenter(orb));
    await t.pump(const Duration(milliseconds: 120));
    await snap('pressed');
    await g.up();
    await t.pump();
    // Listening, quiet, then loud.
    mic.level.add(0.1);
    await snap('listening_quiet');
    mic.level.add(0.9);
    await t.pump(const Duration(milliseconds: 60));
    await snap('listening_loud');
    // Sent: working.
    await t.tap(orb);
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    await snap('thinking');
    repos.next.complete(const VoiceTurn(reply: '好了，两层，10×12 米。'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    await snap('done');
    await t.pump(const Duration(seconds: 2));
    await snap('done_after');
    await t.tap(find.byKey(const Key('voice-close')));
    await t.pumpAndSettle();
    // A failure.
    final failing = repos.next = Completer();
    await t.tap(orb);
    await t.pump();
    mic.level.add(0.9);
    await t.pump(const Duration(milliseconds: 100));
    await t.tap(orb);
    await t.pump();
    failing.completeError(const SocketException('offline'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    await snap('failed');
    await t.pump(const Duration(seconds: 2));
    await t.tap(find.byKey(const Key('voice-close')));
    await t.pumpAndSettle();
    // Listening, then typing instead.
    await t.tap(orb);
    await t.pump();
    await t.tap(find.byKey(const Key('voice-keyboard')));
    await t.pump(const Duration(milliseconds: 400));
    await snap('typing');
    debugDefaultTargetPlatformOverride = null;
  });
}

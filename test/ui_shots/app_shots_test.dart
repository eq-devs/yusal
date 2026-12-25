// The app's main pages with the voice orb over them, for visual review
// (not run in CI).
// SHOTS_OUT=/path flutter test test/ui_shots/app_shots_test.dart
import '../support/test_scope.dart';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../support/mock/mock_backend.dart';
import '../support/mock/mock_clock.dart';
import '../support/mock/mock_seed.dart';
import 'package:yusal/features/voice/repository/voice_repository.dart';
import 'package:yusal/service/storage/project_store.dart';

import '../storage_test.dart' show MemoryFiles;
import 'editor_shots_test.dart' show loadFont;

class SeededVoice extends MockBackend implements VoiceBackend {
  SeededVoice()
      : super(
            clock: MockClock(DateTime.utc(2026, 11, 3, 9)),
            latency: Duration.zero,
            autoReviewDelay: Duration.zero);
  @override
  Future<VoiceTurn> say(
          {required String sessionId,
          required String text,
          required bool spoken,
          required Map<String, Object?> context}) async =>
      const VoiceTurn(reply: '好的。');
  @override
  Future<VoiceTurn> results(
          {required String turnId,
          required List<Map<String, Object?>> results,
          required Map<String, Object?> context}) async =>
      const VoiceTurn(reply: '好的。');
}

void main() {
  final out = Platform.environment['SHOTS_OUT'];
  setUpAll(() async {
    await loadFont('Inter', [
      for (final w in [400, 500, 600, 700, 800]) 'assets/fonts/Inter-$w.otf'
    ]);
    await loadFont('InterDisplay', ['assets/fonts/InterDisplay-600.otf']);
    await loadFont('YusalIcons', ['assets/fonts/YusalIcons.ttf']);
    await loadFont('JetBrainsMono', [
      'assets/fonts/JetBrainsMono-Regular.ttf',
      'assets/fonts/JetBrainsMono-SemiBold.ttf'
    ]);
    final flutter = Platform.environment['FLUTTER_ROOT']!;
    await loadFont('MaterialIcons', [
      '$flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf'
    ]);
    const cjk = '/usr/share/fonts/truetype/wqy/wqy-zenhei.ttc';
    if (File(cjk).existsSync()) await loadFont('Noto Sans SC', [cjk]);
  });

  testWidgets(skip: out == null, 'pages', (t) async {
    Directory(out!).createSync(recursive: true);
    t.view.physicalSize = const Size(412, 915);
    t.view.devicePixelRatio = 1;
    t.view.padding = const FakeViewPadding(top: 40, bottom: 24);
    t.view.viewPadding = const FakeViewPadding(top: 40, bottom: 24);
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({'voice-intro-seen': true});
    final repos = SeededVoice()..signInAs(SeedIds.owner);
    final key = GlobalKey();
    await t.pumpWidget(RepaintBoundary(
        key: key,
        child: testApp(repos, store: ProjectStore(fileSystem: MemoryFiles()))));
    await t.pumpAndSettle();
    var shot = 0;
    Future<void> snap(String name) async {
      await t.pump(const Duration(milliseconds: 400));
      final boundary = t.renderObject<RenderRepaintBoundary>(find.byKey(key));
      await t.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 2);
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        File('$out/${(++shot).toString().padLeft(2, '0')}_$name.png')
            .writeAsBytesSync(data!.buffer.asUint8List());
      });
    }

    await snap('tab_home');
    await openDiscover(t);
    await snap('tab_discover');
    Future<void> me() async {
      // Still open under a page it led to.
      if (find.byKey(const Key('me-sheet')).evaluate().isNotEmpty) return;
      await t.tap(find.byKey(const Key('me-button')).hitTestable().first);
      await t.pumpAndSettle();
    }

    // Me, on its sheet; what comes next is one of its rows.
    await me();
    await snap('me');
    await t.tap(find.byKey(const Key('me-vision')));
    await t.pumpAndSettle();
    await snap('vision');
    for (final id in ['schedule', 'plan', 'jobs']) {
      final card = find.byKey(Key('vision-preview-$id'));
      await Scrollable.ensureVisible(t.element(card), alignment: 0.5);
      await t.pumpAndSettle();
      if (id == 'schedule') await snap('vision_cards');
      await t.tap(card);
      await t.pumpAndSettle();
      await snap('vision_$id');
      t.state<NavigatorState>(find.byType(Navigator).first).pop();
      await t.pumpAndSettle();
    }
    t.state<NavigatorState>(find.byType(Navigator).first).pop();
    await t.pumpAndSettle();
    // Settings, a screen at a time.
    await me();
    await t.tap(find.byKey(const Key('me-settings')));
    await t.pumpAndSettle();
    await snap('settings');
    await t.tap(find.byKey(const Key('me-privacy')));
    await t.pumpAndSettle();
    await snap('settings_privacy');
    t.state<NavigatorState>(find.byType(Navigator).first).pop();
    await t.pumpAndSettle();
    await t.ensureVisible(find.byKey(const Key('me-delete-account')));
    await t.tap(find.byKey(const Key('me-delete-account')));
    await t.pumpAndSettle();
    await snap('delete_confirm');
    await t.tapAt(const Offset(10, 60));
    await t.pumpAndSettle();
    t.state<NavigatorState>(find.byType(Navigator).first).pop();
    await t.pumpAndSettle();
    // Signing out is last on the sheet.
    await t.tap(find.byKey(const Key('me-sign-out')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 90));
    await snap('sign_out_growing');
    await t.pumpAndSettle();
    await snap('sign_out_confirm');
    await t.tapAt(const Offset(10, 60));
    await t.pumpAndSettle();
    t.state<NavigatorState>(find.byType(Navigator).first).pop();
    await t.pumpAndSettle();
    // A conversation, with its input at the bottom.
    if (find.byTooltip('消息').evaluate().isEmpty) return;
    await t.tap(find.byTooltip('消息').first);
    await t.pumpAndSettle();
    final rows = find.byType(ListTile);
    if (rows.evaluate().isNotEmpty) {
      await t.tap(rows.first);
      await t.pumpAndSettle();
      await snap('chat');
      t.view.viewInsets = const FakeViewPadding(bottom: 300);
      await t.pumpAndSettle();
      await snap('chat_keyboard');
      t.view.viewInsets = FakeViewPadding.zero;
    }
  });
}

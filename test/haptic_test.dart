import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taptic_dev/taptic_dev.dart';
import 'package:yusal/service/haptics/haptic.dart';
import 'package:yusal/service/settings/settings.dart';

/// What reached the phone's haptic engine: a preset's name, or `pattern`.
List<String> _played() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('taptic_dev');
  final log = <String>[];
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(channel, (call) async {
    if (call.method == 'preset') {
      log.add(HapticPreset.values[call.arguments as int].name);
    } else if (call.method == 'pattern') {
      log.add('pattern');
    }
    return null;
  });
  addTearDown(() => TestDefaultBinaryMessengerBinding
      .instance.defaultBinaryMessenger
      .setMockMethodCallHandler(channel, null));
  return log;
}

void main() {
  test('each meaning plays its own haptic', () {
    final played = _played();
    Haptic.tick();
    Haptic.tap();
    Haptic.thud();
    Haptic.snap();
    Haptic.success();
    Haptic.warn();
    Haptic.error();
    expect(played, [
      'selection',
      'light',
      'medium',
      'rigid',
      'pattern',
      'pattern',
      'pattern',
    ]);
  });

  test('haptics are on until the user turns them off, and stay off', () async {
    SharedPreferences.setMockInitialValues({});
    await loadSettings();
    final played = _played();
    final container = ProviderContainer();
    addTearDown(container.dispose);
    expect(container.read(settingsProvider).haptics, isTrue);

    container.read(settingsProvider.notifier).setHaptics(false);
    expect(container.read(settingsProvider).haptics, isFalse);
    Haptic.tap();
    Haptic.success();
    HapticTicker(step: 1)
      ..update(0)
      ..update(3);
    expect(played, isEmpty);

    // The next launch reads the choice back.
    await Future<void>.delayed(Duration.zero);
    Haptic.enabled = true;
    await loadSettings();
    expect(Haptic.enabled, isFalse);
    expect(ProviderContainer().read(settingsProvider).haptics, isFalse);
  });

  test('turning haptics back on is answered with a tap', () {
    Haptic.enabled = false;
    final played = _played();
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(settingsProvider.notifier).setHaptics(true);
    expect(played, ['light']);
  });
}

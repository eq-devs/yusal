import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/service/settings/settings.dart';

/// What the app told the phone's launch screen: the theme names sent.
List<String> _told() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('yusal/theme');
  final log = <String>[];
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(channel, (call) async {
    if (call.method == 'set') log.add(call.arguments as String);
    return null;
  });
  addTearDown(() => TestDefaultBinaryMessengerBinding
      .instance.defaultBinaryMessenger
      .setMockMethodCallHandler(channel, null));
  return log;
}

void main() {
  test('the launch screen hears the saved theme at start', () async {
    final told = _told();
    SharedPreferences.setMockInitialValues({'house-theme': 'night'});
    await loadSettings();
    expect(told, ['night']);
  });

  test('a theme picked in the app reaches the next launch screen', () async {
    final told = _told();
    SharedPreferences.setMockInitialValues({});
    await loadSettings();
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(settingsProvider.notifier).setTheme(ThemeChoice.night);
    container.read(settingsProvider.notifier).setTheme(ThemeChoice.day);
    expect(told, ['auto', 'night', 'day']);
  });
}

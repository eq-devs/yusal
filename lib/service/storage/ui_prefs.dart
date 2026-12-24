import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:yusal/service/firebase_setup.dart';

/// How this phone likes its pages shown (the feed as a list or a grid),
/// kept in a Hive box of its own: it belongs to the phone, not to an
/// account, so signing out does not forget it. Storage that cannot open is
/// the same as nothing saved.
abstract final class UiPrefs {
  static const boxName = 'yusal_prefs';
  static Future<Box<dynamic>>? _opening;

  static Future<Box<dynamic>> _box() => _opening ??= () async {
        if (Hive.isBoxOpen(boxName)) return Hive.box<dynamic>(boxName);
        await Hive.initFlutter();
        return Hive.openBox<dynamic>(boxName);
      }();

  /// Opens the box in [dir] instead of the app's folder (tests).
  static void openIn(String dir) {
    Hive.init(dir);
    _opening = Hive.openBox<dynamic>(boxName);
  }

  /// Opens the box while the app starts, so a page can [peek] at how it
  /// was left before its first frame.
  static Future<void> load() => read('');

  /// What is kept under [key], without waiting: null until the box is
  /// open, as when nothing is saved.
  static Object? peek(String key) =>
      Hive.isBoxOpen(boxName) ? Hive.box<dynamic>(boxName).get(key) : null;

  static Future<Object?> read(String key) async {
    try {
      return (await _box()).get(key);
    } catch (e, s) {
      FirebaseSetup.report(e, s, where: 'ui_prefs.read', once: true);
      _opening = null;
      return null;
    }
  }

  static Future<void> write(String key, Object? value) async {
    try {
      await (await _box()).put(key, value);
    } catch (e, s) {
      FirebaseSetup.report(e, s, where: 'ui_prefs.write', once: true);
      _opening = null;
    }
  }
}

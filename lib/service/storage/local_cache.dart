import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:yusal/service/firebase_setup.dart';

/// What the server last answered for a few of my own lists (the profile's
/// published houses), kept in a Hive box so the profile shows them without
/// the network. Keys carry the account id, so another account on the same
/// phone never sees them. Storage that cannot open is the same as an empty
/// cache: the page then waits for the network as before.
abstract final class LocalCache {
  static const boxName = 'yusal_cache';
  static Future<Box<dynamic>>? _opening;

  static Future<Box<dynamic>> _box() => _opening ??= () async {
        if (Hive.isBoxOpen(boxName)) return Hive.box<dynamic>(boxName);
        await Hive.initFlutter();
        return Hive.openBox<dynamic>(boxName);
      }();

  /// Opens the cache in [dir] instead of the app's folder (tests).
  static void openIn(String dir) {
    Hive.init(dir);
    _opening = Hive.openBox<dynamic>(boxName);
  }

  /// The JSON saved under [key], or null.
  static Future<Object?> read(String key) async {
    try {
      return (await _box()).get(key);
    } catch (e, s) {
      FirebaseSetup.report(e, s, where: 'local_cache.read', once: true);
      _opening = null;
      return null;
    }
  }

  static Future<void> write(String key, Object? json) async {
    try {
      await (await _box()).put(key, json);
    } catch (e, s) {
      FirebaseSetup.report(e, s, where: 'local_cache.write', once: true);
      _opening = null;
    }
  }

  /// Forgets everything (sign-out, account deletion).
  static Future<void> clear() async {
    try {
      await (await _box()).clear();
    } catch (e, s) {
      FirebaseSetup.report(e, s, where: 'local_cache.clear', once: true);
      _opening = null;
    }
  }
}

import 'package:flutter/foundation.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:yusal/service/firebase_setup.dart';

/// Plan thumbnails of published houses, kept on the device by snapshot id.
/// A snapshot never changes, so a picture seen once is never downloaded
/// again. Cleared with the rest of the account's data at sign-out.
///
/// The box is lazy: opening it reads the ids, not the pictures.
abstract final class PictureCache {
  static const boxName = 'yusal_pictures';

  /// About 12 MB of thumbnails.
  static const kept = 300;
  static Future<LazyBox<Uint8List>>? _opening;

  // The browser keeps them itself.
  static bool get _off => kIsWeb;

  static Future<LazyBox<Uint8List>> _box() => _opening ??= () async {
        await Hive.initFlutter();
        return Hive.openLazyBox<Uint8List>(boxName);
      }();

  /// Opens the cache in [dir] instead of the app's folder (tests).
  static void openIn(String dir) {
    Hive.init(dir);
    _opening = Hive.openLazyBox<Uint8List>(boxName);
  }

  static Future<Uint8List?> read(String snapshotId) =>
      _try('read', (box) => box.get(snapshotId));

  static Future<void> write(String snapshotId, Uint8List bytes) =>
      _try<void>('write', (box) async {
        await box.put(snapshotId, bytes);
        // Ids start with the time they were made, and the box sorts them:
        // the oldest designs go first.
        final over = box.length - kept;
        if (over > 0) await box.deleteAll(box.keys.take(over).toList());
      });

  static Future<void> clear() => _try('clear', (box) => box.clear());

  /// Storage that fails is the same as an empty cache.
  static Future<T?> _try<T>(
      String what, Future<T?> Function(LazyBox<Uint8List> box) run) async {
    if (_off) return null;
    try {
      return await run(await _box());
    } catch (e, s) {
      FirebaseSetup.report(e, s, where: 'picture_cache.$what', once: true);
      _opening = null;
      return null;
    }
  }
}

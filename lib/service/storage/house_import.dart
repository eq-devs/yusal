import 'dart:typed_data';

import 'package:yusal/service/storage/design_file.dart';
import 'package:yusal/features/editor/engine/core/serialization/house_codec.dart';

/// The last version written as plain JSON, before `.uisal` files.
const _lastPlainVersion = 5;

/// A design file from outside the app: `.uisal`, or the plain JSON of
/// earlier versions, told apart by what is in it. The limits on size and
/// content are the same for both.
LoadResult loadImported(List<int> bytes) =>
    bytes.length > 1 && bytes[0] == 31 && bytes[1] == 139
        ? loadDesignFile(bytes)
        // ignore: avoid_redundant_argument_values, stays when the current moves
        : loadHouse(bytes, newest: _lastPlainVersion);

/// Whether [r] failed only because a later version of the app wrote it.
bool needsNewerApp(LoadResult r) =>
    r.failure?.errors.first.code == 'UNSUPPORTED_NEWER_VERSION';

Future<LoadResult> loadHouseStream(Stream<List<int>> source,
    {int? length}) async {
  LoadResult tooLarge() => const LoadResult.failure(LoadFailure(
      'file', [LoadError('FILE_TOO_LARGE', '', '文件超过 10 MiB，无法打开')]));
  if (length != null && length > maxHouseBytes) return tooLarge();
  final bytes = BytesBuilder(copy: false);
  await for (final chunk in source) {
    if (bytes.length + chunk.length > maxHouseBytes) return tooLarge();
    bytes.add(chunk);
  }
  return loadImported(bytes.takeBytes());
}

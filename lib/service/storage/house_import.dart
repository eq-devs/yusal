import 'dart:typed_data';

import 'package:yusal/service/storage/design_file.dart';
import 'package:yusal/features/editor/engine/core/serialization/house_codec.dart';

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
  return loadDesignFile(bytes.takeBytes());
}

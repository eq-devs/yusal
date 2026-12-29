import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart' show GZipDecoder, GZipEncoder, getCrc32;
import 'package:yusal/features/editor/engine/core/serialization/house_codec.dart';

/// Native and web storage expose the exact bytes for recovery and opening.
abstract interface class PackedDesignStorage {
  Future<Uint8List?> readPacked(String id);
}

/// A .uisal file is a gzip member containing compact UTF-8 design JSON.
Uint8List packDesign(String json) => packDesignBytes(utf8.encode(json));

Uint8List packDesignBytes(List<int> raw) {
  if (raw.length > maxHouseBytes) {
    throw const FormatException('Design too large');
  }
  final packed = const GZipEncoder().encodeBytes(raw, level: 3);
  if (packed.length > maxHouseBytes) {
    throw const FormatException('Export too large');
  }
  return packed;
}

List<int> unpackDesign(List<int> bytes) {
  if (bytes.length < 18 ||
      bytes.length > maxHouseBytes ||
      bytes[0] != 31 ||
      bytes[1] != 139 ||
      bytes[2] != 8) {
    throw const FormatException('Invalid .uisal file');
  }
  final trailer = ByteData.sublistView(
      Uint8List.fromList(bytes.sublist(bytes.length - 8)));
  final size = trailer.getUint32(4, Endian.little);
  if (size == 0 || size > maxHouseBytes) {
    throw const FormatException('Bad size');
  }
  final raw = const GZipDecoder().decodeBytes(bytes, maxOutputSize: size);
  if (raw.length != size ||
      getCrc32(raw) != trailer.getUint32(0, Endian.little)) {
    throw const FormatException('Damaged design');
  }
  return raw;
}

LoadResult loadDesignFile(List<int> bytes) {
  if (bytes.length > maxHouseBytes) {
    return const LoadResult.failure(LoadFailure(
        'file', [LoadError('FILE_TOO_LARGE', '', '文件超过 10 MiB')]));
  }
  const invalid = LoadResult.failure(
      LoadFailure('file', [LoadError('INVALID_FILE', '', '无法读取设计文件')]));
  try {
    return loadHouse(unpackDesign(bytes));
  } on FormatException {
    return invalid;
  } on RangeError {
    // A truncated gzip stream reads past its end.
    return invalid;
  }
}

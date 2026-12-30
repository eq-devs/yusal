import 'dart:convert';
import 'dart:typed_data';

import 'package:yusal/features/editor/engine/core/serialization/house_codec.dart';
import 'package:yusal/service/storage/design_file.dart';

/// Designs were kept as plain JSON (`document.house`, `house:<id>`) until
/// 2026-12-28. This turns one into what is kept now; the platforms read
/// the old copy, which stays as it is, and write the new one.

const _versions = 'versions.json';

/// The old design, put aside when a newer one with its id is here.
const _replacedVersion = 'version-before-uisal.uisal';

/// A design and what is kept beside it, by file name.
typedef StoredDesign = ({List<int>? document, Map<String, List<int>> sides});

/// What to write for [old] when [current] is already stored under its id.
/// A design already here is never replaced: the old one joins its
/// earlier versions.
({Uint8List? document, Map<String, List<int>> sides}) fromLegacy(
    StoredDesign old, StoredDesign current) {
  final here = current.document;
  final sides = <String, List<int>>{};
  final versions = [
    for (final v in here == null ? const [] : _list(current.sides[_versions])) v
  ];
  final known = {for (final v in versions) v['file']};
  for (final MapEntry(key: name, value: bytes) in old.sides.entries) {
    if (name == _versions) continue;
    if (_oldVersion.hasMatch(name)) {
      final packed = _pack(bytes);
      if (packed != null) sides[_newName(name)] = packed;
    } else if (here == null ||
        (name != 'trashed' && !current.sides.containsKey(name))) {
      sides[name] = bytes;
    }
  }
  for (final v in _list(old.sides[_versions])) {
    final file = _newName(v['file']! as String);
    if (sides.containsKey(file) && known.add(file)) {
      versions.add({...v, 'file': file});
    }
  }
  final document = old.document;
  final packed = document == null ? null : _pack(document);
  if (here != null && packed != null && !_same(document!, here)) {
    final at = _savedAt(document);
    if (at != null && known.add(_replacedVersion)) {
      sides[_replacedVersion] = packed;
      versions.add({'file': _replacedVersion, 'savedAt': at, 'keptAt': at});
    }
  }
  if (versions.isNotEmpty) {
    String kept(Map<String, Object?> v) =>
        (v['keptAt'] ?? v['savedAt']).toString();
    versions.sort((a, b) => kept(b).compareTo(kept(a)));
    sides[_versions] = utf8.encode(jsonEncode(versions));
  }
  return (document: here == null ? packed : null, sides: sides);
}

final _oldVersion = RegExp(r'^version-.*\.house$');

String _newName(String name) =>
    name.replaceFirst(RegExp(r'\.house$'), '.uisal');

/// Null when it is over the size limit, which could not be opened before
/// either.
Uint8List? _pack(List<int> bytes) {
  try {
    return packDesignBytes(bytes);
  } on FormatException {
    return null;
  }
}

List<Map<String, Object?>> _list(List<int>? bytes) {
  if (bytes == null) return const [];
  try {
    return [
      for (final v in jsonDecode(utf8.decode(bytes)) as List)
        if (v is Map && v['file'] is String && v['savedAt'] is String)
          v.cast<String, Object?>()
    ];
  } on FormatException {
    return const []; // A damaged list held no version that could be opened.
  }
}

bool _same(List<int> json, List<int> packed) {
  try {
    return utf8.decode(json) == utf8.decode(unpackDesign(packed));
  } on FormatException {
    return false;
  }
}

/// When the design was last changed; null when it is not a design.
String? _savedAt(List<int> bytes) {
  final loaded = loadHouse(bytes).document;
  return loaded?.meta.updatedAt;
}

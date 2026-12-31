import 'dart:collection';

/// A decoded house that notes every field its reader asks for, there or
/// not, under the path `schema_versions.dart` declares it by.
class ReadFields extends MapBase<String, Object?> {
  ReadFields(this.source, this.asked, this.pathOf, [this.at = '']);
  final Map<String, Object?> source;
  final Map<String, Set<String>> asked;
  final String Function(String at, String key) pathOf;
  final String at;

  Object? _inside(String path, Object? v) => switch (v) {
        Map() => ReadFields(v.cast(), asked, pathOf, path),
        List() => [for (final x in v) _inside(path, x)],
        _ => v,
      };

  @override
  Object? operator [](Object? key) {
    final name = '$key';
    (asked[at] ??= {}).add(name);
    return _inside(pathOf(at, name), source[name]);
  }

  @override
  bool containsKey(Object? key) => source.containsKey(key);
  @override
  Iterable<String> get keys => source.keys;

  /// Read whole: its keys are free.
  @override
  Iterable<MapEntry<String, Object?>> get entries {
    (asked[at] ??= {}).add('*');
    return source.entries
        .map((e) => MapEntry(e.key, _inside('$at/*', e.value)));
  }

  @override
  void operator []=(String key, Object? value) => throw UnsupportedError('');
  @override
  void clear() => throw UnsupportedError('');
  @override
  Object? remove(Object? key) => throw UnsupportedError('');
}

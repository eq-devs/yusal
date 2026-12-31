// A file is refused by an app that would save it without something in it:
// every field of a house file says which version it came with.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/core/serialization/schema_versions.dart';

import 'support/read_fields.dart';

/// The version the released 0.4.0+18 reads.
const _released = 5;

Map<String, Object?> _file(String name) =>
    (jsonDecode(File('test/fixtures/$name').readAsStringSync()) as Map).cast();

/// A house with every field there is, none at its default. A roof has one
/// form at a time: the flat one is in the other file.
Map<String, Object?> _every() => _file('schema/every_field.house');
Map<String, Object?> _flat() => _file('minimal_flat.house');

HouseDocument _load(Object? json) {
  final read = loadHouse(utf8.encode(jsonEncode(json)));
  expect(read.failure?.errors.map((e) => '${e.code} ${e.path}'), isNull);
  return read.document!;
}

int _version(HouseDocument d) =>
    (jsonDecode(encodeHouse(d)) as Map)['schemaVersion'] as int;

/// [table] as path → names, for comparing.
Map<String, Set<String>> _names(Iterable<Map<String, String>> table) {
  final out = <String, Set<String>>{};
  for (final paths in table) {
    for (final e in paths.entries) {
      (out[e.key] ??= {}).addAll(e.value.split(' '));
    }
  }
  return out;
}

/// The fields in [json] as written, by the path they are declared under.
void _written(Object? json, String at, Map<String, Set<String>> declared,
    Map<String, Set<String>> out) {
  if (json is List) {
    for (final x in json) {
      _written(x, at, declared, out);
    }
  }
  if (json is! Map || !declared.containsKey(at)) return;
  final free = declared[at]?.contains('*') ?? false;
  for (final e in json.cast<String, Object?>().entries) {
    (out[at] ??= {}).add(free ? '*' : e.key);
    _written(e.value, storedPath(at, e.key), declared, out);
  }
}

void main() {
  final declared = _names(storedFields.values);
  const how = 'declare the field in schema_versions.dart under a new '
      'currentSchemaVersion, and give it a value in every_field.house';

  test('every field read from a file has a version', () {
    final asked = <String, Set<String>>{};
    for (final json in [_every(), _flat()]) {
      expect(decodeV1(ReadFields(json, asked, storedPath)).failure, isNull);
    }
    // Looked at before the rest is read.
    asked['']!.add('schemaVersion');
    // Kept whole: what is in it is the server's.
    expect(declared, isNot(contains('extras/cost/marketSnapshot')));
    expect(asked, declared, reason: how);
  });

  test('every field written to a file has a version', () {
    final out = <String, Set<String>>{};
    for (final json in [_every(), _flat()]) {
      _written(jsonDecode(encodeHouse(_load(json))), '', declared, out);
    }
    expect(out, declared, reason: how);
  });

  test('a field has one version, no later than the current one', () {
    final seen = <String>{};
    for (final paths in storedFields.values) {
      for (final e in paths.entries) {
        for (final name in e.value.split(' ')) {
          expect(seen.add('${e.key} $name'), isTrue, reason: '${e.key} $name');
        }
      }
    }
    expect(storedFields.keys.last, currentSchemaVersion);
    expect([...storedFields.keys]..sort(), storedFields.keys);
  });

  test('what 0.4.0 reads is closed: nothing new is declared as old', () {
    // What its own reader asked for, noted by running it.
    final old = _names([_file('schema/fields_0.4.0.json').cast<String, String>()]);
    // The money in hand, no longer kept.
    expect(old['extras/cost']!.remove('funds'), isTrue);
    old['']!.add('schemaVersion');
    expect(_names([storedFields[_released]!]), old);
  });

  /// The house without what came after the release.
  Map<String, Object?> plain() {
    final json = _every();
    final extras = json['extras']! as Map;
    final cost = extras['cost'] as Map;
    extras.remove('structure');
    cost
      ..remove('details')
      ..remove('installedPrices')
      ..remove('unitsBy')
      ..['outerUnit'] = 'cinder';
    return json;
  }

  test('a house 0.4.0 knows all of is still written for it', () {
    expect(_version(_load(plain())), _released);
    expect(_version(_load(_flat())), _released);
    expect(_version(_load(_file('full_two_floor_gable.house'))), _released);
  });

  group('0.4.0 refuses a house with', () {
    final cost = (_every()['extras']! as Map)['cost'] as Map;
    final details = (cost['details'] as Map).cast<String, Object?>();

    void refused(String what, void Function(Map extras, Map cost) add) =>
        test(what, () {
          final json = plain();
          final extras = json['extras']! as Map;
          add(extras, extras['cost'] as Map);
          json['schemaVersion'] = currentSchemaVersion;
          final doc = _load(json);
          expect(_version(doc), greaterThan(_released));
          expect(_load(jsonDecode(encodeHouse(doc))), doc);
          expect(
              loadHouse(utf8.encode(encodeHouse(doc)), newest: _released)
                  .failure!
                  .errors
                  .single
                  .code,
              'UNSUPPORTED_NEWER_VERSION');
        });

    for (final e in details.entries) {
      refused(e.key, (_, cost) => cost['details'] = {e.key: e.value});
    }
    for (final k in ['installedPrices', 'unitsBy']) {
      refused(k, (_, c) => c[k] = cost[k]);
    }
    refused('structure',
        (extras, _) => extras['structure'] = (_every()['extras']! as Map)['structure']);
    // The first three are as old as the choice itself.
    for (final u in MasonryUnit.values.skip(3)) {
      refused('walls of ${u.name}', (_, cost) => cost['outerUnit'] = u.name);
      refused('inner walls of ${u.name}',
          (_, cost) => cost['innerUnit'] = u.name);
    }
  });
}

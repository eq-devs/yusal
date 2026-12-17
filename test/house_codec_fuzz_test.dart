// Fuzzes the .house decoder: files come from share sheets, downloads, other
// people and backups, so loadHouse must answer every input with a result,
// never throw or hang. Seeded and deterministic; FUZZ_N sets the number of
// inputs per seed file (the suite runs a few thousand in all), FUZZ_SEED the
// seed, FUZZ_ONLY replays one input by its number.
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/commands/command_catalog.dart';
import 'package:yusal/features/editor/engine/core/commands/house_templates.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/core/commands/room_commands.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';

final _env = Platform.environment;
final _count = int.tryParse(_env['FUZZ_N'] ?? '') ?? 200;
final _seed = int.tryParse(_env['FUZZ_SEED'] ?? '') ?? 20261217;
final _only = int.tryParse(_env['FUZZ_ONLY'] ?? '');

/// Inputs the fuzz found, by what they broke. Each must fail cleanly and
/// fast.
final _regressions = <String, String>{
  // Every level built its JSON path from its parent's, so the parse took
  // time and memory quadratic in the depth: seconds at 50,000 levels, all
  // of it spent before the stack ran out.
  'lists nested 50,000 deep': '${'[' * 50000}${']' * 50000}',
  'objects nested 50,000 deep': '${'{"a":' * 50000}1${'}' * 50000}',
  'a deep list inside a house':
      '{"schemaVersion":5,"meta":${'[' * 50000}${']' * 50000}}',
  // -2^63 is its own absolute value, so `v.abs() > 2147483647` let it in.
  'a sleeve at x = -2^63':
      _withExtras('{"sleeves":[{"id":"s1","x":-9223372036854775808,"y":1000,'
          '"diameter":110,"kind":"sewer"}]}'),
  'a footprint -2^63 wide': File('test/fixtures/minimal_flat.house')
      .readAsStringSync()
      .replaceFirst('"width": 6000', '"width": -9223372036854775808'),
};

/// The minimal fixture with [extras].
String _withExtras(String extras) {
  final text = File('test/fixtures/minimal_flat.house').readAsStringSync();
  return '${text.substring(0, text.lastIndexOf('}'))}, "extras": $extras}';
}

void main() {
  final seeds = _seeds();

  test('the seed files load and round-trip', () {
    expect(seeds.length, greaterThanOrEqualTo(10));
    for (final (name, text) in seeds) {
      expect(loadHouse(utf8.encode(text)).isSuccess, isTrue, reason: name);
    }
  });

  test('regression inputs fail cleanly', () {
    for (final MapEntry(key: name, value: text) in _regressions.entries) {
      final watch = Stopwatch()..start();
      final r = _check(name, utf8.encode(text));
      expect(r.isSuccess, isFalse, reason: name);
      expect(watch.elapsed, lessThan(const Duration(milliseconds: 500)),
          reason: name);
    }
  });

  test('-2^63 is refused where it is read', () {
    LoadError first(String text) =>
        loadHouse(utf8.encode(text)).failure!.errors.first;
    expect(first(_regressions['a sleeve at x = -2^63']!).code, 'NOT_INTEGER');
    expect(first(_regressions['a footprint -2^63 wide']!).code,
        'INT_OUT_OF_RANGE');
    // The same file with an ordinary x loads.
    expect(
        loadHouse(utf8.encode(_regressions['a sleeve at x = -2^63']!
                .replaceFirst('-9223372036854775808', '1000')))
            .isSuccess,
        isTrue);
  });

  for (final (name, text) in seeds) {
    test('$name: $_count mutated inputs load without throwing', () {
      final bytes = utf8.encode(text);
      final tree = jsonDecode(text);
      var slowest = (Duration.zero, '');
      for (var i = 0; i < _count; i++) {
        if (_only != null && i != _only) continue;
        final random = Random(_seed ^ _hash(name) ^ (i * 7919));
        final (what, input) = random.nextInt(3) == 0
            ? _mutateBytes(random, bytes, seeds)
            : _mutateTree(random, tree);
        final label = '$name #$i ($what) FUZZ_SEED=$_seed FUZZ_ONLY=$i';
        final watch = Stopwatch()..start();
        _check(label, input);
        if (watch.elapsed > slowest.$1) slowest = (watch.elapsed, label);
      }
      // Never hang: no input may take long (a valid house loads in ms).
      expect(slowest.$1, lessThan(const Duration(seconds: 5)),
          reason: slowest.$2);
    });
  }

  test('every whole number of a full house set to an extreme', () {
    // 64-bit extremes too: -2^63 is its own absolute value.
    const extremes = [
      -9223372036854775808,
      9223372036854775807,
      2147483647,
      -2147483648,
    ];
    final (name, text) = seeds.firstWhere((s) => s.$1 == 'everything compact');
    final tree = jsonDecode(text);
    for (final (box, key) in _slots(tree)) {
      final old = box is Map ? box[key] : (box as List)[key as int];
      if (old is! int) continue;
      for (final v in extremes) {
        if (box is Map) {
          box[key] = v;
        } else {
          (box as List)[key as int] = v;
        }
        final r = _check('$name: $key = $v', utf8.encode(jsonEncode(tree)));
        if (v.abs() > 2147483647 || v < -2147483647) {
          expect(r.isSuccess, isFalse, reason: '$key = $v was accepted');
        }
      }
      if (box is Map) {
        box[key] = old;
      } else {
        (box as List)[key as int] = old;
      }
    }
  });

  test('timestamps of the right shape with any digits', () {
    // The timestamp check catches only FormatException: whatever digits
    // fill the pattern, nothing else may escape it.
    final random = Random(_seed);
    final fixture = File('test/fixtures/minimal_flat.house').readAsStringSync();
    String digits(int n) =>
        [for (var i = 0; i < n; i++) random.nextInt(10)].join();
    for (var i = 0; i < _count * 5; i++) {
      final stamp = '${digits(4)}-${digits(2)}-${digits(2)}T${digits(2)}:'
          '${digits(2)}:${digits(2)}'
          '${random.nextBool() ? '.${digits(1 + random.nextInt(9))}' : ''}'
          '${random.nextBool() ? 'Z' : '${random.nextBool() ? '+' : '-'}${digits(2)}:${digits(2)}'}';
      _check('createdAt $stamp',
          utf8.encode(fixture.replaceFirst('2026-09-29T12:00:00.000Z', stamp)));
    }
  });

  test('decodeV1, below the envelope checks, never throws', () {
    // loadHouse refuses a bad schemaVersion before decodeV1; this aims at
    // the decoder directly with values JSON text cannot spell (NaN).
    final random = Random(_seed);
    for (var i = 0; i < _count; i++) {
      final (name, text) = seeds[random.nextInt(seeds.length)];
      final tree = jsonDecode(text);
      final what = _mutateValue(random, tree, extra: const [
        double.nan,
        double.infinity,
        double.negativeInfinity,
      ]);
      final label = '$name decodeV1 #$i ($what) FUZZ_SEED=$_seed';
      try {
        final r = decodeV1(tree);
        if (r.document case final doc?) _roundTrip(label, doc);
      } catch (e, s) {
        fail('$label threw ${e.runtimeType}: $e\n$s');
      }
    }
  });
}

/// A hash of [s] that is the same on every run.
int _hash(String s) =>
    s.codeUnits.fold(2166136261, (h, c) => ((h ^ c) * 16777619) & 0x7fffffff);

/// Loads [input]; any throw fails the test with [label] to replay it. A
/// document that loads must encode and load again to the same text.
LoadResult _check(String label, List<int> input) {
  final LoadResult r;
  try {
    r = loadHouse(input);
  } catch (e, s) {
    fail('$label threw ${e.runtimeType}: $e\n$s');
  }
  if (r.document case final doc?) _roundTrip(label, doc);
  return r;
}

void _roundTrip(String label, HouseDocument doc) {
  try {
    final text = encodeHouse(doc);
    final again = loadHouse(utf8.encode(text));
    expect(again.isSuccess, isTrue, reason: '$label: reload failed');
    expect(encodeHouse(again.document!), text, reason: '$label: changed');
  } on TestFailure {
    rethrow;
  } catch (e, s) {
    fail('$label: round trip threw ${e.runtimeType}: $e\n$s');
  }
}

// ───────────────────────────── seeds ─────────────────────────────

/// Valid files, pretty and compact: the templates, the fixtures, a house
/// with every kind of extra, and a large plan.
List<(String, String)> _seeds() {
  const stamp = '2026-12-17T00:00:00Z';
  var n = 0;
  String next() => 'f${n++}';
  final docs = <String, HouseDocument>{
    for (final kind in houseTemplates.keys)
      'template $kind': createTemplate(kind, stamp, next),
    'kazakh': createKazakhTemplate(stamp, next),
    'everything': _everything(stamp, next),
    'large': _large(stamp, next),
  };
  return [
    for (final MapEntry(:key, :value) in docs.entries) ...[
      (key, encodeHouse(value)),
      ('$key compact', encodeHouse(value, compact: true)),
    ],
    for (final f in ['minimal_flat', 'full_two_floor_gable'])
      (f, File('test/fixtures/$f.house').readAsStringSync()),
  ];
}

/// Two floors, an attic, drawn walls and one of each extra.
HouseDocument _everything(String stamp, String Function() next) {
  var doc = createKazakhTemplate(stamp, next);
  final ctx = CommandContext(newId: next, now: () => stamp);
  void run(String kind, Map<String, Object?> args) {
    final r = executeJsonCommand(extractDesignState(doc), kind, args, ctx);
    if (r is! Applied) {
      throw StateError('$kind: ${(r as Rejected).message}');
    }
    doc = composeDocument(doc.meta, r.newState);
  }

  final ground = doc.floors.first;
  run('AddFloor', {'floorId': ground.id});
  run('SetRoof', {
    'roof': {'type': 'gable', 'ridgeDir': 'H', 'pitchDeg': 30, 'overhang': 500}
  });
  run('SetAttic', {'knee': 1200});
  run('AddChimney', {'stove': 'fireplace'});
  run('AddBalcony', {'kind': 'balcony'});
  run('AddBalcony', {'kind': 'canopy'});
  run('SetBasement', {'height': 2200, 'insulated': true});
  run('SetSite', {
    'width': 30000,
    'depth': 40000,
    'houseX': 5000,
    'houseY': 5000,
    'fence': true
  });
  run('AddSiteItem',
      {'kind': SiteKind.values.first.name, 'x': 20000, 'y': 30000});
  run('SetExterior',
      {'facade': FacadeFinish.values.last.name, 'facadeColor': 0x336699});
  run('SetFoundation', {'type': 'slab'});
  run('AddSleeve', {'x': 1000, 'y': 1000});
  run('SetCost', {
    'currency': Currency.values.last.name,
    'labourPct': 30,
    'target': 1000000,
    'region': 'almaty'
  });
  run('AddCostItem',
      {'name': '门', 'unit': 'шт', 'quantity': 300, 'price': 5000});
  run('SetHeat', {'fuel': FuelKind.values.last.name});
  run('AddUtility', {
    'floorId': ground.id,
    'kind': UtilityKind.values.first.name,
    'x': 1000,
    'y': 1000,
    'label': 'a'
  });
  run('SetNote', {'key': 'general', 'value': 'note'});
  run('AddIssue', {'title': 'crack', 'text': 'x'});
  run('AddStage', {'name': 'my stage', 'days': 3});
  run('SetAreaBasis', {'basis': 'outer'});
  run('SetRoomInfo', {'roomId': ground.rooms.first.id, 'note': 'hi'});
  run('SetOpeningLabel',
      {'openingId': ground.openings.first.id, 'value': 'D1'});
  final upper = doc.floors.last.id;
  run('EnableWallDrawing', {'floorId': upper});
  run('AddDrawnWall',
      {'floorId': upper, 'x0': 2000, 'y0': 0, 'x1': 2000, 'y1': 13000});
  return doc;
}

/// 36 rooms on a 6 × 6 grid.
HouseDocument _large(String stamp, String Function() next) {
  var doc = createHouse(
      name: '大户型',
      width: 30000,
      depth: 24000,
      columns: 6,
      rows: 6,
      timestamp: stamp,
      newId: next);
  final floor = doc.floors.first.id;
  for (var j = 0; j < 6; j++) {
    for (var i = 0; i < 6; i++) {
      doc = paintCells(doc, floor, [Cell(i, j)],
          RoomType.values[(i + j) % RoomType.values.length], next);
    }
  }
  return doc;
}

// ─────────────────────────── mutations ───────────────────────────

/// Byte-level damage: noise, truncation, bit flips, inserts, deletes and
/// splices with another seed.
(String, List<int>) _mutateBytes(
    Random r, List<int> bytes, List<(String, String)> seeds) {
  final b = [...bytes];
  int at([int extra = 0]) => r.nextInt(b.length + extra);
  switch (r.nextInt(7)) {
    case 0:
      final len = r.nextInt(2048);
      return (
        'random $len bytes',
        [for (var i = 0; i < len; i++) r.nextInt(256)]
      );
    case 1:
      final cut = at(1);
      return ('truncated at $cut', b.sublist(0, cut));
    case 2:
      final flips = 1 + r.nextInt(8);
      for (var k = 0; k < flips; k++) {
        final i = at();
        b[i] ^= 1 << r.nextInt(8);
      }
      return ('$flips bit flips', b);
    case 3:
      final i = at(1);
      final len = 1 + r.nextInt(16);
      b.insertAll(i, [for (var k = 0; k < len; k++) _interesting(r)]);
      return ('$len bytes inserted at $i', b);
    case 4:
      final i = at();
      final len = 1 + r.nextInt(min(64, b.length - i));
      b.removeRange(i, i + len);
      return ('$len bytes deleted at $i', b);
    case 5:
      // A byte swapped for one that means something to JSON.
      final i = at();
      b[i] = _interesting(r);
      return ('byte $i replaced', b);
    default:
      final (other, text) = seeds[r.nextInt(seeds.length)];
      final o = utf8.encode(text);
      final i = at(1);
      final j = r.nextInt(o.length + 1);
      return (
        'spliced at $i with $other from $j',
        [...b.sublist(0, i), ...o.sublist(j)]
      );
  }
}

int _interesting(Random r) {
  const chars = '{}[]",:\\0123456789-+.eEtrufalsn \n';
  return r.nextInt(4) == 0
      ? r.nextInt(256)
      : chars.codeUnitAt(r.nextInt(chars.length));
}

/// Structure-aware damage to a copy of [tree], written back as text.
(String, List<int>) _mutateTree(Random r, Object? tree) {
  final copy = jsonDecode(jsonEncode(tree));
  // Half the inputs keep every value's type, to get past the type checks
  // to the rules behind them.
  final gentle = r.nextBool();
  final steps = [
    for (var k = 1 + r.nextInt(3); k > 0; k--)
      gentle ? _mutateGently(r, copy) : _mutateValue(r, copy)
  ];
  var text = r.nextBool()
      ? jsonEncode(copy)
      : const JsonEncoder.withIndent(' ').convert(copy);
  if (text.contains(_deep)) {
    final depth = const [8, 200, 3000, 50000][r.nextInt(4)];
    text = text.replaceFirst('"$_deep"', '${'[' * depth}${']' * depth}');
  }
  if (r.nextInt(30) == 0) {
    // A key written twice in one object.
    final opens = [
      for (var i = 0; i < text.length; i++)
        if (text[i] == '{') i
    ];
    final i = opens[r.nextInt(opens.length)] + 1;
    final key = text.indexOf('"', i);
    final end = key < 0 ? -1 : text.indexOf('"', key + 1);
    if (end > 0) {
      text =
          '${text.substring(0, i)}${text.substring(key, end + 1)}: 1, ${text.substring(i)}';
      steps.add('a key twice');
    }
  }
  return (steps.join(', '), utf8.encode(text));
}

const _deep = '__deep__';

/// Every place in [tree] a value sits: (its map or list, key or index).
List<(Object, Object)> _slots(Object? tree) {
  final out = <(Object, Object)>[];
  void walk(Object? v) {
    if (v is Map) {
      for (final k in v.keys) {
        out.add((v, k));
        walk(v[k]);
      }
    } else if (v is List) {
      for (var i = 0; i < v.length; i++) {
        out.add((v, i));
        walk(v[i]);
      }
    }
  }

  walk(tree);
  return out;
}

/// Changes one value somewhere in [tree] in place; says what it did.
String _mutateValue(Random r, Object? tree, {List<Object?> extra = const []}) {
  final slots = _slots(tree);
  if (slots.isEmpty) return 'nothing';
  final (box, key) = slots[r.nextInt(slots.length)];
  Object? get() => box is Map ? box[key] : (box as List)[key as int];
  void set(Object? v) =>
      box is Map ? box[key] = v : (box as List)[key as int] = v;
  final old = get();
  final where = box is Map ? '"$key"' : '[$key]';
  final replacements = <Object?>[
    null,
    'x',
    '',
    true,
    <String, Object?>{},
    <Object?>[],
    0,
    -1,
    1,
    2147483647,
    2147483648,
    -2147483649,
    9223372036854775807,
    -9223372036854775808,
    1e308,
    -1e308,
    0.5,
    -0.0,
    4.9e-324,
    'NaN',
    '1e999',
    'a' * (1 + r.nextInt(100000)),
    '\u{1F3E0}\u0000\u202e',
    '2026-02-30T00:00:00Z',
    '9999-12-31T23:59:59-23:59',
    _deep,
    ...extra,
  ];
  switch (r.nextInt(16)) {
    case >= 10:
      return _keepType(r, slots, box, key, where);
    case 0:
      if (box is Map) {
        box.remove(key);
      } else {
        (box as List).removeAt(key as int);
      }
      return 'removed $where';
    case 1:
      // Another id in the house, so two things share one.
      final ids = [
        for (final (b, k) in slots)
          if (b is Map && k == 'id' && b[k] is String) b[k]
      ];
      if (ids.isEmpty) return 'no ids';
      final id = ids[r.nextInt(ids.length)];
      set(id);
      return '$where = id $id';
    case 2:
      if (old is num) {
        set('$old');
        return '$where number as string';
      }
      if (old is String && num.tryParse(old) == null) {
        set(old.length);
        return '$where string as number';
      }
      set(null);
      return '$where = null';
    case 3:
      if (box is List && box.isNotEmpty) {
        final copies = 1 + r.nextInt(r.nextBool() ? 3 : 300);
        box.insertAll(key as int, List.filled(copies, old));
        return '$where copied $copies times';
      }
      if (box is Map) {
        box['zz${r.nextInt(10)}'] = old;
        return 'unknown key next to $where';
      }
      return 'nothing';
    case 4:
      if (old is int) {
        final v = old + const [-1, 1, -1000, 1000][r.nextInt(4)];
        set(v);
        return '$where $old -> $v';
      }
      if (old is double) {
        set(-old);
        return '$where negated';
      }
      set(<Object?>[old]);
      return '$where wrapped in a list';
    default:
      final v = replacements[r.nextInt(replacements.length)];
      set(v);
      final shown =
          v is String && v.length > 40 ? 'a string of ${v.length}' : '$v';
      return '$where = $shown';
  }
}

String _mutateGently(Random r, Object? tree) {
  final slots = _slots(tree);
  final (box, key) = slots[r.nextInt(slots.length)];
  return _keepType(r, slots, box, key, box is Map ? '"$key"' : '[$key]');
}

/// A change that keeps the value's type, so the file gets past the type
/// checks to the rules: a value seen under the same key elsewhere (another
/// id, enum or size), a nudged number, a flipped flag, a list reordered or
/// cut.
String _keepType(Random r, List<(Object, Object)> slots, Object box, Object key,
    String where) {
  final old = box is Map ? box[key] : (box as List)[key as int];
  void set(Object? v) =>
      box is Map ? box[key] = v : (box as List)[key as int] = v;
  if (box is Map && r.nextBool()) {
    final peers = [
      for (final (b, k) in slots)
        if (k == key && b is Map && b[k].runtimeType == old.runtimeType) b[k]
    ];
    final v = peers[r.nextInt(peers.length)];
    if (v is! Map && v is! List) {
      set(v);
      return '$where = $v (seen elsewhere)';
    }
  }
  switch (old) {
    case int():
      final v = switch (r.nextInt(8)) {
        0 => 0,
        1 => -old,
        2 => old * 2,
        3 => old ~/ 2,
        4 => const [2147483647, -2147483648, 1, -1][r.nextInt(4)],
        5 => r.nextInt(2000000) - 1000000,
        _ => old + r.nextInt(2001) - 1000,
      };
      set(v);
      return '$where $old -> $v';
    case bool():
      set(!old);
      return '$where flipped';
    case String():
      final v = switch (r.nextInt(3)) {
        0 => '$old$old',
        1 => old.isEmpty ? 'x' : old.substring(0, r.nextInt(old.length)),
        _ => old.toUpperCase(),
      };
      set(v);
      return '$where "$old" -> "$v"';
    case List() when old.isNotEmpty:
      switch (r.nextInt(3)) {
        case 0:
          old.removeAt(r.nextInt(old.length));
          return '$where lost an item';
        case 1:
          old.add(old[r.nextInt(old.length)]);
          return '$where item repeated';
        default:
          old.shuffle(r);
          return '$where shuffled';
      }
    case Map() when old.isNotEmpty:
      final k = old.keys.elementAt(r.nextInt(old.length));
      old.remove(k);
      return '$where lost "$k"';
  }
  return 'nothing';
}

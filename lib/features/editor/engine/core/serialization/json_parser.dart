import 'dart:convert';
import 'dart:typed_data';

/// An object with the same key twice, at [path].
class DuplicateKey implements Exception {
  DuplicateKey(this.key);
  final String key;
  String path = '';
}

/// How deep objects and lists may nest in a file; a house needs about ten.
const _maxDepth = 256;

/// The JSON value in [bytes]. Like [jsonDecode], but it refuses an object
/// with the same key twice ([DuplicateKey]) and deep nesting. Anything else
/// that is not JSON in UTF-8 is a [FormatException].
Object? parseJson(List<int> bytes) =>
    _Parser(bytes is Uint8List ? bytes : Uint8List.fromList(bytes)).parse();

/// Reads the bytes once, left to right. A file says the same few hundred
/// words thousands of times (field names, line ids), so a short word met
/// before is taken from [_words] instead of made again; equal keys are then
/// the same object, which also makes looking them up cheap.
class _Parser {
  _Parser(this.bytes);
  final Uint8List bytes;
  int i = 0;
  int depth = 0;
  final List<String?> _words = List<String?>.filled(1024, null);

  Object? parse() {
    final result = value();
    skip();
    if (i != bytes.length) throw const FormatException();
    return result;
  }

  @pragma('vm:prefer-inline')
  void skip() {
    while (i < bytes.length) {
      final c = bytes[i];
      if (c > 0x20 || c != 0x20 && c != 0x0a && c != 0x0d && c != 0x09) return;
      i++;
    }
  }

  /// The next byte that is not a space, passed.
  @pragma('vm:prefer-inline')
  int next() {
    skip();
    if (i >= bytes.length) throw const FormatException();
    return bytes[i++];
  }

  Object? value() {
    final c = next();
    if (c == 0x22) return string();
    if (c == 0x7b) return object();
    if (c == 0x5b) return list();
    i--;
    return literal();
  }

  Map<String, Object?> object() {
    if (++depth > _maxDepth) throw const FormatException();
    final map = <String, Object?>{};
    var c = next();
    if (c != 0x7d) {
      while (true) {
        if (c != 0x22) throw const FormatException();
        final key = string();
        final size = map.length;
        map[key] = null;
        if (map.length == size) {
          throw DuplicateKey(key)..path = '/${_escape(key)}';
        }
        if (next() != 0x3a) throw const FormatException();
        try {
          map[key] = value();
        } on DuplicateKey catch (e) {
          e.path = '/${_escape(key)}${e.path}';
          rethrow;
        }
        c = next();
        if (c == 0x7d) break;
        if (c != 0x2c) throw const FormatException();
        c = next();
      }
    }
    depth--;
    return map;
  }

  static String _escape(String key) =>
      key.replaceAll('~', '~0').replaceAll('/', '~1');

  List<Object?> list() {
    if (++depth > _maxDepth) throw const FormatException();
    final out = <Object?>[];
    if (next() != 0x5d) {
      i--;
      while (true) {
        try {
          out.add(value());
        } on DuplicateKey catch (e) {
          e.path = '/${out.length}${e.path}';
          rethrow;
        }
        final c = next();
        if (c == 0x5d) break;
        if (c != 0x2c) throw const FormatException();
      }
    }
    depth--;
    return out;
  }

  /// A string whose opening quote is passed.
  String string() {
    final start = i;
    var hash = 0;
    var seen = 0;
    while (true) {
      if (i >= bytes.length) throw const FormatException();
      final c = bytes[i];
      if (c == 0x22) break;
      if (c == 0x5c || c < 0x20) return _escaped(start);
      hash = (hash * 31 + c) & 0x3fffffff;
      seen |= c;
      i++;
    }
    final end = i++;
    if (seen >= 0x80) {
      // From the quote on: a decoder drops a mark at the very start.
      return utf8
          .decode(Uint8List.sublistView(bytes, start - 1, end))
          .substring(1);
    }
    final length = end - start;
    if (length > 32) return String.fromCharCodes(bytes, start, end);
    final at = (hash ^ (hash >> 10) ^ (hash >> 20)) & 1023;
    final known = _words[at];
    if (known != null && known.length == length) {
      var k = 0;
      while (k < length && known.codeUnitAt(k) == bytes[start + k]) {
        k++;
      }
      if (k == length) return known;
    }
    return _words[at] = String.fromCharCodes(bytes, start, end);
  }

  /// A string with a backslash in it, or a byte no string may hold.
  String _escaped(int start) {
    i = start;
    while (i < bytes.length) {
      final c = bytes[i++];
      if (c == 0x22) break;
      if (c == 0x5c) i++;
    }
    if (i > bytes.length) i = bytes.length;
    return jsonDecode(utf8.decode(Uint8List.sublistView(bytes, start - 1, i)))
        as String;
  }

  /// A number, true, false or null.
  Object? literal() {
    final start = i;
    final negative = bytes[i] == 0x2d;
    if (negative) i++;
    final first = i;
    var n = 0;
    while (i < bytes.length) {
      final digit = bytes[i] ^ 0x30;
      if (digit > 9) break;
      n = n * 10 + digit;
      i++;
    }
    final digits = i - first;
    if ((i == bytes.length || _ends(bytes[i])) &&
        digits > 0 &&
        digits < 18 &&
        (bytes[first] != 0x30 || digits == 1 && !negative)) {
      return negative ? -n : n;
    }
    while (i < bytes.length && !_ends(bytes[i])) {
      i++;
    }
    if (start == i) throw const FormatException();
    return jsonDecode(utf8.decode(Uint8List.sublistView(bytes, start, i)));
  }

  static bool _ends(int c) =>
      c == 0x2c ||
      c == 0x5d ||
      c == 0x7d ||
      c == 0x20 ||
      c == 0x0a ||
      c == 0x0d ||
      c == 0x09;
}

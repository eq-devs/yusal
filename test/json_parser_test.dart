import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/core/serialization/json_parser.dart';

void main() {
  Object? read(String text) => parseJson(utf8.encode(text));

  test('reads what jsonDecode reads, and the same', () {
    for (final text in [
      '{"a":[1,-2,0,-0,1.5,1e3,true,false,null],"b":{},"c":[]}',
      ' { "a" : [ 1 , 2 ] , "b" : "x" } \n',
      '[9223372036854775807,-9223372036854775808,999999999999999999]',
      '[123456789012345678901234567890]',
      r'["\"\\\/\b\f\n\r\t\u0416\ud83c\udfe0","","a\\"]',
      '["Дом","үй","房子","🏠","Ж"]',
      // A byte-order mark inside a string belongs to it.
      '["\uFEFFa","a\uFEFF"]',
      '["${'long ' * 40}","${'long ' * 40}"]',
      // Words of one length and nearly one spelling.
      jsonEncode([
        for (var i = 0; i < 3000; i++) 'b_$i',
        for (var i = 0; i < 3000; i++) 'b_$i',
      ]),
      '7',
      '"x"',
    ]) {
      final got = read(text);
      final want = jsonDecode(text);
      expect(got, want, reason: text);
      expect('$got', '$want', reason: text); // 1 is not 1.0
    }
  });

  test('refuses what is not JSON', () {
    for (final text in [
      '', ' ', '{', '[', '[1', '[1,', '[1,]', '[,1]', '{"a"}', '{"a":}', //
      '{"a":1,}', '{a:1}', '{"a":1]', '[1}', '1 2', '01', '-', '-01', '+1',
      '1.', '.5', 'tru', 'nul', 'True', '"a', r'"a\', r'"\x"', r'"\u12"',
      '"a\nb"', "'a'", '[1 2]', '\u00a01',
    ]) {
      expect(() => read(text), throwsFormatException, reason: text);
      expect(() => jsonDecode(text), throwsFormatException, reason: text);
    }
    expect(() => parseJson([0x22, 0xff, 0x22]), throwsFormatException);
    expect(() => read('${'[' * 257}${']' * 257}'), throwsFormatException);
    expect(read('${'[' * 256}${']' * 256}'), isList);
  });

  test('says where a key is there twice', () {
    final failure = loadHouse(utf8.encode('{"a":[0,{"x/y~":{"k":1,"k":2}}]}'))
        .failure!
        .errors
        .single;
    expect(failure.code, 'DUPLICATE_JSON_KEY');
    expect(failure.path, '/a/1/x~1y~0/k');
  });
}

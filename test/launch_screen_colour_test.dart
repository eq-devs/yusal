import 'dart:convert';
import 'dart:io';

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/constant/theme.dart';

/// `#RRGGBB` of an opaque colour.
String _hex(Color c) =>
    '#${(c.toARGB32() & 0xffffff).toRadixString(16).padLeft(6, '0').toUpperCase()}';

/// The launch screens are drawn by the phone before Flutter starts, so they
/// hold copies of the page colour. The copies follow the theme, or opening
/// the app flashes a second colour.
void main() {
  test('Android launch screens use the page colour of each theme', () {
    String read(String dir) {
      final xml =
          File('android/app/src/main/res/$dir/colors.xml').readAsStringSync();
      return RegExp('name="launch_background">(#[0-9A-Fa-f]{6})<')
          .firstMatch(xml)!
          .group(1)!
          .toUpperCase();
    }

    expect(read('values'), _hex(YTokens.light.bg));
    expect(read('values-night'), _hex(YTokens.night.bg));
  });

  test('iOS launch screen uses the page colour of each theme', () {
    final json = jsonDecode(File(
            'ios/Runner/Assets.xcassets/LaunchBackground.colorset/Contents.json')
        .readAsStringSync()) as Map<String, dynamic>;
    String hex(Map<String, dynamic> entry) {
      final c = (entry['color'] as Map)['components'] as Map;
      String two(String k) => (c[k] as String).substring(2).toUpperCase();
      return '#${two('red')}${two('green')}${two('blue')}';
    }

    final colors = (json['colors'] as List).cast<Map<String, dynamic>>();
    expect(hex(colors.firstWhere((c) => c['appearances'] == null)),
        _hex(YTokens.light.bg));
    expect(hex(colors.firstWhere((c) => c['appearances'] != null)),
        _hex(YTokens.night.bg));
  });
}

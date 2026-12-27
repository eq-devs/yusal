import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Keeps platform pages on the design system: sizes, radii and colours are
/// named in `theme.dart`, not written as numbers in a page.
void main() {
  // The platform look: the shared UI and every feature except the design
  // tool (its own drafting look), the voice orb and the dev lab. The brand
  // palette in features/shared/brand is where colours are named.
  final pages = [
    Directory('lib/features/shared/ui'),
    ...Directory('lib/features').listSync().whereType<Directory>().where((d) =>
        !const ['/editor', '/voice', '/dev', '/shared'].any(d.path.endsWith)),
  ]
      .expand((d) => d.listSync(recursive: true))
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart'))
      // The design list and its start sheet came from the design tool and
      // still use its look; they join these rules when they are restyled.
      .where((f) => !const [
            'lib/features/projects/pages/house_home.dart',
            'lib/features/projects/widgets/start_sheet.dart',
          ].contains(f.path))
      .toList();

  test('finds the platform pages', () {
    expect(pages.length, greaterThan(40));
  });

  Map<String, List<String>> offenders(RegExp pattern,
      {Set<String> allow = const {}}) {
    final out = <String, List<String>>{};
    for (final f in pages) {
      final name = f.path.split('/').last;
      if (allow.contains(name)) continue;
      final hits = [
        for (final (i, line) in f.readAsLinesSync().indexed)
          if (!line.trimLeft().startsWith('//') && pattern.hasMatch(line))
            '${i + 1}: ${line.trim()}'
      ];
      if (hits.isNotEmpty) out[name] = hits;
    }
    return out;
  }

  test('no literal font size in a page', () {
    expect(
        offenders(RegExp(r'fontSize:\s*\d'), allow: {'theme.dart'}), isEmpty);
  });

  test('no literal corner radius in a page', () {
    expect(
        offenders(RegExp(r'[Rr]adius\.circular\(\s*\d'), allow: {'theme.dart'}),
        isEmpty);
  });

  test('no literal colour in a page', () {
    // widgets.dart holds the avatar and placeholder-cover palettes.
    expect(
        offenders(RegExp(r'Color\(0x|Colors\.(white|black)\b'),
            allow: {'theme.dart', 'widgets.dart'}),
        isEmpty);
  });

  test('one look for a choice side by side: Segments', () {
    expect(offenders(RegExp(r'\bSegmentedButton\b'), allow: {'components.dart'}),
        isEmpty);
  });

  test('a page that loads shows its outline, never a spinner', () {
    // widgets.dart holds the one spinner there is: a main button's, once
    // its action has taken long enough to mark.
    expect(
        offenders(RegExp(r'\bCircularProgressIndicator\b'),
            allow: {'widgets.dart'}),
        isEmpty);
  });

  test("no compact density in a page: it takes the finger's room with it", () {
    // Compact density makes a button smaller and, with it, the room it is
    // pressed in: 40 where `yTouch` asks for 44. A small button states
    // its own size and keeps Material's room around it, or reaches for
    // the room over what is beside it (Reach).
    expect(offenders(RegExp(r'\bvisualDensity\b|\bVisualDensity\b')), isEmpty);
  });

  test('Material icons only for the Apple logo', () {
    // YIcons (tool/brand/icons.json) is the icon set. The one Material icon
    // left is Apple's logo on "Sign in with Apple", a brand mark that is
    // not ours to redraw. The sign-in page uses Apple's own button.
    const remaining = {
      'features/auth/pages/sign_in_methods.dart': 1,
    };
    final uses = RegExp(r'\bIcons\.\w+');
    final actual = <String, int>{
      for (final f in Directory('lib').listSync(recursive: true))
        if (f is File && f.path.endsWith('.dart'))
          if (uses.allMatches(f.readAsStringSync()).length case final n
              when n > 0)
            f.path.substring('lib/'.length): n
    }..remove('features/shared/brand/yicons.dart');
    expect(actual, remaining);
  });
}

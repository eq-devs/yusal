import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/number_input.dart';
import 'package:yusal/features/me/pages/intro/pieces.dart';
import 'package:yusal/localization/l10n.dart';
import 'package:yusal/service/settings/settings.dart';

void main() {
  test('amounts are grouped by a space in every language', () {
    final before = appLang;
    addTearDown(() => appLang = before);
    for (final lang in AppLang.values) {
      appLang = lang;
      expect(groupDigits(1250000), '1\u00a0250\u00a0000', reason: lang.name);
      expect(groupDigits(-999.6), '-1\u00a0000', reason: lang.name);
      expect(money(1250000), '1\u00a0250\u00a0000\u00a0₸',
          reason: lang.name);
    }
    expect(money(null), '—');
  });

  test('an amount has no place where a line may break', () {
    final before = appLang;
    addTearDown(() => appLang = before);
    for (final lang in AppLang.values) {
      appLang = lang;
      for (final v in [900, 25088000, 1150000000]) {
        for (final written in [
          groupDigits(v),
          fewFigures(v),
          money(v),
          shortAmount(v.toDouble()),
          shortCost(v),
          introMoney(v),
        ]) {
          expect(written, isNot(contains(' ')), reason: lang.name);
        }
      }
    }
  });

  test('an amount copied from the app is read back as the same amount', () {
    expect(parseAmount(money(25088000)), 25088000);
    expect(parseNumber(groupDigits(25088000)), 25088000);
  });
}

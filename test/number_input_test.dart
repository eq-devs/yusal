import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/number_input.dart';

void main() {
  test('reads decimals with a comma or a dot', () {
    expect(parseNumber('3.6'), 3.6);
    expect(parseNumber('3,6'), 3.6);
    expect(parseNumber(' 12 '), 12);
    expect(parseNumber('.5'), 0.5);
    expect(parseNumber('-2'), -2);
  });

  test('works out simple sums', () {
    expect(parseNumber('3,6+2,4'), 6);
    expect(parseNumber('10-2.5'), 7.5);
    expect(parseNumber('12/3'), 4);
    expect(parseNumber('2+3*4'), 14);
    expect(parseNumber('9 − 1 × 2'), 7);
    expect(parseNumber('-1+3'), 2);
  });

  test('refuses what is not a number', () {
    for (final bad in ['', 'abc', '3..2', '3+', '+3', '1/0', '2(3)', '3,6,1']) {
      expect(parseNumber(bad), isNull, reason: bad);
    }
  });

  test('reads full-width digits and signs, as a Chinese keyboard types them',
      () {
    expect(parseNumber('３．６'), 3.6);
    expect(parseNumber('３，６'), 3.6);
    expect(parseNumber('3。6'), 3.6);
    expect(parseNumber('１２＋３'), 15);
    expect(parseNumber('3 600'), 3600);
  });

  group('an amount of money', () {
    test('digits grouped by spaces, commas or dots', () {
      expect(parseAmount('1200000'), 1200000);
      expect(parseAmount('1 200 000'), 1200000);
      // The spaces a price is printed with: no-break and narrow.
      expect(parseAmount('1\u00A0200\u00A0000'), 1200000);
      expect(parseAmount('1\u202F200\u202F000'), 1200000);
      expect(parseAmount('1,200,000'), 1200000);
      expect(parseAmount('1.200.000'), 1200000);
      expect(parseAmount("1'200'000"), 1200000);
      expect(parseAmount('１２００'), 1200);
    });

    test('one separator before three digits is a thousand, not a fraction',
        () {
      expect(parseAmount('1,200'), 1200);
      expect(parseAmount('12.500'), 12500);
      expect(parseAmount('0,500'), 0.5);
    });

    test('a comma or a dot for the decimal part', () {
      expect(parseAmount('12,5'), 12.5);
      expect(parseAmount('12.5'), 12.5);
      expect(parseAmount('.5'), 0.5);
      expect(parseAmount('1,200.50'), 1200.5);
      expect(parseAmount('1.200,50'), 1200.5);
      expect(parseAmount('1 200,5'), 1200.5);
    });

    test('the currency or unit left on', () {
      expect(parseAmount('1200₸'), 1200);
      expect(parseAmount('1 200 тг'), 1200);
      expect(parseAmount('¥350'), 350);
      expect(parseAmount('350 元'), 350);
      expect(parseAmount('4500 ₸/м²'), 4500);
    });

    test('thousands and millions in words', () {
      expect(parseAmount('30 млн'), 30000000);
      expect(parseAmount('1,5 млн тг'), 1500000);
      expect(parseAmount('500 тыс.'), 500000);
      expect(parseAmount('500 мың'), 500000);
      expect(parseAmount('120万'), 1200000);
      expect(parseAmount('1.2亿'), 120000000);
      expect(parseAmount('120w'), 1200000);
      expect(parseAmount('50k'), 50000);
      expect(parseAmount('1.5M'), 1500000);
      expect(parseAmount('2 mln'), 2000000);
      // With a word after it, one separator is always the decimal part.
      expect(parseAmount('1,250 млн'), 1250000);
    });

    test('refuses what is not an amount', () {
      for (final bad in [
        '',
        'abc',
        '-5',
        '3..2',
        '1,2,3',
        '1,20,000',
        '5+5',
        '1.200.50.3',
        'млн',
        '12 abc 3'
      ]) {
        expect(parseAmount(bad), isNull, reason: bad);
      }
    });
  });
}

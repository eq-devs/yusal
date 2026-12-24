/// Full-width digits and signs, as a Chinese keyboard types them in its
/// full-width mode (`３．６`, `１２＋３`, `3。6`), as their plain forms.
String _plain(String text) {
  final out = StringBuffer();
  for (final rune in text.runes) {
    out.writeCharCode(switch (rune) {
      >= 0xFF01 && <= 0xFF5E => rune - 0xFEE0,
      0x3002 => 0x2E,
      _ => rune,
    });
  }
  return out.toString();
}

/// Reads a number as people type it: a comma or a dot for the decimal
/// part, spaces ignored, full-width digits, and simple sums such as
/// `3,6+2,4` or `12/3` (`*` and `/` before `+` and `-`, no brackets).
/// Returns null for anything else.
double? parseNumber(String text) {
  final s = _plain(text)
      .replaceAll(RegExp(r'[\s ]'), '')
      .replaceAll(',', '.')
      .replaceAll('×', '*')
      .replaceAll('÷', '/')
      .replaceAll('−', '-');
  if (!RegExp(r'^-?\d*\.?\d+([+\-*/]\d*\.?\d+)*$').hasMatch(s)) return null;
  final numbers = RegExp(r'(?:^-)?\d*\.?\d+')
      .allMatches(s)
      .map((m) => double.parse(m[0]!))
      .toList();
  final signs = RegExp(r'(?<=\d)[+\-*/]').allMatches(s).map((m) => m[0]!);
  // Fold products into the running term, then add the terms up.
  var sum = 0.0;
  var term = numbers.first;
  var i = 1;
  for (final sign in signs) {
    final n = numbers[i++];
    switch (sign) {
      case '*':
        term *= n;
      case '/':
        term /= n;
      case '+':
        sum += term;
        term = n;
      case '-':
        sum += term;
        term = -n;
    }
  }
  final value = sum + term;
  return value.isFinite ? value : null;
}

/// The short words for thousands and millions an amount is written with,
/// longest first. The Latin ones stand alone (`50k`, not the `k` of `kzt`).
const _multipliers = <(String, double)>[
  ('миллион', 1e6),
  ('million', 1e6),
  ('thousand', 1e3),
  ('млрд', 1e9),
  ('минг', 1e3),
  ('ming', 1e3),
  ('млн', 1e6),
  ('mln', 1e6),
  ('тыс', 1e3),
  ('мың', 1e3),
  ('миң', 1e3),
  ('千', 1e3),
  ('万', 1e4),
  ('萬', 1e4),
  ('亿', 1e8),
  ('億', 1e8),
  ('k', 1e3),
  ('w', 1e4),
  ('m', 1e6),
];

/// What may stand beside the figure: a currency or a unit (`₸`, `тг`,
/// `元/m2`), with no figure or sum of its own.
final _unit = RegExp(r'^[^\d+\-−*×÷=]*(?:[mм][23])?$');

/// Reads an amount of money as people write it: digits grouped by spaces,
/// commas, dots or apostrophes (`1 200 000`, `1,200,000`), a comma or a
/// dot for the decimal part (`12,5`), the currency or unit left on
/// (`1200₸`, `¥350`), full-width digits, and the short words for
/// thousands and millions (`30 млн`, `500 тыс`, `120万`, `50k`).
///
/// One separator before exactly three digits is a thousand (`1,200` is
/// 1200, not 1.2): prices are whole, and misreading one by a thousand
/// times is worse than refusing it. Returns null for anything else,
/// negative amounts and sums included.
double? parseAmount(String text) {
  final s = _plain(text).toLowerCase().replaceAll(RegExp(r"[\s'’]"), '');
  final parts = RegExp(r'^([^\d.,]*)([\d.,]*\d[\d.,]*)(.*)$').firstMatch(s);
  if (parts == null) return null;
  final before = parts[1]!;
  final after = parts[3]!;
  if (!_unit.hasMatch(before)) return null;
  var times = 1.0;
  var worded = false;
  for (final (word, value) in _multipliers) {
    if (!after.startsWith(word)) continue;
    final rest = after.substring(word.length);
    // `kzt` and `m2` are units, not a thousand and a million.
    final latin = word.codeUnitAt(0) < 0x80;
    if (latin && RegExp('^[a-z0-9²³]').hasMatch(rest)) continue;
    if (!_unit.hasMatch(rest)) continue;
    times = value;
    worded = true;
    break;
  }
  if (!worded && !_unit.hasMatch(after)) return null;
  final figure = _figure(parts[2]!, thousands: !worded);
  if (figure == null) return null;
  final value = figure * times;
  return value.isFinite ? value : null;
}

/// The digits of an amount with their separators told apart: which one
/// groups thousands and which one starts the decimal part.
double? _figure(String digits, {required bool thousands}) {
  // `1200.` is a figure someone has not finished typing, not a mistake.
  final s = RegExp(r'\d[.,]$').hasMatch(digits)
      ? digits.substring(0, digits.length - 1)
      : digits;
  final commas = ','.allMatches(s).length;
  final dots = '.'.allMatches(s).length;
  if (commas == 0 && dots == 0) return double.tryParse(s);
  if (commas > 0 && dots > 0) {
    // Both: the one written last is the decimal part, once.
    final decimal = s.lastIndexOf(',') > s.lastIndexOf('.') ? ',' : '.';
    if ((decimal == ',' ? commas : dots) != 1) return null;
    final at = s.lastIndexOf(decimal);
    final whole = _groups(s.substring(0, at), decimal == ',' ? '.' : ',');
    final fraction = s.substring(at + 1);
    if (whole == null || !RegExp(r'^\d+$').hasMatch(fraction)) return null;
    return double.tryParse('$whole.$fraction');
  }
  final mark = commas > 0 ? ',' : '.';
  if (commas + dots > 1) {
    final whole = _groups(s, mark);
    return whole == null ? null : double.tryParse(whole);
  }
  final at = s.indexOf(mark);
  final head = s.substring(0, at);
  final tail = s.substring(at + 1);
  final thousand = thousands &&
      tail.length == 3 &&
      head.isNotEmpty &&
      head.length <= 3 &&
      int.parse(head) > 0;
  return double.tryParse(
      thousand ? '$head$tail' : '${head.isEmpty ? '0' : head}.$tail');
}

/// [text] with its thousands marks taken out, when they sit where
/// thousands marks do; null otherwise.
String? _groups(String text, String mark) {
  final pieces = text.split(mark);
  if (pieces.first.isEmpty || pieces.first.length > 3) return null;
  for (final piece in pieces.skip(1)) {
    if (piece.length != 3) return null;
  }
  final joined = pieces.join();
  return RegExp(r'^\d+$').hasMatch(joined) ? joined : null;
}

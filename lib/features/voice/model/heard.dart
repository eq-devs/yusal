/// Mends what the recognizer often mishears in a sentence about a house:
/// "спальня" heard as "испания" or near it, "ванна" as "банна" or "банан",
/// "зал қос" as "совхоз", and a size said as one number to another
/// ("тоғызға 11", "5 на 5") written as 9×11 and 5×5. Words a house sentence
/// never needs are the only ones replaced.
String fixHeard(String text) {
  return text
      .replaceAllMapped(_word, (m) => _mend(m[0]!))
      .replaceAllMapped(_size, (m) {
    final a = m[1] ?? '${_dative[m[2]!.toLowerCase()]}';
    return '$a×${m[3]}';
  });
}

const _letters = 'A-Za-zА-Яа-яЁёӘәҒғҚқҢңӨөҰұҮүҺһІі';
final _word = RegExp('[$_letters]+');

/// The bedroom's stem as heard: "испания", "спания", "спанния", "спанья",
/// "спаня", "спалья", "спайния", "спарния", "спадня", "свальня", "пания";
/// the rest of the word is its ending.
final _bedroom = RegExp('^(?:и?с[пв]а|па)(?:нн|нь|н|льн|ль|йн|рн|дн)(?:и|ь)?я',
    caseSensitive: false);

/// The bath's stem as heard: "банна", "панна", "вана", and "анна" before an
/// ending (alone it is a name); and
/// "банан" before an ending that starts with н ("бананның", "бананының").
final _bath =
    RegExp(r'^(?:(?:банн|панн|ван)(а.*)|анн(а.+))$', caseSensitive: false);
final _bananaOf = RegExp(r'^бананы?(н.+)$', caseSensitive: false);

/// "банаға", "панаға", "бананың": one н lost before a case ending.
final _banaOf = RegExp(r'^[бп]ана(ға|ны|ның|да|дағы)$', caseSensitive: false);

/// Whole words heard for a bedroom, a bath or "зал қос".
const _heardAs = {
  'банан': 'ванна',
  'бананы': 'ваннаны',
  'банана': 'ваннаны',
  'банананы': 'ваннаны',
  'спайне': 'спальня',
  'спайненің': 'спальняның',
  'совхоз': 'зал қос',
};

String _mend(String word) {
  final lower = word.toLowerCase();
  String? fixed;
  if (_heardAs[lower] case final w?) {
    fixed = w;
  } else if (_bananaOf.firstMatch(lower) case final m?) {
    fixed = 'ванна${m[1]}';
  } else if (_banaOf.firstMatch(lower) case final m?) {
    fixed = 'ванна${m[1]}';
  } else if (lower.startsWith('ванн')) {
    return word;
  } else if (_bath.firstMatch(lower) case final m?) {
    fixed = 'ванн${m[1] ?? m[2]}';
  } else if (!lower.startsWith('спальн')) {
    if (_bedroom.firstMatch(lower) case final m?) {
      fixed = 'спальня${lower.substring(m.end)}';
    }
  }
  if (fixed == null) return word;
  return word[0] == word[0].toLowerCase()
      ? fixed
      : fixed[0].toUpperCase() + fixed.substring(1);
}

/// A number word with the dative ending, as said before a second size.
const _dative = {
  'екіге': 2,
  'үшке': 3,
  'төртке': 4,
  'беске': 5,
  'алтыға': 6,
  'жетіге': 7,
  'сегізге': 8,
  'тоғызға': 9,
  'онға': 10,
  // Heard with the possessive: "онына 8" for "онға сегіз".
  'екісіне': 2,
  'үшіне': 3,
  'төртіне': 4,
  'бесіне': 5,
  'бесін': 5,
  'алтысына': 6,
  'жетісіне': 7,
  'сегізіне': 8,
  'тоғызына': 9,
  'онына': 10,
};

/// "тоғызға 11", "9-ға 11", "5 на 5", "4 те 6", "онына 8": a number, to, a number.
final _size = RegExp(
  '(?<![$_letters\\d×-])'
  '(?:(\\d+)(?:-?(?:ға|ге|қа|ке|на|не)| (?:на|мына|те|та|ке|ге|ға|қа))|(${_dative.keys.join('|')}))'
  ' (\\d+)(?![$_letters\\d×])',
  caseSensitive: false,
  unicode: true,
);

/// Kazakh number words that are not a multiplier, by value.
const _units = {
  'нөл': 0,
  'бір': 1,
  'екі': 2,
  'үш': 3,
  'төрт': 4,
  'бес': 5,
  'алты': 6,
  'жеті': 7,
  'сегіз': 8,
  'тоғыз': 9,
  'он': 10,
  'жиырма': 20,
  'отыз': 30,
  'қырық': 40,
  'елу': 50,
  'алпыс': 60,
  'жетпіс': 70,
  'сексен': 80,
  'тоқсан': 90,
};

/// Puts a comma between two numbers said one after another, so that turning
/// words into digits keeps them apart: the recognizer writes no commas, and
/// "он бір екі" (11, 2) would otherwise become 13. A unit after a unit, or a
/// ten after a unit or a ten, starts a new number; "жиырма бес" and "екі жүз"
/// stay one.
String splitNumberRuns(String text) {
  final words = text.split(' ');
  final out = StringBuffer();
  int? last;
  for (var i = 0; i < words.length; i++) {
    final word = words[i];
    final value = _units[word.toLowerCase()];
    if (i > 0) {
      final apart = last != null &&
          value != null &&
          !(last >= 10 && last % 10 == 0 && value > 0 && value < 10);
      out.write(apart ? ', ' : ' ');
    }
    out.write(word);
    // Punctuation after a word already ends its number.
    last = value;
  }
  return out.toString();
}

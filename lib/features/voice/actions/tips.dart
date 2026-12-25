import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';
import 'package:yusal/features/editor/engine/render2d/furniture_names.dart';
import 'package:yusal/service/settings/settings.dart';

/// Things to say about the design on screen, named by its own rooms: the
/// largest room made wider, a window for a bedroom (else the next room),
/// and a second floor, or the cost once there is one. Empty when the
/// floor has no rooms yet.
List<String> designTips(HouseDocument doc, String floorId, FloorBase base) {
  final floor = doc.floors.where((f) => f.id == floorId).firstOrNull;
  if (floor == null) return const [];
  double area(Room r) => base.roomsById[r.id]?.nominalArea ?? 0;
  final rooms = [
    for (final r in floor.rooms)
      if (area(r) > 0) r
  ]..sort((a, b) => area(b).compareTo(area(a)));
  if (rooms.isEmpty) return const [];
  final big = rooms.first;
  final window =
      rooms.skip(1).where((r) => r.type == RoomType.bedroom).firstOrNull ??
          (rooms.length > 1 ? rooms[1] : big);
  return [
    _wider(big),
    _window(window),
    if (doc.floors.length == 1)
      tr3('再加一层', 'Тағы бір қабат қос', 'Добавь второй этаж',
          'Add a second floor',
          ky: 'Дагы бир кабат кош', uz: 'Yana bir qavat qoʻsh')
    else
      tr3('这栋房子要花多少钱', 'Бұл үй қанша тұрады?', 'Сколько стоит этот дом?',
          'How much does this house cost?',
          ky: 'Бул үй канча турат?', uz: 'Bu uy qancha turadi?'),
  ];
}

String _wider(Room r) {
  final n = roomLabel(r);
  return tr3('把$n加宽半米', '${_kk(n, _Case.accusative)} жарты метрге кеңейт',
      'Сделай «$n» шире на полметра', 'Make ${_en(r, n)} half a metre wider',
      ky: '${_ky(n, _Case.accusative)} жарым метрге кеңейт',
      uz: '$n${_numbered(n) ? '-' : ''}ni yarim metrga kengaytir');
}

String _window(Room r) {
  final n = roomLabel(r);
  return tr3('给$n加一扇窗', '${_kk(n, _Case.dative)} терезе қос',
      'Добавь окно в «$n»', 'Add a window to ${_en(r, n)}',
      ky: '${_ky(n, _Case.dative)} терезе кош',
      uz: '$n${_numbered(n) ? '-ga' : _uzDative(n)} deraza qoʻsh');
}

/// An automatic name reads as a common noun in English ("the bedroom"); a
/// numbered one as a name ("Bedroom 1"); a given one as is, after "the".
String _en(Room r, String label) => label == roomTypeName(r.type)
    ? 'the ${label.toLowerCase()}'
    : _numbered(label)
        ? label
        : 'the $label';

/// A name with a number after it, as the template's "Bedroom 1".
final _number = RegExp(r'\S \d+$');
bool _numbered(String name) => _number.hasMatch(name);

/// The ending of a numbered name follows how its last digit is said, after
/// a hyphen: "Жатын бөлме 1-ге".
String _afterNumber(
    String name, List<String> digits, String Function(String) inflect) {
  final digit = int.parse(name[name.length - 1]);
  final word = digits[digit];
  return '$name-${inflect(word).substring(word.length)}';
}

enum _Case { accusative, dative }

const _voiceless = 'кқпстфхцчшщ';

String? _lastVowel(String word, String vowels) {
  for (var i = word.length - 1; i >= 0; i--) {
    final c = word[i].toLowerCase();
    if (vowels.contains(c)) return c;
  }
  return null;
}

/// A Kazakh ending by vowel harmony and the last sound.
String _kk(String word, _Case c) {
  if (_numbered(word)) {
    return _afterNumber(
        word,
        const [
          'он',
          'бір',
          'екі',
          'үш',
          'төрт',
          'бес',
          'алты',
          'жеті',
          'сегіз',
          'тоғыз'
        ],
        (w) => _kk(w, c));
  }
  final last = word[word.length - 1].toLowerCase();
  final back = !'әөүіеэи'.contains(_lastVowel(word, 'аоұыяёәөүіеэиу') ?? 'а');
  final vowel = 'аоұыяёәөүіеэиуюАОҰЫЯЁӘӨҮІЕЭИУЮ'.contains(last);
  final hard = _voiceless.contains(last) || 'бвгд'.contains(last);
  return switch (c) {
    _Case.accusative => word +
        (vowel
            ? (back ? 'ны' : 'ні')
            : hard
                ? (back ? 'ты' : 'ті')
                : (back ? 'ды' : 'ді')),
    _Case.dative => word +
        (_voiceless.contains(last)
            ? (back ? 'қа' : 'ке')
            : (back ? 'ға' : 'ге')),
  };
}

/// A Kyrgyz ending by vowel harmony (rounded too) and the last sound.
String _ky(String word, _Case c) {
  if (_numbered(word)) {
    return _afterNumber(
        word,
        const [
          'он',
          'бир',
          'эки',
          'үч',
          'төрт',
          'беш',
          'алты',
          'жети',
          'сегиз',
          'тогуз'
        ],
        (w) => _ky(w, c));
  }
  final last = word[word.length - 1].toLowerCase();
  final v = _lastVowel(word, 'аоуыяёөүеэию') ?? 'а';
  final tail = switch (v) {
    'о' || 'у' || 'ё' || 'ю' => 'о',
    'ө' || 'ү' => 'ө',
    'е' || 'э' || 'и' => 'е',
    _ => 'а',
  };
  final vowel = 'аоуыяёөүеэию'.contains(last);
  final hard = _voiceless.contains(last);
  return switch (c) {
    _Case.accusative => word +
        (vowel
            ? 'н'
            : hard
                ? 'т'
                : 'д') +
        const {'а': 'ы', 'е': 'и', 'о': 'у', 'ө': 'ү'}[tail]!,
    _Case.dative => word + (hard ? 'к' : 'г') + tail,
  };
}

String _uzDative(String word) => switch (word[word.length - 1].toLowerCase()) {
      'k' => 'ka',
      'q' => 'qa',
      _ => 'ga',
    };

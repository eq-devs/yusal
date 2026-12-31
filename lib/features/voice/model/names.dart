/// The short names the language model knows things by ("r1", "o3"): given
/// once, in the order things are first shown, and never given again. A
/// deleted thing's name stays its own, so an undo brings back both, and a
/// name said earlier in the conversation cannot come to mean another thing.
class VoiceNames {
  static const _letters = {
    'floor': 'f',
    'room': 'r',
    'opening': 'o',
    'furniture': 'u',
    'stair': 's',
  };

  final _names = <(String, String), String>{};
  final _last = <String, int>{};

  /// The name of the thing of [kind] with [id] in [design]. A copy of a
  /// design holds the same ids: other things.
  String of(String kind, String design, String id) =>
      _names[(kind, '$design/$id')] ??= _next(_letters[kind]!);

  String _next(String letter) =>
      '$letter${_last[letter] = (_last[letter] ?? 0) + 1}';

  static final _shape = RegExp(r'^[a-z]\d+$');

  /// Whether [ref] is written as a name, so that it is never read as an id.
  static bool looksLike(String ref) => _shape.hasMatch(ref);
}

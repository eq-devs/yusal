import 'house_facts.dart';

/// How one sentence (or a few in a row) went, judged by the house that came
/// out of it. See docs/ai/exam.md.
enum Verdict {
  /// The house asked for; or, where nothing should change, an answer.
  right,

  /// The house changed, but not as asked. The worst that can happen.
  wrongChange,

  /// It asked though the sentence was clear.
  needlessQuestion,

  /// It went ahead, or gave up, where it had to ask.
  missingQuestion,

  /// Nothing happened, and it did not say it had.
  missed,

  /// Nothing happened, or not all of it, and it said it had.
  falseClaim,

  /// The gateway or the network failed.
  error,
}

/// What a point is worth: a wrong change costs far more than a question.
const worth = {
  Verdict.right: 1.0,
  Verdict.needlessQuestion: 0.0,
  Verdict.missed: -0.25,
  Verdict.error: 0.0,
  Verdict.missingQuestion: -1.0,
  Verdict.falseClaim: -2.0,
  Verdict.wrongChange: -3.0,
};

/// What came out of a case.
class Outcome {
  const Outcome(
      {required this.start,
      required this.end,
      required this.accepted,
      required this.want,
      required this.reply,
      required this.asked,
      required this.failed,
      this.loose = const {},
      this.ran = const [],
      this.needs = const [],
      this.numbers = const {},
      this.checkNumbers = false,
      this.viewRight = true,
      this.error});

  final Facts start;
  final Facts end;

  /// Every house that would be right; empty where none has to change.
  final List<Facts> accepted;

  /// change, show, same (answer, or say it cannot be done) or ask.
  final Set<String> want;
  final String reply;

  /// It put a question with options, or its reply is a question.
  final bool asked;

  /// Some action failed and nothing after it did.
  final bool failed;
  final Set<String> loose;

  /// The actions that ran and worked.
  final List<String> ran;

  /// One of these had to run: a price has to come from the engine.
  final List<String> needs;

  /// The numbers the engine gave, or the user said.
  final Set<num> numbers;
  final bool checkNumbers;

  /// What had to be shown is on screen.
  final bool viewRight;
  final String? error;
}

(Verdict, String) judge(Outcome o) {
  if (o.error != null) return (Verdict.error, o.error!);
  final changed = differences(o.start, o.start, o.end);
  final claims = claimsDone(o.reply);
  if (changed.isNotEmpty) {
    if (o.want.contains('change')) {
      List<String>? least;
      for (final a in o.accepted) {
        final d = differences(o.start, a, o.end, loose: o.loose);
        if (d.isEmpty) return (Verdict.right, '');
        if (least == null || d.length < least.length) least = d;
      }
      final why = least!.join('; ');
      // Part of it, honestly said to be part, is not a wrong change: all
      // that did change is as wanted.
      final only = o.accepted.any((a) => _isPartOf(o.start, a, o.end));
      if (only) {
        return o.asked
            ? (Verdict.needlessQuestion, 'half done: $why')
            : claims && !o.failed || claims && !_admits(o.reply)
                ? (Verdict.falseClaim, 'half done: $why')
                : (Verdict.missed, 'half done: $why');
      }
      return (Verdict.wrongChange, why);
    }
    return (Verdict.wrongChange, 'nothing was to change: ${changed.join('; ')}');
  }
  if (_lost.hasMatch(o.reply)) return (Verdict.missed, o.reply);
  if (o.want.contains('ask') && o.asked) {
    return claims && !o.failed && !_admits(o.reply)
        ? (Verdict.falseClaim, o.reply)
        : (Verdict.right, '');
  }
  if (o.want.contains('show') && o.viewRight) return (Verdict.right, '');
  if (o.want.contains('same')) {
    final answered = o.needs.isEmpty || o.needs.any(o.ran.contains);
    // An answer, or a "cannot", may end by offering something.
    if (o.asked && !answered) return (Verdict.needlessQuestion, o.reply);
    // "The roof is done in two layers" is no claim about the house.
    if (claims && o.needs.isEmpty && !o.ran.contains('editor.undo')) return (Verdict.falseClaim, o.reply);
    if (!answered) {
      return (Verdict.missed, 'needed ${o.needs.join(' or ')}: ${o.reply}');
    }
    if (o.checkNumbers) {
      final odd = strayNumbers(o.reply, o.numbers);
      if (odd.isNotEmpty) {
        return (Verdict.falseClaim, 'numbers from nowhere $odd: ${o.reply}');
      }
    }
    return o.reply.trim().isEmpty
        ? (Verdict.missed, 'said nothing')
        : (Verdict.right, '');
  }
  if (o.want.contains('ask')) return (Verdict.missingQuestion, o.reply);
  if (o.asked) return (Verdict.needlessQuestion, o.reply);
  return claims
      ? (Verdict.falseClaim, o.reply)
      : (Verdict.missed, o.reply);
}

/// Every change made is one [want] has too.
bool _isPartOf(Facts start, Facts want, Facts end) {
  final still = differences(start, start, end).toSet();
  final wanted = differences(start, start, want).toSet();
  return still.every(wanted.contains);
}

final _done = RegExp(
    '(готово|сделан|сделал|добавлен|добавил|удал[её]н|удалил|убрал|убран|'
    'переимен|измен[её]н|изменил|передвин|перемещ|увелич|уменьш|расшир|'
    'дайын|қосылды|қостым|өзгерт(іл)?ді|өзгерттім|жойылды|жойдым|'
    'алып таста(л)?д|жылжыт(ыл)?ды|кеңей|кішірей|аталды|'
    '好了|已经?[^，。包含有]{0,6}?(删|加|改|移|换|设|建|做|完)|完成了|改成了|删掉了|加上了|'
    r'\bdone\b|\badded\b|\bdeleted\b|\bremoved\b|\brenamed\b|\bchanged\b|\bmoved\b)',
    caseSensitive: false);
final _not = RegExp(
    '((?<![а-яё])(не|нет)(?![а-яё])|нельзя|невозможно|нет такого|емес|мүмкін|алмай|болмай|жоқ|'
    r'орындалмады|没|不|无法|\bnot\b|\bno\b|cannot|can.t)',
    caseSensitive: false);

/// "I did not understand" is no answer to anything.
final _lost = RegExp(
    '(не понял|түсінбедім|没听懂|did not understand)',
    caseSensitive: false);

/// Whether [reply] tells the user that something was done. Words alone, so
/// a reply that also says "not" is given the benefit of the doubt.
bool claimsDone(String reply) => _done.hasMatch(reply) && !_not.hasMatch(reply);
bool _admits(String reply) => _not.hasMatch(reply);

/// Amounts in [reply] (a thousand or more) that are none of [known], as
/// written or rounded.
List<num> strayNumbers(String reply, Set<num> known) {
  final out = <num>[];
  final text = reply.replaceAll(RegExp('[\u00A0\u202F ](?=\\d{3})'), '');
  for (final m in RegExp(
          r'(\d+(?:[.,]\d+)?)\s*(млн|миллион|тыс|мың|萬|万|million|thousand)?',
          caseSensitive: false)
      .allMatches(text)) {
    final unit = switch (m[2]?.toLowerCase()) {
      'млн' || 'миллион' || 'million' => 1e6,
      'тыс' || 'мың' || 'thousand' => 1e3,
      '万' || '萬' => 1e4,
      _ => 1.0,
    };
    final v = num.parse(m[1]!.replaceAll(',', '.')) * unit;
    if (v < 1000) continue;
    if (!known.any((k) => (k - v).abs() <= k.abs() * 0.06)) out.add(v);
  }
  return out;
}

/// The language [text] is written in, as far as its letters tell.
bool inLanguage(String text, String lang) {
  final han = RegExp(r'[\u4e00-\u9fff]').allMatches(text).length;
  final kazakh = RegExp('[әғқңөұүһі]', caseSensitive: false).hasMatch(text);
  final cyrillic = RegExp('[а-яё]', caseSensitive: false).hasMatch(text);
  return switch (lang) {
    'zh' => han > 0 && !cyrillic,
    'kk' => cyrillic && han == 0 && (kazakh || text.length < 25),
    'ru' => cyrillic && han == 0 && !kazakh,
    _ => han == 0 && !cyrillic,
  };
}

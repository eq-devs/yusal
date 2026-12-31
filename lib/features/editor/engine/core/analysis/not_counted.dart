import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_story.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';

/// What a house also takes and its estimate has no line for.
enum NotCounted {
  design(['проект', 'жоба', 'design', '设计', 'долбоор', 'loyiha']),
  contractor(['подрядчик', 'мердігер', 'contractor', '施工队', 'pudratchi']),
  crane(['автокран', 'кран', 'crane', '吊车', 'avtokran', 'kran'], whole: true),
  waste(['мусор', 'қоқыс', 'waste', '垃圾', 'таштанды', 'chiqindi']),
  ventilation(['вентиляц', 'желдет', 'ventilation', '通风', 'shamollatish']),
  switchboard([
    'щит',
    'электрощит',
    'қалқан',
    'consumer unit',
    '配电箱',
    'калкан',
    'qalqon'
  ]),
  parapetFinish(['парапет', 'parapet', '女儿墙']),
  yard(['забор', 'қоршау', 'fence', '围墙', 'тосмо', 'devor']);

  const NotCounted(this.words, {this.whole = false});

  /// How the user may have called a line of their own for it: the beginning
  /// of a word, or [whole] words where the beginning means other things too
  /// (a crane and a tap in Russian).
  final List<String> words;
  final bool whole;

  static final _breaks = RegExp(r'[\s.,;:()/+-]+');

  bool named(String name) {
    final said = name.toLowerCase();
    // A tap is a "кран" as well.
    if (whole && said.contains('смесител')) return false;
    return words.any((w) => w.contains(' ') || w.codeUnitAt(0) > 0x2e80
        ? said.contains(w)
        : said.split(_breaks).any((s) => whole ? s == w : s.startsWith(w)));
  }
}

/// The lines the estimate leaves out one by one: those the family crossed
/// off, and those its scope waits with though their stage is counted.
List<String> linesLeftOut(HouseDocument doc, CostEstimate e) {
  final details = doc.extras.cost.details;
  final counted = {for (final l in e.lines) l.key};
  return {
    ...details.skipped,
    ...switch (details.scope) {
      CostScope.simple => const <String>{},
      CostScope.rough => const {'sanitary'},
      CostScope.shell => {
          'wallIns',
          'facade',
          if (doc.roof.pitched) 'atticIns',
          'connection'
        },
    }
  }.where((k) => !counted.contains(k)).toList();
}

/// The part of [NotCounted] that is true of this house: nothing that has a
/// line, a contract or an item of the user's own is in it, and nothing of a
/// stage that is left out whole and said by its own name.
List<NotCounted> notCounted(HouseDocument doc, CostEstimate e) {
  final own = [
    for (final l in e.lines)
      if (l.custom) l.name ?? ''
  ];
  final spec = doc.extras.cost;
  final later = stagesLeftOut(spec.details.scope);
  bool stands(NotCounted n) => switch (n) {
        // Whoever works at an agreed price has their profit in it, and who
        // builds alone pays nobody's: it is missing while any of the work is
        // at a rate of ours.
        NotCounted.contractor =>
          e.lines.any((l) => !l.custom && !l.ownLabour && e.lineLabour(l) > 0),
        NotCounted.parapetFinish => !doc.roof.pitched &&
            doc.roof.parapetHeight! > doc.defaults.slabThickness,
        NotCounted.yard =>
          !later.contains('site') && !e.lines.any((l) => l.stage == 'site'),
        NotCounted.switchboard => !later.contains('mep'),
        _ => true,
      };
  return [
    for (final n in NotCounted.values)
      if (stands(n) && !own.any(n.named)) n
  ];
}

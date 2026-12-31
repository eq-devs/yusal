import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_story.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';

/// What a house also takes and its estimate has no line for.
enum NotCounted {
  design(['проект', 'жоба', 'design', '设计', 'долбоор', 'loyiha']),
  contractor(['подрядчик', 'мердігер', 'contractor', '施工队', 'pudratchi']),
  crane(['кран', 'crane', '吊车', 'kran']),
  waste(['мусор', 'қоқыс', 'waste', '垃圾', 'таштанды', 'chiqindi']),
  ventilation(['вентиляц', 'желдет', 'ventilation', '通风', 'shamollatish']),
  switchboard(['щит', 'қалқан', 'consumer unit', '配电箱', 'калкан', 'qalqon']),
  parapetFinish(['парапет', 'parapet', '女儿墙']),
  yard(['забор', 'қоршау', 'fence', '围墙', 'тосмо', 'devor']);

  const NotCounted(this.words);

  /// How the user may have called a line of their own for it.
  final List<String> words;
}

/// The part of [NotCounted] that is true of this house: nothing that has a
/// line, a contract or an item of the user's own is in it, and nothing of a
/// stage that is left out whole and said by its own name.
List<NotCounted> notCounted(HouseDocument doc, CostEstimate e) {
  final own = [
    for (final l in e.lines)
      if (l.custom) (l.name ?? '').toLowerCase()
  ];
  final spec = doc.extras.cost;
  final later = stagesLeftOut(spec.details.scope);
  bool stands(NotCounted n) => switch (n) {
        // Whoever works at an agreed price has their profit in it, and who
        // builds alone pays nobody's.
        NotCounted.contractor => e.allSelf != true &&
            spec.installedPrices.isEmpty &&
            !e.lines.any((l) => l.key == 'contract'),
        NotCounted.parapetFinish => !doc.roof.pitched &&
            doc.roof.parapetHeight! > doc.defaults.slabThickness,
        NotCounted.yard =>
          !later.contains('site') && !e.lines.any((l) => l.stage == 'site'),
        NotCounted.switchboard => !later.contains('mep'),
        _ => true,
      };
  return [
    for (final n in NotCounted.values)
      if (stands(n) && !own.any((name) => n.words.any(name.contains))) n
  ];
}

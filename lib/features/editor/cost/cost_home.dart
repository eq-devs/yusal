import 'package:flutter/material.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/editor_parts.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_journey.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/service/settings/settings.dart';

/// What the pages of the cost on a phone have in common: how its sums are
/// said, and the note of a change.
extension CostHomePart on HouseEditorState {
  static const _figures = [FontFeature.tabularFigures()];

  CostJourney journeyFor(num funds) =>
      costJourney(estimate, funds: funds, paid: paidSoFar);

  /// Something in it has no price, so it can only come to more.
  String atLeast(String sum) => tr3(
      '至少 $sum', 'кемінде $sum', 'от $sum', 'at least $sum',
      ky: 'кеминде $sum', uz: 'kamida $sum');

  /// The total as it is written away from this page: with something
  /// unpriced it can only be more.
  String costFigure(CostEstimate e, [num? v]) {
    final sum = costShort((v ?? e.total).round(), e.currency);
    return e.complete ? '≈ $sum' : atLeast(sum);
  }

  /// From the least to the most, the million said once.
  String range(CostEstimate e) {
    final (a, b) = (shortCash(e.low), shortCash(e.high));
    final (x, y) = (a.split(' '), b.split(' '));
    return x.length == 2 && y.length == 2 && x.last == y.last
        ? '${x.first}–$b'
        : '$a–$b';
  }

  /// How far the money goes, by the prices there are.
  String costVerdict(CostJourney j) {
    if (j.done) {
      return estimate.complete
          ? tr3('预计够把整栋房子盖完', 'Үйді аяқтауға жетуі керек',
              'Должно хватить на весь дом',
              'Should be enough for the whole house',
              ky: 'Үйдү бүтүрүүгө жетиши керек',
              uz: 'Uyni bitirishga yetishi kerak')
          : tr3('有价格的部分都够了', 'Бағасы белгілі бөлігіне жетеді',
              'Хватает на всё, у чего есть цена',
              'Enough for all that has a price',
              ky: 'Баасы белгилүү бөлүгүнө жетет',
              uz: 'Narxi maʼlum qismiga yetadi');
    }
    if (j.last < 0) {
      final next = this.costStageName(j.next!.stage);
      return tr3('还不够做完“$next”', '«$next» кезеңіне әлі жетпейді',
          'Пока не хватает на «$next»', 'Not yet enough for $next',
          ky: '«$next» этабына азырынча жетпейт',
          uz: '«$next» uchun hali yetmaydi');
    }
    final done = this.costStageName(j.stops[j.last].stage);
    return tr3('预计能盖完“$done”', 'Шамамен «$done» бітеді',
        'Примерно хватит по этап «$done»', 'Should pay through $done',
        ky: 'Болжол менен «$done» бүтөт', uz: 'Taxminan «$done» bitadi');
  }

  /// Two names at most, and how many more there are.
  String buyNames(Set<String> keys) => [
        for (final k in keys.take(2)) buyName(k),
        if (keys.length > 2) '+${keys.length - 2}',
      ].join(appLang == AppLang.zh ? '、' : ', ');

  String get _undoText => tr3('撤销', 'Қайтару', 'Вернуть', 'Undo',
      ky: 'Кайтаруу', uz: 'Qaytarish');

  /// What the last change did to the total, and the way back.
  Widget costChangeBar() {
    final t = Tokens.of(context);
    final back = t.dark ? const Color(0xffF5EFE8) : const Color(0xff26211D);
    final ink = t.dark ? const Color(0xff26211D) : Colors.white;
    return Material(
        color: back,
        elevation: 4,
        shadowColor: Colors.black.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: Row(children: [
          Expanded(
              child: InkWell(
                  onTap: openChange,
                  child: Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 8, 16),
                  child: Semantics(
                      liveRegion: true,
                      child: Text(changeNote ?? '',
                          key: const Key('change-note'),
                          style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: ink,
                              fontFeatures: _figures)))))),
          if (changeWas != null) Icon(YIcons.chevronRight, size: 16, color: ink),
          if (history.canUndo)
            TextButton(
                key: const Key('phone-undo'),
                style: TextButton.styleFrom(
                    foregroundColor: ink,
                    minimumSize: const Size(64, 52),
                    padding: const EdgeInsets.symmetric(horizontal: 16)),
                onPressed: undo,
                child: Text(
                    _undoText,
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w700))),
        ]));
  }

  /// What the change just made did, before and after it.
  void openChange() {
    if (quoteWas == null || costOpen == 'change') return;
    if (tab != 'cost') {
      showTab('cost');
      if (costOpen != null) openCost(null);
    }
    openCostPage('change');
  }
}

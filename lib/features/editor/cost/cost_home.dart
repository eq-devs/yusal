import 'package:flutter/material.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/editor_parts.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_journey.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/shared/motion/motion.dart';
import 'package:yusal/features/voice/widgets/voice_overlay.dart';
import 'package:yusal/service/settings/settings.dart';

/// What the pages of the cost on a phone have in common: how its sums are
/// said, the note of a change and the bar with the price and the shopping.
extension CostHomePart on HouseEditorState {
  static const _figures = [FontFeature.tabularFigures()];

  /// Room under a page for the bar over its foot.
  static const costFoot = 160.0;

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
    return e.missing.isEmpty ? '≈ $sum' : atLeast(sum);
  }

  /// Everything but the reserve: what a part of the house is marked with,
  /// and what a stage is before its reserve.
  String get worksName => tr3('工程费用', 'Құрылыс шығыны', 'Сама стройка',
      'Building cost',
      ky: 'Курулуш чыгымы', uz: 'Qurilish xarajati');

  /// Under a sum without the reserve: that it is, and what it is with it.
  String withReserve(double works, CostEstimate e) {
    final all = shortCash(works * (1 + e.reserveShare));
    return tr3(
        '不含预备费，加上是 $all',
        'Резервсіз. Резервпен $all',
        'Без резерва. С резервом $all',
        'Without the reserve. With it, $all',
        ky: 'Резервсиз. Резерв менен $all',
        uz: 'Zaxirasiz. Zaxira bilan $all');
  }

  String get sumsWithoutReserve => tr3('价格不含预备费', 'Бағалар резервсіз',
      'Цены без резерва', 'Prices without the reserve',
      ky: 'Баалар резервсиз', uz: 'Narxlar zaxirasiz');

  /// From the least to the most, the million said once.
  String range(CostEstimate e) {
    final (a, b) = (shortCash(e.low), shortCash(e.high));
    final (x, y) = (a.split(' '), b.split(' '));
    return x.length == 2 && y.length == 2 && x.last == y.last
        ? '${x.first}–$b'
        : '$a–$b';
  }

  /// Whose prices the total stands on, in a sentence.
  String costTrustText(CostEstimate e) {
    if (e.missing.isNotEmpty) {
      return tr3('只算了有价格的', 'Бағасы барлары ғана', 'Только то, что с ценой',
          'Only what has a price',
          ky: 'Баасы барлары гана', uz: 'Faqat narxi borlari');
    }
    final sums = sourceSums(e);
    if (sums.length != 1) {
      return tr3('一部分是示例价', 'Бір бөлігі үлгі бағамен', 'Часть цен примерные',
          'Some prices are examples',
          ky: 'Бир бөлүгү үлгү баа менен', uz: 'Bir qismi namuna narxda');
    }
    return switch (sums.single.$1) {
      PriceSource.example => tr3('按示例价算的', 'Үлгі бағамен есептелді',
          'По примерным ценам', 'At example prices',
          ky: 'Үлгү баа менен эсептелди', uz: 'Namuna narxda hisoblangan'),
      PriceSource.region => tr3('按地区价算的', 'Аймақ бағасымен есептелді',
          'По ценам региона', 'At regional prices',
          ky: 'Аймак баасы менен эсептелди', uz: 'Hudud narxida hisoblangan'),
      PriceSource.own => tr3('按你的报价算的', 'Өз бағаңызбен есептелді',
          'По вашим ценам', 'At your own prices',
          ky: 'Өз бааңыз менен эсептелди', uz: 'Oʻz narxingizda hisoblangan'),
    };
  }

  /// How far the money goes, by the prices there are.
  String costVerdict(CostJourney j) {
    if (j.done) {
      return estimate.missing.isEmpty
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

  // ------------------------------------------------------------- the bar

  /// The budget and what to buy, and the assistant beside them.
  Widget costDock() {
    final t = Tokens.of(context);
    final names = [
      priceName,
      tr3('采购', 'Сатып алу', 'Закупка', 'Shopping',
          ky: 'Сатып алуу', uz: 'Xarid'),
    ];
    const keys = ['cost-lens-parts', 'cost-lens-list'];
    const icons = [YIcons.home, YIcons.list];
    final at = costLens == 'list' ? 1 : 0;
    void go(int i) {
      Haptic.tick();
      final again = at == i;
      // The price is come back to where it was left, and a second tap on
      // it goes to the whole house.
      if (i == 1 && !again) {
        quoteRead[costOpen ?? ''] = quoteScroll.value;
      }
      if (i == 0 && !again) {
        update(() => costLens = 'parts');
        return;
      }
      if (i == 0) quoteRead.clear();
      update(() {
        clearCostTrial();
        costHeld.value = null;
        if (i == 0) {
          costOpen = null;
          costTrail = const [];
          quoteBack = true;
        }
        scenePicked = null;
        if (i == 0) {
          costLens = 'parts';
        } else {
          costLens = 'list';
          // The first stop with something still to buy; a second tap
          // shows the whole house.
          shoppingStage = again ? null : nextStageToBuy();
          goodsSearch = null;
        }
      });
    }

    return Row(children: [
      Expanded(
          child: Material(
              color: Tokens.mix(t.ink, t.dark ? 0.16 : 0.09, t.panel),
              shape: const StadiumBorder(),
              child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: LayoutBuilder(builder: (context, c) {
                    final w = c.maxWidth / names.length;
                    return ThumbRow(
                        selected: at,
                        color: t.panel,
                        radius: 999,
                        shadow:
                            Colors.black.withValues(alpha: t.dark ? 0.3 : 0.08),
                        children: [
                          for (final (i, name) in names.indexed)
                            Semantics(
                                button: true,
                                selected: at == i,
                                label: name,
                                excludeSemantics: true,
                                child: Material(
                                    color: Colors.transparent,
                                    child: InkWell(
                                        key: ValueKey(keys[i]),
                                        customBorder: const StadiumBorder(),
                                        onTap: () => go(i),
                                        child: SizedBox(
                                            width: w,
                                            height: 48,
                                            child: Column(
                                                mainAxisAlignment:
                                                    MainAxisAlignment.center,
                                                children: [
                                                  Icon(icons[i],
                                                      size: 18,
                                                      color: at == i
                                                          ? t.ink
                                                          : t.muted),
                                                  const SizedBox(height: 1),
                                                  Padding(
                                                      padding: const EdgeInsets
                                                          .symmetric(
                                                          horizontal: 6),
                                                      child: FittedBox(
                                                          fit: BoxFit.scaleDown,
                                                          child: Text(name,
                                                              maxLines: 1,
                                                              textScaler: MediaQuery
                                                                      .textScalerOf(
                                                                          context)
                                                                  .clamp(
                                                                      maxScaleFactor:
                                                                          1.2),
                                                              style: TextStyle(
                                                                  fontSize: 12,
                                                                  height: 1.2,
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .w600,
                                                                  color: at == i
                                                                      ? t.ink
                                                                      : t.muted)))),
                                                ]))))),
                        ]);
                  })))),
      // A gap away when the assistant shows, as beside every bar.
      ValueListenableBuilder<int>(
          valueListenable: VoiceSlot.revision,
          builder: (context, _, slot) => Padding(
              padding: EdgeInsetsDirectional.only(
                  start: VoiceSlot.wanted() ? 12 : 0),
              child: slot),
          child: const VoiceSlot(size: 52, beside: true)),
    ]);
  }
}

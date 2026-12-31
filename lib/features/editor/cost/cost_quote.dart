import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:yusal/features/editor/editor_parts.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_breakdown.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_choices.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_quote.dart';
import 'package:yusal/features/editor/engine/core/analysis/house_walls.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/shared/motion/motion.dart';
import 'package:yusal/service/settings/settings.dart';

/// The house as its own quotation, two pages deep and no deeper.
/// [HouseEditorState.costOpen] says what is looked at:
///
/// - null, the whole house taken apart and its stages;
/// - `stage:roof`, one stage with everything it takes;
/// - `try:roof/profiled`, another way of building, before it is chosen;
/// - `change`, what the plan came to since it was last looked at.
extension CostQuotePart on HouseEditorState {
  String? _open(String kind) => (costOpen ?? '').startsWith('$kind:')
      ? costOpen!.substring(kind.length + 1)
      : null;

  /// The stage looked at, while the estimate has it.
  String? get quoteStage {
    final s = _open('stage');
    return s != null && journeyFor(0).of(s) != null ? s : null;
  }

  /// The whole wall any of whose pieces the page [what] names.
  HouseWall? wallAt(String what) {
    for (final inner in const [false, true]) {
      for (final w in houseWalls(history.present, derived, inner: inner)) {
        if (w.refs.any((r) => wallPageOf(r) == what)) return w;
      }
    }
    return null;
  }

  CostChoice? get quoteTrial {
    final id = _open('try');
    if (id == null) return null;
    return costChoiceList()
        .where((c) => '${c.group}/${c.value.name}' == id && !c.current)
        .firstOrNull;
  }

  /// The page says itself what the change came to.
  bool get quoteSaysChange =>
      quoteChanging ||
      quoteTrial != null ||
      priceWhole && quoteHome && quoteWas != null && !quoteWasBrief;

  bool get quoteChanging => costOpen == 'change' && quoteWas != null;

  /// What the page is about; the whole house when what was open is gone.
  bool get quoteHome =>
      quoteStage == null && quoteTrial == null && !quoteChanging;

  /// The first page or a stage: over the whole screen, with a head of its
  /// own.
  bool get priceWhole =>
      phone &&
      tab == 'cost' &&
      costPageTitle == null &&
      quoteTrial == null &&
      !quoteChanging;

  /// The same as the third view of the house: under the plan's own bar.
  bool get priceShell => priceWorkOn && priceWhole;

  /// Where a page asked for by a part, a wall or a product is: on a phone
  /// all of it is on the page of its stage.
  String? quotePlace(String? what) {
    if (!phone || what == null) return what;
    final cut = what.indexOf(':');
    if (cut < 0) return what;
    final id = what.substring(cut + 1);
    switch (what.substring(0, cut)) {
      case 'wall':
        return 'stage:walls';
      case 'part':
        if (id == 'outerWalls' || id == 'innerWalls') return 'stage:walls';
        final attic = history.present.roof.attic;
        final s =
            stageOfPart(estimate, id, (l) => partOfLine(l, attic: attic));
        return s == null ? null : 'stage:$s';
    }
    return what;
  }

  /// The name of what is open on the house, for the way back to it.
  String quoteName(String? what) {
    if (what == null) return priceName;
    if (costPageName(what) case final name?) return name;
    final at = what.indexOf(':') + 1;
    final id = what.substring(at);
    return switch (at == 0 ? what : what.substring(0, at - 1)) {
      'stage' => this.costStageName(id),
      'change' => changeName,
      _ => priceName,
    };
  }

  String get priceName =>
      tr3('价格', 'Баға', 'Цена', 'Price', ky: 'Баа', uz: 'Narx');
  String get changeName => tr3(
      '设计改了', 'Жоспар өзгерді', 'План изменился', 'The plan has changed',
      ky: 'План өзгөрдү', uz: 'Reja oʻzgardi');

  String wallName(HouseWall w) {
    final name = switch (w.side) {
      null => wallCostName(w.pieces.first),
      WallSide.front => tr3(
          '正面墙', 'Алдыңғы қабырға', 'Передняя стена', 'Front wall',
          ky: 'Алдыңкы дубал', uz: 'Old devor'),
      WallSide.back => tr3(
          '背面墙', 'Артқы қабырға', 'Задняя стена', 'Back wall',
          ky: 'Арткы дубал', uz: 'Orqa devor'),
      WallSide.left => tr3(
          '左侧墙', 'Сол жақ қабырға', 'Левая стена', 'Left wall',
          ky: 'Сол дубал', uz: 'Chap devor'),
      WallSide.right => tr3(
          '右侧墙', 'Оң жақ қабырға', 'Правая стена', 'Right wall',
          ky: 'Оң дубал', uz: 'Oʻng devor'),
    };
    final floors = history.present.floors;
    return [
      if (floors.length > 1) displayFloorName(floors[w.floor].name),
      w.number == null ? name : '$name ${w.number}',
    ].join(' · ');
  }

  // ------------------------------------------------------------- figures

  /// A sum in the rows: three figures from a million up, so that what
  /// stands under one another can be told apart and added up.
  String quoteSum(double v) => appLang == AppLang.zh && v >= 1e4 && v < 999500
      ? '${(v / 1e4).toStringAsFixed(1)}\u00a0万'
      : v < 999500 || appLang == AppLang.zh
      ? shortCash(v)
      : isEn
          ? '${(v / 1e6).toStringAsFixed(2)}M'
          : '${dec((v / 1e6).toStringAsFixed(2))} ${isUz ? 'mln' : 'млн'}'
              .replaceAll(' ', '\u00a0');

  String quoteCash(double v) =>
      '${currencySymbol(estimate.currency)}\u00a0${quoteSum(v)}';

  String quoteSigned(double v) =>
      '${v < 0 ? '−' : '+'}${quoteSum(v.abs())}';

  /// How many, as they are counted out: 355 bars, 8,5 m³.
  String quoteCount(double v, String unit) {
    final whole = (v - v.roundToDouble()).abs() < 0.005;
    final text = whole || v >= 100
        ? groupDigits(v.round())
        : dec(v.toStringAsFixed(v >= 10 ? 1 : 2));
    return '$text\u00a0${_countUnit(unit)}';
  }

  String _countUnit(String unit) =>
      const {'pcs', 'm', 'm2', 'm3', 'kg', 't', 'l', 'set'}.contains(unit)
          ? unitName(unit)
          : packName(unit);

  // -------------------------------------------------------------- the page

  Widget costMain() {
    final stage = quoteStage;
    final page = stage != null
        ? 'stage:$stage'
        : quoteHome
            ? 'home'
            : 'change';
    // The house stays in sight from the whole to a stage and back.
    if (priceWorkOn && phone && (stage != null || quoteHome)) {
      return priceWork();
    }
    return quoteSlide(
        page: page,
        child: stage != null
            ? priceStage(stage)
            : quoteHome
                ? priceHome()
                : _changed());
  }

  /// The house over what a change does to its price.
  Widget _changed() => LayoutBuilder(
      builder: (context, box) => Column(children: [
            SizedBox(
                height: math.max(
                    130,
                    box.maxHeight * 0.36 -
                        (MediaQuery.textScalerOf(context).scale(1) - 1) * 70),
                child: changeHouse(context)),
            Expanded(
                child: ListView(
                    key: const PageStorageKey('quote-rows'),
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                    children: quoteChangeRows())),
          ]));

  /// What is opened comes in from the right, what is gone back to from the
  /// left.
  Widget quoteSlide({required String page, required Widget child}) {
    final from = quoteBack ? -1.0 : 1.0;
    final now = ValueKey('quote-slide-$page');
    return ClipRect(
        child: AnimatedSwitcher(
            duration: Motion.reduced(context) ? Duration.zero : Motion.enter,
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            transitionBuilder: (child, a) => FadeTransition(
                opacity: a,
                child: SlideTransition(
                    position: a.drive(Tween(
                        begin: Offset(child.key == now ? from * 0.25 : -from * 0.25, 0),
                        end: Offset.zero)),
                    child: child)),
            child: KeyedSubtree(key: now, child: child)));
  }

  /// The plan has changed the price and nobody has looked at it yet.
  bool get quoteNews {
    final was = quoteWas;
    return was != null &&
        !quoteWasBrief &&
        (estimate.total - was.estimate.total).abs() >= 1000;
  }
}

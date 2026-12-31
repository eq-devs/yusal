import 'package:flutter/material.dart';
import 'package:yusal/features/editor/cost/cost_structure.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/editor_parts.dart';
import 'package:yusal/features/editor/engine/core/analysis/material_prices.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/service/settings/settings.dart';

/// The pages opened over the cost: each answers one question about one
/// figure and goes back to where it was opened from.
extension CostPagesPart on HouseEditorState {
  /// The name of the page [what], or null when it is not one: the house,
  /// a part of it or a stage stay on the cost itself.
  String? costPageName(String? what) => switch (what) {
        null => null,
        'list' => shoppingTitle,
        'basis' => costBasisTitle,
        'gaps' => gapsTitle,
        'site' => siteTitle,
        'savings' => savingsTitle,
        'saving' => savingPlanTitle,
        'heat' => heatTitle,
        'structure' => structureTitle,
        'draft' => draftTitle,
        'plans' => plansTitle,
        _ when what.startsWith('beside:') => tryTitle(what),
        _ when what.startsWith('buy:') => purchaseOf(what) == null
            ? shoppingTitle
            : buyName(purchaseOf(what)!.line.key),
        // On a phone a wall opens over the page of the walls.
        _ when !phone && wallOfPage(what) != null =>
          wallCostName(wallOfPage(what)!.wall),
        _ when what.startsWith('works:') => worksTitle,
        _ when what.startsWith('compare:') => what.substring(8),
        _ => null,
      };

  Widget costPageBody() => switch (costOpen) {
        'list' => shoppingPage(),
        'gaps' => gapsPage(),
        'site' => sitePage(),
        'savings' => savingsPage(),
        'saving' => savingPlanPage(),
        'heat' => heatPage(),
        'structure' => structurePage(),
        'draft' => draftPage(),
        'plans' => plansPage(),
        final String w when w.startsWith('beside:') => tryPage(w),
        final String w when w.startsWith('buy:') => buyPage(w),
        final String w when wallOfPage(w) != null => wallPage(wallOfPage(w)!),
        final String w when w.startsWith('works:') =>
          worksPage(w.substring(6)),
        final String w when w.startsWith('compare:') =>
          comparePage(w.substring(8)),
        _ => costBasisPage(),
      };

  /// Opens [what] over what is open now, which the way back returns to.
  void openCostPage(String what) {
    final to = quotePlace(what) ?? '';
    if (to == costOpen) return;
    final from = [...costTrail, costOpen];
    // The next page is read from its beginning; the way back leads to where
    // this one was left.
    quoteRead.remove(to);
    quoteMore.remove(to);
    openCost(what);
    update(() => costTrail = from);
  }

  /// What to buy for [stage]; else at the first stage with something still to
  /// buy.
  void openList([String? stage]) {
    update(() {
      shoppingStage = stage ?? nextStageToBuy();
      goodsSearch = null;
    });
    openCostPage('list');
  }

  void costBackStep() {
    final to = costTrail.lastOrNull;
    final rest =
        costTrail.isEmpty ? costTrail : costTrail.sublist(0, costTrail.length - 1);
    openCost(to);
    update(() {
      costTrail = rest;
      quoteBack = true;
    });
  }

  /// The row of the shopping list the page [what] is about; null once the
  /// house no longer needs it.
  MaterialCost? purchaseOf(String what) {
    for (final c in estimate.purchases) {
      if (buyId(c) == what) return c;
    }
    return null;
  }

  String buyId(MaterialCost c) => 'buy:${c.line.stage}/${c.line.id}';

  /// A page's rows on a phone and on a wide screen alike.
  Widget costPageList(String name, List<Widget> rows) => ListView(
      key: PageStorageKey('cost-page-$name'),
      // The last row scrolls clear of the change bubble.
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 88),
      children: [
        for (final r in rows)
          Center(
              child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: SizedBox(width: double.infinity, child: r)))
      ]);

  Widget pageHeading(String text, {String? value}) {
    final t = Tokens.of(context);
    return Padding(
        padding: const EdgeInsets.only(top: 22, bottom: 2),
        child: Semantics(
            header: true,
            child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                children: [
              Text(text,
                  style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                      color: t.ink)),
              if (value != null)
                Text(value,
                    style: TextStyle(
                        fontSize: 15,
                        color: t.muted,
                        fontFeatures: const [FontFeature.tabularFigures()])),
            ])));
  }

  List<Widget> pageRows(List<Widget> rows) => [
        for (final (i, r) in rows.indexed) ...[
          if (i > 0) Divider(height: 1, color: Tokens.of(context).line),
          r
        ]
      ];

  /// A fact and its value; with [onTap] it can be changed or opened. A long
  /// word pushes the value under it instead of cutting either.
  Widget factRow(String name, String value,
      {Key? key, VoidCallback? onTap, Color? color, bool strong = false}) {
    final t = Tokens.of(context);
    return InkWell(
        key: key,
        onTap: onTap,
        child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: onTap == null ? 38 : 48),
            child: Row(children: [
              Expanded(
                  child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 12,
                          runSpacing: 2,
                          children: [
                            Text(name,
                                style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: strong
                                        ? FontWeight.w600
                                        : FontWeight.w400,
                                    color: t.ink)),
                            Text(value,
                                style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: strong
                                        ? FontWeight.w700
                                        : FontWeight.w400,
                                    color: color ?? (strong ? t.ink : t.muted),
                                    fontFeatures: const [
                                      FontFeature.tabularFigures()
                                    ])),
                          ]))),
              if (onTap != null) ...[
                const SizedBox(width: 4),
                Icon(YIcons.chevronRight, size: 18, color: t.muted),
              ],
            ])));
  }

  Widget switchRow(String name, bool value, void Function(bool) onChanged,
          {Key? key}) =>
      SwitchListTile.adaptive(
          key: key,
          contentPadding: EdgeInsets.zero,
          title: Text(name, style: const TextStyle(fontSize: 16)),
          value: value,
          onChanged: onChanged);

  /// Says what is short, not that something went wrong.
  Widget warnLine(String text, {Key? key}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Text(text,
          key: key,
          style: TextStyle(fontSize: 14, color: Tokens.of(context).warnText)));

  void patchCost(Map<String, Object?> patch) =>
      action('SetCostDetails', {'details': patch});

  /// Asks one whole number and lays it into [patch]; what the design
  /// refuses is said by the change itself.
  Future<void> askSpec(
      String title, int now, String suffix, void Function(int v) put) async {
    final v = await askNumber(title, now, suffix: suffix);
    if (v != null) put(v.round());
  }

  String get notSaid => tr3('没说', 'айтылмаған', 'не указано', 'not said',
      ky: 'айтылган эмес', uz: 'aytilmagan');
}

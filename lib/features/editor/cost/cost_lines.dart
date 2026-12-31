import 'package:flutter/material.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_breakdown.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/editor/editor_parts.dart';

/// The lines of the cost panel: one line with its menu, the house part by
/// part, and the lines folded away on this device.
extension CostLinesPart on HouseEditorState {
  /// Rows folded away on this device, by project: display only, so the
  /// budget and the design never change by it.
  String get costHiddenKey => 'cost_hidden_${widget.entry.id}';

  Future<void> loadCostHidden() async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(costHiddenKey) ?? const <String>[];
    if (mounted) update(() => costHidden = {...list});
  }

  void setCostHidden(String key, bool hidden) {
    final next = {...?costHidden};
    hidden ? next.add(key) : next.remove(key);
    update(() => costHidden = next);
    SharedPreferences.getInstance()
        .then((p) => p.setStringList(costHiddenKey, next.toList()..sort()));
  }

  String get costHideLabel => tr3('收起此项', 'Жасыру', 'Свернуть', 'Fold away',
      ky: 'Жашыруу', uz: 'Yigʻish');

  String get costShowLabel =>
      tr3('重新显示', 'Қайта көрсету', 'Показать снова', 'Show again',
          ky: 'Кайра көрсөтүү', uz: 'Qayta koʻrsatish');

  /// One line of the cost panel: name, quantity, amount, and its "⋯".
  Widget costLine(Tokens t,
      {required String name,
      String qty = '',
      String note = '',
      bool below = false,
      required String amount,
      Color? dot,
      bool strong = false,
      bool struck = false,
      Key? key,
      VoidCallback? onTap,
      VoidCallback? onAmount,
      List<(String, VoidCallback)> menu = const []}) {
    const figures = [FontFeature.tabularFigures()];
    final weight = strong ? FontWeight.w600 : FontWeight.w400;
    return InkWell(
        key: key,
        onTap: onTap,
        child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(children: [
              if (dot != null)
                Container(
                    width: 10,
                    height: 10,
                    margin: const EdgeInsets.only(right: 8),
                    decoration: BoxDecoration(
                        color: dot, borderRadius: BorderRadius.circular(3))),
              Expanded(
                  flex: 5,
                  child: note.isEmpty
                      ? Text(name, style: TextStyle(fontWeight: weight))
                      : below
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                  Text(name,
                                      style: TextStyle(fontWeight: weight)),
                                  Text(note,
                                      style: TextStyle(
                                          color: t.muted,
                                          fontSize: 13,
                                          fontFeatures: figures)),
                                ])
                          : Text.rich(TextSpan(children: [
                              TextSpan(
                                  text: name,
                                  style: TextStyle(fontWeight: weight)),
                              TextSpan(
                                  text: '  $note',
                                  style: TextStyle(
                                      color: t.muted,
                                      fontSize: 13,
                                      fontFeatures: figures)),
                            ]))),
              if (qty.isNotEmpty)
                Expanded(
                    flex: 4,
                    child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Text(qty,
                            maxLines: 1,
                            style: TextStyle(
                                fontWeight: weight, fontFeatures: figures)))),
              Expanded(
                  flex: 4,
                  child: InkWell(
                      key: onAmount != null && key is ValueKey<String>
                          ? ValueKey('${key.value}-price')
                          : null,
                      onTap: onAmount,
                      child: Padding(
                          padding: EdgeInsets.symmetric(
                              vertical: onAmount == null ? 0 : 8),
                          child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerRight,
                              child: Text(amount,
                                  maxLines: 1,
                                  style: TextStyle(
                                      fontWeight: weight,
                                      fontFeatures: figures,
                                      color: struck ? t.muted : null,
                                      decoration: onAmount != null && !struck
                                          ? TextDecoration.underline
                                          : struck
                                              ? TextDecoration.lineThrough
                                              : null,
                                      decorationStyle:
                                          TextDecorationStyle.dotted)))))),
              SizedBox(
                  width: 44,
                  height: 36,
                  child: menu.isEmpty
                      ? null
                      : costRowMenu(
                          t, key is ValueKey<String> ? key.value : '', menu)),
            ])));
  }

  /// What else can be said of a line: have it already, hide it.
  Widget costRowMenu(Tokens t, String key, List<(String, VoidCallback)> menu) =>
      PopupMenuButton<int>(
          key: ValueKey('$key-menu'),
          padding: EdgeInsets.zero,
          style: const ButtonStyle(
              minimumSize: WidgetStatePropertyAll(Size(44, 36))),
          iconSize: 18,
          icon: Icon(YIcons.more, size: 18, color: t.muted),
          onSelected: (i) => menu[i].$2(),
          itemBuilder: (context) => [
                for (var i = 0; i < menu.length; i++)
                  PopupMenuItem(value: i, child: Text(menu[i].$1)),
              ]);

  /// The whole house, part by part, with the contingency apart: the lines
  /// add up to the total.
  List<Widget> housePartRows(CostBreakdown split, Tokens t) {
    final cur = split.estimate.currency;
    final hidden = costHidden ?? const <String>{};
    final rows = <Widget>[];
    final folded = <PartCost>[];
    for (final p in split.parts) {
      if (hidden.contains('p:${p.part}')) {
        folded.add(p);
        continue;
      }
      rows.add(costLine(t,
          key: ValueKey('cost-part-${p.part}'),
          dot: costColor(p.part),
          name: costPartName(p.part),
          note: split.estimate.total <= 0
              ? ''
              : '${(p.budget / split.estimate.total * 100).round()}%',
          amount: costCash(p.budget.round(), cur),
          onTap: () => update(() {
                scenePicked = PartSource(p.part);
                costMore = false;
              }),
          menu: [(costHideLabel, () => setCostHidden('p:${p.part}', true))]));
    }
    final contingency = split.estimate.contingency;
    if (contingency > 0) {
      rows.add(costLine(t,
          key: const ValueKey('cost-contingency'),
          name:
              '${tr3('不可预见费', 'Күтпеген шығын', 'Непредвиденные', 'Contingency', ky: 'Күтүлбөгөн чыгым', uz: 'Kutilmagan xarajat')} ${split.estimate.contingencyPct}%',
          amount: costCash(contingency, cur)));
    }
    rows.addAll(foldedRows(t, [
      for (final p in folded)
        (
          'p:${p.part}',
          costPartName(p.part),
          costCash(p.budget, cur),
          costColor(p.part)
        )
    ]));
    return rows;
  }

  /// Lines folded away on this device: still in the total, listed under
  /// one line that opens them.
  List<Widget> foldedRows(
      Tokens t, List<(String, String, String, Color?)> folded) {
    if (folded.isEmpty) return const [];
    final open = costShowHidden;
    return [
      InkWell(
          key: const ValueKey('cost-folded'),
          onTap: () => update(() => costShowHidden = !costShowHidden),
          child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text(
                  '${tr3('已收起', 'Жасырылған', 'Свёрнуто', 'Folded away', ky: 'Жашырылган', uz: 'Yigʻilgan')} ${folded.length} ${tr3('项 (仍计入总额)', '(жиынтықта бар)', '(в итоге учтены)', '(still in the total)', ky: '(жыйынтыкта бар)', uz: '(jamida bor)')} ${open ? '▾' : '▸'}',
                  style: TextStyle(color: t.muted, fontSize: 13)))),
      if (open)
        for (final (key, name, amount, dot) in folded)
          DefaultTextStyle.merge(
              style: TextStyle(color: t.muted),
              child: costLine(t,
                  key: ValueKey('cost-folded-$key'),
                  dot: dot,
                  name: name,
                  amount: amount,
                  menu: [(costShowLabel, () => setCostHidden(key, false))])),
    ];
  }
}

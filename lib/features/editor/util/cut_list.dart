import 'package:yusal/features/editor/engine/core/analysis/block_layout.dart';
import 'package:yusal/features/editor/engine/core/analysis/house_analysis.dart';
import 'package:yusal/features/editor/engine/core/analysis/linear_cut.dart';
import 'package:yusal/features/editor/engine/core/analysis/roof_sheets.dart';
import 'package:yusal/features/editor/engine/core/analysis/roof_timber.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';
import 'package:yusal/service/settings/settings.dart';

/// What the saw and the mason need, by number: the same plans the pages,
/// the shopping list and the price go by.

/// A piece to cut or a wall to lay, under the number written on it.
class CutRow {
  const CutRow(
      this.group, this.name, this.count, this.length, this.pieces, this.offcut);
  final String group;
  final String name;

  /// How many are made this way, and how long each is bought, mm.
  final int count;
  final int length;

  /// What it is cut into, or what is said about it.
  final String pieces;
  final int offcut;
}

String faceName(int i, FaceSheets f) =>
    '${i + 1} · ${houseSideName(f.face.side)}';

String wallTag(int i, bool outside, double length) =>
    '${outside ? tr3('外', 'сырт', 'нар.', 'out', ky: 'сырт', uz: 'tash') : tr3('内', 'іш', 'вн.', 'in', ky: 'ич', uz: 'ich')} ${i + 1} · ${dec((length / 1000).toStringAsFixed(2))} $unitM';

String timberName(String key) => switch (key) {
      'rafter' => tr3('椽子', 'Сырғауыл', 'Стропила', 'Rafters',
          ky: 'Устундар', uz: 'Stropila'),
      'hip' => tr3('脊檩和斜梁', 'Жота мен қыр бөренелері', 'Конёк и накосные',
          'Ridge and hips',
          ky: 'Кыр жана жантайма устундар', uz: 'Konyok va qirralar'),
      'plate' => tr3('檐檩', 'Мауэрлат', 'Мауэрлат', 'Wall plates',
          ky: 'Мауэрлат', uz: 'Mauerlat'),
      'ceiling' => tr3(
          '顶棚梁', 'Төбе арқалықтары', 'Балки потолка', 'Ceiling beams',
          ky: 'Шыптын устундары', uz: 'Shift toʻsinlari'),
      'counter' => tr3(
          '顺水条', 'Контробрешётка', 'Контробрешётка', 'Counter battens',
          ky: 'Контробрешётка', uz: 'Kontrobreshyotka'),
      _ => tr3('挂瓦条', 'Обрешётка', 'Обрешётка', 'Battens',
          ky: 'Обрешётка', uz: 'Obreshyotka'),
    };

/// The walls laid from [unit], outside ones first.
List<(bool, LaidWall)> wallsLaidFrom(
        HouseDocument doc, DerivedHouse derived, MasonryUnit unit) =>
    [
      for (final outside in [true, false])
        if ((outside ? doc.extras.cost.outerUnit : doc.extras.cost.innerUnit) ==
            unit)
          for (final w in laidWallsOf(doc, derived, exterior: outside))
            (outside, w)
    ];

/// Bars cut the same way, and how many of each.
List<(CutBar, int)> cutWays(CutPlan plan) {
  final ways = <String, (CutBar, int)>{};
  for (final b in plan.bars) {
    final way = '${b.stock}:${b.cuts.map((c) => c.length).join(',')}';
    ways[way] = (b, (ways[way]?.$2 ?? 0) + 1);
  }
  return [...ways.values];
}

List<(int, int)> _byLength(List<CutNeed> needs) {
  final out = <int, int>{};
  for (final n in needs) {
    out[n.length] = (out[n.length] ?? 0) + 1;
  }
  return [for (final e in out.entries) (e.key, e.value)];
}

/// Every sheet, every way a bar is cut and every wall laid.
List<CutRow> cutList(HouseDocument doc, DerivedHouse derived) =>
    [...sheetCuts(doc), ...timberCuts(doc), ...wallCuts(doc, derived)];

List<CutRow> sheetCuts(HouseDocument doc) {
  final trim = tr3('要裁', 'кесіледі', 'подрезать', 'to trim',
      ky: 'кесилет', uz: 'kesiladi');
  final sheets = roofSheets(doc);
  return [
    if (sheets != null)
      for (final (i, f) in sheets.faces.indexed)
        for (final s in f.sheets)
          CutRow(
              '${tr3('屋面', 'Шатыр', 'Кровля', 'Roof', ky: 'Чатыр', uz: 'Tom')} ${faceName(i, f)}',
              '${s.number}',
              1,
              s.length,
              s.cut ? trim : '',
              0),
  ];
}

List<CutRow> timberCuts(HouseDocument doc) {
  final timber = roofTimber(doc);
  return [
    if (timber != null)
      for (final g in timber.groups) ...[
        for (final (i, (b, n)) in cutWays(g.plan).indexed)
          CutRow('${timberName(g.key)} ${g.section}', '${i + 1}', n, b.stock,
              b.cuts.map((c) => '${c.length}').join(' + '), b.offcut),
        for (final (length, n) in _byLength(g.plan.impossible))
          CutRow(
              '${timberName(g.key)} ${g.section}',
              '!',
              n,
              length,
              tr3('现有长度做不出', 'бұл ұзындықтан шықпайды',
                  'из этой длины не выходит', 'does not come out of this stock',
                  ky: 'бул узундуктан чыкпайт', uz: 'bu uzunlikdan chiqmaydi'),
              0),
      ],
  ];
}

List<CutRow> wallCuts(HouseDocument doc, DerivedHouse derived) => [
      for (final u in MasonryUnit.values)
        for (final (i, (outside, w)) in wallsLaidFrom(doc, derived, u).indexed)
          if (wallLayout(doc, derived, w.wall.segment.ref) case final lay?)
            CutRow(
                tr3('墙', 'Қабырға', 'Стены', 'Walls', ky: 'Дубал', uz: 'Devor'),
                wallTag(i, outside, w.length),
                lay.mothers,
                lay.spec.length,
                '${tr3('整块', 'бүтін', 'целых', 'whole', ky: 'бүтүн', uz: 'butun')} ${lay.whole * lay.leaves}, ${tr3('切块', 'кесілген', 'резаных', 'cut', ky: 'кесилген', uz: 'kesilgan')} ${lay.cut * lay.leaves}',
                0),
    ];

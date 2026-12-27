import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/widgets/editor_kit.dart';
import 'package:yusal/features/editor/engine/core/analysis/house_analysis.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';
import 'package:yusal/features/shared/motion/motion.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/editor/editor_parts.dart';

/// Balconies of an upper floor, or canopies over the ground floor doors:
/// a row on the house card that opens a sheet to add, size and remove them.
extension BalconySheetPart on HouseEditorState {
  String balconyTitle(bool ground) => ground
      ? tr3('门口雨棚', 'Кіреберіс күнқағары', 'Козырьки над входом',
          'Entrance canopies',
          ky: 'Кире бериш күнкалкасы', uz: 'Kirish soyabonlari')
      : tr3('阳台', 'Балкондар', 'Балконы', 'Balconies',
          ky: 'Балкондор', uz: 'Balkonlar');

  /// The row of the house card for the floor at [index].
  Kv balconyKv(int index) {
    final doc = history.present;
    final n = balconiesOn(doc, doc.floors[index].id).length;
    return Kv('$n', balconyTitle(index == 0),
        onTap: () => chooseBalconies(index));
  }

  /// A canopy over the main entrance when there is one, else centred on
  /// the front.
  Map<String, dynamic> canopyOverEntrance() {
    final doc = history.present;
    final g = derived.floors.first;
    final p = g.openings
        .where((p) => p.opening.id == doc.mainEntranceOpeningId)
        .firstOrNull;
    final k = p?.host == null
        ? -1
        : g.base.wallSegments.indexWhere((s) => s.ref == p!.host!.ref);
    if (p == null || k < 0) return {'kind': BalconyKind.canopy};
    final r = g.base.wallRects[k];
    final horizontal = g.base.wallSegments[k].axis.dir == AxisDir.H;
    final side = horizontal
        ? (r.bottom < doc.footprint.depth / 2
            ? HouseSide.front
            : HouseSide.back)
        : (r.left < doc.footprint.width / 2 ? HouseSide.left : HouseSide.right);
    final along = horizontal ? doc.footprint.width : doc.footprint.depth;
    final length =
        math.min(along, math.max(2000, (p.end - p.start).round() + 1000));
    final offset =
        ((p.start + p.end) / 2 - length / 2).round().clamp(0, along - length);
    return {
      'kind': BalconyKind.canopy,
      'side': side,
      'offset': offset,
      'length': length,
    };
  }

  Future<void> chooseBalconies(int index) async {
    await showMotionSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (context) => StatefulBuilder(builder: (context, setSheet) {
              final t = Tokens.of(context);
              final doc = history.present;
              if (index >= doc.floors.length) return const SizedBox.shrink();
              final floor = doc.floors[index];
              final ground = index == 0;
              final items = balconiesOn(doc, floor.id);
              void run(String kind, Map<String, dynamic> args) {
                action(kind, args);
                setSheet(() {});
              }

              Future<void> size(
                  Balcony b, String field, String title, int value) async {
                final v = await askMm(title, value);
                if (v != null) {
                  run('UpdateBalcony', {'balconyId': b.id, field: v});
                }
              }

              Widget item(Balcony b) => Container(
                  margin: const EdgeInsets.only(top: 12),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                      color: softFill(t),
                      borderRadius: BorderRadius.circular(14)),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                            '${balconyKindName(b.kind)} · ${houseSideName(b.side)}',
                            style: const TextStyle(
                                fontSize: 15, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 8),
                        KvGrid([
                          Kv(
                              houseSideName(b.side),
                              tr3('朝向 (点此换一面)', 'Жағы (ауыстыру)',
                                  'Сторона (сменить)', 'Side (tap to change)',
                                  ky: 'Тарабы (алмаштыруу)',
                                  uz: 'Tomoni (almashtirish)'),
                              onTap: () => run('UpdateBalcony', {
                                    'balconyId': b.id,
                                    'side': HouseSide.values[
                                        (b.side.index + 1) %
                                            HouseSide.values.length],
                                    'offset': 0,
                                    'length': math.min(
                                        b.length,
                                        sideLength(
                                            doc,
                                            HouseSide.values[
                                                (b.side.index + 1) %
                                                    HouseSide.values.length])),
                                  })),
                          Kv(
                              '${b.length}',
                              tr3('长 mm', 'Ұзындығы, мм', 'Длина, мм',
                                  'Length, mm',
                                  ky: 'Узундугу, мм', uz: 'Uzunligi, mm'),
                              onTap: () => size(
                                  b,
                                  'length',
                                  tr3(
                                      '沿墙长度',
                                      'Қабырға бойымен ұзындығы',
                                      'Длина вдоль стены',
                                      'Length along the wall',
                                      ky: 'Дубал боюнча узундугу',
                                      uz: 'Devor boʻylab uzunligi'),
                                  b.length)),
                          Kv(
                              '${b.depth}',
                              tr3('挑出 mm', 'Шығыңқы, мм', 'Вынос, мм',
                                  'Depth, mm',
                                  ky: 'Чыгышы, мм', uz: 'Chiqishi, mm'),
                              onTap: () => size(
                                  b,
                                  'depth',
                                  tr3('挑出墙外多少', 'Қабырғадан шығуы',
                                      'Вынос от стены', 'Out from the wall',
                                      ky: 'Дубалдан чыгышы',
                                      uz: 'Devordan chiqishi'),
                                  b.depth)),
                          Kv(
                              '${b.offset}',
                              tr3('距墙端 mm', 'Қабырға шетінен, мм',
                                  'От края стены, мм', 'From the wall end, mm',
                                  ky: 'Дубалдын четинен, мм',
                                  uz: 'Devor chetidan, mm'),
                              onTap: () => size(
                                  b,
                                  'offset',
                                  tr3(
                                      '距左端 (或下端) 距离',
                                      'Сол (не төменгі) шетінен',
                                      'От левого (или нижнего) края',
                                      'From the left (or bottom) end',
                                      ky: 'Сол (же төмөнкү) четинен',
                                      uz: 'Chap (yoki pastki) chetidan'),
                                  b.offset)),
                        ]),
                        const SizedBox(height: 8),
                        Btn(
                            label: tr3('删除', 'Жою', 'Удалить', 'Remove',
                                ky: 'Өчүрүү', uz: 'Oʻchirish'),
                            icon: YIcons.delete,
                            onPressed: () =>
                                run('DeleteBalcony', {'balconyId': b.id})),
                      ]));

              return SafeArea(
                  child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                                '${balconyTitle(ground)} · ${displayFloorName(floor.name)}',
                                style: const TextStyle(
                                    fontSize: 20, fontWeight: FontWeight.w700)),
                            const SizedBox(height: 4),
                            Text(
                                ground
                                    ? tr3(
                                        '雨棚挂在一层门口上方，两根立柱撑着，计入屋面预算和购买清单。',
                                        'Күнқағар кіреберіс үстінде, екі тірекке сүйенеді; смета мен сатып алу тізіміне кіреді.',
                                        'Козырёк над входом на двух стойках; входит в смету и список покупок.',
                                        'A canopy over a ground floor door on two posts; it goes into the estimate and shopping list.',
                                        ky:
                                            'Күнкалка кире бериштин үстүндө, эки тирекке таянат; сметага жана сатып алуу тизмесине кирет.',
                                        uz:
                                            'Soyabon kirish ustida, ikki ustunga tayanadi; smeta va xaridlar roʻyxatiga kiradi.')
                                    : tr3(
                                        '阳台是和这层楼板一起浇的悬挑板，三面有栏杆。记得在这面墙上开一扇门。',
                                        'Балкон — қабат плитасымен бірге құйылатын консоль, үш жағында қоршау. Осы қабырғаға есік қоюды ұмытпаңыз.',
                                        'Балкон — консольная плита, отливаемая вместе с перекрытием, с ограждением с трёх сторон. Не забудьте дверь в этой стене.',
                                        'A balcony is a cantilevered slab cast with this floor, with a railing on three sides. Remember a door in that wall.',
                                        ky: 'Балкон — кабат плитасы менен бирге куюлуучу консоль, үч тарабында тосмо. Бул дубалга эшик коюуну унутпаңыз.',
                                        uz: 'Balkon — qavat plitasi bilan birga quyiladigan konsol, uch tomonida panjara. Shu devorga eshik qoʻyishni unutmang.'),
                                style: TextStyle(fontSize: 13, color: t.muted)),
                            for (final (b, _) in items) item(b),
                            const SizedBox(height: 16),
                            Btn(
                                label: ground
                                    ? tr3('门口加雨棚', 'Күнқағар қосу',
                                        'Добавить козырёк', 'Add a canopy',
                                        ky: 'Күнкалка кошуу',
                                        uz: 'Soyabon qoʻshish')
                                    : tr3('加阳台', 'Балкон қосу',
                                        'Добавить балкон', 'Add a balcony',
                                        ky: 'Балкон кошуу',
                                        uz: 'Balkon qoʻshish'),
                                icon: YIcons.add,
                                onPressed: () => run(
                                    'AddBalcony',
                                    ground
                                        ? canopyOverEntrance()
                                        : {
                                            'kind': BalconyKind.balcony,
                                            'floorId': floor.id
                                          })),
                          ])));
            }));
  }
}

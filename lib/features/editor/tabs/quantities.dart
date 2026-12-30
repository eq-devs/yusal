import 'package:yusal/features/editor/engine/core/number_input.dart';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/widgets/editor_kit.dart';
import 'package:yusal/features/editor/engine/core/analysis/house_analysis.dart';
import 'package:yusal/features/shared/motion/motion.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/editor/editor_parts.dart';

/// The quantities page: the schedule of windows and doors, the rooms' areas
/// beside those on the drawing, and the main quantities of the work.
extension QuantitiesTabPart on HouseEditorState {
  Widget quantitiesTab(bool wide) {
    final t = Tokens.of(context);
    final doc = history.present;
    final multi = doc.floors.length > 1;
    var doorNo = 0;
    var windowNo = 0;
    final rows = <List<TableCellData>>[];
    for (var f = 0; f < doc.floors.length; f++) {
      for (final p in derived.floors[f].openings) {
        final o = p.opening;
        final door = o.kind != OpeningKind.window;
        final code = door ? 'M${++doorNo}' : 'C${++windowNo}';
        rows.add([
          TableCellData(code, bold: true),
          if (multi)
            TableCellData(displayFloorName(doc.floors[f].name), muted: true),
          TableCellData(openingLabel(p, f), onTap: () async {
            final v = await askText(
                tr3('名称 / 位置', 'Атауы / орны', 'Название / расположение',
                    'Name / location',
                    ky: 'Аталышы / жайгашкан жери', uz: 'Nomi / joylashuvi'),
                doc.extras.openingLabels[o.id] ?? openingLabel(p, f));
            if (v != null) {
              action('SetOpeningLabel', {
                'openingId': o.id,
                'value': v.trim() == openingLabel(p, f) ? '' : v
              });
            }
          }),
          TableCellData('${o.width} × ${o.height}', numeric: true,
              onTap: () async {
            final w = await askMm(
                tr3('宽度', 'Ені', 'Ширина', 'Width', ky: 'Туурасы', uz: 'Eni'),
                o.width);
            if (w != null) {
              action('ResizeOpening', {'openingId': o.id, 'width': w});
            }
            if (!mounted) return;
            final h = await askMm(
                tr3('高度', 'Биіктігі', 'Высота', 'Height',
                    ky: 'Бийиктиги', uz: 'Balandligi'),
                o.height);
            if (h != null) {
              action('ResizeOpening', {'openingId': o.id, 'height': h});
            }
          }),
          TableCellData(o.sill == 0 ? '—' : '${o.sill}',
              numeric: true,
              onTap: o is DoorOpening
                  ? null
                  : () async {
                      final v = await askMm(
                          tr3('窗台高度', 'Терезе алды', 'Высота подоконника',
                              'Sill height',
                              ky: 'Терезе алдынын бийиктиги',
                              uz: 'Deraza tokchasi balandligi'),
                          o.sill);
                      if (v != null) {
                        action('ResizeOpening', {'openingId': o.id, 'sill': v});
                      }
                    }),
          TableCellData(
              switch (o) {
                DoorOpening() => tr3(
                    '平开门', 'Ашылмалы есік', 'Распашная дверь', 'Hinged door',
                    ky: 'Ачылма эшик', uz: 'Ochiladigan eshik'),
                SlidingOpening() => tr3(
                    '推拉门', 'Сырғымалы есік', 'Раздвижная дверь', 'Sliding door',
                    ky: 'Жылма эшик', uz: 'Surma eshik'),
                WindowOpening() => tr3('窗', 'Терезе', 'Окно', 'Window',
                    ky: 'Терезе', uz: 'Deraza'),
              },
              color: p.status == 'ok' ? null : t.crit, onTap: () async {
            final kind = await showMotionSheet<OpeningKind>(
                context: context,
                builder: (context) => SafeArea(
                        child: ListView(shrinkWrap: true, children: [
                      for (final k in OpeningKind.values)
                        ListTile(
                            contentPadding: tilePad,
                            title: Text(switch (k) {
                              OpeningKind.door => tr3('平开门', 'Ашылмалы есік',
                                  'Распашная дверь', 'Hinged door',
                                  ky: 'Ачылма эшик', uz: 'Ochiladigan eshik'),
                              OpeningKind.sliding => tr3(
                                  '推拉门',
                                  'Сырғымалы есік',
                                  'Раздвижная дверь',
                                  'Sliding door',
                                  ky: 'Жылма эшик',
                                  uz: 'Surma eshik'),
                              OpeningKind.window => tr3(
                                  '窗', 'Терезе', 'Окно', 'Window',
                                  ky: 'Терезе', uz: 'Deraza'),
                            }),
                            selected: k == o.kind,
                            onTap: () => Navigator.pop(context, k))
                    ])));
            if (kind != null && kind != o.kind) {
              action('SetOpeningKind', {'openingId': o.id, 'kind': kind});
            }
          }),
        ]);
      }
    }
    // Areas.
    final areaRows = <List<TableCellData>>[];
    var sumCalc = 0.0;
    var sumLabel = 0.0;
    for (var f = 0; f < doc.floors.length; f++) {
      for (final room in doc.floors[f].rooms) {
        final g = derived.floors[f].base.roomGeometry
            .firstWhere((r) => r.id == room.id);
        final a = g.area(doc.extras.areaBasis) / 1e6;
        final lab = doc.extras.rooms[room.id]?.labelArea;
        final l = lab == null ? null : lab / 100;
        sumCalc += a;
        sumLabel += l ?? 0;
        final diff = l == null ? null : a - l;
        areaRows.add([
          TableCellData(displayRoomName(room)),
          if (multi)
            TableCellData(displayFloorName(doc.floors[f].name), muted: true),
          TableCellData(dec(a.toStringAsFixed(1)), numeric: true),
          TableCellData(
              l == null ? '—' : dec(l.toStringAsFixed(l % 1 == 0 ? 0 : 1)),
              numeric: true, onTap: () async {
            final text = await promptText(context,
                title: tr3('图纸标注面积', 'Сызбадағы аудан', 'Площадь по чертежу',
                    'Drawing area',
                    ky: 'Чийме аянты', uz: 'Chizma maydoni'),
                initial: l == null ? '' : '$l',
                cancel: cancelText,
                ok: okText,
                number: true,
                suffix: unitM2);
            if (text == null) return;
            final v = parseNumber(text);
            action('SetRoomInfo', {
              'roomId': room.id,
              'labelArea': v == null ? null : (v * 100).round()
            });
          }),
          TableCellData(
              diff == null
                  ? '—'
                  : '${diff > 0 ? '+' : ''}${dec(diff.toStringAsFixed(1))}',
              numeric: true,
              color: diff != null && diff.abs() > 2 ? t.crit : null),
        ]);
      }
    }
    areaRows.add([
      TableCellData(
          tr3('合计', 'Барлығы', 'Итого', 'Total', ky: 'Бардыгы', uz: 'Jami'),
          bold: true),
      if (multi) const TableCellData(''),
      TableCellData(dec(sumCalc.toStringAsFixed(1)), numeric: true, bold: true),
      TableCellData(sumLabel == 0 ? '—' : dec(sumLabel.toStringAsFixed(1)),
          numeric: true, bold: true),
      TableCellData(
          sumLabel == 0
              ? '—'
              : '${sumCalc - sumLabel > 0 ? '+' : ''}${dec((sumCalc - sumLabel).toStringAsFixed(1))}',
          numeric: true,
          bold: true),
    ]);
    return page([
      compareCard(),
      InfoCard(
          title: tr3('门窗表', 'Есік-терезе кестесі', 'Ведомость окон и дверей',
              'Window and door schedule',
              ky: 'Терезе жана эшик тизмеси',
              uz: 'Deraza va eshiklar roʻyxati'),
          children: [
            const SizedBox(height: 6),
            PlainTable(header: [
              tr3('编号', 'Код', 'Марка', 'Mark', ky: 'Белги', uz: 'Belgi'),
              if (multi)
                tr3('楼层', 'Қабат', 'Этаж', 'Floor', ky: 'Кабат', uz: 'Qavat'),
              tr3('位置', 'Орны', 'Место', 'Location',
                  ky: 'Жайгашкан жери', uz: 'Joylashuvi'),
              tr3('宽 × 高 mm', 'Ені × биіктігі, мм', 'Ширина × высота, мм',
                  'Width × height, mm',
                  ky: 'Туурасы × бийиктиги, мм', uz: 'Eni × balandligi, mm'),
              tr3('窗台 mm', 'Терезе алды, мм', 'Подоконник, мм', 'Sill, mm',
                  ky: 'Терезе алды, мм', uz: 'Deraza tokchasi, mm'),
              tr3('类型', 'Түрі', 'Тип', 'Type', ky: 'Түрү', uz: 'Turi'),
            ], rows: rows),
            if (rows.isEmpty)
              Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                      tr3(
                          '还没有门窗，到 2D 平面里拖入。',
                          'Есік-терезе әлі жоқ, 2D жоспарға сүйреп қосыңыз.',
                          'Окон и дверей пока нет, перетащите их на 2D-план.',
                          'No windows or doors yet; drag them onto the 2D plan.',
                          ky: 'Азырынча терезе же эшик жок; аларды 2D планга сүйрөп келиңиз.',
                          uz: 'Hozircha deraza yoki eshik yoʻq; ularni 2D rejaga sudrab keling.'),
                      style: TextStyle(color: t.muted))),
          ]),
      InfoCard(
          title: tr3('房间面积对照', 'Бөлме аудандарын салыстыру',
              'Сравнение площадей комнат', 'Room area comparison',
              ky: 'Бөлмө аянттарын салыштыруу',
              uz: 'Xona maydonlarini solishtirish'),
          children: [
            const SizedBox(height: 6),
            PlainTable(header: [
              tr3('房间', 'Бөлме', 'Комната', 'Room', ky: 'Бөлмө', uz: 'Xona'),
              if (multi)
                tr3('楼层', 'Қабат', 'Этаж', 'Floor', ky: 'Кабат', uz: 'Qavat'),
              tr3('实算 m²', 'Есеп, м²', 'Расчёт, м²', 'Calculated, m²',
                  ky: 'Эсептелген, м²', uz: 'Hisoblangan, m²'),
              tr3('图纸 m²', 'Сызба, м²', 'Чертёж, м²', 'Drawing, m²',
                  ky: 'Чийме, м²', uz: 'Chizma, m²'),
              tr3('差值', 'Айырма', 'Разница', 'Difference',
                  ky: 'Айырма', uz: 'Farq'),
            ], rows: areaRows),
            editableNote('areas'),
          ]),
      InfoCard(
          title: tr3('主要工程量估算', 'Негізгі көлемдерді бағалау',
              'Оценка основных объёмов работ', 'Main quantities estimate',
              ky: 'Негизги көлөмдөрдүн баасы', uz: 'Asosiy miqdorlar hisobi'),
          children: [
            const SizedBox(height: 6),
            PlainTable(header: [
              tr3('项目', 'Атауы', 'Наименование', 'Item',
                  ky: 'Аталышы', uz: 'Nomi'),
              tr3('算法', 'Есептеу', 'Расчёт', 'Calculation',
                  ky: 'Эсептөө', uz: 'Hisob'),
              tr3('数量', 'Мөлшері', 'Количество', 'Quantity',
                  ky: 'Саны', uz: 'Miqdori'),
              '',
            ], rows: quantityRows()),
            editableNote('qty'),
          ]),
    ]);
  }

  List<List<TableCellData>> quantityRows() {
    final doc = history.present;
    final fd = foundationTakeoff(doc, derived);
    final wt = wallTakeoff(doc, derived);
    final w = doc.footprint.width / 1000;
    final d = doc.footprint.depth / 1000;
    final t = doc.defaults.outerWallThickness / 1000;
    final h = wt.height / 1000;
    String ds(num v) =>
        dec(v.toStringAsFixed(2).replaceAll(RegExp(r'\.?0+$'), ''));
    final m = unitM;
    final m2 = unitM2;
    final m3 = unitM3;
    final op = tr3('洞口', 'ойықтар', 'проёмы', 'openings',
        ky: 'тешиктер', uz: 'teshiklar');
    final f = doc.extras.foundation;
    final rebarT = (fd.mainBarLength / 1000 * barKgPerM(f.barDia) +
            fd.partitionBarLength / 1000 * barKgPerM(f.partitionBarDia) +
            fd.stirrupLength / 1000 * barKgPerM(f.stirrupDia) +
            fd.partitionStirrupLength /
                1000 *
                barKgPerM(f.partitionStirrupDia)) /
        1000;
    List<TableCellData> row(
            String item, String how, double value, String unit) =>
        [
          TableCellData(item),
          TableCellData(how, muted: true),
          TableCellData(dec(value.toStringAsFixed(1)), numeric: true),
          TableCellData(unit),
        ];
    final slab = doc.defaults.slabThickness / 1000;
    final roof = doc.roof;
    return [
      row(
          tr3('建筑面积', 'Құрылыс ауданы', 'Общая площадь', 'Total area',
              ky: 'Жалпы аянт', uz: 'Umumiy maydon'),
          '${ds(w)} × ${ds(d)}',
          w * d,
          m2),
      row(
          tr3('首层室内地坪', 'Ішкі еден', 'Пол первого этажа',
              'Ground floor build-up',
              ky: 'Биринчи кабаттын полунун катмарлары',
              uz: 'Birinchi qavat poli qatlamlari'),
          '${ds(w - 2 * t)} × ${ds(d - 2 * t)}',
          (w - 2 * t) * (d - 2 * t),
          m2),
      row(
          tr3(
              '外墙外表面 (毛)',
              'Сыртқы қабырға беті (жалпы)',
              'Наружная поверхность стен (брутто)',
              'Outer wall surface (gross)',
              ky: 'Сырткы дубалдын бети (жалпы)',
              uz: 'Tashqi devor yuzasi (yalpi)'),
          '${ds(2 * (w + d))} × ${ds(h)}',
          wt.exteriorGross / 1e6,
          m2),
      row(
          tr3('外墙门窗洞口', 'Сыртқы қабырға ойықтары', 'Проёмы в наружных стенах',
              'Openings in outer walls',
              ky: 'Сырткы дубалдардагы тешиктер',
              uz: 'Tashqi devorlardagi teshiklar'),
          tr3('合计', 'жиыны', 'итого', 'total', ky: 'бардыгы', uz: 'jami'),
          wt.exteriorOpenings / 1e6,
          m2),
      row(
          tr3(
              '外墙净面积 (保温/饰面)',
              'Сыртқы қабырға таза ауданы',
              'Чистая площадь наружных стен (утепление/отделка)',
              'Net outer wall area (insulation/finish)',
              ky: 'Сырткы дубалдын таза аянты (жылуулоо/жасалгалоо)',
              uz: 'Tashqi devorning sof maydoni (izolyatsiya/pardoz)'),
          tr3('毛 − 洞口', 'жалпы − ойықтар', 'брутто − проёмы',
              'gross − openings',
              ky: 'жалпы − тешиктер', uz: 'yalpi − teshiklar'),
          (wt.exteriorGross - wt.exteriorOpenings) / 1e6,
          m2),
      row(
          tr3('外墙砌体', 'Сыртқы қабырға қалауы', 'Кладка наружных стен',
              'Outer wall masonry',
              ky: 'Сырткы дубалды тургузуу', uz: 'Tashqi devorni terish'),
          '(L × H − $op) × t',
          wt.exteriorVolume / 1e9,
          m3),
      row(
          tr3('内承重墙砌体', 'Ішкі көтергіш қабырға', 'Внутренние несущие стены',
              'Interior load-bearing walls',
              ky: 'Ички көтөрүүчү дубалдар',
              uz: 'Ichki yuk koʻtaruvchi devorlar'),
          '${ds(wt.bearingLength / 1000)} $m × H − $op',
          wt.bearingVolume / 1e9,
          m3),
      row(
          tr3('隔墙砌体', 'Қалқа қабырға қалауы', 'Кладка перегородок',
              'Partition masonry',
              ky: 'Тосмо дубалды тургузуу', uz: 'Toʻsiq devorni terish'),
          '${ds(wt.partitionLength / 1000)} $m × H − $op',
          wt.partitionVolume / 1e9,
          m3),
      row(
          tr3('条形基础长度', 'Таспалы іргетас ұзындығы',
              'Длина ленточного фундамента', 'Strip foundation length',
              ky: 'Тасма пайдубалдын узундугу',
              uz: 'Lentali poydevor uzunligi'),
          f.partitions
              ? tr3('含隔墙', 'қалқамен', 'с перегородками', 'with partitions',
                  ky: 'тосмолор менен', uz: 'toʻsiqlar bilan')
              : tr3('外墙 + 承重墙', 'сыртқы + көтергіш', 'наружные + несущие',
                  'outer + load-bearing',
                  ky: 'сырткы + көтөрүүчү', uz: 'tashqi + yuk koʻtaruvchi'),
          (fd.mainLength + fd.partitionLength) / 1000,
          m),
      row(
          tr3('基础混凝土', 'Іргетас бетоны', 'Бетон фундамента',
              'Foundation concrete',
              ky: 'Пайдубал бетону', uz: 'Poydevor betoni'),
          '${f.width} × ${f.height}',
          fd.concrete / 1e9,
          m3),
      row(
          tr3('基础钢筋', 'Іргетас арматурасы', 'Арматура фундамента',
              'Foundation rebar',
              ky: 'Пайдубал арматурасы', uz: 'Poydevor armaturasi'),
          'Ø${f.barDia} / Ø${f.stirrupDia}',
          rebarT,
          tr3('吨', 'т', 'т', 't', ky: 'т', uz: 't')),
      row(
          tr3('基础挖土', 'Іргетас үшін қазу', 'Выемка грунта под фундамент',
              'Foundation excavation',
              ky: 'Пайдубал үчүн казуу', uz: 'Poydevor uchun qazish'),
          '${ds((f.width + 600) / 1000)} × ${ds((f.height - f.plinth + f.cushion) / 1000)}',
          fd.excavation / 1e9,
          m3),
      if (roof.type == RoofType.flat) ...[
        row(
            tr3('屋面板混凝土', 'Жабын плитасы бетоны', 'Бетон плиты покрытия',
                'Roof slab concrete',
                ky: 'Чатыр жабуусунун бетону', uz: 'Tom yopmasi betoni'),
            '${ds(w)} × ${ds(d)} × ${ds(slab)}',
            w * d * slab,
            m3),
        row(
            tr3(
                '屋面防水 / 保温',
                'Шатыр гидро- / жылу оқшауы',
                'Гидро- / теплоизоляция кровли',
                'Roof waterproofing / insulation',
                ky: 'Чатырдын гидроизоляциясы / жылуулоосу',
                uz: 'Tom gidroizolyatsiyasi / izolyatsiyasi'),
            '${ds(w - 2 * t)} × ${ds(d - 2 * t)}',
            (w - 2 * t) * (d - 2 * t),
            m2),
        row(
            tr3(
                '女儿墙上翻防水',
                'Парапетке көтерілетін гидрооқшау',
                'Заведение гидроизоляции на парапет',
                'Waterproofing up the parapet',
                ky: 'Парапетке көтөрүлгөн гидроизоляция',
                uz: 'Parapetga koʻtarilgan gidroizolyatsiya'),
            '${ds(2 * (w + d) - 4 * t)} × ${dec('0.3')}',
            (2 * (w + d) - 4 * t) * 0.3,
            m2),
      ] else
        row(
            tr3('坡屋面面积', 'Шатыр ауданы', 'Площадь кровли', 'Roof area',
                ky: 'Чатырдын аянты', uz: 'Tom maydoni'),
            '(${ds(w)} + 2o)(${ds(d)} + 2o) / cos ${roof.pitchDeg}°',
            (w + 2 * roof.overhang! / 1000) *
                (d + 2 * roof.overhang! / 1000) /
                math.cos(roof.pitchDeg! * math.pi / 180),
            m2),
    ];
  }
}

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/widgets/editor_kit.dart';
import 'package:yusal/features/editor/engine/core/analysis/house_analysis.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/editor/editor_parts.dart';

/// The basement under the ground floor: add it, size it, take it away.
extension BasementCardPart on HouseEditorState {
  Widget basementCard() {
    final doc = history.present;
    final b = doc.extras.basement;
    final q = basementTakeoff(doc);
    final title = tr3('地下室', 'Жертөле', 'Подвал', 'Basement',
        ky: 'Жертөлө', uz: 'Yertoʻla');
    String n1(double v) => dec(v.toStringAsFixed(1));
    if (b == null) {
      return InfoCard(title: title, children: [
        Text(
            tr3(
                '在首层下面挖一个地下室或储藏地窖：混凝土墙和底板，外侧防水。',
                'Бірінші қабаттың астында жертөле: бетон қабырға мен еден, сырты гидрооқшауланған.',
                'Подвал или погреб под первым этажом: бетонные стены и пол, гидроизоляция снаружи.',
                'A basement or cellar under the ground floor: concrete walls and floor, waterproofed outside.',
                ky: 'Биринчи кабаттын астында жертөлө: бетон дубалдар жана пол, сырты гидроизоляцияланган.',
                uz: 'Birinchi qavat ostida yertoʻla: beton devorlar va pol, tashqaridan gidroizolyatsiya.'),
            style: TextStyle(fontSize: 13, color: Tokens.of(context).muted)),
        Wrap(spacing: 8, runSpacing: 8, children: [
          Btn(
              label: tr3(
                  '加地下室', 'Жертөле қосу', 'Добавить подвал', 'Add a basement',
                  ky: 'Жертөлө кошуу', uz: 'Yertoʻla qoʻshish'),
              icon: YIcons.stairs,
              onPressed: () => action('SetBasement', {})),
        ]),
      ]);
    }
    Future<void> size() async {
      final w = await askMm(
          tr3('地下室宽度 (东西)', 'Жертөле ені', 'Ширина подвала', 'Basement width',
              ky: 'Жертөлөнүн туурасы', uz: 'Yertoʻla eni'),
          b.x1 - b.x0);
      if (w == null) return;
      final d = await askMm(
          tr3('地下室进深 (南北)', 'Жертөле тереңдігі (ұзындығы)',
              'Глубина подвала (длина)', 'Basement depth (front to back)',
              ky: 'Жертөлөнүн узундугу', uz: 'Yertoʻla uzunligi'),
          b.y1 - b.y0);
      if (d == null) return;
      action('SetBasement', {'x1': b.x0 + w, 'y1': b.y0 + d});
    }

    return InfoCard(title: title, subtitle: basementLabel(b), children: [
      KvGrid([
        Kv(
            '${b.height}',
            tr3('净高 mm', 'Биіктігі, мм', 'Высота в чистоте, мм',
                'Clear height, mm',
                ky: 'Таза бийиктиги, мм',
                uz: 'Toza balandligi, mm'), onTap: () async {
          final v = await askMm(
              tr3('地下室净高', 'Жертөле биіктігі', 'Высота подвала',
                  'Basement clear height',
                  ky: 'Жертөлөнүн бийиктиги', uz: 'Yertoʻla balandligi'),
              b.height);
          if (v != null) action('SetBasement', {'height': v});
        }),
        Kv(
            '${b.x1 - b.x0} × ${b.y1 - b.y0}',
            tr3('外尺寸 mm', 'Сыртқы өлшемі, мм', 'Наружный размер, мм',
                'Outside size, mm',
                ky: 'Сырткы өлчөмү, мм', uz: 'Tashqi oʻlchami, mm'),
            onTap: size),
        Kv(
            b.insulated
                ? tr3('有', 'Бар', 'Есть', 'Yes', ky: 'Бар', uz: 'Bor')
                : tr3('无', 'Жоқ', 'Нет', 'No', ky: 'Жок', uz: 'Yoʻq'),
            tr3('外墙保温 (XPS)', 'Сыртқы жылу оқшаулау (XPS)',
                'Утепление снаружи (XPS)', 'Outside insulation (XPS)',
                ky: 'Сырттан жылуулоо (XPS)', uz: 'Tashqi izolyatsiya (XPS)'),
            onTap: () => action('SetBasement', {'insulated': !b.insulated})),
        if (q != null) ...[
          Kv(
              n1(q.floorArea / 1e6),
              tr3('使用面积 m²', 'Пайдалы ауданы, м²', 'Площадь пола, м²',
                  'Floor area, m²',
                  ky: 'Пол аянты, м²', uz: 'Pol maydoni, m²')),
          Kv(
              n1(q.digDepth / 1000),
              tr3('开挖深度 m', 'Қазу тереңдігі, м', 'Глубина котлована, м',
                  'Dig depth, m',
                  ky: 'Казуу тереңдиги, м', uz: 'Qazish chuqurligi, m')),
          Kv(
              n1(q.concrete / 1e9),
              tr3('混凝土 m³', 'Бетон, м³', 'Бетон, м³', 'Concrete, m³',
                  ky: 'Бетон, м³', uz: 'Beton, m³')),
        ],
      ]),
      Text(
          tr3(
              '地下水高的地块要先打探坑，必要时加排水管。',
              'Жер асты суы жоғары болса, алдымен шурф қазып, қажет болса дренаж салыңыз.',
              'При высоких грунтовых водах сначала выкопайте шурф и при необходимости сделайте дренаж.',
              'Where groundwater is high, dig a test pit first and add a drain if needed.',
              ky: 'Жер астындагы суу жогору болсо, адегенде шурф казып, керек болсо дренаж жасаңыз.',
              uz: 'Yer osti suvi baland boʻlsa, avval sinov chuquri qazing, kerak boʻlsa drenaj qiling.'),
          style: TextStyle(fontSize: 12, color: Tokens.of(context).muted)),
      Wrap(spacing: 8, runSpacing: 8, children: [
        Btn(
            label: tr3('去掉地下室', 'Жертөлені алып тастау', 'Убрать подвал',
                'Remove the basement',
                ky: 'Жертөлөнү алып салуу', uz: 'Yertoʻlani olib tashlash'),
            icon: YIcons.delete,
            onPressed: () => action('SetBasement', {'remove': true})),
      ]),
    ]);
  }
}

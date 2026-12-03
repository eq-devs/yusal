part of '../page.dart';

/// The basement under the ground floor: add it, size it, take it away.
extension _BasementCard on _HouseEditorState {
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
                '在首层下面挖一个地下室或储藏地窖：混凝土墙和底板，外侧防水。挖方、混凝土、钢筋、防水和保温会自动进入预算和购买清单。',
                'Бірінші қабаттың астында жертөле: бетон қабырға мен еден, сырты гидрооқшауланған. Қазу, бетон, арматура, гидро- және жылу оқшаулау сметаға және сатып алу тізіміне өзі қосылады.',
                'Подвал или погреб под первым этажом: бетонные стены и пол, гидроизоляция снаружи. Выемка грунта, бетон, арматура, гидро- и теплоизоляция сами попадут в смету и список покупок.',
                'A basement or cellar under the ground floor: concrete walls and floor, waterproofed outside. Digging, concrete, rebar, waterproofing and insulation go into the estimate and shopping list.',
                ky: 'Биринчи кабаттын астында жертөлө: бетон дубалдар жана пол, сырты гидроизоляцияланган. Казуу, бетон, арматура, гидро- жана жылуулоо сметага жана сатып алуу тизмесине өзү кошулат.',
                uz: 'Birinchi qavat ostida yertoʻla: beton devorlar va pol, tashqaridan gidroizolyatsiya. Qazish, beton, armatura, gidro- va issiqlik izolyatsiyasi smeta va xaridlar roʻyxatiga oʻzi qoʻshiladi.'),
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
              '墙厚 200 mm、底板 150 mm 现浇混凝土，下面 200 mm 碎石垫层，外侧满做防水。地下水高的地块要先打探坑，必要时加排水管。',
              'Қабырға 200 мм, еден 150 мм құйма бетон, астында 200 мм қиыршық тас, сырты толық гидрооқшауланған. Жер асты суы жоғары болса, алдымен шурф қазып, қажет болса дренаж салыңыз.',
              'Стены 200 мм и пол 150 мм из монолитного бетона на подушке из щебня 200 мм, снаружи сплошная гидроизоляция. При высоких грунтовых водах сначала выкопайте шурф и при необходимости сделайте дренаж.',
              'Walls 200 mm and floor 150 mm of cast concrete on a 200 mm gravel bed, waterproofed all round outside. Where groundwater is high, dig a test pit first and add a drain if needed.',
              ky: 'Дубал 200 мм жана пол 150 мм куюлма бетон, астында 200 мм шагыл, сырты толук гидроизоляцияланган. Жер астындагы суу жогору болсо, адегенде шурф казып, керек болсо дренаж жасаңыз.',
              uz: 'Devorlar 200 mm va pol 150 mm quyma beton, ostida 200 mm shagʻal, tashqaridan toʻliq gidroizolyatsiya. Yer osti suvi baland boʻlsa, avval sinov chuquri qazing, kerak boʻlsa drenaj qiling.'),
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

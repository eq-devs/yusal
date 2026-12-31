import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/util/roof_layers.dart';
import 'package:yusal/features/editor/widgets/editor_kit.dart';
import 'package:yusal/features/editor/engine/core/analysis/house_analysis.dart';
import 'package:yusal/features/editor/engine/render2d/furniture_names.dart';
import 'package:yusal/features/editor/engine/render2d/section_painters.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';
import 'package:yusal/features/shared/motion/motion.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/editor/editor_parts.dart';

/// The construction details page: the foundation, the layers of the walls,
/// roof and floor, and the windows and doors, each number open to change.
extension DetailsTabPart on HouseEditorState {
  Widget detailsTab(bool wide) {
    final t = Tokens.of(context);
    final doc = history.present;
    final x = doc.extras;
    return page([
      foundationCard(),
      grid2([
        layerCard(
            title: tr3('外墙', 'Сыртқы қабырға', 'Толщина наружной стены',
                'Outer wall thickness',
                ky: 'Сырткы дубалдын калыңдыгы', uz: 'Tashqi devor qalinligi'),
            group: 'wall',
            layers: x.wallLayers,
            note: 'wall',
            horizontal: true),
        layerCard(
            title: switch (doc.roof.type) {
              RoofType.flat => tr3('平屋顶 · 坡度 2%', 'Тегіс шатыр · еңісі 2%',
                  'Плоская крыша · уклон 2%', 'Flat roof · 2% slope',
                  ky: 'Жалпак чатыр · 2% жантаюу', uz: 'Tekis tom · 2% nishab'),
              RoofType.gable => tr3('双坡屋顶', 'Қос беткейлі шатыр',
                  'Двускатная крыша', 'Gable roof',
                  ky: 'Эки капталдуу чатыр', uz: 'Ikki nishabli tom'),
              RoofType.hip => tr3(
                  '四坡屋顶', 'Төрт беткейлі шатыр', 'Вальмовая крыша', 'Hip roof',
                  ky: 'Төрт капталдуу чатыр', uz: 'Toʻrt nishabli tom'),
            },
            group: 'roof',
            layers: x.roofLayers,
            note: 'roof',
            built: doc.roof.pitched ? builtRoof(doc) : null,
            extra: roofFigures()),
        layerCard(
            title: tr3('地坪 (首层地面)', 'Еден (бірінші қабат)',
                'Пол по грунту (первый этаж)', 'Floor on ground (ground floor)',
                ky: 'Жердеги пол (биринчи кабат)',
                uz: 'Yerdagi pol (birinchi qavat)'),
            group: 'floor',
            layers: x.floorLayers,
            note: 'floor'),
        basementCard(),
        InfoCard(
            title: tr3(
                '室内风格 · 哈萨克乡村',
                'Интерьер · қазақ ауылы стилі',
                'Интерьер · стиль казахского аула',
                'Interior · Kazakh village style',
                ky: 'Интерьер · казак айылынын стили',
                uz: 'Interyer · qozoq qishlogʻi uslubi'),
            children: [
              KvGrid([
                for (final k in [
                  FurnitureKind.rug,
                  FurnitureKind.wallRug,
                  FurnitureKind.sandyq,
                  FurnitureKind.korpe,
                ])
                  Kv('${x.furniture.where((f) => f.kind == k).length}',
                      furnitureName(k)),
              ]),
              Wrap(spacing: 8, runSpacing: 8, children: [
                Btn(
                    label: tr3('布置家具', 'Жиһаз қою', 'Расставить мебель',
                        'Arrange furniture',
                        ky: 'Эмеректерди жайгаштыруу',
                        uz: 'Mebellarni joylashtirish'),
                    icon: YIcons.chair,
                    onPressed: () {
                      showTab('plan');
                      chooseFurniture();
                    })
              ]),
              editableNote('style'),
            ]),
        windowsCard(),
        doorsCard(),
      ]),
      Text(
          tr3(
              '最终厚度、配筋和冻深以当地规范和计算为准。',
              'Нақты қалыңдық, арматура және қату тереңдігі жергілікті нормалар мен есеп бойынша анықталады.',
              'Окончательные толщины, армирование и глубина промерзания определяются по местным нормам и расчёту.',
              'Final thicknesses, reinforcement and frost depth are set by local codes and calculation.',
              ky: 'Акыркы калыңдыктарды, арматураны жана тоңуу тереңдигин жергиликтүү ченемдер жана эсептөө аныктайт.',
              uz: 'Yakuniy qalinliklar, armatura va muzlash chuqurligini mahalliy meʼyorlar va hisob belgilaydi.'),
          style: TextStyle(fontSize: 12, color: t.muted)),
    ]);
  }

  List<Widget> roofFigures() => [
        roofNumbers(),
        Wrap(spacing: 8, runSpacing: 8, children: [
          roofStyleButton(),
          if (history.present.roof.pitched) atticButton(),
          Btn(
              label: tr3('外观和材料', 'Сыртқы көрінісі мен материалы',
                  'Внешний вид и материалы', 'Exterior and materials',
                  ky: 'Сырткы көрүнүшү жана материалдары',
                  uz: 'Tashqi koʻrinish va materiallar'),
              icon: YIcons.palette,
              onPressed: chooseExterior),
        ]),
      ];

  Widget roofNumbers() {
    final roof = history.present.roof;
    if (roof.type == RoofType.flat) {
      return KvGrid([
        Kv(
            '${roof.parapetHeight}',
            tr3('女儿墙高出墙顶 mm', 'Парапет биіктігі, мм', 'Высота парапета, мм',
                'Parapet height, mm',
                ky: 'Парапеттин бийиктиги, мм',
                uz: 'Parapet balandligi, mm'), onTap: () async {
          final v = await askMm(
              tr3('女儿墙高度', 'Парапет биіктігі', 'Высота парапета',
                  'Parapet height',
                  ky: 'Парапеттин бийиктиги', uz: 'Parapet balandligi'),
              roof.parapetHeight ?? 900);
          if (v != null) {
            action('SetRoof', {
              'roof': {'type': 'flat', 'parapetHeight': v}
            });
          }
        }),
        Kv(
            '2%',
            tr3('排水坡度', 'Су ағатын еңіс', 'Уклон для стока воды',
                'Drainage slope',
                ky: 'Суу агуу жантаюусу', uz: 'Suv oqish nishabi')),
        Kv(
            '${history.present.defaults.slabThickness}',
            tr3('屋面板 mm', 'Жабын плитасы, мм', 'Плита покрытия, мм',
                'Roof slab, mm',
                ky: 'Чатыр жабуусу, мм',
                uz: 'Tom yopmasi, mm'), onTap: () async {
          final v = await askMm(
              tr3('楼板厚度', 'Плита қалыңдығы', 'Толщина плиты', 'Slab thickness',
                  ky: 'Жабуунун калыңдыгы', uz: 'Yopma qalinligi'),
              history.present.defaults.slabThickness);
          if (v != null) {
            action('SetDefault', {'field': 'slabThickness', 'value': v});
          }
        }),
      ]);
    }
    Future<void> gable(String field, String title, int value) async {
      final v = await askMm(title, value);
      if (v == null) return;
      action('SetRoof', {
        'roof': {
          'type': roof.type.name,
          if (roof.type == RoofType.gable) 'ridgeDir': roof.ridgeDir!.name,
          'pitchDeg': field == 'pitch' ? v : roof.pitchDeg,
          'overhang': field == 'overhang' ? v : roof.overhang,
        }
      });
    }

    return KvGrid([
      Kv('${roof.pitchDeg}°',
          tr3('坡度', 'Еңісі', 'Уклон', 'Slope', ky: 'Жантаюу', uz: 'Nishab'),
          onTap: () => gable(
              'pitch',
              tr3('坡度 (度)', 'Еңісі (градус)', 'Уклон (градусы)',
                  'Slope (degrees)',
                  ky: 'Жантаюу (градус)', uz: 'Nishab (gradus)'),
              roof.pitchDeg!)),
      Kv(
          '${roof.overhang}',
          tr3('挑檐 mm', 'Карниз, мм', 'Свес карниза, мм', 'Eaves overhang, mm',
              ky: 'Карниздин чыгышы, мм', uz: 'Karniz chiqishi, mm'),
          onTap: () => gable(
              'overhang',
              tr3('挑檐', 'Карниз', 'Свес карниза', 'Eaves overhang',
                  ky: 'Карниздин чыгышы', uz: 'Karniz chiqishi'),
              roof.overhang!)),
      if (roof.type == RoofType.hip)
        Kv(
            '${dec((math.min(history.present.footprint.width, history.present.footprint.depth) / 2 * math.tan(roof.pitchDeg! * math.pi / 180) / 1000).toStringAsFixed(2))} $unitM',
            tr3('屋脊高出墙顶', 'Жота қабырғадан биік', 'Высота конька над стеной',
                'Ridge height above the wall',
                ky: 'Кырчанын дубалдан бийиктиги',
                uz: 'Tizmaning devordan balandligi'))
      else
        Kv(
            roof.ridgeDir == AxisDir.H
                ? tr3('左右', 'көлденең', 'по горизонтали', 'horizontal',
                    ky: 'туурасынан', uz: 'gorizontal')
                : tr3('上下', 'тік', 'по вертикали', 'vertical',
                    ky: 'тикесинен', uz: 'vertikal'),
            tr3('屋脊方向', 'Жота бағыты', 'Направление конька', 'Ridge direction',
                ky: 'Кырчанын багыты', uz: 'Tizma yoʻnalishi'),
            onTap: () => action('SetRoof', {
                  'roof': {
                    'type': 'gable',
                    'ridgeDir': roof.ridgeDir == AxisDir.H ? 'V' : 'H',
                    'pitchDeg': roof.pitchDeg,
                    'overhang': roof.overhang,
                  }
                })),
      atticKv(),
    ]);
  }

  Widget roofStyleButton() => Btn(
      label: tr3('换屋顶样式', 'Шатыр түрін ауыстыру', 'Сменить тип крыши',
          'Change the roof type',
          ky: 'Чатырдын түрүн өзгөртүү', uz: 'Tom turini oʻzgartirish'),
      icon: YIcons.roof,
      onPressed: chooseRoof);

  Widget layerCard(
      {required String title,
      required String group,
      required List<Layer> layers,
      required String note,
      bool horizontal = false,
      List<NamedLayer>? built,
      List<Widget> extra = const []}) {
    final t = Tokens.of(context);
    final names = [for (final l in layers) tr(l.name, l.nameKk)];
    // A pitched roof is drawn as it is built; what is chosen here is its
    // insulation.
    final drawn = built ??
        [for (final (i, l) in layers.indexed) (layer: l, name: names[i])];
    final total = layers.fold(0, (s, l) => s + l.thickness);
    void save(List<Layer> next) =>
        action('SetLayers', {'group': group, 'layers': next});
    Future<void> editLayer(int i) async {
      final l = layers[i];
      final name = await askText(
          tr3('名称', 'Атауы', 'Наименование', 'Name', ky: 'Аталышы', uz: 'Nomi'),
          names[i]);
      if (name == null || !mounted) return;
      final thickness = await askMm(
          tr3('厚度', 'Қалыңдығы', 'Толщина', 'Thickness',
              ky: 'Калыңдыгы', uz: 'Qalinligi'),
          l.thickness);
      if (thickness == null || !mounted) return;
      final material = await showMotionSheet<LayerMaterial>(
          context: context,
          builder: (context) => SafeArea(
                  child: ListView(shrinkWrap: true, children: [
                for (final m in LayerMaterial.values)
                  ListTile(
                      contentPadding: tilePad,
                      leading: SizedBox(
                          width: 28,
                          height: 18,
                          child: CustomPaint(painter: _MaterialSwatch(m, t))),
                      title: Text(materialName(m)),
                      selected: m == l.material,
                      onTap: () => Navigator.pop(context, m))
              ])));
      final next = [...layers];
      next[i] = Layer(
          isWestern ? l.name : name.trim(),
          isWestern ? name.trim() : l.nameKk,
          thickness,
          material ?? l.material);
      save(next);
    }

    return InfoCard(
        title: built == null ? '$title · $total $unitMm' : title,
        trailing: IconButton(
            tooltip: tr3(
                '恢复默认构造',
                'Әдепкі құрылым',
                'Вернуть конструкцию по умолчанию',
                'Restore the default build-up',
                ky: 'Демейки катмарларды калыбына келтирүү',
                uz: 'Standart qatlamlarni tiklash'),
            visualDensity: VisualDensity.compact,
            onPressed: () => save(switch (group) {
                  'wall' => defaultWallLayers,
                  'roof' => defaultRoofLayers,
                  _ => defaultFloorLayers
                }),
            icon: const Icon(YIcons.refresh, size: 18)),
        children: [
          const SizedBox(height: 6),
          SectionView(
              painter: horizontal
                  ? WallSectionPainter(t, layers, names,
                      outside: tr3('室外', 'Сырты', 'Снаружи', 'Outside',
                          ky: 'Сырты', uz: 'Tashqari'),
                      inside: tr3('室内', 'Іші', 'Внутри', 'Inside',
                          ky: 'Ичи', uz: 'Ichkari'))
                  : LayerStackPainter(t, [for (final d in drawn) d.layer],
                      [for (final d in drawn) d.name],
                      scale: group == 'roof' ? 0.22 : 0.2)),
          const SizedBox(height: 6),
          for (var i = 0; i < layers.length; i++)
            if (built == null || layers[i].material == LayerMaterial.ins)
              InkWell(
                onTap: () => editLayer(i),
                child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(children: [
                      SizedBox(
                          width: 22,
                          height: 14,
                          child: CustomPaint(
                              painter: _MaterialSwatch(layers[i].material, t))),
                      const SizedBox(width: 8),
                      Expanded(
                          child: Text(names[i],
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 13))),
                      Text('${layers[i].thickness}',
                          style: mono(color: t.muted)),
                      if (built == null)
                        IconButton(
                          tooltip: tr3('上移', 'Жоғары', 'Вверх', 'Up',
                              ky: 'Өйдө', uz: 'Yuqoriga'),
                          visualDensity: VisualDensity.compact,
                          onPressed: i == 0
                              ? null
                              : () {
                                  final next = [...layers];
                                  next.insert(i - 1, next.removeAt(i));
                                  save(next);
                                },
                          icon: const Icon(YIcons.arrowUp, size: 16)),
                      IconButton(
                          tooltip: tr3('删除这一层', 'Қабатты жою', 'Удалить слой',
                              'Delete the layer',
                              ky: 'Катмарды өчүрүү', uz: 'Qatlamni oʻchirish'),
                          visualDensity: VisualDensity.compact,
                          onPressed: layers.length <= 1
                              ? null
                              : () => save([...layers]..removeAt(i)),
                          icon: const Icon(YIcons.close, size: 16)),
                    ]))),
          Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                  onPressed: () => save([
                        ...layers,
                        Layer(
                            tr3('新构造层', 'Жаңа қабат', 'Новый слой', 'New layer',
                                ky: 'Жаңы катмар', uz: 'Yangi qatlam'),
                            'Жаңа қабат',
                            50,
                            built == null
                                ? LayerMaterial.plaster
                                : LayerMaterial.ins)
                      ]),
                  icon: const Icon(YIcons.add, size: 16),
                  label: Text(tr3(
                      '添加一层', 'Қабат қосу', 'Добавить слой', 'Add a layer',
                      ky: 'Катмар кошуу', uz: 'Qatlam qoʻshish')))),
          ...extra,
          editableNote(note),
        ]);
  }

  Widget foundationCard() {
    final t = Tokens.of(context);
    final doc = history.present;
    final f = doc.extras.foundation;
    final q = foundationTakeoff(doc, derived);
    String n1(double v) => dec(v.toStringAsFixed(1));
    String n0(double v) => '${v.round()}';
    Future<void> edit(String field, String title) async {
      final v = await askMm(title, f.ints[field]!);
      if (v != null) action('SetFoundation', {'field': field, 'value': v});
    }

    final slab = f.type == FoundationType.slab;
    final pile = f.type == FoundationType.pile;
    TableCellData e(String text, String field, String title) =>
        TableCellData(text, numeric: true, onTap: () => edit(field, title));
    final params = <List<TableCellData>>[
      [
        TableCellData(tr3('类型', 'Түрі', 'Тип', 'Type', ky: 'Түрү', uz: 'Turi')),
        TableCellData(
            '${foundationTypeName(f.type)} · ${tr3('点此更换', 'ауыстыру үшін басыңыз', 'нажмите, чтобы сменить', 'tap to change', ky: 'алмаштыруу үчүн басыңыз', uz: 'almashtirish uchun bosing')}',
            onTap: () => action('SetFoundation', {
                  'type': FoundationType
                      .values[(f.type.index + 1) % FoundationType.values.length]
                }))
      ],
      if (slab) ...[
        [
          TableCellData(tr3('板厚 mm', 'Тақта қалыңдығы, мм', 'Толщина плиты, мм',
              'Slab thickness, mm',
              ky: 'Плитанын калыңдыгы, мм', uz: 'Plita qalinligi, mm')),
          e(
              '${f.slabThickness}',
              'slabThickness',
              tr3('筏板厚度', 'Тақта қалыңдығы', 'Толщина плиты', 'Slab thickness',
                  ky: 'Плитанын калыңдыгы', uz: 'Plita qalinligi'))
        ],
        [
          TableCellData(tr3('双层钢筋网间距 mm', 'Екі қабат тордың қадамы, мм',
              'Шаг двух сеток, мм', 'Spacing of the two meshes, mm',
              ky: 'Эки тордун кадамы, мм', uz: 'Ikki toʻr qadami, mm')),
          e(
              '${f.slabBarStep}',
              'slabBarStep',
              tr3('钢筋网间距', 'Тор қадамы', 'Шаг сетки', 'Mesh spacing',
                  ky: 'Тордун кадамы', uz: 'Toʻr qadami'))
        ],
      ],
      if (pile) ...[
        [
          TableCellData(tr3('桩径 mm', 'Қада диаметрі, мм', 'Диаметр сваи, мм',
              'Pile diameter, mm',
              ky: 'Мамынын диаметри, мм', uz: 'Qoziq diametri, mm')),
          e(
              '${f.pileDia}',
              'pileDia',
              tr3('桩径', 'Қада диаметрі', 'Диаметр сваи', 'Pile diameter',
                  ky: 'Мамынын диаметри', uz: 'Qoziq diametri'))
        ],
        [
          TableCellData(tr3('桩深 mm', 'Қада тереңдігі, мм', 'Глубина сваи, мм',
              'Pile depth, mm',
              ky: 'Мамынын тереңдиги, мм', uz: 'Qoziq chuqurligi, mm')),
          e(
              '${f.pileDepth}',
              'pileDepth',
              tr3('桩深', 'Қада тереңдігі', 'Глубина сваи', 'Pile depth',
                  ky: 'Мамынын тереңдиги', uz: 'Qoziq chuqurligi'))
        ],
        [
          TableCellData(tr3(
              '桩距 mm', 'Қада қадамы, мм', 'Шаг свай, мм', 'Pile spacing, mm',
              ky: 'Мамылардын кадамы, мм', uz: 'Qoziqlar qadami, mm')),
          e(
              '${f.pileStep}',
              'pileStep',
              tr3('桩距', 'Қада қадамы', 'Шаг свай', 'Pile spacing',
                  ky: 'Мамылардын кадамы', uz: 'Qoziqlar qadami'))
        ],
      ],
      if (!slab)
        [
          TableCellData(tr3('宽 mm', 'Ені, мм', 'Ширина, мм', 'Width, mm',
              ky: 'Туурасы, мм', uz: 'Eni, mm')),
          e(
              '${f.width}',
              'width',
              tr3('基础宽度', 'Іргетас ені', 'Ширина фундамента',
                  'Foundation width',
                  ky: 'Пайдубалдын туурасы', uz: 'Poydevor eni'))
        ],
      if (!slab)
        [
          TableCellData(tr3('高 mm', 'Биіктігі, мм', 'Высота, мм', 'Height, mm',
              ky: 'Бийиктиги, мм', uz: 'Balandligi, mm')),
          e(
              '${f.height}',
              'height',
              tr3('基础高度', 'Іргетас биіктігі', 'Высота фундамента',
                  'Foundation height',
                  ky: 'Пайдубалдын бийиктиги', uz: 'Poydevor balandligi'))
        ],
      [
        TableCellData(tr3('露出地面 (勒脚) mm', 'Жер үстінде (цоколь), мм',
            'Над землёй (цоколь), мм', 'Above ground (plinth), mm',
            ky: 'Жерден жогору (цоколь), мм', uz: 'Yerdan yuqori (sokol), mm')),
        e(
            '${f.plinth}',
            'plinth',
            tr3('露出地面高度', 'Цоколь биіктігі', 'Высота цоколя', 'Plinth height',
                ky: 'Цоколдун бийиктиги', uz: 'Sokol balandligi'))
      ],
      [
        TableCellData(tr3('砂砾石垫层 mm', 'Құм-қиыршық төсеме, мм',
            'Песчано-гравийная подушка, мм', 'Sand and gravel bed, mm',
            ky: 'Кум-шагыл төшөмө, мм', uz: 'Qum-shagʻal toʻshama, mm')),
        e(
            '${f.cushion}',
            'cushion',
            tr3('垫层厚度', 'Төсеме қалыңдығы', 'Толщина подушки', 'Bed thickness',
                ky: 'Төшөмөнүн калыңдыгы', uz: 'Toʻshama qalinligi'))
      ],
      if (!slab)
        [
          TableCellData(tr3(
              '垫层每侧加宽 mm',
              'Төсеме кеңейтуі, мм',
              'Уширение подушки с каждой стороны, мм',
              'Bed widening on each side, mm',
              ky: 'Төшөмөнүн ар тараптан кеңейиши, мм',
              uz: 'Toʻshamaning har tomondan kengayishi, mm')),
          e(
              '${f.cushionExtra}',
              'cushionExtra',
              tr3('垫层加宽', 'Кеңейту', 'Уширение подушки', 'Bed widening',
                  ky: 'Төшөмөнүн кеңейиши', uz: 'Toʻshama kengayishi'))
        ],
      [
        TableCellData(
            tr3('混凝土', 'Бетон', 'Бетон', 'Concrete', ky: 'Бетон', uz: 'Beton')),
        TableCellData(f.concrete, onTap: () async {
          final v = await askText(
              tr3('混凝土', 'Бетон', 'Бетон', 'Concrete',
                  ky: 'Бетон', uz: 'Beton'),
              f.concrete);
          if (v != null && v.trim().isNotEmpty) {
            action('SetFoundation', {'concrete': v.trim()});
          }
        })
      ],
      if (!slab)
        [
          TableCellData(tr3('上部纵筋 根', 'Үстіңгі арматура, дана',
              'Верхняя арматура, шт.', 'Top bars, pcs',
              ky: 'Үстүнкү чыбыктар, даана', uz: 'Yuqori sterjenlar, dona')),
          e(
              '${f.topBars}',
              'topBars',
              tr3('上部纵筋根数', 'Үстіңгі арматура саны', 'Число верхних стержней',
                  'Number of top bars',
                  ky: 'Үстүнкү чыбыктардын саны', uz: 'Yuqori sterjenlar soni'))
        ],
      if (!slab)
        [
          TableCellData(tr3('下部纵筋 根', 'Астыңғы арматура, дана',
              'Нижняя арматура, шт.', 'Bottom bars, pcs',
              ky: 'Астыңкы чыбыктар, даана', uz: 'Pastki sterjenlar, dona')),
          e(
              '${f.bottomBars}',
              'bottomBars',
              tr3('下部纵筋根数', 'Астыңғы арматура саны', 'Число нижних стержней',
                  'Number of bottom bars',
                  ky: 'Астыңкы чыбыктардын саны', uz: 'Pastki sterjenlar soni'))
        ],
      [
        TableCellData(tr3('纵筋直径 Ø', 'Арматура Ø', 'Арматура Ø', 'Rebar Ø',
            ky: 'Арматура Ø', uz: 'Armatura Ø')),
        e(
            '${f.barDia}',
            'barDia',
            tr3('纵筋直径', 'Арматура диаметрі', 'Диаметр арматуры',
                'Rebar diameter',
                ky: 'Арматуранын диаметри', uz: 'Armatura diametri'))
      ],
      if (!slab)
        [
          TableCellData(tr3('箍筋 Ø / 间距', 'Қамыт Ø / қадамы', 'Хомуты Ø / шаг',
              'Stirrups Ø / spacing',
              ky: 'Хомут Ø / кадам', uz: 'Xomut Ø / qadam')),
          TableCellData('Ø${f.stirrupDia} @${f.stirrupStep}', numeric: true,
              onTap: () async {
            await edit(
                'stirrupDia',
                tr3('箍筋直径', 'Қамыт диаметрі', 'Диаметр хомутов',
                    'Stirrup diameter',
                    ky: 'Хомуттун диаметри', uz: 'Xomut diametri'));
            if (mounted) {
              await edit(
                  'stirrupStep',
                  tr3('箍筋间距', 'Қамыт қадамы', 'Шаг хомутов', 'Stirrup spacing',
                      ky: 'Хомуттун кадамы', uz: 'Xomut qadami'));
            }
          })
        ],
      [
        TableCellData(tr3(
            '保护层 mm', 'Қорғаныш қабаты, мм', 'Защитный слой, мм', 'Cover, mm',
            ky: 'Коргоочу катмар, мм', uz: 'Himoya qatlami, mm')),
        e(
            '${f.cover}',
            'cover',
            tr3('保护层', 'Қорғаныш қабаты', 'Защитный слой', 'Cover',
                ky: 'Коргоочу катмар', uz: 'Himoya qatlami'))
      ],
      if (!slab)
        [
          TableCellData(tr3(
              '承重墙判定 (墙厚 ≥) mm',
              'Көтергіш қабырға (≥), мм',
              'Несущая стена (толщина ≥), мм',
              'Load-bearing wall (thickness ≥), mm',
              ky: 'Көтөрүүчү дубал (калыңдыгы ≥), мм',
              uz: 'Yuk koʻtaruvchi devor (qalinligi ≥), mm')),
          e(
              '${f.bearingMin}',
              'bearingMin',
              tr3(
                  '承重墙最小厚度',
                  'Көтергіш қабырғаның ең аз қалыңдығы',
                  'Минимальная толщина несущей стены',
                  'Minimum load-bearing wall thickness',
                  ky: 'Көтөрүүчү дубалдын минималдуу калыңдыгы',
                  uz: 'Yuk koʻtaruvchi devorning minimal qalinligi'))
        ],
      if (!slab)
        [
          TableCellData(tr3('隔墙基础', 'Қалқа іргетасы',
              'Фундамент под перегородки', 'Foundation under partitions',
              ky: 'Тосмо дубалдардын астындагы пайдубал',
              uz: 'Toʻsiq devorlar ostidagi poydevor')),
          TableCellData(
              f.partitions
                  ? '${f.partitionWidth} × ${f.partitionHeight} · ${f.partitionBars}Ø${f.partitionBarDia}'
                  : tr3('不做 (点此开启)', 'Жоқ (қосу үшін басыңыз)',
                      'Нет (нажмите, чтобы включить)', 'None (tap to turn on)',
                      ky: 'Жок (күйгүзүү үчүн басыңыз)',
                      uz: 'Yoʻq (yoqish uchun bosing)'),
              numeric: f.partitions,
              onTap: () =>
                  action('SetFoundation', {'partitions': !f.partitions}))
        ],
    ];
    const kg = barKgPerM;
    final m = unitM;
    final m2 = unitM2;
    final m3 = unitM3;
    final qty = <List<TableCellData>>[
      if (pile)
        [
          TableCellData(
              '${tr3('桩', 'Қадалар', 'Сваи', 'Piles', ky: 'Мамылар', uz: 'Qoziqlar')} Ø${f.pileDia} × ${f.pileDepth}'),
          TableCellData('${q.piles.length}', numeric: true),
          TableCellData(unitName('pcs'))
        ],
      if (q.mainLength > 0)
        [
          TableCellData(
              '${tr3('主基础长度', 'Негізгі іргетас ұзындығы', 'Длина основного фундамента', 'Main foundation length', ky: 'Негизги пайдубалдын узундугу', uz: 'Asosiy poydevor uzunligi')} ${f.width}×${f.height}'),
          TableCellData(n1(q.mainLength / 1000), numeric: true),
          TableCellData(m)
        ],
      if (q.partitionLength > 0)
        [
          TableCellData(
              '${tr3('隔墙基础长度', 'Қалқа іргетасы ұзындығы', 'Длина фундамента под перегородки', 'Partition foundation length', ky: 'Тосмо астындагы пайдубалдын узундугу', uz: 'Toʻsiq ostidagi poydevor uzunligi')} ${f.partitionWidth}×${f.partitionHeight}'),
          TableCellData(n1(q.partitionLength / 1000), numeric: true),
          TableCellData(m)
        ],
      [
        TableCellData(
            tr3('混凝土', 'Бетон', 'Бетон', 'Concrete', ky: 'Бетон', uz: 'Beton')),
        TableCellData(
            '${n1(q.concrete / 1e9)} (+3% ≈ ${n1(q.concrete * 1.03 / 1e9)})',
            numeric: true),
        TableCellData(m3)
      ],
      [
        TableCellData(
            '${tr3('纵筋', 'Бойлық арматура', 'Продольная арматура', 'Longitudinal rebar', ky: 'Узатасынан арматура', uz: 'Boʻylama armatura')} Ø${f.barDia}'),
        TableCellData(
            '${n0(q.mainBarLength / 1000)} $m ≈ ${n0(q.mainBarLength / 1000 * kg(f.barDia))} kg',
            numeric: true),
        const TableCellData('')
      ],
      if (q.partitionLength > 0)
        [
          TableCellData(
              '${tr3('隔墙纵筋', 'Қалқа арматурасы', 'Арматура под перегородки', 'Partition rebar', ky: 'Тосмо арматурасы', uz: 'Toʻsiq armaturasi')} Ø${f.partitionBarDia}'),
          TableCellData(
              '${n0(q.partitionBarLength / 1000)} $m ≈ ${n0(q.partitionBarLength / 1000 * kg(f.partitionBarDia))} kg',
              numeric: true),
          const TableCellData('')
        ],
      [
        TableCellData(
            '${tr3('箍筋', 'Қамыт', 'Хомут', 'Stirrup', ky: 'Хомут', uz: 'Xomut')} Ø${f.stirrupDia}'),
        TableCellData(
            '${q.stirrups} ${tr3('个', 'дана', 'шт.', 'pcs', ky: 'даана', uz: 'dona')} · ${n0(q.stirrupLength / 1000)} $m ≈ ${n0(q.stirrupLength / 1000 * kg(f.stirrupDia))} kg',
            numeric: true),
        const TableCellData('')
      ],
      [
        TableCellData(
            '${tr3('挖土 (沟宽', 'Топырақ қазу (ор ені', 'Выемка грунта (ширина траншеи', 'Excavation (trench width', ky: 'Казуу иштери (траншеянын туурасы', uz: 'Qazish ishlari (transheya eni')} ${dec(((f.width + 600) / 1000).toStringAsFixed(2))})'),
        TableCellData(n1(q.excavation / 1e9), numeric: true),
        TableCellData(m3)
      ],
      [
        TableCellData(tr3('砂砾石垫层', 'Құм-қиыршық төсеме',
            'Песчано-гравийная подушка', 'Sand and gravel bed',
            ky: 'Кум-шагыл төшөмө', uz: 'Qum-shagʻal toʻshama')),
        TableCellData(n1(q.cushion / 1e9), numeric: true),
        TableCellData(m3)
      ],
      [
        TableCellData(tr3('模板 (两侧)', 'Қалып (екі жағы)',
            'Опалубка (с двух сторон)', 'Formwork (both sides)',
            ky: 'Калып (эки тарабы)', uz: 'Qolip (ikki tomoni)')),
        TableCellData(n1(q.formwork / 1e6), numeric: true),
        TableCellData(m2)
      ],
      [
        TableCellData(tr3(
            '外侧 XPS 50', 'Сыртқы XPS 50', 'Наружный XPS 50', 'Outer XPS 50',
            ky: 'Сырткы XPS 50', uz: 'Tashqi XPS 50')),
        TableCellData(n1(q.xps / 1e6), numeric: true),
        TableCellData(m2)
      ],
      [
        TableCellData(tr3(
            '保温散水 (混凝土 + XPS)',
            'Жылы отмостка (бетон + XPS)',
            'Утеплённая отмостка (бетон + XPS)',
            'Insulated apron (concrete + XPS)',
            ky: 'Жылуу отмостка (бетон + XPS)',
            uz: 'Isitilgan otmostka (beton + XPS)')),
        TableCellData(n1(q.blinding / 1e6), numeric: true),
        TableCellData(m2)
      ],
      [
        TableCellData(tr3(
            '水平防水 (2 层)',
            'Көлденең гидрооқшау (2 қабат)',
            'Горизонтальная гидроизоляция (2 слоя)',
            'Damp-proof course (2 layers)',
            ky: 'Гидроизоляция (2 катмар)',
            uz: 'Gidroizolyatsiya (2 qatlam)')),
        TableCellData(n1(q.waterproofing / 1e6), numeric: true),
        TableCellData(m2)
      ],
      [
        TableCellData(tr3('预留套管', 'Гильзалар', 'Гильзы', 'Sleeves',
            ky: 'Гильзалар', uz: 'Gilzalar')),
        TableCellData('${doc.extras.sleeves.length}', numeric: true),
        TableCellData(tr3('个', 'дана', 'шт.', 'pcs', ky: 'даана', uz: 'dona'))
      ],
    ];
    final labels = {
      'ground': tr3('室外地面', 'жер беті', 'уровень земли', 'ground level',
          ky: 'жер деңгээли', uz: 'yer sathi'),
      'wall':
          '${tr3('外墙', 'Сыртқы қабырға', 'Толщина наружной стены', 'Outer wall thickness', ky: 'Сырткы дубалдын калыңдыгы', uz: 'Tashqi devor qalinligi')} ${doc.defaults.outerWallThickness}',
      'damp': tr3(
          '水平防水：2 层卷材',
          'Көлденең гидрооқшау: 2 қабат',
          'Горизонтальная гидроизоляция: 2 слоя рулонного материала',
          'Damp-proof course: 2 layers of roll membrane',
          ky: 'Гидроизоляция: 2 катмар рулон мембрана',
          uz: 'Gidroizolyatsiya: 2 qatlam rulonli membrana'),
      'topBars':
          '${tr3('上部纵筋', 'Үстіңгі арматура', 'Верхняя арматура', 'Top rebar', ky: 'Үстүнкү арматура', uz: 'Yuqori armatura')} ${f.topBars}Ø${f.barDia}',
      'floor': tr3('地坪（见地坪构造）', 'Еден (еден құрылымын қараңыз)',
          'Пол (см. конструкцию пола)', 'Floor (see floor build-up)',
          ky: 'Пол (пол катмарларын караңыз)',
          uz: 'Pol (pol qatlamlariga qarang)'),
      'stirrups':
          '${tr3('箍筋', 'Қамыт', 'Хомут', 'Stirrup', ky: 'Хомут', uz: 'Xomut')} Ø${f.stirrupDia} @${f.stirrupStep}',
      'concrete':
          '${tr3('混凝土', 'Бетон', 'Бетон', 'Concrete', ky: 'Бетон', uz: 'Beton')} ${f.concrete}',
      'bottomBars':
          '${tr3('下部纵筋', 'Астыңғы арматура', 'Нижняя арматура', 'Bottom rebar', ky: 'Астыңкы арматура', uz: 'Pastki armatura')} ${f.bottomBars}Ø${f.barDia}',
      'cover':
          '${tr3('保护层', 'Қорғаныш қабаты', 'Защитный слой', 'Cover', ky: 'Коргоочу катмар', uz: 'Himoya qatlami')} ${f.cover} $unitMm',
      'cushion':
          '${tr3('砂砾石垫层', 'Құм-қиыршық', 'Песчано-гравийная подушка', 'Sand and gravel bed', ky: 'Кум-шагыл төшөмө', uz: 'Qum-shagʻal toʻshama')} ${f.cushion}',
      'blind': tr3(
          '保温散水 1000 · 下铺 XPS 50',
          'Жылы отмостка 1000 · астында XPS 50',
          'Утеплённая отмостка 1000 · снизу XPS 50',
          'Insulated apron 1000 · XPS 50 below',
          ky: 'Жылуу отмостка 1000 · астында XPS 50',
          uz: 'Isitilgan otmostka 1000 · ostida XPS 50'),
      'xps': tr3('XPS 50 + 沥青防水', 'XPS 50 + битум', 'XPS 50 + битум',
          'XPS 50 + bitumen',
          ky: 'XPS 50 + битум', uz: 'XPS 50 + bitum'),
    };
    return InfoCard(
        title: slab
            ? '${foundationTypeName(f.type)} · ${f.slabThickness}'
            : '${foundationTypeName(f.type)} · ${f.width} × ${f.height}',
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          IconButton(
              tooltip: tr3('在平面图中查看', 'Жоспардан көру', 'Открыть на плане',
                  'Open on the plan',
                  ky: 'Планда ачуу', uz: 'Rejada ochish'),
              visualDensity: VisualDensity.compact,
              onPressed: () => update(() {
                    showFoundation = true;
                    floorIndex = 0;
                    derive();
                    tab = 'plan';
                  }),
              icon: const Icon(YIcons.layers, size: 18)),
          IconButton(
              tooltip: tr3(
                  '恢复默认参数',
                  'Әдепкі параметрлер',
                  'Вернуть параметры по умолчанию',
                  'Restore the default parameters',
                  ky: 'Демейки параметрлерди калыбына келтирүү',
                  uz: 'Standart parametrlarni tiklash'),
              visualDensity: VisualDensity.compact,
              onPressed: () => action('SetFoundation', {'reset': true}),
              icon: const Icon(YIcons.refresh, size: 18)),
        ]),
        children: [
          const SizedBox(height: 8),
          if (!slab)
            SectionView(
                painter: FoundationSectionPainter(
                    t, f, doc.defaults.outerWallThickness, labels)),
          const SizedBox(height: 8),
          grid2([
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(
                  tr3('参数', 'Параметрлер', 'Параметры', 'Parameters',
                      ky: 'Параметрлер', uz: 'Parametrlar'),
                  style: const TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w700)),
              PlainTable(rows: params),
            ]),
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(
                  '${tr3('材料用量', 'Материал көлемі', 'Расход материалов', 'Material quantities', ky: 'Материалдардын көлөмү', uz: 'Material miqdorlari')} · ${dec((doc.footprint.width / 1000).toString())}×${dec((doc.footprint.depth / 1000).toString())}',
                  style: const TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w700)),
              PlainTable(rows: qty),
              Note(tr3(
                  '钢筋长度含约 8% 搭接和转角附加筋；未计混凝土垫块和绑扎丝。',
                  'Арматура ұзындығына ~8% жалғау мен бұрыш қосымшасы кірді; тірек пен байлау сымы кірмейді.',
                  'В длину арматуры включено ~8% на нахлёст и угловые усиления; фиксаторы и вязальная проволока не учтены.',
                  "Rebar length includes ~8% for laps and corner reinforcement; chairs and tie wire aren't included.",
                  ky: 'Арматуранын узундугуна кабатталуу жана бурчтарды бекемдөө үчүн ~8% кошулган; тирөөчтөр жана байлоочу зым кирбейт.',
                  uz: 'Armatura uzunligiga ustma-ustlik va burchaklarni mustahkamlash uchun ~8% qoʻshilgan; tayanchlar va bogʻlovchi sim kirmaydi.')),
              const SizedBox(height: 6),
              sleevesEditor(),
            ]),
          ]),
          editableNote('foundation', color: t.warnText),
        ]);
  }

  Widget sleevesEditor() {
    final t = Tokens.of(context);
    final sleeves = history.present.extras.sleeves;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(
          tr3('预留套管', 'Гильзалар', 'Гильзы', 'Sleeves',
              ky: 'Гильзалар', uz: 'Gilzalar'),
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
      for (final s in sleeves)
        Row(children: [
          Icon(YIcons.dot, size: 10, color: t.chk),
          const SizedBox(width: 6),
          Expanded(
              child: Text(
                  '${sleeveName(s.kind)} Ø${s.diameter} · (${s.x}, ${s.y})',
                  style: mono(size: 12))),
          IconButton(
              tooltip: deleteText,
              visualDensity: VisualDensity.compact,
              onPressed: () => action('DeleteSleeve', {'sleeveId': s.id}),
              icon: const Icon(YIcons.close, size: 16)),
        ]),
      Wrap(spacing: 6, children: [
        for (final kind in SleeveKind.values)
          Btn(
              label: '+ ${sleeveName(kind)}',
              onPressed: () async {
                final walls = wallsOf(derived.floors.first.base,
                        history.present.extras.foundation)
                    .where((w) => w.role == WallRole.exterior)
                    .toList();
                if (walls.isEmpty) return;
                final w = walls[(sleeves.length) % walls.length];
                final cx = ((w.rect.left + w.rect.right) / 2).round();
                final cy = ((w.rect.bottom + w.rect.top) / 2).round();
                final along = (sleeves.length + 1) * 700;
                action('AddSleeve', {
                  'x': w.horizontal
                      ? (w.rect.left + along)
                          .clamp(w.rect.left, w.rect.right)
                          .round()
                      : cx,
                  'y': w.horizontal
                      ? cy
                      : (w.rect.bottom + along)
                          .clamp(w.rect.bottom, w.rect.top)
                          .round(),
                  'diameter': kind == SleeveKind.sewer ? 110 : 50,
                  'kind': kind
                });
                update(() => showFoundation = true);
              }),
      ]),
    ]);
  }

  Widget windowsCard() {
    final windows = [
      for (final g in derived.floors)
        for (final p in g.openings)
          if (p.opening.kind != OpeningKind.door) p
    ];
    final d = history.present.defaults;
    return InfoCard(
        title: tr3('窗', 'Терезе', 'Окно', 'Window', ky: 'Терезе', uz: 'Deraza'),
        children: [
          KvGrid([
            Kv(
                '${windows.length} ${tr3('扇', 'дана', 'шт.', 'pcs', ky: 'даана', uz: 'dona')}',
                tr3('窗 / 推拉门', 'Терезе / сырғымалы есік',
                    'Окно / раздвижная дверь', 'Window / sliding door',
                    ky: 'Терезе / жылма эшик', uz: 'Deraza / surma eshik')),
            Kv(
                '${dec((windows.fold(0.0, (s, p) => s + p.opening.width * p.opening.height) / 1e6).toStringAsFixed(2))} $unitM2',
                tr3('总窗面积', 'Жалпы терезе ауданы', 'Общая площадь окон',
                    'Total window area',
                    ky: 'Терезелердин жалпы аянты',
                    uz: 'Derazalarning umumiy maydoni')),
            Kv(
                '${d.windowSill}',
                tr3('常规窗台高 mm', 'Әдеттегі терезе алды, мм',
                    'Обычная высота подоконника, мм', 'Usual sill height, mm',
                    ky: 'Терезе алдынын адаттагы бийиктиги, мм',
                    uz: 'Deraza tokchasining odatiy balandligi, mm'),
                onTap: () async {
              final v = await askMm(
                  tr3('默认窗台高度', 'Әдепкі терезе алды',
                      'Высота подоконника по умолчанию', 'Default sill height',
                      ky: 'Терезе алдынын демейки бийиктиги',
                      uz: 'Deraza tokchasining standart balandligi'),
                  d.windowSill);
              if (v != null) {
                action('SetDefault', {'field': 'windowSill', 'value': v});
              }
            }),
            Kv(
                '${d.windowWidth} × ${d.windowHeight}',
                tr3('新窗默认 mm', 'Жаңа терезе, мм', 'Новое окно, мм',
                    'New window, mm',
                    ky: 'Жаңы терезе, мм',
                    uz: 'Yangi deraza, mm'), onTap: () async {
              final w = await askMm(
                  tr3('默认窗宽', 'Әдепкі терезе ені', 'Ширина окна по умолчанию',
                      'Default window width',
                      ky: 'Терезенин демейки туурасы',
                      uz: 'Derazaning standart eni'),
                  d.windowWidth);
              if (w != null) {
                action('SetDefault', {'field': 'windowWidth', 'value': w});
              }
              if (!mounted) return;
              final h = await askMm(
                  tr3('默认窗高', 'Әдепкі терезе биіктігі',
                      'Высота окна по умолчанию', 'Default window height',
                      ky: 'Терезенин демейки бийиктиги',
                      uz: 'Derazaning standart balandligi'),
                  d.windowHeight);
              if (h != null) {
                action('SetDefault', {'field': 'windowHeight', 'value': h});
              }
            }),
          ]),
          editableNote('windows'),
        ]);
  }

  Widget doorsCard() {
    final d = history.present.defaults;
    final entrance = [
      for (final g in derived.floors)
        for (final p in g.openings)
          if (p.opening.id == history.present.mainEntranceOpeningId) p
    ].firstOrNull;
    return InfoCard(
        title: tr3('门', 'Есік', 'Дверь', 'Door', ky: 'Эшик', uz: 'Eshik'),
        children: [
          KvGrid([
            Kv(
                entrance == null
                    ? '—'
                    : '${entrance.opening.width} × ${entrance.opening.height}',
                tr3('入户门', 'Кіреберіс есігі', 'Входная дверь', 'Front door',
                    ky: 'Кире бериш эшик', uz: 'Kirish eshigi')),
            Kv(
                '${d.doorWidth} × ${d.doorHeight}',
                tr3(
                    '室内门默认',
                    'Ішкі есік, әдепкі',
                    'Межкомнатная дверь, по умолчанию',
                    'Interior door, default',
                    ky: 'Ички эшик, демейки',
                    uz: 'Ichki eshik, standart'), onTap: () async {
              final w = await askMm(
                  tr3('默认门宽', 'Әдепкі есік ені', 'Ширина двери по умолчанию',
                      'Default door width',
                      ky: 'Эшиктин демейки туурасы',
                      uz: 'Eshikning standart eni'),
                  d.doorWidth);
              if (w != null) {
                action('SetDefault', {'field': 'doorWidth', 'value': w});
              }
              if (!mounted) return;
              final h = await askMm(
                  tr3('默认门高', 'Әдепкі есік биіктігі',
                      'Высота двери по умолчанию', 'Default door height',
                      ky: 'Эшиктин демейки бийиктиги',
                      uz: 'Eshikning standart balandligi'),
                  d.doorHeight);
              if (h != null) {
                action('SetDefault', {'field': 'doorHeight', 'value': h});
              }
            }),
            Kv(
                '${[
                  for (final g in derived.floors) ...g.openings
                ].where((p) => p.opening.kind == OpeningKind.door).length}',
                tr3('门 总数', 'Есік саны', 'Количество дверей', 'Number of doors',
                    ky: 'Эшиктердин саны', uz: 'Eshiklar soni')),
          ]),
          editableNote('doors'),
        ]);
  }
}

class _MaterialSwatch extends CustomPainter {
  const _MaterialSwatch(this.material, this.t);
  final LayerMaterial material;
  final Tokens t;
  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    paintMaterial(canvas, r, material, t);
    canvas.drawRect(
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = t.ink
          ..strokeWidth = 0.8);
  }

  @override
  bool shouldRepaint(covariant _MaterialSwatch old) => old.material != material;
}

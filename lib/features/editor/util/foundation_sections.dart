import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/render2d/section_painters.dart';
import 'package:yusal/service/settings/settings.dart';

String get underBearing => tr3('外墙和承重墙下', 'Көтергіш қабырғалар астында',
    'Под несущими стенами', 'Under bearing walls',
    ky: 'Көтөрүүчү дубалдардын астында', uz: 'Yuk koʻtaruvchi devorlar ostida');
String get underPartitions => tr3('隔墙下', 'Қалқа қабырғалар астында',
    'Под перегородками', 'Under partitions',
    ky: 'Тосмолордун астында', uz: 'Toʻsiqlar ostida');

/// The size a foundation is known by.
String foundationSize(FoundationSpec f) => switch (f.type) {
      FoundationType.slab => '${f.slabThickness} $unitMm',
      FoundationType.pile => 'Ø${f.pileDia} × ${f.pileDepth}',
      FoundationType.strip => '${f.width} × ${f.height}',
    };

/// The cuts through the strips a house stands on, each with its name and the
/// part of the sheet's height it may take: under the bearing walls and,
/// with [partitions], under the partitions. A slab has none, nor have piles:
/// a strip on its bed of gravel is not what stands on them.
List<(String, FoundationSectionPainter, double)> foundationSections(
    HouseDocument doc,
    {required bool partitions}) {
  final f0 = doc.extras.foundation;
  if (f0.type != FoundationType.strip) return const [];
  final topName = tr3('上部纵筋', 'Үстіңгі арматура', 'Верхняя арматура', 'Top rebar', ky: 'Үстүнкү арматура', uz: 'Yuqori armatura');
  final bottomName = tr3('下部纵筋', 'Астыңғы арматура', 'Нижняя арматура', 'Bottom rebar', ky: 'Астыңкы арматура', uz: 'Pastki armatura');
  final stirrupName = tr3('箍筋', 'Қамыт', 'Хомут', 'Stirrup', ky: 'Хомут', uz: 'Xomut');
  final labels = {
    'ground': tr3('室外地面', 'жер беті', 'уровень земли', 'ground level', ky: 'жер деңгээли', uz: 'yer sathi'),
    'wall':
        '${tr3('外墙', 'Сыртқы қабырға', 'Толщина наружной стены', 'Outer wall thickness', ky: 'Сырткы дубалдын калыңдыгы', uz: 'Tashqi devor qalinligi')} ${doc.defaults.outerWallThickness}',
    'damp': tr3('水平防水：2 层卷材', 'Көлденең гидрооқшау: 2 қабат',
        'Горизонтальная гидроизоляция: 2 слоя рулонного материала',
        'Damp-proof course: 2 layers of roll membrane', ky: 'Гидроизоляция: 2 катмар рулон мембрана', uz: 'Gidroizolyatsiya: 2 qatlam rulonli membrana'),
    'topBars': '$topName ${f0.topBars}Ø${f0.barDia}',
    'floor': tr3('地坪（见地坪构造）', 'Еден (еден құрылымын қараңыз)',
        'Пол (см. конструкцию пола)',
        'Floor (see floor build-up)', ky: 'Пол (пол катмарларын караңыз)', uz: 'Pol (pol qatlamlariga qarang)'),
    'stirrups': '$stirrupName Ø${f0.stirrupDia} @${f0.stirrupStep}',
    'concrete': '${tr3('混凝土', 'Бетон', 'Бетон', 'Concrete', ky: 'Бетон', uz: 'Beton')} ${f0.concrete}',
    'bottomBars': '$bottomName ${f0.bottomBars}Ø${f0.barDia}',
    'cover':
        '${tr3('保护层', 'Қорғаныш қабаты', 'Защитный слой', 'Cover', ky: 'Коргоочу катмар', uz: 'Himoya qatlami')} ${f0.cover} $unitMm',
    'cushion':
        '${tr3('砂砾石垫层', 'Құм-қиыршық', 'Песчано-гравийная подушка', 'Sand and gravel bed', ky: 'Кум-шагыл төшөмө', uz: 'Qum-shagʻal toʻshama')} ${f0.cushion}',
    'blind': tr3(
        '保温散水 1000 · 下铺 XPS 50',
        'Жылы отмостка 1000 · астында XPS 50',
        'Утеплённая отмостка 1000 · снизу XPS 50',
        'Insulated apron 1000 · XPS 50 below', ky: 'Жылуу отмостка 1000 · астында XPS 50', uz: 'Isitilgan otmostka 1000 · ostida XPS 50'),
    'xps': tr3('XPS 50 + 沥青防水', 'XPS 50 + битум', 'XPS 50 + битум', 'XPS 50 + bitumen', ky: 'XPS 50 + битум', uz: 'XPS 50 + bitum'),
  };
  final up = f0.partitionBars ~/ 2;
  final down = f0.partitionBars - up;
  return [
    (
      '$underBearing · ${f0.width} × ${f0.height}',
      FoundationSectionPainter(
          Tokens.light, f0, doc.defaults.outerWallThickness, labels),
      partitions ? 0.36 : 0.55
    ),
    if (partitions)
      (
        '$underPartitions · ${f0.partitionWidth} × ${f0.partitionHeight}',
        FoundationSectionPainter(
            Tokens.light,
            f0
                .withInt('width', f0.partitionWidth)
                .withInt('height', f0.partitionHeight)
                .withInt('topBars', up)
                .withInt('bottomBars', down)
                .withInt('barDia', f0.partitionBarDia)
                .withInt('stirrupDia', f0.partitionStirrupDia),
            doc.defaults.innerWallThickness,
            {
              for (final k in ['damp', 'floor', 'concrete', 'cover', 'cushion'])
                k: labels[k]!,
              'wall': tr3('内墙', 'Ішкі қабырға', 'Внутренняя стена', 'Inner wall',
                  ky: 'Ички дубал', uz: 'Ichki devor'),
              'topBars': '$topName $upØ${f0.partitionBarDia}',
              'bottomBars': '$bottomName $downØ${f0.partitionBarDia}',
              'stirrups':
                  '$stirrupName Ø${f0.partitionStirrupDia} @${f0.stirrupStep}',
            },
            inner: true),
        0.26
      ),
  ];
}

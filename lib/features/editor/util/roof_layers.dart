import 'package:yusal/features/editor/engine/core/analysis/materials.dart';
import 'package:yusal/features/editor/engine/core/analysis/roof_timber.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';
import 'package:yusal/service/settings/settings.dart';

/// Boards under a cold attic, mm, as the material list counts them.
const ceilingBoardMm = ceilingBoard;

typedef NamedLayer = ({Layer layer, String name});

/// The roof as it is built, from the top: what a drawing shows. A flat roof
/// has the layers of the document; a pitched one is what the material list
/// buys for it, and of the document's layers only the insulation is its own.
/// A thickness of 0 is one nobody has said.
List<NamedLayer> builtRoof(HouseDocument doc) {
  final x = doc.extras;
  if (!doc.roof.pitched) {
    return [
      for (final l in x.roofLayers) (layer: l, name: tr(l.name, l.nameKk))
    ];
  }
  final t = x.cost.details.timber;
  final ins = [
    for (final l in x.roofLayers)
      if (l.material == LayerMaterial.ins && l.thickness > 0) l
  ];
  NamedLayer layer(String name, int thickness, LayerMaterial of) =>
      (layer: Layer(name, name, thickness, of), name: name);
  return [
    layer(roofCoveringName(x.exterior.roof), 0, LayerMaterial.metal),
    if (x.exterior.roof == RoofCovering.shingle)
      layer('OSB', 9, LayerMaterial.wood),
    layer(
        '${tr3('挂瓦条', 'Торлама', 'Обрешётка', 'Battens', ky: 'Торчо', uz: 'Obreshetka')} 25×100 @${t.battenStep}',
        25,
        LayerMaterial.wood),
    layer(
        tr3('防水透气膜', 'Гидрооқшау мембранасы', 'Подкровельная мембрана',
            'Roof underlay',
            ky: 'Чатыр мембранасы', uz: 'Tom osti membranasi'),
        0,
        LayerMaterial.film),
    layer(
        '${tr3('椽子', 'Итарқа', 'Стропила', 'Rafters', ky: 'Устундар', uz: 'Stropila')} ${t.rafterWidth}×${t.rafterDepth} @${t.rafterStep}',
        t.rafterDepth,
        LayerMaterial.wood),
    // Without a layer of its own the list takes 200 mm.
    if (ins.isEmpty)
      layer(
          tr3('岩棉', 'Минералды мақта', 'Минеральная вата', 'Mineral wool',
              ky: 'Минерал пахта', uz: 'Mineral paxta'),
          atticWool(doc.extras.roofLayers),
          LayerMaterial.ins),
    for (final l in ins) (layer: l, name: tr(l.name, l.nameKk)),
    if (doc.roof.attic) ...[
      layer(
          tr3('隔汽层', 'Бу оқшаулағыш', 'Пароизоляция', 'Vapour barrier',
              ky: 'Буу тосмо', uz: 'Bugʻ izolyatsiyasi'),
          0,
          LayerMaterial.film),
      layer(
          '${tr3('石膏板', 'Гипсокартон', 'Гипсокартон', 'Plasterboard', ky: 'Гипсокартон', uz: 'Gipsokarton')} ${dec('12.5')} $unitMm',
          0,
          LayerMaterial.gyp),
    ] else
      layer(
          tr3('顶棚木板', 'Төбе тақтайы', 'Доска потолка', 'Ceiling boards',
              ky: 'Шып тактайы', uz: 'Shift taxtasi'),
          ceilingBoard,
          LayerMaterial.wood),
  ];
}

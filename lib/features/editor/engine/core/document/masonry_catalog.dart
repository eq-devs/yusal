import 'package:yusal/features/editor/engine/core/document/extras_planning.dart';

/// What walls are laid from: three groups of brick, six of block and the
/// cinder block sold beside them, each with the sizes it is usually made in.
/// It ships with the app, so it is there without a connection; the back end
/// serves the same list under the same version. Pure Dart.
///
/// A size being on this list says that it is made, not that it may carry a
/// house: that is for the project and the maker's papers. The density mark
/// of a block (D500) is not its strength. A unit without a price has none
/// here either, and is said to need one.

/// Goes up when an entry changes or is added; an entry is never given
/// another meaning.
const masonryCatalogVersion = 1;

enum MasonryGroup { brick, block, special }

class MasonryKind {
  const MasonryKind(
      {required this.group,
      required this.key,
      required this.sizes,
      required this.density,
      this.lambda,
      this.marks = const [],
      this.byVolume = false});
  final MasonryGroup group;

  /// Its key on the shopping list, kept for good: prices and purchases are
  /// written down under it.
  final String key;

  /// The usual size first.
  final List<BlockSpec> sizes;

  /// Usual weight of a cubic metre of it, kg, voids counted: for lorries,
  /// not for loads on a wall.
  final int density;

  /// Usual conductivity of the wall laid from it, thousandths of W/(m·K);
  /// null where the design's own wall layer says it.
  final int? lambda;

  /// What sellers call it by besides its size.
  final List<String> marks;

  /// Sold by the cubic metre rather than by the piece.
  final bool byVolume;
}

const _brickSizes = [
  BlockSpec(length: 250, height: 65, width: 120),
  BlockSpec(length: 250, height: 88, width: 120),
];
const _halfBlock = [BlockSpec(length: 390, height: 188, width: 190)];

const masonryCatalog = <MasonryUnit, MasonryKind>{
  MasonryUnit.brick: MasonryKind(
      group: MasonryGroup.brick,
      key: 'brick',
      sizes: [
        ..._brickSizes,
        BlockSpec(length: 250, height: 140, width: 120),
      ],
      density: 1800,
      lambda: 700,
      marks: [
        'M75 hollow',
        'M100 hollow',
        'M125 hollow',
        'M100 solid',
        'M125 solid',
        'M150 solid',
      ]),
  MasonryUnit.silicate: MasonryKind(
      group: MasonryGroup.brick,
      key: 'brickSilicate',
      sizes: _brickSizes,
      density: 1850,
      lambda: 870,
      marks: ['M100', 'M125', 'M150', 'M200']),
  MasonryUnit.concreteBrick: MasonryKind(
      group: MasonryGroup.brick,
      key: 'brickConcrete',
      sizes: _brickSizes,
      density: 2000,
      lambda: 930,
      marks: ['M100', 'M150', 'M200']),
  MasonryUnit.aerated: MasonryKind(
      group: MasonryGroup.block,
      key: 'blockAerated',
      sizes: [
        BlockSpec(length: 600, height: 200, joint: 0),
        BlockSpec(length: 600, height: 250, joint: 0),
        BlockSpec(length: 600, height: 300, joint: 0),
      ],
      density: 600,
      marks: ['D400', 'D500', 'D600', 'D700'],
      byVolume: true),
  MasonryUnit.foam: MasonryKind(
      group: MasonryGroup.block,
      key: 'blockFoam',
      sizes: [
        BlockSpec(length: 600, height: 300),
        BlockSpec(length: 600, height: 200),
      ],
      density: 700,
      lambda: 260,
      marks: ['D500', 'D600', 'D700', 'D800']),
  MasonryUnit.sandCement: MasonryKind(
      group: MasonryGroup.block,
      key: 'blockSand',
      sizes: _halfBlock,
      density: 1500,
      lambda: 800,
      marks: ['M50', 'M75', 'M100']),
  MasonryUnit.claydite: MasonryKind(
      group: MasonryGroup.block,
      key: 'blockClaydite',
      sizes: _halfBlock,
      density: 1000,
      lambda: 410,
      marks: ['M35', 'M50', 'M75']),
  MasonryUnit.polystyrene: MasonryKind(
      group: MasonryGroup.block,
      key: 'blockPolystyrene',
      sizes: [
        BlockSpec(length: 500, height: 200, width: 300),
        BlockSpec(length: 600, height: 300),
      ],
      density: 500,
      lambda: 200,
      marks: ['D400', 'D500', 'D600']),
  MasonryUnit.ceramicBlock: MasonryKind(
      group: MasonryGroup.block,
      key: 'blockCeramic',
      sizes: [BlockSpec(length: 250, height: 219)],
      density: 850,
      lambda: 220,
      marks: ['M75', 'M100', 'M125', 'M150']),
  MasonryUnit.cinder: MasonryKind(
      group: MasonryGroup.special,
      key: 'blockCinder',
      sizes: _halfBlock,
      density: 1220,
      lambda: 500,
      marks: ['M35', 'M50', 'M75', 'M100']),
};

/// The unit each shopping-list key is.
final masonryUnitOf = {
  for (final e in masonryCatalog.entries) e.value.key: e.key
};

extension MasonryUnitKind on MasonryUnit {
  MasonryKind get kind => masonryCatalog[this]!;

  /// Its key on the shopping list.
  String get key => kind.key;
}

/// A whole number of blocks laid in a joint this thin goes on glue.
const thinJoint = 3;

/// The list as the back end serves it, to check that the two agree.
Map<String, Object?> masonryCatalogJson() => {
      'version': masonryCatalogVersion,
      'units': [
        for (final e in masonryCatalog.entries)
          {
            'id': e.key.name,
            'group': e.value.group.name,
            'key': e.value.key,
            'sold_by': e.value.byVolume ? 'm3' : 'pcs',
            'density': e.value.density,
            if (e.value.lambda != null) 'lambda': e.value.lambda,
            'marks': e.value.marks,
            'sizes': [
              for (final s in e.value.sizes)
                {
                  'length': s.length,
                  if (s.width > 0) 'width': s.width,
                  'height': s.height,
                  'joint': s.joint,
                }
            ],
          }
      ],
    };

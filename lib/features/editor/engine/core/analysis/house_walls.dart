import 'package:yusal/features/editor/engine/core/analysis/block_layout.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/wall_cost.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';

/// The walls as people see them: a whole side of the house from corner to
/// corner, not the pieces the engine keeps between two junctions. The sums
/// are those of the pieces (see wall_cost.dart). Pure Dart.

/// Which way an outside wall faces, seen by someone at the front door.
enum WallSide { front, back, left, right }

/// A door or a window as it stands in a wall, metres along it from its start
/// and up from the floor.
typedef WallHole = ({
  String id,
  double from,
  double to,
  double sill,
  double head
});

class HouseWall {
  const HouseWall(
      {required this.pieces,
      required this.rects,
      required this.horizontal,
      required this.outward,
      required this.holes,
      this.side,
      this.number});

  /// The engine's pieces, from the start of the wall to its end.
  final List<WallShare> pieces;
  final List<PlanRect> rects;

  /// Runs along x on the plan.
  final bool horizontal;

  /// Which way its outside looks across it: -1 to the lower coordinate, 1 to
  /// the higher; 0 for an inner wall.
  final int outward;
  final List<WallHole> holes;
  final WallSide? side;

  /// Its number among the walls of the same floor facing the same way; null
  /// for the only one.
  final int? number;

  WallRef get ref => pieces.first.ref;
  Set<WallRef> get refs => {for (final p in pieces) p.ref};
  int get floor => pieces.first.floor;
  bool get inner => pieces.first.inner;
  double get height => pieces.first.height;
  double get length => pieces.fold(0.0, (s, p) => s + p.length);
  double get openings => pieces.fold(0.0, (s, p) => s + p.openings);
  double get share => pieces.fold(0.0, (s, p) => s + p.share);

  /// Faces in m²: the whole of it, its doors and windows, what is laid.
  double get gross => length * height / 1e6;
  double get open => openings / 1e6;
  double get net => pieces.fold(0.0, (s, p) => s + p.net);

  /// The body of the wall on the plan.
  PlanRect get rect => rects.reduce((a, b) => PlanRect(
      a.left < b.left ? a.left : b.left,
      a.bottom < b.bottom ? a.bottom : b.bottom,
      a.right > b.right ? a.right : b.right,
      a.top > b.top ? a.top : b.top));

  HouseWall numbered(int n) => HouseWall(
      pieces: pieces,
      rects: rects,
      horizontal: horizontal,
      outward: outward,
      holes: holes,
      side: side,
      number: n);
}

/// The outside walls of the house, or its [inner] ones, floor by floor.
List<HouseWall> houseWalls(HouseDocument doc, DerivedHouse derived,
    {required bool inner}) {
  final shares = {
    for (final s in inner
        ? innerWallShares(doc, derived)
        : exteriorWallShares(doc, derived))
      s.ref: s
  };
  final door = [
    for (final f in derived.floors)
      for (final p in f.openings)
        if (p.opening.id == doc.mainEntranceOpeningId) p
  ].firstOrNull;
  final frontTop = door?.axis.id == '@top';
  final out = <HouseWall>[];
  for (final floor in derived.floors) {
    final base = floor.base;
    final all = [
      for (final (i, s) in base.wallSegments.indexed)
        if (shares[s.ref] case final share?)
          (seg: s, rect: base.wallRects[i], share: share)
    ];
    int outward(WallSegment s) {
      if (inner || s.edges.isEmpty) return 0;
      final e = s.edges.first;
      final low = e.negative == null || base.owners[e.negative] == null;
      return low ? -1 : 1;
    }

    final groups =
        <List<({WallSegment seg, PlanRect rect, WallShare share})>>[];
    all.sort((a, b) {
      final byAxis = a.seg.axis.id.compareTo(b.seg.axis.id);
      return byAxis != 0 ? byAxis : a.seg.start.pos.compareTo(b.seg.start.pos);
    });
    for (final w in all) {
      final last = groups.lastOrNull?.last;
      if (last != null &&
          last.seg.axis.id == w.seg.axis.id &&
          last.seg.end.pos == w.seg.start.pos &&
          last.share.thickness == w.share.thickness &&
          outward(last.seg) == outward(w.seg)) {
        groups.last.add(w);
      } else {
        groups.add([w]);
      }
    }
    final floorWalls = <HouseWall>[];
    for (final g in groups) {
      final first = g.first.seg;
      final h = first.axis.dir == AxisDir.H;
      final o = outward(first);
      final from = first.start.pos.toDouble();
      final refs = {for (final p in g) p.seg.ref};
      floorWalls.add(HouseWall(
          pieces: [for (final p in g) p.share],
          rects: [for (final p in g) p.rect],
          horizontal: h,
          outward: o,
          side: inner
              ? null
              : h
                  ? ((o < 0) != frontTop ? WallSide.front : WallSide.back)
                  : ((o < 0) != frontTop ? WallSide.left : WallSide.right),
          holes: [
            for (final p in floor.openings)
              if (p.status == 'ok' && refs.contains(p.host?.ref))
                (
                  id: p.opening.id,
                  from: (p.start - from) / 1000,
                  to: (p.end - from) / 1000,
                  sill: p.opening.sill / 1000,
                  head: (p.opening.sill + p.opening.height) / 1000
                )
          ]));
    }
    final alike = <WallSide?, List<HouseWall>>{};
    for (final w in floorWalls) {
      (alike[w.side] ??= []).add(w);
    }
    for (final same in alike.values) {
      out.addAll(same.length < 2
          ? same
          : [for (final (i, w) in same.indexed) w.numbered(i + 1)]);
    }
  }
  return out;
}

/// What a whole wall takes and costs: the sums of its pieces, before the
/// reserve.
class HouseWallCost {
  const HouseWallCost(this.pieces, this.layouts);
  final List<WallCost> pieces;

  /// How each piece is laid, course by course.
  final List<WallLayout> layouts;

  /// Whole blocks taken off the pallet, the cut ones among them: summed over
  /// the walls, what the shopping list starts from before its spare.
  int get blocks => layouts.fold(0, (s, l) => s + l.mothers);
  double get materials => pieces.fold(0.0, (s, p) => s + p.budgetMaterials);
  double get labour => pieces.fold(0.0, (s, p) => s + p.budgetLabour);
  double get before => materials + labour;

  /// Its share of what the whole house lays, product by product, the block
  /// first.
  List<WallMaterial> get goods {
    final out = <(String, String), WallMaterial>{};
    WallMaterial sum(WallMaterial a, WallMaterial b) => WallMaterial(
        key: a.key,
        quantity: a.quantity + b.quantity,
        unit: a.unit,
        detail: a.detail,
        price: a.price,
        priceUnit: a.priceUnit,
        priced: a.priced + b.priced,
        source: a.source,
        parts: _merge([...a.parts, ...b.parts], sum));
    for (final p in pieces) {
      for (final m in p.materials) {
        final k = (m.key, m.detail);
        final was = out[k];
        out[k] = was == null ? m : sum(was, m);
      }
    }
    return out.values.toList();
  }

  static List<WallMaterial> _merge(List<WallMaterial> all,
      WallMaterial Function(WallMaterial, WallMaterial) sum) {
    final out = <(String, String), WallMaterial>{};
    for (final m in all) {
      final k = (m.key, m.detail);
      final was = out[k];
      out[k] = was == null ? m : sum(was, m);
    }
    return out.values.toList();
  }
}

HouseWallCost houseWallCost(
        HouseDocument doc, DerivedHouse derived, HouseWall wall,
        {required CostEstimate estimate, PriceBook? book}) =>
    HouseWallCost([
      for (final p in wall.pieces)
        wallCost(doc, derived, p.ref,
            currency: estimate.currency, book: book, estimate: estimate)!
    ], [
      for (final p in wall.pieces) wallLayout(doc, derived, p.ref)!
    ]);

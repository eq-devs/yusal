import 'package:yusal/features/editor/engine/core/document/house_extras.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';

/// Where a dragged piece of furniture should land: flush against a wall
/// of the room it is in when it is within [reach] mm of that wall,
/// otherwise where it is. [rooms] are the clear rectangles of each room.
/// One already flush in [before], where it was a moment ago, lets go only
/// half as far again, so it does not jump on and off as the finger shakes.
FurnitureItem snapToWalls(FurnitureItem f, Iterable<List<PlanRect>> rooms,
    {int reach = 150, FurnitureItem? before}) {
  final cx = f.x + f.width / 2;
  final cy = f.y + f.depth / 2;
  for (final clear in rooms) {
    final rect = clear.where((r) => r.contains(cx, cy)).firstOrNull;
    if (rect == null) continue;
    // An edge is a wall unless the room carries on past it.
    bool wall(double x, double y) => !clear.any((r) => r.contains(x, y));
    var x = f.x;
    var y = f.y;
    int near(bool held) => held ? reach * 3 ~/ 2 : reach;
    final left = rect.left.ceil();
    final right = rect.right.floor() - f.width;
    final bottom = rect.bottom.ceil();
    final top = rect.top.floor() - f.depth;
    if ((f.x - rect.left).abs() <= near(before?.x == left) &&
        wall(rect.left - 1, cy)) {
      x = left;
    } else if ((rect.right - f.right).abs() <= near(before?.x == right) &&
        wall(rect.right + 1, cy)) {
      x = right;
    }
    if ((f.y - rect.bottom).abs() <= near(before?.y == bottom) &&
        wall(cx, rect.bottom - 1)) {
      y = bottom;
    } else if ((rect.top - f.top).abs() <= near(before?.y == top) &&
        wall(cx, rect.top + 1)) {
      y = top;
    }
    return f.copyWith(x: x, y: y);
  }
  return f;
}

import 'dart:math' as math;
import 'dart:ui';

/// Where names and prices stand in a column beside the house, each joined
/// to its place by a line: as near the height of the place as the others
/// let it, and in an order in which no two lines cross. Pure Dart.

/// One label to be seated: where on the house its line ends, and its height.
typedef ColumnLabel = ({Offset anchor, double height});

/// The top of each label, in the order given, in a column [room] high whose
/// lines start at [x]. Labels that do not fit are for the caller to leave
/// out beforehand (see [columnFits]).
List<double> seatColumn(List<ColumnLabel> labels, double x, double room,
    {double top = 6, double gap = 6}) {
  final order = [for (var i = 0; i < labels.length; i++) i]..sort((a, b) {
      final (p, q) = (labels[a].anchor, labels[b].anchor);
      final byY = p.dy.compareTo(q.dy);
      return byY != 0 ? byY : p.dx.compareTo(q.dx);
    });
  final at = List<double>.filled(labels.length, top);
  void seat() {
    var y = top;
    for (final i in order) {
      final l = labels[i];
      at[i] = math.max(y, l.anchor.dy - l.height / 2);
      y = at[i] + l.height + gap;
    }
    var limit = room;
    for (final i in order.reversed) {
      at[i] = math.min(at[i], limit - labels[i].height);
      limit = at[i] - gap;
    }
  }

  Offset end(int i) => Offset(x, at[i] + labels[i].height / 2);
  double side(Offset a, Offset b, Offset c) =>
      (b.dx - a.dx) * (c.dy - a.dy) - (b.dy - a.dy) * (c.dx - a.dx);
  bool cross(int i, int j) {
    final (a, b, c, d) = (labels[i].anchor, end(i), labels[j].anchor, end(j));
    return side(a, b, c) * side(a, b, d) < 0 &&
        side(c, d, a) * side(c, d, b) < 0;
  }

  seat();
  for (var round = 0; round < labels.length + 4; round++) {
    var moved = false;
    for (var k = 0; k + 1 < order.length; k++) {
      if (!cross(order[k], order[k + 1])) continue;
      final i = order[k];
      order[k] = order[k + 1];
      order[k + 1] = i;
      moved = true;
      seat();
    }
    if (!moved) break;
  }
  return at;
}

/// How many of [heights], given the most important first, fit in [room]
/// with [rest] kept for the one that says what the others come to.
int columnFits(List<double> heights, double room, double rest,
    {double top = 6, double gap = 6}) {
  double all(int n) => heights.take(n).fold(top, (s, h) => s + h + gap);
  if (all(heights.length) - gap <= room) return heights.length;
  var n = heights.length;
  while (n > 0 && all(n) + rest > room) {
    n--;
  }
  return n;
}

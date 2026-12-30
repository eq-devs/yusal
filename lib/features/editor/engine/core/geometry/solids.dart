/// Square-edged bodies along the axes of the plan, for taking off concrete
/// and masonry where they run into each other: what two of them share is
/// counted once. A turned or sloping body is not one of these. Pure Dart,
/// millimetres.
class Solid {
  const Solid(this.x0, this.x1, this.y0, this.y1, this.z0, this.z1);
  final double x0;
  final double x1;
  final double y0;
  final double y1;
  final double z0;
  final double z1;

  bool get isEmpty => !(x1 > x0 && y1 > y0 && z1 > z0);
  double get volume => isEmpty ? 0 : (x1 - x0) * (y1 - y0) * (z1 - z0);

  Solid meet(Solid o) => Solid(
      x0 > o.x0 ? x0 : o.x0,
      x1 < o.x1 ? x1 : o.x1,
      y0 > o.y0 ? y0 : o.y0,
      y1 < o.y1 ? y1 : o.y1,
      z0 > o.z0 ? z0 : o.z0,
      z1 < o.z1 ? z1 : o.z1);
}

/// Volume of all of [solids] together, each part of space once, mm³.
double unionVolume(Iterable<Solid> solids) {
  final all = [
    for (final s in solids)
      if (!s.isEmpty) s
  ];
  if (all.isEmpty) return 0;
  if (all.length == 1) return all.single.volume;
  List<double> cuts(double Function(Solid) a, double Function(Solid) b) => {
        for (final s in all) ...[a(s), b(s)]
      }.toList()
        ..sort();
  final xs = cuts((s) => s.x0, (s) => s.x1);
  var sum = 0.0;
  // Slab by slab along x, only what stands in the slab is looked at.
  for (var i = 0; i + 1 < xs.length; i++) {
    final here = [
      for (final s in all)
        if (s.x0 <= xs[i] && s.x1 >= xs[i + 1]) s
    ];
    if (here.isEmpty) continue;
    final ys = {
      for (final s in here) ...[s.y0, s.y1]
    }.toList()
      ..sort();
    for (var j = 0; j + 1 < ys.length; j++) {
      final spans = [
        for (final s in here)
          if (s.y0 <= ys[j] && s.y1 >= ys[j + 1]) (s.z0, s.z1)
      ]..sort((a, b) => a.$1.compareTo(b.$1));
      var height = 0.0;
      var top = double.negativeInfinity;
      for (final (a, b) in spans) {
        if (b <= top) continue;
        height += b - (a > top ? a : top);
        top = b;
      }
      sum += (xs[i + 1] - xs[i]) * (ys[j + 1] - ys[j]) * height;
    }
  }
  return sum;
}

/// What is left of [s] once [taken] have their part of it, mm³.
double volumeLess(Solid s, Iterable<Solid> taken) {
  if (s.isEmpty) return 0;
  final left = s.volume - unionVolume([for (final t in taken) s.meet(t)]);
  return left < 0 ? 0 : left;
}

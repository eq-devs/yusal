/// Find one closest valid centre per free interval in wall-local mm.
/// The start must be an integer, including for an odd opening width.
List<double> openingFits(
    double length, int width, double tap, List<(double, double)> occupied) {
  if (width <= 0 || width > length) return [];
  final ordered = [...occupied]..sort((a, b) => a.$1.compareTo(b.$1));
  final result = <double>[];
  var left = 0.0;
  void gap(double right) {
    final first = left.ceil();
    final last = (right - width).floor();
    if (first > last) return;
    result.add(width / 2 + (tap - width / 2).round().clamp(first, last));
  }

  for (final (a, b) in ordered) {
    if (a >= length) break;
    if (b <= left || b <= a) continue;
    gap(a);
    left = b;
  }
  gap(length);
  result.sort((a, b) {
    final order = (a - tap).abs().compareTo((b - tap).abs());
    return order == 0 ? a.compareTo(b) : order;
  });
  return result;
}

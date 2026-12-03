import 'dart:ui';
import 'package:meta/meta.dart';

/// A label standing by a part of the house in the 3D view: what the part
/// is and what it comes to, tied to it by a line. The numbers are the
/// page's; the view only finds where each label can stand.
@immutable
class SceneTag {
  const SceneTag(this.part, this.title, this.amount, this.color, {this.material});
  final String part;
  final String title;
  final String amount;
  final Color color;
  final String? material;

  String label(bool detailed) => detailed && material != null
      ? '$title · $material'
      : title;
}

/// How the labels are drawn, in the page's own colours.
@immutable
class SceneTagStyle {
  const SceneTagStyle(
      {required this.panel,
      required this.ink,
      required this.muted,
      required this.line});
  final Color panel;
  final Color ink;
  final Color muted;
  final Color line;
}

/// Whether the house is near enough for its parts to be labelled. [share]
/// is how much of the view's short side the house takes; [shown] is
/// whether the labels are there now, so that they do not flicker at the
/// edge: they come at one size and go at a smaller one.
bool tagsFit(double share, bool shown) => share > (shown ? 0.19 : 0.24);

/// Where labels of [sizes] stand in a view of [view], each by its
/// [anchors] point on the house: pushed outward from the middle of the
/// view, kept inside it, clear of [avoid] and of each other. A label
/// with no room left is null.
List<Rect?> placeTags(List<Offset> anchors, List<Size> sizes, Size view,
    {List<Rect> avoid = const [], double margin = 6, double gap = 6}) {
  final out = List<Rect?>.filled(anchors.length, null);
  final taken = [...avoid];
  final order = [for (var i = 0; i < anchors.length; i++) i]
    ..sort((a, b) => anchors[a].dy.compareTo(anchors[b].dy));
  final mid = view.center(Offset.zero);
  for (final i in order) {
    final a = anchors[i];
    final s = sizes[i];
    if (s.width + margin * 2 > view.width ||
        s.height + margin * 2 > view.height) {
      continue;
    }
    final left = a.dx < mid.dx;
    final up = a.dy < mid.dy;
    double clampX(double x) => x.clamp(margin, view.width - margin - s.width);
    double clampY(double y) => y.clamp(margin, view.height - margin - s.height);
    final x = clampX(left ? a.dx - s.width - 22 : a.dx + 22);
    var y = clampY(up ? a.dy - s.height - 14 : a.dy + 14);
    Rect at(double y) => Rect.fromLTWH(x, y, s.width, s.height);
    Rect? hit(Rect r) {
      for (final t in taken) {
        if (t.inflate(gap).overlaps(r)) return t;
      }
      return null;
    }

    // Down past whatever is in the way, then up if the bottom is reached.
    Rect? box = at(y);
    for (var tries = 0; tries < 12 && box != null; tries++) {
      final t = hit(box);
      if (t == null) break;
      y = t.bottom + gap + 0.5;
      box = y + s.height + margin > view.height ? null : at(y);
    }
    if (box == null || hit(box) != null) {
      y = clampY(up ? a.dy - s.height - 14 : a.dy + 14);
      box = at(y);
      for (var tries = 0; tries < 12 && box != null; tries++) {
        final t = hit(box);
        if (t == null) break;
        y = t.top - gap - 0.5 - s.height;
        box = y < margin ? null : at(y);
      }
    }
    if (box == null || hit(box) != null) continue;
    out[i] = box;
    taken.add(box);
  }
  // Two labels one over the other whose lines would cross change places,
  // when each still has room where the other stood.
  bool free(int i, Rect r) {
    if (r.left < 0 ||
        r.top < 0 ||
        r.right > view.width ||
        r.bottom > view.height) {
      return false;
    }
    for (final t in avoid) {
      if (t.overlaps(r)) return false;
    }
    for (var k = 0; k < out.length; k++) {
      if (k != i && out[k] != null && out[k]!.overlaps(r)) return false;
    }
    return true;
  }

  for (var i = 0; i < out.length; i++) {
    for (var j = i + 1; j < out.length; j++) {
      final a = out[i];
      final b = out[j];
      if (a == null || b == null) continue;
      if (a.right <= b.left || b.right <= a.left) continue;
      final anchorsDown = anchors[i].dy < anchors[j].dy;
      if (anchors[i].dy == anchors[j].dy || anchorsDown == (a.top < b.top)) {
        continue;
      }
      final a2 = Rect.fromLTWH(a.left, b.top, a.width, a.height);
      final b2 = Rect.fromLTWH(b.left, a.top, b.width, b.height);
      out[i] = null;
      out[j] = null;
      if (!a2.overlaps(b2) && free(i, a2) && free(j, b2)) {
        out[i] = a2;
        out[j] = b2;
      } else {
        out[i] = a;
        out[j] = b;
      }
    }
  }
  return out;
}

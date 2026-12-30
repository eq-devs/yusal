import 'dart:math' as math;
import 'dart:ui';
import 'package:meta/meta.dart';
import 'package:yusal/features/editor/engine/render3d/scene_model.dart';

/// A size that stands on the house itself, at a place in it in metres.
@immutable
class SceneMark {
  const SceneMark(this.id, this.text, {required this.at});
  final String id;
  final String text;
  final Vec3 at;
}

/// Where marks of [sizes] stand in [view]: each on its [anchors] point, moved
/// no further than it must to be clear of the others and of [avoid].
List<Rect?> placeMarks(List<Offset> anchors, List<Size> sizes, Size view,
    {List<Rect> avoid = const [], double margin = 4, double gap = 3}) {
  final out = List<Rect?>.filled(anchors.length, null);
  final taken = [...avoid];
  for (var i = 0; i < anchors.length; i++) {
    final s = sizes[i];
    if (s.width + margin * 2 > view.width ||
        s.height + margin * 2 > view.height) {
      continue;
    }
    Rect at(Offset c) => Rect.fromCenter(
        center: Offset(
            c.dx.clamp(margin + s.width / 2, view.width - margin - s.width / 2),
            c.dy.clamp(
                margin + s.height / 2, view.height - margin - s.height / 2)),
        width: s.width,
        height: s.height);
    bool free(Rect r) => !taken.any((t) => t.inflate(gap).overlaps(r));
    Rect? box = at(anchors[i]);
    if (!free(box)) {
      box = null;
      final step = math.max(8.0, s.height * 0.4);
      search:
      for (var ring = 1; ring <= 12; ring++) {
        for (final (dx, dy) in const [
          (0, -1),
          (0, 1),
          (1, 0),
          (-1, 0),
          (1, -1),
          (-1, -1),
          (1, 1),
          (-1, 1)
        ]) {
          final r = at(anchors[i] + Offset(dx * step * ring, dy * step * ring));
          if (free(r)) {
            box = r;
            break search;
          }
        }
      }
    }
    if (box == null) continue;
    out[i] = box;
    taken.add(box);
  }
  return out;
}

/// A line drawn over the house, in metres: a joint between two blocks, the
/// edge of a layer, a steel bar, a dimension with its two end strokes.
enum StudyLine { joint, edge, bar, dimension }

typedef SceneStroke = ({StudyLine kind, Vec3 a, Vec3 b});

/// A place of the house looked at closely: where the camera goes, and what
/// is drawn there that the house itself does not have.
@immutable
class SceneStudy {
  const SceneStudy(
      {required this.id,
      required this.low,
      required this.high,
      required this.yaw,
      required this.pitch,
      this.faces,
      this.strokes});

  /// Two studies of the same id are the same place, seen the same way.
  final String id;
  final Vec3 low;
  final Vec3 high;
  final double yaw;
  final double pitch;

  /// What stands there besides the house, by how far it has come out of it,
  /// 0 to 1: the layers of a wall drawn apart.
  final List<Face3> Function(double open)? faces;
  final List<SceneStroke> Function(double open)? strokes;
}

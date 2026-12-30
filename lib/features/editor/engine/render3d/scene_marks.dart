import 'dart:math' as math;
import 'dart:ui';
import 'package:meta/meta.dart';
import 'package:yusal/features/editor/engine/render3d/scene_model.dart';

/// What stands on the house itself, tied to a place in it: the number a part
/// has in the price list, an amount, or a size. Smaller than a label
/// (scene_tags.dart), and always all there.
enum MarkKind { pin, amount, size }

@immutable
class SceneMark {
  const SceneMark(this.id, this.text,
      {this.kind = MarkKind.pin,
      this.part,
      this.at,
      this.said,
      this.on = false,
      this.tap = true})
      : assert(part != null || at != null, 'a mark stands somewhere');

  final String id;
  final String text;
  final MarkKind kind;

  /// The part of the house it stands by, or the place itself in metres.
  final String? part;
  final Vec3? at;

  /// How it is read out, when the text alone says too little.
  final String? said;
  final bool on;
  final bool tap;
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
/// edge of a layer, a dimension with its two end strokes.
enum StudyLine { joint, edge, dimension }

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

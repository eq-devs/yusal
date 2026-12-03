import 'dart:math';
import 'dart:ui';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/render3d/scene_tags.dart';

void main() {
  const view = Size(360, 420);
  const size = Size(118, 40);

  test('labels stay in the view and clear of each other', () {
    final r = Random(7);
    for (var round = 0; round < 200; round++) {
      final anchors = [
        for (var i = 0; i < 4; i++)
          Offset(40 + r.nextDouble() * 280, 40 + r.nextDouble() * 340)
      ];
      final boxes = placeTags(anchors, [for (final _ in anchors) size], view);
      final placed = boxes.whereType<Rect>().toList();
      for (final b in placed) {
        expect(b.left >= 0 && b.right <= view.width, isTrue);
        expect(b.top >= 0 && b.bottom <= view.height, isTrue);
      }
      for (var i = 0; i < placed.length; i++) {
        for (var j = i + 1; j < placed.length; j++) {
          expect(placed[i].overlaps(placed[j]), isFalse);
        }
      }
    }
  });

  test('labels whose points coincide are still set apart', () {
    const a = Offset(180, 200);
    final boxes = placeTags([a, a, a], [size, size, size], view);
    expect(boxes.whereType<Rect>().length, 3);
  });

  test('a label keeps clear of what is already on the view', () {
    const button = Rect.fromLTWH(304, 8, 48, 48);
    final boxes =
        placeTags([const Offset(300, 70)], [size], view, avoid: [button]);
    expect(boxes.single, isNotNull);
    expect(boxes.single!.overlaps(button), isFalse);
  });

  test('labels one over the other stand in the order of their points', () {
    // Three points close together on the left: the last has no room
    // under the others and goes above them.
    final anchors = [
      const Offset(150, 300),
      const Offset(200, 330),
      const Offset(150, 331),
    ];
    final boxes = placeTags(anchors, [size, size, size], view);
    final a = boxes[0]!;
    final c = boxes[2]!;
    expect(a.top < c.top, isTrue);
  });

  test('a label too big for the view is left out', () {
    expect(
        placeTags([const Offset(10, 10)], [const Size(400, 40)], view), [null]);
  });

  test('labels come at one size and go at a smaller one', () {
    expect(tagsFit(0.25, false), isTrue);
    expect(tagsFit(0.21, false), isFalse);
    expect(tagsFit(0.21, true), isTrue);
    expect(tagsFit(0.18, true), isFalse);
  });
}

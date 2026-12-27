import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/editor/editor_parts.dart';

/// Rooms and stairs put down by size, as a stamp the finger moves.
extension StampToolPart on HouseEditorState {
  bool get spatialTool => tool == EditorTool.box || tool == EditorTool.split;

  bool get stamping => tool == EditorTool.box && roomStamp != null;

  bool get stairStamping => stamping && stampStair;

  /// The stair's width and length typed in; it stays on its corner.
  Future<void> resizeStair(Stair stair) async {
    final at = resolveRect(base.axes, stair.region).rect;
    if (at == null) return;
    final w = await length(
        tr3('楼梯间的宽（米）', 'Баспалдақ орнының ені (м)',
            'Ширина места под лестницу (м)', 'Stair space width (m)',
            ky: 'Тепкич ордунун туурасы (м)', uz: 'Zinapoya joyining eni (m)'),
        at.right - at.left);
    if (w == null || !mounted) return;
    final d = await length(
        tr3('楼梯间的长（米）', 'Баспалдақ орнының ұзындығы (м)',
            'Длина места под лестницу (м)', 'Stair space length (m)',
            ky: 'Тепкич ордунун узундугу (м)',
            uz: 'Zinapoya joyining uzunligi (m)'),
        at.top - at.bottom);
    if (d == null || !mounted) return;
    startStairStamp(moving: stair, size: (w: w, d: d));
    update(() => setStamp(at.left.toDouble(), at.bottom.toDouble(), reach: 0));
  }

  /// Puts the stamp's lower left corner near ([x], [y]): inside the house,
  /// on a wall line when one is close, else on the 100 mm grid.
  void setStamp(double x, double y, {double reach = 250}) {
    final s = roomStamp!;
    final fp = history.present.footprint;
    int place(double low, int length, int extent, List<ResolvedAxis> axes) {
      final v = low.round().clamp(0, math.max(0, extent - length));
      for (final a in axes) {
        if ((a.pos - v).abs() < reach) return a.pos;
      }
      for (final a in axes) {
        if ((a.pos - (v + length)).abs() < reach) return a.pos - length;
      }
      return ((v / 100).round() * 100).clamp(0, math.max(0, extent - length));
    }

    final left = place(x, s.w, fp.width, base.axes.v);
    final bottom = place(y, s.d, fp.depth, base.axes.h);
    spatialStart = Offset(left.toDouble(), bottom.toDouble());
    spatialEnd = Offset((left + s.w).toDouble(), (bottom + s.d).toDouble());
    spatialPreview = PlanRect(
        spatialStart!.dx, spatialStart!.dy, spatialEnd!.dx, spatialEnd!.dy);
    validateSpatialPreview();
    if (spatialError == null) placementHint = null;
  }

  /// Starts sliding a [type] room of [w] × [d] mm, first in the corner
  /// asked for, or the first corner where it fits.
  void startStamp(RoomType type, int w, int d, String corner) {
    final fp = history.present.footprint;
    update(() {
      clearSelection();
      clearWallSelection();
      view3d = false;
      tool = EditorTool.box;
      brush = type;
      stampStair = false;
      movingStairId = null;
      roomStamp = (w: w, d: d);
      // At the corner asked for, or the nearest place to it that works;
      // never off to another corner. Where nothing near it works, it
      // stays in that corner and says why.
      final x0 = corner.endsWith('l') ? 0.0 : (fp.width - w).toDouble();
      final y0 = corner.startsWith('b') ? 0.0 : (fp.depth - d).toDouble();
      final sx = corner.endsWith('l') ? 1 : -1;
      final sy = corner.startsWith('b') ? 1 : -1;
      const steps = [0, 300, 600, 1200, 2000];
      final tries = [
        for (final i in steps)
          for (final j in steps) (i, j)
      ]..sort((a, b) => (a.$1 + a.$2).compareTo(b.$1 + b.$2));
      var found = false;
      for (final (i, j) in tries) {
        if (x0 + sx * i < 0 || x0 + sx * i + w > fp.width) continue;
        if (y0 + sy * j < 0 || y0 + sy * j + d > fp.depth) continue;
        setStamp(x0 + sx * i, y0 + sy * j);
        if (spatialError == null) {
          found = true;
          break;
        }
      }
      // Nothing near the corner: the nearest corner of a room it fits in,
      // so it lies where it can be put down instead of where it cannot.
      if (!found) {
        final rooms = [
          for (final g in base.roomGeometry)
            for (final r in g.clearRects)
              if (r.right - r.left >= w - stampWalls &&
                  r.top - r.bottom >= d - stampWalls)
                for (final (x, y) in [
                  (r.left, r.bottom),
                  (r.right - w, r.bottom),
                  (r.left, r.top - d),
                  (r.right - w, r.top - d)
                ])
                  (
                    x.clamp(0, math.max(0, fp.width - w)).toDouble(),
                    y.clamp(0, math.max(0, fp.depth - d)).toDouble()
                  )
        ]..sort((a, b) => ((a.$1 - x0).abs() + (a.$2 - y0).abs())
            .compareTo((b.$1 - x0).abs() + (b.$2 - y0).abs()));
        for (final (x, y) in rooms) {
          setStamp(x, y);
          if (spatialError == null) {
            found = true;
            break;
          }
        }
      }
      if (!found) setStamp(x0, y0);
    });
    if (spatialPreview != null) reveal(spatialPreview!);
  }

  void cancelStamp() => update(() {
        roomStamp = null;
        stampStair = false;
        movingStairId = null;
        spatialStart = null;
        spatialEnd = null;
        spatialPreview = null;
        spatialDocument = null;
        spatialBase = null;
        spatialError = null;
        placementHint = null;
        tool = EditorTool.browse;
      });

  /// Builds the room where the stamp lies and shows its card.
  void placeStamp() {
    final r = spatialPreview;
    if (r == null) return;
    if (spatialError != null) {
      notify(spatialError!);
      return;
    }
    final known = {for (final room in floor.rooms) room.id};
    final args = <String, dynamic>{
      'floorId': floor.id,
      'left': r.left.round(),
      'bottom': r.bottom.round(),
      'right': r.right.round(),
      'top': r.top.round(),
      'roomType': brush
    };
    if (stampStair) {
      final moving = movingStairId;
      final before = history.present;
      cancelStamp();
      action('PlaceStair',
          {...args, if (moving != null) 'stairId': moving}..remove('roomType'));
      if (history.present != before) {
        notify(
            moving != null
                ? tr3('楼梯已挪好', 'Баспалдақ жылжытылды', 'Лестница перенесена',
                    'Stairs moved',
                    ky: 'Тепкич жылдырылды', uz: 'Zinapoya surildi')
                : tr3('楼梯已放好', 'Баспалдақ қойылды', 'Лестница поставлена',
                    'Stairs placed',
                    ky: 'Тепкич коюлду', uz: 'Zinapoya qoʻyildi'),
            undo: undo);
      }
      return;
    }
    cancelStamp();
    action('CarveRoom', args);
    final added =
        floor.rooms.where((room) => !known.contains(room.id)).firstOrNull;
    if (added == null) return;
    update(() {
      selectedRoomId = added.id;
      panelCollapsed = phoneTools;
    });
    revealRoom(added.id);
  }
}

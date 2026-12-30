import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import 'package:flutter/services.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/core/commands/drawn_wall_commands.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/features/shared/motion/motion.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/editor/editor_parts.dart';

/// Pulling a side of the selected room: the room follows the finger and the
/// one behind the wall gives way, with both sizes on the plan meanwhile.
extension RoomSideToolPart on HouseEditorState {
  /// The sides of the selected room that can be pulled, from the design as
  /// it was when the finger came down.
  List<RoomSideLine> get roomSides {
    final id = selectedRoomId;
    if (id == null || !browse) return const [];
    final memo = roomSidesMemo;
    if (memo != null && identical(memo.$1, base) && memo.$2 == id) {
      return memo.$3;
    }
    final sides = roomSideLines(base, id);
    roomSidesMemo = (base, id, sides);
    return sides;
  }

  /// Takes hold of the side under [local]: its grip, or anywhere along its
  /// wall that is not a door or a window. False when there is none.
  bool beginRoomSide(Offset local, Size size) {
    final painter = interactionPainter();
    RoomSideLine? best;
    var nearest = 24.0;
    for (final line in roomSides) {
      final h = line.side.horizontal;
      Offset at(double along) => h
          ? painter.point(line.pos.toDouble(), along, size)
          : painter.point(along, line.pos.toDouble(), size);
      final toGrip =
          (local - at((line.from + line.to) / 2)).distance * canvasZoom;
      final a = at(line.from);
      final b = at(line.to);
      final beside = h
          ? local.dy > math.min(a.dy, b.dy) && local.dy < math.max(a.dy, b.dy)
          : local.dx > math.min(a.dx, b.dx) && local.dx < math.max(a.dx, b.dx);
      final off = (h ? local.dx - a.dx : local.dy - a.dy).abs() * canvasZoom;
      final onWall = beside && off < 14 && openingAt(local, size) == null;
      final reach = onWall ? math.min(off, toGrip) : toGrip;
      if (reach < nearest) {
        nearest = reach;
        best = line;
      }
    }
    if (best == null) return false;
    dragCoordinatePainter = painter;
    final w = painter.worldPoint(local, size);
    roomSide = best;
    roomSideAt = best.pos;
    roomSideGrab = (best.side.horizontal ? w.x : w.y) - best.pos;
    return true;
  }

  /// The wall under the finger, in steps of 50 mm; it clicks into line with
  /// other walls and stops where a room would get too narrow.
  void previewRoomSide(Offset local, Size size) {
    final line = roomSide!;
    if (!dragAttempted &&
        (downPoint! - local).distance * canvasZoom < 8) {
      return;
    }
    dragAttempted = true;
    final painter = dragCoordinatePainter!;
    final w = painter.worldPoint(local, size);
    final h = line.side.horizontal;
    final want = (h ? w.x : w.y) - roomSideGrab;
    final reach = 8 * mmPerPixel(painter, size);
    final inLine = [
      for (final a in h ? base.axes.v : base.axes.h)
        if ((a.pos - want).abs() < reach) a.pos
    ]..sort((a, b) => (a - want).abs().compareTo((b - want).abs()));
    final to = (inLine.firstOrNull ?? (want / 50).round() * 50)
        .clamp(line.min, line.max);
    if (to == roomSideAt) return;
    final result = executeCommand(
        presentState,
        DesignCommand('MoveRoomSide', roomSideArguments(to)),
        CommandContext(newId: () => const Uuid().v4(), now: () => 'unused'));
    // Where the house cannot follow (a door in the way), the wall stays at
    // the last place it could.
    if (result is! Applied) return;
    if (to == line.min || to == line.max) {
      Haptic.thud();
    } else if (inLine.isNotEmpty) {
      Haptic.tick();
    }
    roomSideAt = to;
    spatialDocument = composeDocument(history.present.meta, result.newState);
    spatialBase = deriveFloorBase(spatialDocument!, floor.id);
  }

  Map<String, dynamic> roomSideArguments(int to) => {
        'floorId': floor.id,
        'roomId': selectedRoomId,
        'side': roomSide!.side,
        'pos': to,
      };

  /// Lets go: the house is built with the wall where it was left. False
  /// when the finger never moved it, so the press was a tap.
  bool finishRoomSide() {
    final moved = dragAttempted;
    final args =
        roomSideAt == roomSide!.pos ? null : roomSideArguments(roomSideAt);
    cancelDrag();
    if (args == null) {
      update(() {});
    } else {
      action('MoveRoomSide', args);
    }
    return moved;
  }

  /// Clear width × depth and area of [room] as the plan shows it now, in
  /// the middle of a drag too.
  String roomSizeText(Room room) {
    final g = (spatialBase ?? base).roomsById[room.id];
    if (g == null || g.clearRects.isEmpty) return '';
    final r = g.clearRects.reduce((a, b) => a.area >= b.area ? a : b);
    // In metres, as the size dialog takes it; the ㎡ after it says so, and
    // the line stays one line on a phone.
    return '${m2dp(r.right - r.left)} × ${m2dp(r.top - r.bottom)}'
        ' · ${dec((g.area(history.present.extras.areaBasis) / 1e6).toStringAsFixed(1))} $unitM2';
  }

  /// Says beside undo what the last change came to: the selected room's
  /// area and the house's cost. Gone again after a moment.
  void noteChange(DerivedHouse before, num costBefore) {
    final basis = history.present.extras.areaBasis;
    final parts = <String>[];
    String signed(num v, String text) => '${v < 0 ? '−' : '+'}$text';
    final id = selectedRoomId;
    double? area(DerivedHouse d) => floorIndex < d.floors.length
        ? d.floors[floorIndex].base.roomsById[id]?.area(basis)
        : null;
    final (was, now) = (area(before), area(derived));
    if (was != null && now != null && (now - was).abs() >= 0.05e6) {
      final room = floor.rooms.firstWhere((r) => r.id == id);
      parts.add('${displayRoomName(room)} ${signed(now - was, '${dec(((now - was).abs() / 1e6).toStringAsFixed(1))} $unitM2')}');
      // And the room on the other side of the wall: what it comes to.
      String m2(double v) => dec((v / 1e6).toStringAsFixed(1));
      if (floorIndex < before.floors.length) {
        for (final r in floor.rooms) {
          if (r.id == id) continue;
          final a = before.floors[floorIndex].base.roomsById[r.id]?.area(basis);
          final b = derived.floors[floorIndex].base.roomsById[r.id]?.area(basis);
          if (a == null || b == null || (b - a).abs() < 0.05e6) continue;
          parts.add('${displayRoomName(r)} ${m2(a)} → ${m2(b)} $unitM2');
        }
      }
    }
    final cost = estimate.total - costBefore;
    // With columns or beams still to be given, the sum fell short, it did
    // not get cheaper.
    if (cost.abs() >= 1000 && !(cost < 0 && estimate.gaps.isNotEmpty)) {
      final amount = signed(cost, costShort(cost.abs().round(), estimate.currency));
      // Beside a room's area the money is the whole house's, and says so:
      // a room grown can leave the house cheaper.
      parts.add(parts.isEmpty && tab != 'cost'
          ? amount
          : '${tr3('全屋', 'Бүкіл үй', 'Весь дом', 'House', ky: 'Бүт үй', uz: 'Butun uy')} $amount');
    }
    changeNoteTimer?.cancel();
    changeNote = parts.isEmpty ? null : parts.join(' · ');
    if (changeNote == null) return;
    // On the cost page there is more to read: every stop says its part.
    changeNoteTimer = Timer(Duration(seconds: tab == 'cost' ? 8 : 4), () {
      if (!mounted) return;
      update(() {
        changeNote = null;
        costWas = null;
        changeWas = null;
        dropBriefWas();
      });
    });
  }
}

import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';
import 'package:yusal/features/editor/engine/core/geometry/furniture_snap.dart';
import 'package:yusal/features/editor/engine/core/geometry/furniture_rules.dart';
import 'package:yusal/features/editor/util/wall_snap.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/widgets/editor_kit.dart';
import 'package:yusal/features/editor/engine/core/commands/extras_commands.dart';
import 'package:yusal/features/editor/engine/render2d/furniture_names.dart';
import 'package:yusal/features/shared/motion/motion.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/editor/editor_parts.dart';

/// Furniture: pick from a grouped palette, tap the plan to place, then drag
/// the selected piece, its corner grip (size) or its turn grip (90°).
/// The tape measure lives here too: two taps, distance in millimetres.
extension FurnitureToolPart on HouseEditorState {
  Future<FurnitureKind?> pickFurnitureKind() => showMotionSheet<FurnitureKind>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
          child: SizedBox(
              height: math.min(MediaQuery.sizeOf(context).height * 0.75, 560),
              child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: furniturePalette(
                      (kind) => Navigator.pop(context, kind))))));

  /// The furniture in groups, each a button; on a sheet of its own, or on
  /// the phone's bottom sheet past the tools.
  Widget furniturePalette(ValueChanged<FurnitureKind> onPick, {Widget? title}) {
    final t = Tokens.of(context);
    return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          title ??
              Text(
                  tr3('选择家具', 'Жиһаз таңдау', 'Выбрать мебель',
                      'Pick furniture',
                      ky: 'Эмерек тандоо', uz: 'Mebel tanlash'),
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.w700)),
          for (final (group, kinds) in furnitureGroups()) ...[
            Padding(
                padding: const EdgeInsets.only(top: 14, bottom: 6),
                child: Text(group,
                    style: TextStyle(fontSize: 12, color: t.muted))),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final kind in kinds)
                Btn(
                    key: ValueKey('furniture-${kind.name}'),
                    label: furnitureName(kind),
                    icon: furnitureIcon(kind),
                    onPressed: () => onPick(kind)),
            ]),
          ],
        ]);
  }

  Future<void> chooseFurniture() async {
    final kind = await pickFurnitureKind();
    if (kind == null || !mounted) return;
    startFurniture(kind);
  }

  /// Takes up [kind]: each tap on the plan places one.
  void startFurniture(FurnitureKind kind) {
    update(() {
      cancelDrag();
      clearWallSelection();
      clearSelection();
      showFurniture = true;
      placingFurniture = kind;
      tool = EditorTool.placeFurniture;
      placementHint = tr3(
          '点平面放置「${furnitureName(kind)}」，可连续放置',
          '«${furnitureName(kind)}» қою үшін жоспарды басыңыз, бірнеше рет қоюға болады',
          'Нажмите на план, чтобы поставить «${furnitureName(kind)}»; можно ставить несколько раз подряд',
          'Tap the plan to place “${furnitureName(kind)}”; you can place several in a row',
          ky: '«${furnitureName(kind)}» коюу үчүн планды басыңыз; катары менен бир нечесин койсоңуз болот',
          uz: '“${furnitureName(kind)}” ni joylash uchun rejaga bosing; ketma-ket bir nechtasini qoʻyish mumkin');
    });
  }

  Offset worldAt(Offset local, Size size) {
    final w = interactionPainter().worldPoint(local, size);
    return Offset(w.x, w.y);
  }

  static int snap50(double v) => (v / 50).round() * 50;

  void placeFurnitureAt(Offset local, Size size) {
    final kind = placingFurniture;
    if (kind == null) return;
    final p = worldAt(local, size);
    // A tap on a piece already there takes that piece, rather than
    // putting a second one on top of it.
    final there = furnitureAtWorld(p);
    if (there != null) {
      update(() {
        resetInteraction();
        selectedFurnitureId = there.id;
        panelCollapsed = phoneTools;
      });
      return;
    }
    final d = furnitureDefaults[kind]!;
    final id = const Uuid().v4();
    var item = FurnitureItem(
        id: id,
        floorId: floor.id,
        kind: kind,
        x: snap50(p.dx - d.$1 / 2),
        y: snap50(p.dy - d.$2 / 2),
        width: d.$1,
        depth: d.$2,
        height: d.$3,
        elevation: d.$4);
    // Tapped in a room near its wall: it stands against the wall rather
    // than in it. Outside the house the engine says why not.
    final ground = furnitureFloor(history.present, floor.id);
    if (ground.any((r) => r.contains(p.dx, p.dy))) {
      item = moveOntoFloor(item, ground) ?? item;
    }
    final before = history.present;
    action('AddFurniture', {
      'id': id,
      'floorId': floor.id,
      'kind': kind,
      'x': item.x,
      'y': item.y,
    });
    if (history.present != before) {
      // The tool stays in hand with its way out: no card comes up over the
      // piece just put down. A tap on the piece picks it.
      final name = furnitureName(kind);
      update(() => placementHint = tr3(
          '已放下「$name」，点平面再放一件',
          '«$name» қойылды, тағы қою үшін жоспарды басыңыз',
          '«$name» поставлено; нажмите на план, чтобы поставить ещё',
          '“$name” placed; tap the plan to place another',
          ky: '«$name» коюлду; дагы коюу үчүн планды басыңыз',
          uz: '“$name” qoʻyildi; yana qoʻyish uchun rejaga bosing'));
      warnIfInTheWay(id);
    }
  }

  /// Says so when the piece [id] stands in another one: a hint, not a
  /// refusal, as a chair may be meant to stand half under a table.
  void warnIfInTheWay(String id) {
    final all = history.present.extras.furniture;
    final f = all.where((f) => f.id == id).firstOrNull;
    if (f == null) return;
    final hit = furnitureInTheWay(f, all).firstOrNull;
    if (hit == null) return;
    final name = furnitureName(hit.kind);
    notify(tr3('和「$name」叠在一起了', '«$name» жиһазымен қабаттасып тұр',
        'Стоит внахлёст с «$name»', 'It overlaps the $name',
        ky: '«$name» менен үстөкө-үстү турат',
        uz: '“$name” bilan ustma-ust turibdi'));
  }

  List<FurnitureItem> get floorFurniture => [
        for (final f in history.present.extras.furniture)
          if (f.floorId == floor.id) f
      ];

  /// The piece under [world], raised furniture before rugs.
  FurnitureItem? furnitureAtWorld(Offset world) {
    if (!showFurniture) return null;
    final items = floorFurniture
      ..sort((a, b) => (isFlatFurniture(a.kind) ? 0 : 1)
          .compareTo(isFlatFurniture(b.kind) ? 0 : 1));
    for (final f in items.reversed) {
      if (world.dx >= f.x &&
          world.dx <= f.right &&
          world.dy >= f.y &&
          world.dy <= f.top) {
        return f;
      }
    }
    return null;
  }

  /// Start moving, sizing or turning the selected piece under [local].
  bool beginFurnitureGesture(Offset local, Size size) {
    // Of several picked, the one under the finger leads the move.
    if (pickedFurniture.length > 1) {
      final under = furnitureAtWorld(worldAt(local, size));
      if (under != null && pickedFurniture.contains(under.id)) {
        selectedFurnitureId = under.id;
      }
    }
    final f =
        floorFurniture.where((f) => f.id == selectedFurnitureId).firstOrNull;
    if (f == null || !showFurniture) return false;
    final painter = interactionPainter();
    final r = painter.rectangle(
        PlanRect(f.x.toDouble(), f.y.toDouble(), f.right.toDouble(),
            f.top.toDouble()),
        size);
    final zoom = canvasZoom;
    final corner = r.bottomRight;
    final turn = Offset(r.center.dx, r.top - 18 / zoom);
    FurnitureGrip? grip;
    if ((local - turn).distance * zoom <= 22) {
      grip = FurnitureGrip.rotate;
    } else if ((local - corner).distance * zoom <= 22) {
      grip = FurnitureGrip.resize;
    } else if (r.inflate(4 / zoom).contains(local)) {
      grip = FurnitureGrip.move;
    }
    if (grip == null) return false;
    furnitureGrip = grip;
    furnitureDown = worldAt(local, size);
    furnitureDraft = null;
    return true;
  }

  void previewFurniture(Offset local, Size size) {
    final f =
        floorFurniture.where((f) => f.id == selectedFurnitureId).firstOrNull;
    if (f == null || furnitureGrip == null || furnitureDown == null) return;
    if (furnitureDraft == null &&
        downPoint != null &&
        (local - downPoint!).distance * canvasZoom < 6) {
      return;
    }
    final p = worldAt(local, size);
    final delta = p - furnitureDown!;
    switch (furnitureGrip) {
      case FurnitureGrip.move:
        // Close to a wall it goes flush against it; at a wall it stops,
        // and it never leaves the house.
        final moved = snapToWalls(
            f.copyWith(x: snap50(f.x + delta.dx), y: snap50(f.y + delta.dy)),
            [for (final r in base.roomGeometry) r.clearRects],
            // As near on the glass at any zoom.
            reach: (14 * mmPerPixel(interactionPainter(), size))
                .round()
                .clamp(20, 250),
            before: furnitureDraft);
        furnitureDraft =
            moveOntoFloor(moved, furnitureFloor(history.present, floor.id)) ??
                furnitureDraft ??
                f;
        final hit =
            furnitureInTheWay(furnitureDraft!, history.present.extras.furniture)
                .firstOrNull;
        placementHint = hit != null
            ? tr3(
                '会和「${furnitureName(hit.kind)}」叠在一起',
                '«${furnitureName(hit.kind)}» жиһазымен қабаттасады',
                'Встанет внахлёст с «${furnitureName(hit.kind)}»',
                'It will overlap the ${furnitureName(hit.kind)}',
                ky: '«${furnitureName(hit.kind)}» менен үстөкө-үстү турат',
                uz: '“${furnitureName(hit.kind)}” bilan ustma-ust turadi')
            : tr3('松手放下', 'Жіберіп қойыңыз', 'Отпустите, чтобы поставить',
                'Release to place',
                ky: 'Коюу үчүн коё бериңиз',
                uz: 'Joylash uchun qoʻyib yuboring');
      case FurnitureGrip.resize:
        // The corner stops where the piece would be too big or too small
        // for its kind, or would reach into a wall.
        final right = math.max(f.x + 100, snap50(p.dx));
        final bottom = math.min(f.top - 100, snap50(p.dy));
        var sized =
            f.copyWith(width: right - f.x, y: bottom, depth: f.top - bottom);
        if (furnitureSizeProblem(sized) != null) {
          final c = clampFurnitureSize(sized);
          sized = sized.copyWith(
              width: c.width, depth: c.depth, y: sized.top - c.depth);
        }
        if (furniturePlaceProblem(history.present, sized) == null) {
          furnitureDraft = sized;
        }
        furnitureDraft ??= f;
        placementHint =
            '${m2dp(furnitureDraft!.width)} × ${m2dp(furnitureDraft!.depth)} $unitM';
      default:
        furnitureDraft = f;
    }
  }

  void finishFurniture() {
    final f =
        floorFurniture.where((f) => f.id == selectedFurnitureId).firstOrNull;
    final draft = furnitureDraft;
    final grip = furnitureGrip;
    furnitureDraft = null;
    furnitureGrip = null;
    furnitureDown = null;
    placementHint = null;
    if (f == null) return;
    if (grip == FurnitureGrip.rotate) {
      action('RotateFurniture', {'furnitureId': f.id});
      return;
    }
    if (draft == null ||
        (draft.x == f.x &&
            draft.y == f.y &&
            draft.width == f.width &&
            draft.depth == f.depth)) {
      update(() {});
      return;
    }
    // One of several picked: they all go the same way, as one step.
    if (grip == FurnitureGrip.move &&
        pickedFurniture.length > 1 &&
        pickedFurniture.contains(f.id)) {
      action('MoveFurnitureGroup', {
        'furnitureIds': [...pickedFurniture],
        'dx': draft.x - f.x,
        'dy': draft.y - f.y
      });
      return;
    }
    if (action('UpdateFurniture', {
      'furnitureId': f.id,
      'x': draft.x,
      'y': draft.y,
      'width': draft.width,
      'depth': draft.depth
    }) is Applied) {
      warnIfInTheWay(f.id);
    }
  }

  /// A measured distance in metres, to the millimetre, with its two
  /// sides when it is not straight across.
  String measureText(Offset a, Offset b) {
    String m(double mm) => dec((mm / 1000).toStringAsFixed(3));
    final d = b - a;
    final total = '${m(d.distance)} $unitM';
    if (d.dx == 0 || d.dy == 0) return total;
    return '$total (${m(d.dx.abs())} × ${m(d.dy.abs())})';
  }

  void addMeasurePoint(Offset local, Size size) {
    final p = worldAt(local, size);
    final q = snapMeasurePoint([
      ...base.wallRects,
      for (final w in base.lowWalls) w.rect,
    ], p, 16 * mmPerPixel(interactionPainter(), size));
    update(() {
      if (measurePoints.length >= 2) measurePoints = [];
      measurePoints = [...measurePoints, q];
      placementHint = measurePoints.length == 1
          ? tr3('再点第二个点', 'Екінші нүктені басыңыз', 'Укажите вторую точку',
              'Set the second point',
              ky: 'Экинчи чекитти коюңуз', uz: 'Ikkinchi nuqtani belgilang')
          : '${measureText(measurePoints[0], measurePoints[1])} · ${tr3('再点一次重新开始', 'Қайта бастау үшін тағы басыңыз', 'Нажмите ещё раз, чтобы начать заново', 'Tap again to start over', ky: 'Кайра баштоо үчүн дагы басыңыз', uz: 'Qaytadan boshlash uchun yana bosing')}';
    });
  }

  /// Where to stand in a room for the walk-through: clear of furniture,
  /// off-centre, looking across the room (plan mm, walker yaw).
  ({double x, double y, double yaw}) roomSpot(
      SpaceGeometry room, int floorIdx) {
    final rects = room.clearRects;
    final r = rects.isEmpty
        ? PlanRect(room.labelAnchor.x, room.labelAnchor.y, room.labelAnchor.x,
            room.labelAnchor.y)
        : rects.reduce((a, b) => a.area >= b.area ? a : b);
    final cx = (r.left + r.right) / 2;
    final cy = (r.bottom + r.top) / 2;
    final floorId = history.present.floors[floorIdx].id;
    final obstacles = [
      for (final f in history.present.extras.furniture)
        if (f.floorId == floorId &&
            !isFlatFurniture(f.kind) &&
            f.kind != FurnitureKind.wallRug &&
            f.kind != FurnitureKind.korpe &&
            f.kind != FurnitureKind.cushion)
          PlanRect(f.x - 300.0, f.y - 300.0, f.right + 300.0, f.top + 300.0)
    ];
    const inset = 450.0;
    // Like a photo of a room: stand at the middle of one side and look
    // across along the room's length, so the room is in view rather than
    // the corner across a diagonal. The longest clear look wins.
    final sides = [
      (x: cx, y: r.bottom + inset, yaw: 0.0, depth: r.top - r.bottom),
      (x: cx, y: r.top - inset, yaw: math.pi, depth: r.top - r.bottom),
      (x: r.left + inset, y: cy, yaw: -math.pi / 2, depth: r.right - r.left),
      (x: r.right - inset, y: cy, yaw: math.pi / 2, depth: r.right - r.left),
    ]..sort((a, b) => b.depth.compareTo(a.depth));
    for (final side in sides) {
      if (side.depth < 2 * inset + 600) continue;
      if (obstacles.any((o) => o.contains(side.x, side.y))) continue;
      return (x: side.x, y: side.y, yaw: side.yaw);
    }
    const steps = 8;
    var best = (x: cx, y: cy);
    var bestScore = -double.infinity;
    final w = math.max(0.0, r.right - r.left - 2 * inset);
    final h = math.max(0.0, r.top - r.bottom - 2 * inset);
    for (var i = 0; i <= steps; i++) {
      for (var j = 0; j <= steps; j++) {
        final x = r.left + inset + w * i / steps;
        final y = r.bottom + inset + h * j / steps;
        if (obstacles.any((o) => o.contains(x, y))) continue;
        var clearance = 800.0;
        for (final o in obstacles) {
          final dx = math.max(0.0, math.max(o.left - x, x - o.right));
          final dy = math.max(0.0, math.max(o.bottom - y, y - o.top));
          clearance = math.min(clearance, math.sqrt(dx * dx + dy * dy));
        }
        final score = clearance * 2 +
            math.sqrt((x - cx) * (x - cx) + (y - cy) * (y - cy)) * 0.6;
        if (score > bestScore) {
          bestScore = score;
          best = (x: x, y: y);
        }
      }
    }
    // Face the middle of the room (yaw 0 looks up the drawing).
    final yaw = (best.x - cx).abs() + (best.y - cy).abs() < 1
        ? 0.0
        : math.atan2(-(cx - best.x), cy - best.y);
    return (x: best.x, y: best.y, yaw: yaw);
  }

  /// The walk-through from the view switch: where the walker last stood,
  /// else in the selected room, else the living room or the largest room
  /// of this floor; outside the front door when the floor has no rooms.
  void walkHere() {
    if (walkStart != null || tab == 'walk') {
      showTab('walk');
      return;
    }
    final rooms = derived.floors[floorIndex].base.roomGeometry;
    final types = {for (final r in floor.rooms) r.id: r.type};
    final picked = rooms.where((r) => r.id == selectedRoomId).firstOrNull ??
        rooms.fold<SpaceGeometry?>(null, (best, r) {
          if (best == null) return r;
          final living = types[r.id] == RoomType.living;
          final bestLiving = types[best.id] == RoomType.living;
          if (living != bestLiving) return living ? r : best;
          return r.clearArea > best.clearArea ? r : best;
        });
    if (picked == null) {
      showTab('walk');
      return;
    }
    wallTrial = null;
    Haptic.tick();
    resetInteraction();
    lastInGroup['view'] = 'walk';
    walkInto(picked.id);
  }

  /// Go to the walk-through, standing in [roomId].
  void walkInto(String roomId) {
    final g = derived.floors[floorIndex].base.roomGeometry
        .where((r) => r.id == roomId)
        .firstOrNull;
    if (g == null) return;
    final spot = roomSpot(g, floorIndex);
    update(() {
      walkStart = (
        floorIndex: floorIndex,
        x: spot.x,
        y: spot.y,
        yaw: spot.yaw,
        token: (walkStart?.token ?? 0) + 1
      );
      cancelDrag();
      clearWallSelection();
      tab = 'walk';
    });
  }
}

import 'package:yusal/features/shared/ui/widgets.dart' show confirmDialog;
import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import 'package:flutter/foundation.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';
import 'package:yusal/features/editor/engine/render2d/floor_plan_painter.dart';
import 'package:yusal/features/editor/widgets/wall_length_dialog.dart';
import 'package:yusal/features/editor/util/wall_attachment_points.dart';
import 'package:yusal/features/editor/util/wall_snap.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/shared/motion/motion.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/editor/editor_parts.dart';

/// Drawing, picking, moving and measuring walls on the plan.
extension WallEditPart on HouseEditorState {
  /// Floating sheet over the plan (wall menu, live status).
  Widget floatingSurface(Widget child) {
    final t = Tokens.of(context);
    return Material(
        color: t.panel,
        elevation: 2,
        clipBehavior: Clip.antiAlias,
        shadowColor: Colors.black.withValues(alpha: 0.12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: child);
  }

  /// The ring of the last snap, over the drawing at the joint. It paints
  /// once for a fifth of a second and then nothing; a new joint keys a new
  /// one.
  Widget? snapPulseMark() {
    final at = snapPulse.$1;
    if (at == null || view3d || canvasSize.isEmpty) return null;
    final point = MatrixUtils.transformPoint(canvasTransform.value,
        interactionPainter().point(at.dx, at.dy, canvasSize));
    const size = 56.0;
    return Positioned(
        left: point.dx - size / 2,
        top: point.dy - size / 2,
        child: SnapPulse(
            key: ValueKey(snapPulse.$2), color: Tokens.of(context).accent));
  }

  /// Hairlines through the free end of the wall being drawn, which the
  /// finger covers, and a tail of ink behind it. Always in the plan's
  /// stack, so the tail can dry after the finger lifts.
  Widget? inkTrailMark() {
    if (view3d || canvasSize.isEmpty) return null;
    final end = drawingOrigin == null ? null : drawingEnd;
    return Positioned.fill(
        child: InkTrail(
            point: end == null ? null : _onCanvas(end),
            color: Tokens.of(context).accent));
  }

  /// One item for a screen reader over each room of the plan, where it is
  /// drawn: its name and area, and a double tap selects it. Fingers pass
  /// through to the drawing.
  Widget? roomReaders() {
    if (view3d) return null;
    final basis = history.present.extras.areaBasis;
    final shapes = base.roomsById;
    // Moved with the drawing as it is panned and zoomed.
    return Positioned.fill(
        child: ListenableBuilder(
            listenable: canvasTransform,
            // Laid out after the drawing, so its size is known here.
            builder: (context, _) => LayoutBuilder(
                builder: (context, _) => canvasSize.isEmpty
                    ? const SizedBox()
                    : Stack(children: [
                        for (final room in floor.rooms)
                          if (shapes[room.id] case final g?
                              when g.clearRects.isNotEmpty)
                            () {
                              final corners = [
                                for (final r in g.clearRects) ...[
                                  _onCanvas(Offset(r.left, r.bottom)),
                                  _onCanvas(Offset(r.right, r.top)),
                                ]
                              ];
                              final box = corners.skip(1).fold(
                                  Rect.fromPoints(corners.first, corners.first),
                                  (Rect b, p) =>
                                      b.expandToInclude(Rect.fromPoints(p, p)));
                              return Positioned.fromRect(
                                  rect: box,
                                  child: Semantics(
                                      key: ValueKey('room-reader-${room.id}'),
                                      container: true,
                                      button: true,
                                      selected: selectedRoomId == room.id,
                                      label: '${displayRoomName(room)}, '
                                          '${dec((g.area(basis) / 1e6).toStringAsFixed(1))} $unitM2',
                                      onTap: () {
                                        update(() {
                                          clearSelection();
                                          selectedRoomId = room.id;
                                          panelCollapsed = phoneTools;
                                        });
                                        revealRoom(room.id);
                                      },
                                      child: const SizedBox.expand()));
                            }(),
                      ]))));
  }

  Offset _onCanvas(Offset world) => MatrixUtils.transformPoint(
      canvasTransform.value,
      interactionPainter().point(world.dx, world.dy, canvasSize));

  /// One struck frame over the plan when a single edit closes a new room:
  /// the moment walls become a room is the one worth marking.
  Widget? roomImpactMark() {
    final ids = {for (final room in floor.rooms) room.id};
    if (roomsFloor == floor.id && ids.length == roomsValue.length + 1) {
      final fresh = ids.difference(roomsValue);
      final rects =
          fresh.length == 1 ? base.roomsById[fresh.first]?.clearRects : null;
      if (rects != null && rects.isNotEmpty) {
        final r = rects.reduce((a, b) => a.area >= b.area ? a : b);
        roomImpact = (
          Offset((r.left + r.right) / 2, (r.bottom + r.top) / 2),
          roomImpact.$2 + 1
        );
        Haptic.thud();
      }
    }
    roomsFloor = floor.id;
    roomsValue = ids;
    final at = roomImpact.$1;
    if (at == null || view3d || canvasSize.isEmpty) return null;
    final n = roomImpact.$2;
    return Positioned.fill(
        child: ImpactFrame(
            key: ValueKey(n),
            origin: _onCanvas(at),
            color: Tokens.of(context).ink,
            // Once only: coming back to the plan must not replay it.
            onDone: () {
              if (roomImpact.$2 == n) roomImpact = (null, n);
            }));
  }

  (Offset, Offset)? guideFor(WallEndSnap snap) {
    final v = snap.aligned;
    if (v == null) return null;
    final w = base.axes.v.last.pos.toDouble();
    final d = base.axes.h.last.pos.toDouble();
    // The end lies on an existing wall line across the drawing direction.
    return snap.horizontal
        ? (Offset(v, 0), Offset(v, d))
        : (Offset(0, v), Offset(w, v));
  }

  void closeWallMenu() {
    menuWall = null;
    menuPoint = null;
  }

  void clearWallSelection() {
    closeWallMenu();
    selectedWall = null;
    selectedDrawnId = null;
    selectedDrawnAnchor = null;
    editStart = null;
    editEnd = null;
  }

  void selectWallForEdit(WallSegment wall, double x, double y,
      {bool keepTool = false}) {
    final along = wall.axis.dir == AxisDir.V ? y : x;
    final solid = floor.wallOverrides.whereType<SolidWall>().where((w) {
      final c = resolveAnchor(base.axes, w.anchor).chain!;
      return c.carrier.id == wall.axis.id &&
          c.startPos <= along &&
          c.endPos >= along;
    }).firstOrNull;
    final a = solid?.anchor ?? wall.ref.anchor;
    final c = resolveAnchor(base.axes, a).chain!;
    update(() {
      cancelDrag();
      selectedWall = wall;
      selectedDrawnId = solid?.id;
      selectedDrawnAnchor = a;
      editStart = c.carrier.dir == AxisDir.V
          ? Offset(c.carrier.pos.toDouble(), c.startPos.toDouble())
          : Offset(c.startPos.toDouble(), c.carrier.pos.toDouble());
      editEnd = c.carrier.dir == AxisDir.V
          ? Offset(c.carrier.pos.toDouble(), c.endPos.toDouble())
          : Offset(c.endPos.toDouble(), c.carrier.pos.toDouble());
      if (!keepTool) {
        tool = EditorTool.editWall;
      }
      placementHint = tr3(
          '拖两端改长度 · 拖墙身移动',
          'Ұштарын сүйреп ұзындығын, денесін сүйреп орнын өзгертіңіз',
          'Перетащите концы, чтобы изменить длину, или саму стену, чтобы переместить',
          'Drag the ends to change the length, or the wall itself to move it',
          ky: 'Узундугун өзгөртүү үчүн учтарын, жылдыруу үчүн дубалдын өзүн сүйрөңүз',
          uz: 'Uzunlikni oʻzgartirish uchun uchlarini, surish uchun devorning oʻzini suring');
    });
  }

  Map<String, dynamic> wallEditArguments(Offset start, Offset end) => {
        'floorId': floor.id,
        if (selectedDrawnId != null) 'wallId': selectedDrawnId,
        if (selectedDrawnId == null) 'anchor': selectedDrawnAnchor,
        'x0': start.dx.round(),
        'y0': start.dy.round(),
        'x1': end.dx.round(),
        'y1': end.dy.round()
      };

  void beginWallEdit(Offset local, Size size) {
    wallGrip = null;
    editDown = null;
    lastWallSnap = null;
    bodySideways = null;
    if (editStart == null || editEnd == null) return;
    final painter = interactionPainter();
    final a = painter.point(editStart!.dx, editStart!.dy, size);
    final b = painter.point(editEnd!.dx, editEnd!.dy, size);
    final grips = wallGrips(a, b, zoom: canvasZoom);
    final handles = {
      if (grips.middle != null) WallGrip.middle: grips.middle!,
      WallGrip.start: grips.start,
      WallGrip.end: grips.end
    }.entries.toList()
      ..sort((x, y) =>
          (local - x.value).distance.compareTo((local - y.value).distance));
    if ((local - handles.first.value).distance * canvasZoom <= 24) {
      wallGrip = handles.first.key;
    } else if (distanceToSegment(local, a, b) * canvasZoom <= 18) {
      // The whole wall body moves the wall; easier than a small middle grip.
      wallGrip = WallGrip.middle;
    }
    final world = painter.worldPoint(local, size);
    editDown = Offset(world.x, world.y);
    alignGuide = null;
    editPreviewStart = null;
    editPreviewEnd = null;
    editCommand = null;
    editArgs = null;
    spatialError = null;
  }

  bool get previewIsCurrent =>
      pendingKind == null ||
      (pendingKind == previewedKind && mapEquals(pendingArgs, previewedArgs));

  void schedulePreview(String kind, Map<String, dynamic> args,
      {required String ok, required String failed}) {
    pendingKind = kind;
    pendingArgs = args;
    pendingText = (ok: ok, failed: failed);
    if (previewIsCurrent) return;
    final wait = previewCost.inMilliseconds < 24
        ? Duration.zero
        : Duration(milliseconds: math.max(100, previewCost.inMilliseconds * 2));
    final elapsed = previewClock.isRunning ? previewClock.elapsed : wait;
    if (elapsed >= wait) {
      runPreview();
    } else {
      previewTimer ??= Timer(wait - elapsed, () {
        previewTimer = null;
        if (!mounted || pendingKind == null || previewIsCurrent) return;
        update(runPreview);
      });
    }
  }

  void runPreview() {
    final kind = pendingKind;
    final args = pendingArgs;
    final text = pendingText;
    if (kind == null || args == null || text == null) return;
    final watch = Stopwatch()..start();
    final result = executeCommand(presentState, DesignCommand(kind, args),
        CommandContext(newId: () => const Uuid().v4(), now: () => 'unused'));
    if (result is Applied) {
      spatialDocument = composeDocument(history.present.meta, result.newState);
      spatialBase = deriveFloorBase(spatialDocument!, floor.id);
      spatialError = null;
      placementHint = text.ok;
    } else {
      spatialDocument = null;
      spatialBase = null;
      spatialError = result is Rejected ? result.message : text.failed;
      placementHint = spatialError;
    }
    previewCost = watch.elapsed;
    previewClock
      ..reset()
      ..start();
    previewedKind = kind;
    previewedArgs = args;
  }

  /// Release must judge the final position, not a throttled older one.
  void settlePreview() {
    previewTimer?.cancel();
    previewTimer = null;
    if (!previewIsCurrent) runPreview();
  }

  void resetPreview() {
    previewTimer?.cancel();
    previewTimer = null;
    pendingKind = null;
    pendingArgs = null;
    pendingText = null;
    previewedKind = null;
    previewedArgs = null;
  }

  void refreshWallSelection(Offset start, Offset end) {
    final vertical = start.dx == end.dx;
    final along0 = vertical ? start.dy : start.dx;
    final along1 = vertical ? end.dy : end.dx;
    final solid = floor.wallOverrides.whereType<SolidWall>().where((w) {
      final c = resolveAnchor(base.axes, w.anchor).chain!;
      return c.carrier.dir == (vertical ? AxisDir.V : AxisDir.H) &&
          c.carrier.pos == (vertical ? start.dx : start.dy) &&
          c.startPos == math.min(along0, along1) &&
          c.endPos == math.max(along0, along1);
    }).firstOrNull;
    if (solid == null) {
      clearWallSelection();
      if (tool == EditorTool.editWall) {
        tool = EditorTool.browse;
      }
      return;
    }
    selectedDrawnId = solid.id;
    selectedDrawnAnchor = solid.anchor;
    editStart = start;
    editEnd = end;
    selectedWall = base.allWallSegments
            .where((w) =>
                w.axis.dir == (vertical ? AxisDir.V : AxisDir.H) &&
                w.axis.pos == (vertical ? start.dx : start.dy) &&
                w.start.pos >= math.min(along0, along1) &&
                w.end.pos <= math.max(along0, along1))
            .firstOrNull ??
        selectedWall;
  }

  void finishWallEdit() {
    settlePreview();
    final start = editPreviewStart;
    final end = editPreviewEnd;
    final error = spatialError;
    final kind = editCommand;
    final args = editArgs;
    cancelDrag();
    spatialError = null;
    if (start != null &&
        end != null &&
        error == null &&
        kind != null &&
        args != null) {
      final before = history.present;
      action(kind, args);
      if (history.present != before) refreshWallSelection(start, end);
    }
    if (error != null) notify(error);
    placementHint = tr3(
        '拖两端改长度 · 拖墙身移动',
        'Ұштарын сүйреп ұзындығын, денесін сүйреп орнын өзгертіңіз',
        'Перетащите концы, чтобы изменить длину, или саму стену, чтобы переместить',
        'Drag the ends to change the length, or the wall itself to move it',
        ky: 'Узундугун өзгөртүү үчүн учтарын, жылдыруу үчүн дубалдын өзүн сүйрөңүз',
        uz: 'Uzunlikni oʻzgartirish uchun uchlarini, surish uchun devorning oʻzini suring');
    update(() {});
  }

  /// Whether the given end of the selected wall touches another wall.
  bool selectedEndJoins(Offset end) {
    if (editStart == null || editEnd == null) return false;
    final vertical = editStart!.dx == editEnd!.dx;
    final carrier = vertical ? editStart!.dx : editStart!.dy;
    return endJoinsWall(base, end,
        horizontal: !vertical,
        ignore: (w) =>
            w.axis.dir == (vertical ? AxisDir.V : AxisDir.H) &&
            w.axis.pos == carrier);
  }

  Future<void> preciseWallLength() async {
    if (editStart == null || editEnd == null) return;
    // Start at the left or bottom end, as the dialog names them.
    final ordered = editStart!.dx + editStart!.dy <= editEnd!.dx + editEnd!.dy;
    final start = ordered ? editStart! : editEnd!;
    final end = ordered ? editEnd! : editStart!;
    final vertical = start.dx == end.dx;
    // Offer to keep the end that is joined to another wall and move the
    // free one; the user can pick the other end.
    final choice = await showDialog<WallResizeChoice>(
        context: context,
        builder: (_) => WallResizeDialog(
            initial: (end - start).distance.round(),
            vertical: vertical,
            keepEnd: selectedEndJoins(end) && !selectedEndJoins(start)));
    if (choice == null || !mounted) return;
    final value = choice.length;
    final keepEnd = choice.keepEnd;
    final direction = vertical ? const Offset(0, 1) : const Offset(1, 0);
    final from = keepEnd ? end - direction * value.toDouble() : start;
    final to = keepEnd ? end : start + direction * value.toDouble();
    final before = history.present;
    action('UpdateDrawnWall', wallEditArguments(from, to));
    if (history.present != before) {
      update(() => refreshWallSelection(from, to));
      notify(tr3(
          '墙长已改为 ${(value / 1000).toStringAsFixed(2)} 米',
          'Қабырға ұзындығы ${m2dp(value)} м болды',
          'Длина стены теперь ${m2dp(value)} м',
          'Wall length is now ${m2dp(value)} m',
          ky: 'Дубалдын узундугу эми ${m2dp(value)} м',
          uz: 'Devor uzunligi endi ${m2dp(value)} m'));
    }
  }

  Future<void> preciseWallPosition() async {
    if (editStart == null || editEnd == null) return;
    final vertical = editStart!.dx == editEnd!.dx;
    final value = await length(
        vertical
            ? tr3(
                '墙到左侧外墙的距离',
                'Сол сыртқы қабырғаға дейінгі қашықтық',
                'Расстояние до левой наружной стены',
                'Distance to the left outer wall',
                ky: 'Сол сырткы дубалга чейинки аралык',
                uz: 'Chap tashqi devorgacha masofa')
            : tr3(
                '墙到下侧外墙的距离',
                'Төменгі сыртқы қабырғаға дейінгі қашықтық',
                'Расстояние до нижней наружной стены',
                'Distance to the bottom outer wall',
                ky: 'Ылдыйкы сырткы дубалга чейинки аралык',
                uz: 'Pastki tashqi devorgacha masofa'),
        (vertical ? editStart!.dx : editStart!.dy).round());
    if (value == null || !mounted) return;
    final start = vertical
        ? Offset(value.toDouble(), editStart!.dy)
        : Offset(editStart!.dx, value.toDouble());
    final end = vertical
        ? Offset(value.toDouble(), editEnd!.dy)
        : Offset(editEnd!.dx, value.toDouble());
    final before = history.present;
    action('MoveDrawnWall', {
      'floorId': floor.id,
      if (selectedDrawnId != null) 'wallId': selectedDrawnId,
      if (selectedDrawnId == null) 'anchor': selectedDrawnAnchor,
      'pos': value
    });
    if (history.present != before) {
      update(() => refreshWallSelection(start, end));
    }
  }

  double get canvasZoom => canvasTransform.value.getMaxScaleOnAxis();

  /// Plan millimetres that one screen pixel covers at the current zoom,
  /// for [painter]'s fit of the plan. Every pick and snap radius is written
  /// in screen pixels and multiplied by this, so it stays one finger wide
  /// whether the plan is zoomed in or out.
  double mmPerPixel(FloorPlanPainter painter, Size size) =>
      1 / (painter.scale(size) * canvasZoom);

  List<Offset> visibleWallAttachments(Size size) {
    final seed = tool == EditorTool.drawWall ? drawingOrigin : null;
    final memo = attachmentMemo;
    if (memo != null &&
        identical(memo.$1, base) &&
        memo.$2 == canvasZoom &&
        memo.$3 == size &&
        memo.$4 == seed &&
        memo.$5 == editStart &&
        memo.$6 == editEnd) {
      return memo.$7;
    }
    final result = computeWallAttachments(size);
    attachmentMemo = (base, canvasZoom, size, seed, editStart, editEnd, result);
    return result;
  }

  List<Offset> computeWallAttachments(Size size) {
    final painter = interactionPainter();
    final result = <Offset>[];
    // The active start point and the selected wall's grips own their spots.
    final reserved = [
      if (tool == EditorTool.drawWall && drawingOrigin != null)
        painter.point(drawingOrigin!.dx, drawingOrigin!.dy, size)
    ];
    bool onSelected(Offset p) {
      if (editStart == null || editEnd == null) return false;
      final vertical = editStart!.dx == editEnd!.dx;
      final along = vertical ? p.dy : p.dx;
      return (vertical ? p.dx == editStart!.dx : p.dy == editStart!.dy) &&
          along >=
              math.min(vertical ? editStart!.dy : editStart!.dx,
                  vertical ? editEnd!.dy : editEnd!.dx) &&
          along <=
              math.max(vertical ? editStart!.dy : editStart!.dx,
                  vertical ? editEnd!.dy : editEnd!.dx);
    }

    for (final p
        in wallAttachmentPoints(base, derived.floors[floorIndex].openings)) {
      if (onSelected(p)) continue;
      final local = painter.point(p.dx, p.dy, size);
      if (reserved.any((q) => (local - q).distance * canvasZoom < 34)) continue;
      if (result.every((q) =>
          (local - painter.point(q.dx, q.dy, size)).distance * canvasZoom >=
          52)) {
        result.add(p);
      }
    }
    return result;
  }

  /// The start point or plus under [local] within a finger-sized radius.
  Offset? attachmentAt(Offset local, Size size) {
    final painter = interactionPainter();
    final candidates = [
      if (tool == EditorTool.drawWall && drawingOrigin != null) drawingOrigin!,
      ...visibleWallAttachments(size)
    ]..sort((a, b) => (painter.point(a.dx, a.dy, size) - local)
        .distance
        .compareTo((painter.point(b.dx, b.dy, size) - local).distance));
    if (candidates.isEmpty) return null;
    final first = candidates.first;
    return (painter.point(first.dx, first.dy, size) - local).distance *
                canvasZoom <=
            24
        ? first
        : null;
  }

  WallSegment? wallAtPoint(Offset local, Size size, {double radius = 18}) {
    final painter = interactionPainter();
    final world = painter.worldPoint(local, size);
    return nearestWall(
        base, Offset(world.x, world.y), radius * mmPerPixel(painter, size));
  }

  Offset attachmentOnWall(WallSegment wall, Offset local, Size size) {
    final world = interactionPainter().worldPoint(local, size);
    final horizontal = wall.axis.dir == AxisDir.H;
    final along = ((horizontal ? world.x : world.y) / 100).round() * 100.0;
    return horizontal
        ? Offset(along.clamp(wall.start.pos, wall.end.pos).toDouble(),
            wall.axis.pos.toDouble())
        : Offset(wall.axis.pos.toDouble(),
            along.clamp(wall.start.pos, wall.end.pos).toDouble());
  }

  void scheduleWallHold(Offset local, Offset screen, Size size) {
    wallHoldTimer?.cancel();
    wallHoldScreen = screen;
    if (!(browse ||
        tool == EditorTool.drawWall ||
        tool == EditorTool.editWall ||
        tool == EditorTool.selectWall)) {
      return;
    }
    // Pressing a plus before dragging is common; it must not open a menu.
    if ((tool == EditorTool.drawWall || tool == EditorTool.selectWall) &&
        attachmentAt(local, size) != null) {
      return;
    }
    final wall = wallAtPoint(local, size);
    if (wall == null) return;
    wallHoldTimer = Timer(const Duration(milliseconds: 500), () {
      if (!mounted ||
          pointers.length != 1 ||
          cancelledStroke ||
          furnitureGrip != null) {
        return;
      }
      final point = attachmentOnWall(wall, local, size);
      update(() {
        cancelDrag();
        wallGesture = WallGesture.held;
        showWallContext(wall, point);
      });
    });
  }

  /// Select [wall] and open its nearby action menu. Inner walls also get
  /// grips; outer walls belong to the footprint and only offer actions.
  void showWallContext(WallSegment wall, Offset point) {
    final inner = wall.axis.kind != 'boundary';
    if (inner) {
      selectWallForEdit(wall, point.dx, point.dy,
          keepTool: tool == EditorTool.drawWall);
    } else {
      clearWallSelection();
    }
    menuWall = wall;
    menuPoint = point;
    panelCollapsed = phoneTools;
    // Selecting ends "continue from the last wall"; the menu can restart it.
    drawingOrigin = null;
    Haptic.tick();
  }

  /// Takes away a stretch of outer wall: asked first, since that side of
  /// the house is then open to the weather, and given back from the
  /// message after.
  /// Deletes a door or window, and offers it back. The way in asks first:
  /// without it the house has no door to the street.
  Future<void> deleteOpening(Opening o) async {
    if (o.id == history.present.mainEntranceOpeningId) {
      final yes = await confirmDialog(
          context,
          tr3('删掉入户门？', 'Кіреберіс есігі жойылсын ба?',
              'Удалить входную дверь?', 'Delete the front door?',
              ky: 'Кире бериш эшиги өчүрүлсүнбү?',
              uz: 'Kirish eshigi oʻchirilsinmi?'),
          body: tr3('房子就没有入口了。', 'Үйге кіретін есік қалмайды.',
              'В доме не останется входа.', 'The house will have no way in.',
              ky: 'Үйгө кире турган эшик калбайт.',
              uz: 'Uyga kiradigan eshik qolmaydi.'),
          ok: tr3('删除', 'Жою', 'Удалить', 'Delete',
              ky: 'Өчүрүү', uz: 'Oʻchirish'),
          danger: true);
      if (!yes || !mounted) return;
    }
    final before = history.present;
    update(clearSelection);
    action('DeleteOpening', {'openingId': o.id});
    if (history.present == before) return;
    notify(
        tr3('已删除${openingKindName(o)}', '${openingKindName(o)} жойылды',
            'Удалено: ${openingKindName(o)}', 'Deleted: ${openingKindName(o)}',
            ky: 'Өчүрүлдү: ${openingKindName(o)}',
            uz: 'Oʻchirildi: ${openingKindName(o)}'),
        undo: undo);
  }

  Future<void> openOuterWall(WallSegment wall) async {
    // An outer wall taken away leaves that side of the house open to
    // the weather: asked first, and given back from the message after.
    final yes = await confirmDialog(
        context,
        tr3(
            '去掉这段外墙？',
            'Сыртқы қабырғаның бұл бөлігі алынсын ба?',
            'Убрать этот участок наружной стены?',
            'Remove this part of the outer wall?',
            ky: 'Сырткы дубалдын бул бөлүгү алынсынбы?',
            uz: 'Tashqi devorning bu qismi olib tashlansinmi?'),
        body: tr3(
            '房子这一面会敞开。',
            'Үйдің бұл жағы ашық қалады.',
            'Эта сторона дома останется открытой.',
            'This side of the house will be open.',
            ky: 'Үйдүн бул тарабы ачык калат.',
            uz: 'Uyning bu tomoni ochiq qoladi.'),
        ok: tr3('去掉', 'Алу', 'Убрать', 'Remove',
            ky: 'Алуу', uz: 'Olib tashlash'),
        danger: true);
    if (!yes || !mounted) return;
    final anchor = wall.ref.anchor;
    final done = action('SetWallOverride',
        {'floorId': floor.id, 'anchor': anchor, 'type': 'open'});
    if (done is Applied) {
      notify(
          tr3('已去掉这段外墙', 'Сыртқы қабырға алынды',
              'Участок наружной стены убран', 'The outer wall is removed',
              ky: 'Сырткы дубал алынды', uz: 'Tashqi devor olib tashlandi'),
          undo: undo,
          undoLabel: tr3(
              '恢复原样', 'Бастапқы қалпы', 'Вернуть как было', 'Restore',
              ky: 'Баштапкы абалы', uz: 'Asl holiga qaytarish'));
    }
  }

  Future<void> wallMenuAction(String choice) async {
    final wall = menuWall ?? barWall;
    if (wall == null) return;
    final point = pointOnWall(wall);
    // The bar's card stays with its wall while a size is typed; an inner
    // wall is found again by its ends, an outer one by where it runs.
    if (!phone || wall.axis.kind != 'boundary') update(closeWallMenu);
    void again() {
      if (!mounted || !identical(menuWall, wall)) return;
      update(() => menuWall =
          base.wallSegments.where((w) => w.ref == wall.ref).firstOrNull);
    }

    if (choice == 'add') {
      update(() {
        clearWallSelection();
        startWallDrawing();
        drawingOrigin = point;
        placementHint = tr3(
            '按住大 ＋ 拖出新墙',
            'Үлкен ＋ белгісін ұстап, жаңа қабырға тартыңыз',
            'Удерживайте большой ＋ и протяните новую стену',
            'Hold the big ＋ and drag out a new wall',
            ky: 'Чоң ＋ белгисин басып кармап, жаңы дубалды сүйрөп чыгарыңыз',
            uz: 'Katta ＋ ni bosib turing va yangi devorni sudrab chiqaring');
      });
      return;
    }
    if (choice == 'area' || choice == 'target-area') {
      return chooseWallTarget(wall);
    }
    if (choice == 'footprint') {
      await footprintOptions();
      return again();
    }
    if (choice == 'open' && wall.axis.kind == 'boundary') {
      await openOuterWall(wall);
      return again();
    }
    if (choice == 'open' || choice == 'default') {
      action('SetWallOverride',
          {'floorId': floor.id, 'anchor': wall.ref.anchor, 'type': choice});
      return again();
    }
    if (choice == 'outerThickness') {
      final value = await showDialog<int>(
          context: context,
          builder: (_) => WallThicknessDialog(initial: wall.thickness.round()));
      if (value != null && mounted) {
        action('SetWallOverride', {
          'floorId': floor.id,
          'anchor': wall.ref.anchor,
          'type': 'thickness',
          'value': value
        });
      }
      return again();
    }
    if (choice == 'length') await preciseWallLength();
    if (choice == 'move') await preciseWallPosition();
    if (choice == 'thickness') await wallSettings(directThickness: true);
    if (choice == 'height') {
      await chooseWallHeight();
      final (from, to) = (editStart, editEnd);
      if (mounted && from != null && to != null) {
        update(() => refreshWallSelection(from, to));
      }
    }
    if (choice == 'delete') await deleteSelectedWall();
  }

  /// A tap in the wall tool: select a wall and show its menu, open a door
  /// or window, or clear the selection. The start point never moves here.
  void wallToolTap(Offset local, Size size) {
    final painter = interactionPainter();
    final world = painter.worldPoint(local, size);
    final tolerance = 14 * mmPerPixel(painter, size);
    final opening = derived.floors[floorIndex].openings.where((p) {
      final along = p.axis.dir == AxisDir.H ? world.x : world.y;
      final cross = p.axis.dir == AxisDir.H ? world.y : world.x;
      return along >= p.start - tolerance &&
          along <= p.end + tolerance &&
          (cross - p.axis.pos).abs() <= tolerance;
    }).firstOrNull;
    if (opening != null) {
      update(clearWallSelection);
      selectOpening(opening.opening);
      return;
    }
    final wall = wallAtPoint(local, size, radius: 16);
    update(() {
      if (wall == null) {
        clearWallSelection();
        placementHint = null;
      } else {
        showWallContext(wall, attachmentOnWall(wall, local, size));
      }
    });
  }

  /// The plan rectangle around the cells of the room with [roomId].
  PlanRect? roomBox(String roomId) {
    final cells = [
      for (final e in base.owners.entries)
        if (e.value == roomId) e.key
    ];
    if (cells.isEmpty) return null;
    final v = base.axes.v;
    final h = base.axes.h;
    var box = PlanRect(
        v[cells.first.i].pos.toDouble(),
        h[cells.first.j].pos.toDouble(),
        v[cells.first.i + 1].pos.toDouble(),
        h[cells.first.j + 1].pos.toDouble());
    for (final c in cells.skip(1)) {
      box = PlanRect(
          math.min(box.left, v[c.i].pos.toDouble()),
          math.min(box.bottom, h[c.j].pos.toDouble()),
          math.max(box.right, v[c.i + 1].pos.toDouble()),
          math.max(box.top, h[c.j + 1].pos.toDouble()));
    }
    return box;
  }

  /// Slides the plan, without zooming, until [box] shows above the folded
  /// selection card. A selection the card would cover is no selection.
  void reveal(PlanRect box) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || canvasSize.isEmpty || !phoneTools) return;
      final m = canvasTransform.value;
      final r = MatrixUtils.transformRect(
          m, interactionPainter().rectangle(box, canvasSize));
      final view = Rect.fromLTRB(12, 12, canvasSize.width - 12,
          canvasSize.height - HouseEditorState.foldedCardHeight);
      if (view.height < 80) return;
      double shift(double lo, double hi, double viewLo, double viewHi) {
        if (hi - lo > viewHi - viewLo) {
          return (viewLo + viewHi) / 2 - (lo + hi) / 2;
        }
        if (lo < viewLo) return viewLo - lo;
        if (hi > viewHi) return viewHi - hi;
        return 0;
      }

      final dx = shift(r.left, r.right, view.left, view.right);
      final dy = shift(r.top, r.bottom, view.top, view.bottom);
      if (dx == 0 && dy == 0) return;
      canvasTransform.value = Matrix4.translationValues(dx, dy, 0)..multiply(m);
    });
  }

  void revealRoom(String roomId) {
    final box = roomBox(roomId);
    if (box != null) reveal(box);
  }

  void panCanvas(Offset delta) {
    final next = Matrix4.translationValues(delta.dx, delta.dy, 0)
      ..multiply(canvasTransform.value);
    final painter = interactionPainter();
    final house = Rect.fromPoints(
        MatrixUtils.transformPoint(next, painter.point(0, 0, canvasSize)),
        MatrixUtils.transformPoint(
            next,
            painter.point(base.axes.v.last.pos.toDouble(),
                base.axes.h.last.pos.toDouble(), canvasSize)));
    if (!house.overlaps((Offset.zero & canvasSize).deflate(60))) return;
    canvasTransform.value = next;
  }

  Offset wallPoint(Offset local, Size size) {
    final painter = interactionPainter();
    final world = painter.worldPoint(local, size);
    final tolerance = 14 * mmPerPixel(painter, size);
    double snap(double value, List<ResolvedAxis> axes) {
      ResolvedAxis? best;
      var distance = tolerance;
      for (final axis in axes) {
        if ((axis.pos - value).abs() < distance) {
          best = axis;
          distance = (axis.pos - value).abs();
        }
      }
      return best?.pos.toDouble() ?? (value / 100).round() * 100.0;
    }

    return Offset(snap(world.x, base.axes.v), snap(world.y, base.axes.h));
  }

  /// Decide what a single finger does in the wall tool: grips and body of
  /// the selected wall edit it, a plus draws, anything else is a tap or pan.
  void beginWallTool(Offset local, Size size) {
    if (editStart != null && editEnd != null) {
      beginWallEdit(local, size);
      // The selected wall wins, even where a door sits on it.
      if (wallGrip != null) {
        wallGesture = WallGesture.edit;
        closeWallMenu();
        return;
      }
      wallGrip = null;
    }
    if (beginOpeningDrag(local, size)) {
      wallGesture = WallGesture.opening;
      clearWallSelection();
      return;
    }
    if (attachmentAt(local, size) != null || placingWallStart) {
      clearWallSelection();
      wallGesture = WallGesture.draw;
      beginWallStroke(local, size);
      return;
    }
    // Anywhere on a wall's line, not only on a plus: a drag pulls a new
    // wall out of it, a tap still selects it.
    final painter = interactionPainter();
    final world = painter.worldPoint(local, size);
    final wall = nearestWall(
        base, Offset(world.x, world.y), 18 * mmPerPixel(painter, size));
    if (wall != null && wall.kind != 'low') {
      pressedWall = wall;
      wallGesture = WallGesture.fromWall;
      return;
    }
    wallGesture = WallGesture.tap;
  }

  /// Starts a new wall out of [wall] at the point of it nearest [local],
  /// as a stroke from a plus there would. False where no wall can start
  /// (too near an end, or on a door or window): the drag then pans.
  bool pullWallFrom(WallSegment wall, Offset local, Size size) {
    final world = interactionPainter().worldPoint(local, size);
    final vertical = wall.axis.dir == AxisDir.V;
    final lo = wall.start.pos + 300.0;
    final hi = wall.end.pos - 300.0;
    if (hi <= lo) return false;
    final along =
        (((vertical ? world.y : world.x) / 100).round() * 100.0).clamp(lo, hi);
    final foot = vertical
        ? Offset(wall.axis.pos.toDouble(), along)
        : Offset(along, wall.axis.pos.toDouble());
    if (!canExtendWallFrom(base, derived.floors[floorIndex].openings, foot)) {
      return false;
    }
    clearWallSelection();
    beginWallStroke(local, size);
    strokeFromAttachment = true;
    drawingOrigin = foot;
    slideHost = wall;
    return true;
  }

  /// A tap on the already selected wall shows its menu again.
  void reopenWallMenu(Offset local, Size size) {
    if (editStart == null || editEnd == null || selectedWall == null) return;
    final world = interactionPainter().worldPoint(local, size);
    final vertical = editStart!.dx == editEnd!.dx;
    final lo = math.min(vertical ? editStart!.dy : editStart!.dx,
        vertical ? editEnd!.dy : editEnd!.dx);
    final hi = math.max(vertical ? editStart!.dy : editStart!.dx,
        vertical ? editEnd!.dy : editEnd!.dx);
    final along = ((vertical ? world.y : world.x) / 100).round() * 100.0;
    final at = along.clamp(lo, hi);
    menuWall = selectedWall;
    menuPoint =
        vertical ? Offset(editStart!.dx, at) : Offset(at, editStart!.dy);
  }

  /// Where the wall just drawn would meet the next wall if it ran on,
  /// for the "接到对面" button; null once its end is no longer loose.
  Offset? get reachAcrossPoint {
    final loose = looseEnd;
    final origin = drawingOrigin;
    if (tool != EditorTool.drawWall ||
        drawingStrokeActive ||
        loose == null ||
        origin == null ||
        loose.at != origin) {
      return null;
    }
    return wallAhead(base, loose.at, loose.heading);
  }

  void slideFoot(double x, double y) {
    final host = slideHost;
    if (host == null) return;
    final vertical = host.axis.dir == AxisDir.V;
    final lo = host.start.pos + 300.0;
    final hi = host.end.pos - 300.0;
    if (hi <= lo) return;
    // Once the finger has left the wall the foot stays where it was put,
    // so a hand that drifts while drawing does not drag the wall along.
    if (((vertical ? x : y) - host.axis.pos).abs() > 500) {
      slideHost = null;
      return;
    }
    final along = (((vertical ? y : x) / 100).round() * 100.0).clamp(lo, hi);
    final p = vertical
        ? Offset(host.axis.pos.toDouble(), along)
        : Offset(along, host.axis.pos.toDouble());
    if (!canExtendWallFrom(base, derived.floors[floorIndex].openings, p)) {
      return;
    }
    drawingOrigin = p;
    final (a, b) = clearAlong(host, along);
    slideNote = vertical
        ? tr3(
            '下边 ${m2dp(a)} 米 · 上边 ${m2dp(b)} 米',
            'Төменде ${m2dp(a)} м · жоғарыда ${m2dp(b)} м',
            'Снизу ${m2dp(a)} м · сверху ${m2dp(b)} м',
            'Bottom ${m2dp(a)} m · top ${m2dp(b)} m',
            ky: 'Ылдыйда ${m2dp(a)} м · өйдөдө ${m2dp(b)} м',
            uz: 'Pastda ${m2dp(a)} m · tepada ${m2dp(b)} m')
        : tr3(
            '左边 ${m2dp(a)} 米 · 右边 ${m2dp(b)} 米',
            'Сол жақта ${m2dp(a)} м · оң жақта ${m2dp(b)} м',
            'Слева ${m2dp(a)} м · справа ${m2dp(b)} м',
            'Left ${m2dp(a)} m · right ${m2dp(b)} m',
            ky: 'Солдо ${m2dp(a)} м · оңдо ${m2dp(b)} м',
            uz: 'Chapda ${m2dp(a)} m · oʻngda ${m2dp(b)} m');
  }

  void beginWallStroke(Offset local, Size size) {
    drawingStrokeActive = true;
    lastWallSnap = null;
    drawingBefore = drawingOrigin;
    final hit = attachmentAt(local, size);
    strokeFromAttachment = hit != null;
    slideHost = null;
    if (hit != null) {
      drawingOrigin = hit;
      // Pulled from the middle of a wall, the new wall's foot follows the
      // finger along that wall until it is pulled into the room.
      slideHost = base.wallSegments.where((w) {
        final vertical = w.axis.dir == AxisDir.V;
        final along = vertical ? hit.dy : hit.dx;
        final cross = vertical ? hit.dx : hit.dy;
        return cross == w.axis.pos && along > w.start.pos && along < w.end.pos;
      }).firstOrNull;
    } else if (placingWallStart) {
      drawingOrigin = wallPoint(local, size);
      placingWallStart = false;
    }
    drawingEnd = null;
    drawConnected = false;
    alignGuide = null;
    spatialError = null;
    spatialDocument = null;
    spatialBase = null;
  }

  Map<String, dynamic> get drawingArguments => {
        'floorId': floor.id,
        'x0': drawingOrigin!.dx.round(),
        'y0': drawingOrigin!.dy.round(),
        'x1': drawingEnd!.dx.round(),
        'y1': drawingEnd!.dy.round()
      };

  void previewWallStroke(Offset local, Size size) {
    if (drawingOrigin == null) return;
    if (drawingEnd == null &&
        downPoint != null &&
        (local - downPoint!).distance * canvasZoom < 8) {
      return;
    }
    final painter = interactionPainter();
    final world = painter.worldPoint(local, size);
    final pixel = mmPerPixel(painter, size);
    slideNote = null;
    slideFoot(world.x, world.y);
    final snap = lastWallSnap = snapWallEnd(
        base, drawingOrigin!, Offset(world.x, world.y),
        connectRadius: 22 * pixel,
        alignRadius: 14 * pixel,
        previous: lastWallSnap);
    if (snap.end != drawingEnd && snap.connected && !drawConnected) {
      Haptic.tick();
      // Seen as well as felt: a ring leaves the joint.
      snapPulse = (snap.end, snapPulse.$2 + 1);
    }
    drawingEnd = snap.end;
    drawConnected = snap.connected;
    final guided = alignGuide != null;
    alignGuide = guideFor(snap);
    // Lining up with another wall is felt as the guide appears (a joint
    // has its own tick above); never per grid step.
    if (alignGuide != null && !guided && !snap.connected) Haptic.tick();
    if ((drawingEnd! - drawingOrigin!).distance < 300) {
      resetPreview();
      spatialDocument = null;
      spatialBase = null;
      spatialError = null;
      // Still on the wall: say where the new wall would stand.
      if (slideNote != null) {
        placementHint = tr3('$slideNote · 往里拖出墙', '$slideNote · ішке тартыңыз',
            '$slideNote · тяните внутрь', '$slideNote · drag inward',
            ky: '$slideNote · ичкери сүйрөңүз',
            uz: '$slideNote · ichkariga suring');
      }
      return;
    }
    final ok = tr3(
        '松手建墙，末端可以继续拖',
        'Жіберсеңіз қабырға салынады, ұшынан жалғастыруға болады',
        'Отпустите, чтобы построить стену; от её конца можно продолжить',
        'Release to build the wall; you can continue from its end',
        ky: 'Дубалды куруу үчүн коё бериңиз; анын учунан уланта аласыз',
        uz: 'Devorni qurish uchun qoʻyib yuboring; uning uchidan davom ettirishingiz mumkin');
    schedulePreview('AddDrawnWall', drawingArguments,
        ok: slideNote == null
            ? ok
            : '$slideNote · ${tr3('松手建墙', 'жіберіңіз', 'отпустите', 'release', ky: 'коё бериңиз', uz: 'qoʻyib yuboring')}',
        failed: tr3('此处无法建墙', 'Мұнда қабырға салу мүмкін емес',
            'Здесь нельзя построить стену', "Can't build a wall here",
            ky: 'Бул жерге дубал куруу мүмкүн эмес',
            uz: 'Bu yerga devor qurib boʻlmaydi'));
  }

  Future<void> addWallByLength() async {
    if (drawingOrigin == null) return;
    final value = await showDialog<WallLengthChoice>(
        context: context, builder: (_) => const WallLengthDialog());
    if (value == null || !mounted || drawingOrigin == null) return;
    final origin = drawingOrigin!;
    final delta = switch (value.direction) {
      'up' => Offset(0, value.length.toDouble()),
      'down' => Offset(0, -value.length.toDouble()),
      'left' => Offset(-value.length.toDouble(), 0),
      _ => Offset(value.length.toDouble(), 0)
    };
    final end = origin + delta;
    final before = history.present;
    action('AddDrawnWall', {
      'floorId': floor.id,
      'x0': origin.dx.round(),
      'y0': origin.dy.round(),
      'x1': end.dx.round(),
      'y1': end.dy.round()
    });
    if (history.present != before) update(() => drawingOrigin = end);
  }
}

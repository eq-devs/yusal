import 'package:flutter/material.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/features/editor/widgets/editor_kit.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/editor/editor_parts.dart';

/// The selected wall on a phone: its card stands in the bar like any other
/// selection's, where the thumb is and clear of the wall. Wider screens
/// have the menu beside the wall.
extension WallCardPart on HouseEditorState {
  /// The wall the bar is about; while one is dragged or changed it stays.
  WallSegment? get barWall => !phone
      ? null
      : menuWall ?? (tool == EditorTool.editWall ? selectedWall : null);

  /// The place of the outer wall in the bar, to be marked on the plan; an
  /// inner one has its grips.
  PlanRect? get barOuterWall {
    final wall = barWall;
    if (wall == null || wall.axis.kind != 'boundary') return null;
    final i = base.wallSegments.indexWhere((w) => identical(w, wall));
    return i < 0 ? null : base.wallRects[i];
  }

  /// Where on [wall] things are added: where it was tapped, else its middle.
  Offset pointOnWall(WallSegment wall) {
    if (menuPoint case final p?) return p;
    final middle = (wall.start.pos + wall.end.pos) / 2;
    final across = wall.axis.pos.toDouble();
    return wall.axis.dir == AxisDir.H
        ? Offset(middle, across)
        : Offset(across, middle);
  }

  void closeWallCard() => update(() {
        clearWallSelection();
        if (tool == EditorTool.editWall) tool = EditorTool.browse;
        placementHint = null;
      });

  /// Puts a door or a window on [wall] where it was tapped.
  void addToWall(WallSegment wall, OpeningKind kind) {
    final at = pointOnWall(wall);
    final along = wall.axis.dir == AxisDir.H ? at.dx : at.dy;
    if (tool == EditorTool.editWall) update(() => tool = EditorTool.browse);
    placeOpening({
      'floorId': floor.id,
      'anchor': wall.ref.anchor,
      'kind': kind,
      'centerAtTap': true,
      'tapT': (along - wall.start.pos).clamp(0, wall.end.pos - wall.start.pos),
    }, at: at);
  }

  Widget wallCard(WallSegment wall) {
    final inner = wall.axis.kind != 'boundary';
    final low =
        base.lowWalls.where((w) => identical(w.segment, wall)).firstOrNull;
    final from = editPreviewStart ?? editStart;
    final to = editPreviewEnd ?? editEnd;
    final length = inner && from != null && to != null
        ? (to - from).distance
        : (wall.end.pos - wall.start.pos).toDouble();
    final open = wall.kind == 'open';
    final size = low != null ? low.height : wall.thickness;
    final sizeName = low != null
        ? tr3('高', 'биіктігі', 'высота', 'height',
            ky: 'бийиктиги', uz: 'balandligi')
        : tr3('厚', 'қалыңдығы', 'толщина', 'thickness',
            ky: 'калыңдыгы', uz: 'qalinligi');
    Btn does(String key, IconData icon, String label, {String? short}) => Btn(
        key: ValueKey(key),
        label: label,
        short: short,
        icon: icon,
        onPressed: () => wallMenuAction(key.substring('wall-'.length)));
    Btn adds(OpeningKind kind, IconData icon, String name, {bool bar = true}) =>
        Btn(
            key: ValueKey('wall-add-${kind.name}'),
            label: name,
            short: bar ? name : null,
            icon: icon,
            onPressed: () => addToWall(wall, kind));
    final door = adds(OpeningKind.door, YIcons.door,
        tr3('门', 'Есік', 'Дверь', 'Door', ky: 'Эшик', uz: 'Eshik'));
    final sliding = tr3(
        '推拉门', 'Сырғымалы есік', 'Раздвижная дверь', 'Sliding door',
        ky: 'Жылма эшик', uz: 'Surma eshik');
    final thickness = tr3('墙厚', 'Қалыңдық', 'Толщина', 'Thickness',
        ky: 'Калыңдыгы', uz: 'Qalinligi');
    final height = tr3('高度', 'Биіктік', 'Высота', 'Height',
        ky: 'Бийиктиги', uz: 'Balandligi');
    final place = tr3('位置', 'Орны', 'Место', 'Location',
        ky: 'Жайгашкан жери', uz: 'Joylashuvi');
    return panel(
        title: titleText(low != null
            ? tr3('矮墙', 'Аласа қабырға', 'Низкая стена', 'Low wall',
                ky: 'Жапыз дубал', uz: 'Past devor')
            : inner
                ? tr3('内墙', 'Ішкі қабырға', 'Перегородка', 'Partition',
                    ky: 'Тосмо', uz: 'Toʻsiq devor')
                : tr3('外墙', 'Сыртқы қабырға', 'Наружная стена', 'Outer wall',
                    ky: 'Сырткы дубал', uz: 'Tashqi devor')),
        summary: '${meters(length)} $unitM'
            '${open ? '' : ' · $sizeName ${meters(size)} $unitM'}',
        summaryKey: const Key('wall-size'),
        onSummary: () => wallMenuAction(inner ? 'length' : 'footprint'),
        onClose: closeWallCard,
        deleteLabel: '删除墙体'.trKey('Қабырғаны жою', 'Удалить стену',
            'Delete the wall', 'Дубалды өчүрүү', 'Devorni oʻchirish'),
        onDelete: inner ? () => wallMenuAction('delete') : null,
        actions: [
          if (!inner && !open)
            adds(
                OpeningKind.window,
                YIcons.window,
                tr3('窗', 'Терезе', 'Окно', 'Window',
                    ky: 'Терезе', uz: 'Deraza')),
          if (low == null && !open) door,
          if (inner)
            does(
                'wall-length',
                YIcons.ruler,
                tr3('改长度', 'Ұзындығы', 'Изменить длину', 'Change the length',
                    ky: 'Узундугу', uz: 'Uzunligi'),
                short: tr3('长度', 'Ұзындық', 'Длина', 'Length',
                    ky: 'Узундугу', uz: 'Uzunligi'))
          else
            does(
                'wall-footprint',
                YIcons.fit,
                tr3('房屋尺寸', 'Үй өлшемі', 'Размеры дома', 'House dimensions',
                    ky: 'Үйдүн өлчөмдөрү', uz: 'Uy oʻlchamlari'),
                short: tr3('长宽', 'Үй', 'Размер', 'House', ky: 'Үй', uz: 'Uy')),
          if (low == null && !open)
            does(inner ? 'wall-thickness' : 'wall-outerThickness',
                YIcons.thickness, thickness,
                short: thickness),
          if (low != null)
            does('wall-height', YIcons.measure, height, short: height),
          if (inner)
            does('wall-move', YIcons.move, place,
                short: low == null ? null : place),
          if (low == null && !open)
            adds(OpeningKind.sliding, YIcons.slidingDoor, sliding, bar: false),
          if (!open)
            does(
                'wall-add',
                YIcons.add,
                tr3('接墙', 'Жалғау', 'Пристроить', 'Extend',
                    ky: 'Узартуу', uz: 'Uzaytirish')),
          if (inner && low == null && selectedDrawnId != null)
            does('wall-height', YIcons.measure, height),
          if (inner && low == null && wallRooms(wall) != null)
            does(
                'wall-target-area',
                YIcons.room,
                tr3('按面积移', 'Аудан бойынша', 'По площади', 'By area',
                    ky: 'Аянт боюнча', uz: 'Maydon boʻyicha')),
          if (!inner && !open)
            does(
                'wall-open',
                YIcons.delete,
                tr3('去掉这段墙', 'Қабырғасыз', 'Убрать стену', 'Remove this wall',
                    ky: 'Дубалды алып салуу', uz: 'Devorni olib tashlash')),
          if (!inner &&
              floor.wallOverrides.any((w) => w.anchor == wall.ref.anchor))
            does(
                'wall-default',
                YIcons.refresh,
                tr3('恢复原样', 'Бастапқы қалпы', 'Вернуть как было', 'Restore',
                    ky: 'Баштапкы абалы', uz: 'Asl holiga qaytarish')),
        ],
        children: const []);
  }
}

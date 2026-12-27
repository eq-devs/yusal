import 'package:yusal/features/shared/ui/toast.dart';
import 'package:flutter/material.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/localization/messages.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/features/shared/motion/motion.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/editor/editor_parts.dart';

/// Doors and windows: choosing, dragging onto a wall and placing.
extension OpeningToolPart on HouseEditorState {
  String openingName(Opening o) => switch (o) {
        DoorOpening() =>
          tr3('门', 'есік', 'дверь', 'door', ky: 'эшик', uz: 'eshik'),
        WindowOpening() =>
          tr3('窗', 'терезе', 'окно', 'window', ky: 'терезе', uz: 'deraza'),
        SlidingOpening() => tr3(
            '推拉门', 'сырғымалы есік', 'раздвижная дверь', 'sliding door',
            ky: 'жылма эшик', uz: 'surma eshik')
      };

  Map<OpeningKind, String> get openingNames => {
        OpeningKind.door:
            tr3('门', 'есік', 'дверь', 'door', ky: 'эшик', uz: 'eshik'),
        OpeningKind.window:
            tr3('窗', 'терезе', 'окно', 'window', ky: 'терезе', uz: 'deraza'),
        OpeningKind.sliding: tr3(
            '推拉门', 'сырғымалы есік', 'раздвижная дверь', 'sliding door',
            ky: 'жылма эшик', uz: 'surma eshik')
      };

  void startOpening(OpeningKind kind) {
    placingOpening = kind;
    tool = EditorTool.placeOpening;
    placementHint = phone
        ? tr3('点一下墙面放置', 'Қабырғаны басып қойыңыз',
            'Нажмите на стену, чтобы поставить', 'Tap a wall to place it',
            ky: 'Коюу үчүн дубалды басыңыз', uz: 'Joylash uchun devorga bosing')
        : tr3(
            '点一下墙面放置，也可以从工具栏直接拖入',
            'Қабырғаны басып қойыңыз, не құралдар жолынан сүйреп әкеліңіз',
            'Нажмите на стену, чтобы поставить, или перетащите с панели инструментов',
            'Tap a wall to place it, or drag it from the toolbar',
            ky: 'Коюу үчүн дубалды басыңыз же аспаптар тилкесинен сүйрөп келиңиз',
            uz: 'Joylash uchun devorga bosing yoki asboblar panelidan sudrab keling');
  }

  Widget openingTool(OpeningKind kind, IconData icon, String label) {
    final button = basicTool(
        icon,
        label,
        tool == EditorTool.placeOpening && placingOpening == kind,
        () => startOpening(kind));
    return Draggable<OpeningKind>(
        data: kind,
        // Sideways swipes scroll the tool row; dragging up takes the item.
        affinity: Axis.vertical,
        dragAnchorStrategy: (_, __, ___) => HouseEditorState.openingDragAnchor,
        feedback: Material(
            color: Colors.transparent,
            child: Container(
                width: 72,
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: const [
                      BoxShadow(blurRadius: 8, color: Color(0x33000000))
                    ]),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(icon, size: 28),
                  Text(openingNames[kind]!,
                      style: const TextStyle(fontSize: 13)),
                  const Icon(YIcons.arrowDown, size: 16),
                ]))),
        onDragStarted: () => update(() {
              cancelDrag();
              clearWallSelection();
              draggingNewOpening = kind;
            }),
        onDragEnd: (_) => update(() {
              draggingNewOpening = null;
              openingDrop = null;
              placementHint = null;
              derive();
            }),
        child: button);
  }

  /// The door or window under [local], nearest first, with a screen-sized
  /// tolerance so it stays easy to grab at any zoom.
  OpeningPlacement? openingAt(Offset local, Size size) {
    final painter = interactionPainter();
    final world = painter.worldPoint(local, size);
    final tolerance = 14 * mmPerPixel(painter, size);
    final hits = derived.floors[floorIndex].openings.where((p) {
      final along = p.axis.dir == AxisDir.H ? world.x : world.y;
      final cross = p.axis.dir == AxisDir.H ? world.y : world.x;
      return along >= p.start - tolerance &&
          along <= p.end + tolerance &&
          (cross - p.axis.pos).abs() <= tolerance;
    }).toList()
      ..sort((a, b) =>
          ((a.axis.dir == AxisDir.H ? world.y : world.x) - a.axis.pos)
              .abs()
              .compareTo(
                  ((b.axis.dir == AxisDir.H ? world.y : world.x) - b.axis.pos)
                      .abs()));
    return hits.firstOrNull;
  }

  /// Start moving a placed door or window from any wall tool.
  bool beginOpeningDrag(Offset local, Size size) {
    final hit = openingAt(local, size);
    if (hit == null) return false;
    draggingAxis = null;
    dragArguments = null;
    dragKind = null;
    dragged = false;
    dragAttempted = false;
    dragValid = false;
    dragCoordinatePainter = interactionPainter();
    draggingOpening = hit;
    return true;
  }

  void placeOpening(Map<String, dynamic> arguments, {Offset? at}) {
    final before = history.present;
    final ids = {for (final o in floor.openings) o.id};
    action('AddOpening', arguments);
    if (history.present == before) {
      if (at != null) showOpeningInTheWay(at);
      return;
    }
    // A window between two rooms is seldom meant: said at once, with the
    // door it more likely was.
    final added = floor.openings.where((o) => !ids.contains(o.id)).firstOrNull;
    final host = added is WindowOpening
        ? derived.floors[floorIndex].openings
            .where((p) => p.opening.id == added.id)
            .firstOrNull
            ?.host
        : null;
    if (added != null && host != null && host.kind != 'exterior') {
      notify(
          tr3(
              '这扇窗在两间房之间',
              'Бұл терезе екі бөлменің арасында',
              'Это окно между двумя комнатами',
              'This window is between two rooms',
              ky: 'Бул терезе эки бөлмөнүн ортосунда',
              uz: 'Bu deraza ikki xona orasida'),
          undo: () => action('SetOpeningKind',
              {'openingId': added.id, 'kind': OpeningKind.door}),
          undoLabel: tr3(
              '换成门', 'Есікке ауыстыру', 'Сделать дверью', 'Make it a door',
              ky: 'Эшикке алмаштыруу', uz: 'Eshikka almashtirish'),
          duration: const Duration(seconds: 6));
      if (phone && planPanel == PlanPanel.opening) {
        Haptic.tick();
        return;
      }
    }
    // From the bar it stays in hand: a house has a dozen windows, and each
    // wall tapped gets one until 结束.
    if (phone && planPanel == PlanPanel.opening) {
      Haptic.tick();
      update(() => placementHint = tr3('接着点下一面墙', 'Келесі қабырғаны басыңыз',
          'Нажмите на следующую стену', 'Tap the next wall',
          ky: 'Кийинки дубалды басыңыз', uz: 'Keyingi devorga bosing'));
      return;
    }
    if (phone) tool = EditorTool.browse;
    // Select it at once: its card says how to change or delete it.
    if (added != null) selectOpening(added);
    notify(
        tr3(
            '已放置${openingNames[arguments['kind']]} · 可以直接拖动它调整位置',
            '${openingNames[arguments['kind']]} қойылды · оны сүйреп жылжытуға болады',
            'Добавлено: ${openingNames[arguments['kind']]} · можно перетащить, чтобы изменить положение',
            'Added: ${openingNames[arguments['kind']]} · drag to change its position',
            ky: 'Кошулду: ${openingNames[arguments['kind']]} · ордун өзгөртүү үчүн сүйрөңүз',
            uz: 'Qoʻshildi: ${openingNames[arguments['kind']]} · joyini oʻzgartirish uchun suring'),
        undo: undo);
  }

  /// A new door or window did not fit because one is already there (a
  /// kitchen's wall often has its window): pick that one and say what can
  /// be done with it, instead of only "overlaps".
  bool showOpeningInTheWay(Offset world) {
    final near = derived.floors[floorIndex].openings.where((p) {
      final along = p.axis.dir == AxisDir.H ? world.dx : world.dy;
      final cross = p.axis.dir == AxisDir.H ? world.dy : world.dx;
      return (cross - p.axis.pos).abs() < 400 &&
          along > p.start - 1500 &&
          along < p.end + 1500;
    }).toList()
      ..sort((a, b) {
        double gap(dynamic p) {
          final along = p.axis.dir == AxisDir.H ? world.dx : world.dy;
          return along < p.start
              ? p.start - along
              : along > p.end
                  ? along - p.end
                  : 0.0;
        }

        return gap(a).compareTo(gap(b));
      });
    final hit = near.firstOrNull;
    if (hit == null) return false;
    // Out of placing mode: the card of the one that is there takes over.
    update(resetInteraction);
    selectOpening(hit.opening);
    final name = openingNames[hit.opening.kind];
    notify(tr3(
        '这里已经有一扇$name，已选中它',
        'Мұнда $name бар, ол таңдалды',
        'Здесь уже есть: $name. Выбрано',
        'There is already a ${name?.toLowerCase()} here; it is selected',
        ky: 'Бул жерде $name бар, ал тандалды',
        uz: 'Bu yerda $name bor, u tanlandi'));
    return true;
  }

  /// A short message under the bar; [undo] adds an undo button, called
  /// [undoLabel] when that says better what it gives back.
  void notify(String message,
      {VoidCallback? undo, String? undoLabel, Duration? duration}) {
    if (!mounted) return;
    showToast(context, coreMessage(message),
        duration: duration,
        // Under the plan / 3D / cost switch on a phone, not over it.
        below: phone ? 44 : 0,
        actionLabel: undoLabel ??
            tr3('撤销', 'Болдырмау', 'Отменить', 'Undo',
                ky: 'Артка кайтаруу', uz: 'Bekor qilish'),
        action: undo);
  }
}

import 'dart:math' as math;

import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';
import 'package:yusal/features/editor/engine/core/geometry/opening_constraints.dart';
import 'package:yusal/service/settings/settings.dart';

/// What one step of undo or redo changed, said in a few words, and where
/// it is: the floor and the place on its plan, when there is one.
typedef StepNote = ({String text, String? floorId, PlanRect? area});

enum _Thing { furniture, opening, room, stair, wall, floor, size, utility }

String _noun(_Thing t) => switch (t) {
      _Thing.furniture =>
        tr3('家具', 'жиһаз', 'мебель', 'furniture', ky: 'эмерек', uz: 'mebel'),
      _Thing.opening => tr3(
          '门窗', 'есік-терезе', 'дверь или окно', 'door or window',
          ky: 'эшик-терезе', uz: 'eshik-deraza'),
      _Thing.room =>
        tr3('房间', 'бөлме', 'комната', 'room', ky: 'бөлмө', uz: 'xona'),
      _Thing.stair =>
        tr3('楼梯', 'баспалдақ', 'лестница', 'stairs', ky: 'тепкич', uz: 'zina'),
      _Thing.wall =>
        tr3('墙', 'қабырға', 'стена', 'wall', ky: 'дубал', uz: 'devor'),
      _Thing.floor =>
        tr3('楼层', 'қабат', 'этаж', 'floor', ky: 'кабат', uz: 'qavat'),
      _Thing.size => tr3('房屋长宽', 'үйдің өлшемі', 'размер дома', 'house size',
          ky: 'үйдүн өлчөмү', uz: 'uy oʻlchami'),
      _Thing.utility => tr3(
          '水电点', 'инженерлік нүкте', 'точка коммуникаций', 'utility point',
          ky: 'инженердик чекит', uz: 'kommunikatsiya nuqtasi'),
    };

/// What [kind], a design command, works on; null when it says nothing.
_Thing? _thingOf(String kind) => kind == 'CopyRoom'
    // Fits a room out, adding none: what differs says it better.
    ? null
    : kind.contains('Furni')
        ? _Thing.furniture
        : kind.contains('Utility')
            ? _Thing.utility
            : kind.contains('Opening') ||
                    kind.contains('Entrance') ||
                    kind.contains('Door')
                ? _Thing.opening
                : kind.contains('Stair')
                    ? _Thing.stair
                    : kind.contains('Floor')
                        ? _Thing.floor
                        : kind.contains('Footprint') || kind.contains('Outline')
                            ? _Thing.size
                            : kind.contains('Wall') || kind.contains('Axis')
                                ? _Thing.wall
                                : kind.contains('Room') ||
                                        kind.contains('Cells') ||
                                        kind.contains('Space') ||
                                        kind.contains('Carve')
                                    ? _Thing.room
                                    : null;

/// 1 for a command that adds, -1 for one that takes away, 0 otherwise.
int _signOf(String kind) => kind.startsWith('Add') ||
        kind.startsWith('Copy') ||
        kind.startsWith('Furnish') ||
        kind.startsWith('Paint') ||
        kind.startsWith('Carve')
    ? 1
    : kind.startsWith('Delete') ||
            kind.startsWith('Remove') ||
            kind.startsWith('Erase')
        ? -1
        : 0;

/// [was] is the design before the step was undone (or [redo]ne), [now] the
/// design after it; [kind] the command of that step, when known. Null when
/// nothing the plan shows changed.
StepNote? stepNote(HouseDocument was, HouseDocument now,
    {String? kind, bool redo = false}) {
  final found = _found(was, now);
  if (found == null) return null;
  final named = kind == null ? null : _thingOf(kind);
  final thing = named ?? found.thing;
  // [grew]: what the step did, as an undo sees it (taken away: -1).
  final grew = named != null ? -_signOf(kind!) : found.grew;
  final n = _noun(thing);
  final String text;
  if (!redo) {
    text = grew < 0
        ? tr3('撤掉了刚加的$n', 'Жаңа қосылған $n алынды',
            'Убрано только что добавленное: $n', 'Took away the $n just added',
            ky: 'Жаңы кошулган $n алынды',
            uz: 'Yangi qoʻshilgan $n olib tashlandi')
        : grew > 0
            ? tr3('刚删的$n回来了', 'Өшірілген $n қайтарылды',
                'Вернулось удалённое: $n', 'The $n deleted is back',
                ky: 'Өчүрүлгөн $n кайтарылды', uz: 'Oʻchirilgan $n qaytdi')
            : tr3('$n改回去了', '$n бұрынғы күйіне қайтты',
                'Возвращено как было: $n', 'The $n is back as it was',
                ky: '$n мурунку абалына кайтты',
                uz: '$n avvalgi holiga qaytdi');
  } else {
    // A redo does the step again: what an undo took away comes back.
    text = grew > 0
        ? tr3('又删掉了$n', '$n қайта жойылды', 'Снова удалено: $n',
            'Deleted the $n again',
            ky: '$n кайра өчүрүлдү', uz: '$n yana oʻchirildi')
        : grew < 0
            ? tr3('又加上了$n', '$n қайта қосылды', 'Снова добавлено: $n',
                'Added the $n again',
                ky: '$n кайра кошулду', uz: '$n yana qoʻshildi')
            : tr3('又改了$n', '$n қайта өзгертілді', 'Снова изменено: $n',
                'Changed the $n again',
                ky: '$n кайра өзгөртүлдү', uz: '$n yana oʻzgartirildi');
  }
  return (
    text: text,
    floorId: found.floorId,
    area: thing == found.thing ? found.area : null
  );
}

/// The first thing that differs, as an undo from [was] to [now] sees it.
({_Thing thing, int grew, String? floorId, PlanRect? area})? _found(
    HouseDocument was, HouseDocument now) {
  ({_Thing thing, int grew, String? floorId, PlanRect? area}) note(
          _Thing t, int grew,
          {String? floorId, PlanRect? area}) =>
      (thing: t, grew: grew, floorId: floorId, area: area);

  if (now.floors.length != was.floors.length) {
    final grew = now.floors.length - was.floors.length;
    final changed = (grew > 0 ? now : was)
        .floors
        .where((f) => !(grew > 0 ? was : now).floors.any((g) => g.id == f.id))
        .firstOrNull;
    return note(_Thing.floor, grew,
        floorId: grew > 0 ? changed?.id : now.floors.last.id);
  }
  if (now.footprint != was.footprint) return note(_Thing.size, 0);

  final furniture =
      _diff(was.extras.furniture, now.extras.furniture, (f) => f.id);
  if (furniture != null) {
    final f = furniture.item;
    return note(_Thing.furniture, furniture.grew,
        floorId: f.floorId,
        area: PlanRect(f.x.toDouble(), f.y.toDouble(), f.right.toDouble(),
            f.top.toDouble()));
  }
  final utility =
      _diff(was.extras.utilities, now.extras.utilities, (u) => u.id);
  if (utility != null) {
    return note(_Thing.utility, utility.grew, floorId: utility.item.floorId);
  }
  for (var i = 0; i < now.floors.length; i++) {
    final a = was.floors[i];
    final b = now.floors[i];
    if (identical(a, b)) continue;
    final opening = _diff(a.openings, b.openings, (o) => o.id);
    if (opening != null) {
      final doc = opening.grew < 0 ? was : now;
      final at = documentOpenings(doc, floorId: b.id)
          .where((p) => p.opening.id == opening.item.id)
          .firstOrNull;
      return note(_Thing.opening, opening.grew,
          floorId: b.id,
          area: at == null
              ? null
              : at.axis.dir == AxisDir.H
                  ? PlanRect(at.start, at.axis.pos - 200.0, at.end,
                      at.axis.pos + 200.0)
                  : PlanRect(at.axis.pos - 200.0, at.start, at.axis.pos + 200.0,
                      at.end));
    }
    final room = _diff(a.rooms, b.rooms, (r) => r.id);
    if (room != null) {
      final doc = room.grew < 0 ? was : now;
      final clear =
          deriveFloorBase(doc, b.id).roomsById[room.item.id]?.clearRects ??
              const <PlanRect>[];
      return note(_Thing.room, room.grew, floorId: b.id, area: _box(clear));
    }
    final stair = _diff(a.stairs, b.stairs, (s) => s.id);
    if (stair != null) return note(_Thing.stair, stair.grew, floorId: b.id);
    final wall = _diff(a.wallOverrides, b.wallOverrides, (w) => w.id);
    return note(_Thing.wall, wall?.grew ?? 0, floorId: b.id);
  }
  return null;
}

/// The first thing that differs between [a] and [b]: one only in [b]
/// (grew 1), one only in [a] (grew -1), or one in both that changed.
({T item, int grew})? _diff<T>(List<T> a, List<T> b, String Function(T) id) {
  final before = {for (final x in a) id(x): x};
  final after = {for (final x in b) id(x): x};
  for (final x in b) {
    if (!before.containsKey(id(x))) return (item: x, grew: 1);
  }
  for (final x in a) {
    if (!after.containsKey(id(x))) return (item: x, grew: -1);
  }
  for (final x in b) {
    if (before[id(x)] != x) return (item: x, grew: 0);
  }
  return null;
}

PlanRect? _box(List<PlanRect> rects) {
  if (rects.isEmpty) return null;
  var box = rects.first;
  for (final a in rects.skip(1)) {
    box = PlanRect(math.min(box.left, a.left), math.min(box.bottom, a.bottom),
        math.max(box.right, a.right), math.max(box.top, a.top));
  }
  return box;
}

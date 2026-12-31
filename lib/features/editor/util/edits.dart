import 'package:yusal/features/editor/engine/core/document/site_records.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';
import 'package:yusal/features/editor/util/undo_note.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/features/editor/engine/core/analysis/house_analysis.dart';
import 'package:yusal/features/shared/motion/motion.dart';
import 'package:yusal/features/editor/editor_parts.dart';
import 'package:yusal/features/editor/page.dart';

/// Every change of the design from the editor: a command run, a step undone
/// or done again, and what is said of it.
extension EditorEdits on HouseEditorState {
  /// Every delete of one thing is done at once and offers it back.
  void saidDeleted(String what) => notify(
      tr3('已删除$what', '$what жойылды', 'Удалено: $what', 'Deleted: $what',
          ky: 'Өчүрүлдү: $what', uz: 'Oʻchirildi: $what'),
      undo: undo);

  /// Says what an undo or redo changed, and shows where on the plan.
  void sayStep(HouseDocument was, String fallback, {bool redo = false}) {
    final from = redo ? undone : steps;
    final to = redo ? steps : undone;
    final top = from.lastOrNull;
    final kind = top != null && identical(top.doc, was) ? top.kind : null;
    if (kind != null) {
      from.removeLast();
      to.add((doc: history.present, kind: kind));
    } else {
      from.clear();
    }
    final note = stepNote(was, history.present, kind: kind, redo: redo);
    notify(note?.text ?? fallback);
    if (note == null || tab != 'plan') return;
    final away = note.floorId != null && note.floorId != floor.id;
    if (note.area != null || away) {
      locate(note.floorId ?? floor.id, [if (note.area case final a?) a]);
    }
  }

  void undo() {
    if (!history.canUndo) return;
    Haptic.tap();
    final was = history.present;
    update(() {
      cancelDrag();
      editor.undo();
      changeNote = null;
      costWas = null;
      changeWas = null;
      changed();
      dropStaleWallState();
      if (tool == EditorTool.editWall) {
        tool = EditorTool.browse;
      }
    });
    sayStep(
        was,
        tr3('已撤销上一步', 'Соңғы әрекет болдырылмады',
            'Последнее действие отменено', 'Last action undone',
            ky: 'Акыркы аракет жокко чыгарылды',
            uz: 'Oxirgi amal bekor qilindi'));
  }

  void redo() {
    if (!history.canRedo) return;
    Haptic.tap();
    final was = history.present;
    update(() {
      cancelDrag();
      editor.redo();
      changeNote = null;
      costWas = null;
      changeWas = null;
      changed();
      dropStaleWallState();
      if (tool == EditorTool.editWall) {
        tool = EditorTool.browse;
      }
    });
    sayStep(
        was,
        tr3('已重做', 'Қайталанды', 'Действие повторено', 'Action redone',
            ky: 'Аракет кайра аткарылды', uz: 'Amal qayta bajarildi'),
        redo: true);
  }

  /// Sets a floor's height and says at once when a stair no longer fits
  /// it, rather than only on the checks page.
  void setFloorHeight(String floorId, int value) {
    Set<String> unfit() => {
          for (final f in derived.floors)
            for (final s in f.stairs)
              if (!s.fits) s.stairId
        };
    final before = unfit();
    if (action('SetFloorHeight', {'floorId': floorId, 'value': value})
        is! Applied) {
      return;
    }
    if (unfit().difference(before).isEmpty) return;
    notify(
        tr3(
            '这个层高楼梯放不下。把楼梯间加大，或者把层高改低。',
            'Бұл биіктікке баспалдақ сыймайды. Баспалдақ орнын үлкейтіңіз не биіктікті азайтыңыз.',
            'При такой высоте лестница не помещается. Увеличьте место под лестницу или уменьшите высоту.',
            "The stairs don't fit this height. Give them more room or lower the floor.",
            ky: 'Бул бийиктикке тепкич батпайт. Тепкичке орун көбөйтүңүз же бийиктикти азайтыңыз.',
            uz: 'Bu balandlikka zinapoya sigʻmaydi. Zinapoyaga joy koʻpaytiring yoki balandlikni pasaytiring.'),
        undo: undo);
  }

  /// Runs a design command and returns what came of it. A failure is
  /// shown to the user unless [quiet], for callers that report it
  /// themselves.
  CommandResult action(String kind, Map<String, dynamic> args,
      {bool quiet = false}) {
    final result = editor.run(kind, args);
    if (result is Applied) {
      final before = derived;
      final was = history.present;
      final notes = phone && (tab == 'plan' || tab == 'cost');
      final earlier = notes ? estimate : null;
      final cost = earlier?.total ?? 0;
      final priced = tab == 'cost' ? earlier : null;
      update(() {
        if (editor.commitState(result.newState)) {
          changed();
          if (notes) {
            noteChange(before, cost);
            keepQuoteWas(was, earlier!);
            costWas = changeNote == null ? null : priced;
            changeWas =
                changeNote == null || (estimate.total - cost).abs() < 1000
                    ? null
                    : earlier;
          }
          if (onlySiteRecords(was, history.present)) {
            // No step of undo: the last one is still the one on top.
            if (steps.lastOrNull case final top? when identical(top.doc, was)) {
              steps.last = (doc: history.present, kind: top.kind);
            }
          } else {
            steps.add((doc: history.present, kind: kind));
            if (steps.length > 200) steps.removeAt(0);
            undone.clear();
          }
        }
      });
      if (!quiet &&
          !warnBig(was) &&
          kind != 'MoveFurnitureIn' &&
          !warnPressed(was) &&
          kind.endsWith('DrawnWall')) {
        warnNoDoor(was, before);
      }
    } else if (!quiet) {
      final blocked =
          result is Rejected ? openingInTheWay(result.objectIds) : null;
      final message = blocked?.$1 ??
          (result is Rejected
              ? result.message
              : (result as NeedsResolution).conflict.message);
      if (blocked != null) flash([blocked.$2], brief: true);
      notify(message);
    }
    return result;
  }

  /// The first of [ids] that is a door or window on this house, said by
  /// the rooms it is between, and where it is: what stands in the way of
  /// an edit, so the one refused knows what to move.
  (String, PlanRect)? openingInTheWay(List<String> ids) {
    for (final id in ids) {
      for (var i = 0; i < history.present.floors.length; i++) {
        final g = derived.floors[i];
        final p = g.openings.where((p) => p.opening.id == id).firstOrNull;
        if (p == null) continue;
        final rooms = {
          for (final r in history.present.floors[i].rooms) r.id: r
        };
        final names = <String>{
          for (final e in g.base.edgesOnAxis(p.axis.id))
            if (e.start.pos < p.end && p.start < e.end.pos)
              for (final c in [e.negative, e.positive])
                if (rooms[g.base.owners[c]] case final room?)
                  displayRoomName(room)
        }.toList();
        final kind = openingName(p.opening);
        final where = switch (names.length) {
          0 => kind,
          1 => tr3('「${names[0]}」的$kind', '«${names[0]}» бөлмесінің $kind',
              '$kind в «${names[0]}»', 'the $kind of the ${names[0]}',
              ky: '«${names[0]}» бөлмөсүнүн $kind',
              uz: '“${names[0]}” xonasining $kind'),
          _ => tr3(
              '「${names[0]}」和「${names[1]}」之间的$kind',
              '«${names[0]}» мен «${names[1]}» арасындағы $kind',
              '$kind между «${names[0]}» и «${names[1]}»',
              'the $kind between the ${names[0]} and the ${names[1]}',
              ky: '«${names[0]}» менен «${names[1]}» ортосундагы $kind',
              uz: '“${names[0]}” va “${names[1]}” orasidagi $kind'),
        };
        final u = (p.start + p.end) / 2;
        final c = p.axis.pos.toDouble();
        final half = (p.end - p.start) / 2;
        final at = p.axis.dir == AxisDir.H
            ? PlanRect(u - half, c - 200, u + half, c + 200)
            : PlanRect(c - 200, u - half, c + 200, u + half);
        return (
          tr3(
              '会碰到$where，先挪开它或少改一点',
              '$where кедергі болады: оны жылжытыңыз не азырақ өзгертіңіз',
              'Мешает $where: передвиньте её или измените меньше',
              'It would hit $where; move that first or change less',
              ky: '$where тоскоол болот: аны жылдырыңыз же азыраак өзгөртүңүз',
              uz: '$where xalaqit beradi: uni suring yoki kamroq oʻzgartiring'),
          at
        );
      }
    }
    return null;
  }

  /// Clear distances along [host] from a new wall at [p] to the walls on
  /// either side of it: the figures the plan will show once it is built.
  (double, double) clearAlong(WallSegment host, double p) {
    final vertical = host.axis.dir == AxisDir.V;
    final c = host.axis.pos.toDouble();
    var lo = host.start.pos.toDouble();
    var hi = host.end.pos.toDouble();
    for (final w in wallsOf(base, const FoundationSpec())) {
      if (w.horizontal != vertical || w.role == WallRole.temporary) continue;
      final r = w.rect;
      final crosses = vertical
          ? r.left <= c + 1 && r.right >= c - 1
          : r.bottom <= c + 1 && r.top >= c - 1;
      if (!crosses) continue;
      final a = vertical ? r.bottom : r.left;
      final b = vertical ? r.top : r.right;
      if (b <= p && b > lo) lo = b;
      if (a >= p && a < hi) hi = a;
    }
    final half = history.present.defaults.innerWallThickness / 2;
    return (p - half - lo, hi - p - half);
  }
}

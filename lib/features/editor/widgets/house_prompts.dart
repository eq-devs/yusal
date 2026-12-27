import 'package:yusal/features/shared/ui/widgets.dart' show confirmDialog;
import 'package:yusal/features/editor/engine/core/number_input.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/core/geometry/furniture_rules.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/checks/check_engine.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/features/editor/widgets/editor_kit.dart';
import 'package:yusal/features/shared/motion/motion.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/editor/editor_parts.dart';

/// Warnings after a change and the small questions the editor asks.
extension HousePromptsPart on HouseEditorState {
  String houseSize(int w, int d) =>
      '${dec((w / 1000).toStringAsFixed(1))} × ${dec((d / 1000).toStringAsFixed(1))} $unitM';

  /// Sets the house's size from a dialog; a size far beyond a home's asks
  /// first.
  Future<void> resizeHouse(Map<String, dynamic> args) async {
    final fp = history.present.footprint;
    final w = (args['width'] as int?) ?? fp.width;
    final d = (args['depth'] as int?) ?? fp.depth;
    if (HouseEditorState.bigHouse(w, d) &&
        !HouseEditorState.bigHouse(fp.width, fp.depth)) {
      final yes = await confirmDialog(
          context,
          tr3('房子要这么大吗？', 'Үй осынша үлкен бола ма?',
              'Дом будет таким большим?', 'Make the house this big?',
              ky: 'Үй ушунчалык чоң болобу?',
              uz: 'Uy shunchalik katta boʻladimi?'),
          body: tr3(
              '${houseSize(w, d)}，比一般的住宅大很多。',
              '${houseSize(w, d)}, әдеттегі үйден әлдеқайда үлкен.',
              '${houseSize(w, d)} — намного больше обычного дома.',
              '${houseSize(w, d)} is far bigger than a usual home.',
              ky: '${houseSize(w, d)}, кадимки үйдөн алда канча чоң.',
              uz: '${houseSize(w, d)}, oddiy uydan ancha katta.'),
          ok: tr3('就这么大', 'Осылай қалсын', 'Да, такой', 'Yes, this big',
              ky: 'Ушундай болсун', uz: 'Shunday boʻlsin'));
      if (!yes || !mounted) return;
    }
    bigAsked = true;
    action('SetFootprintSize', args);
    bigAsked = false;
  }

  /// After a drag made the house far bigger than a home, without asking:
  /// says how big, and offers the size it was.
  bool warnBig(HouseDocument before) {
    final fp = history.present.footprint;
    if (bigAsked ||
        !HouseEditorState.bigHouse(fp.width, fp.depth) ||
        HouseEditorState.bigHouse(
            before.footprint.width, before.footprint.depth)) {
      return false;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      notify(
          tr3(
              '房子有 ${houseSize(fp.width, fp.depth)}，比一般的住宅大很多',
              'Үй ${houseSize(fp.width, fp.depth)}, әдеттегі үйден әлдеқайда үлкен',
              'Дом ${houseSize(fp.width, fp.depth)} — намного больше обычного',
              'The house is ${houseSize(fp.width, fp.depth)}, far bigger than a usual home',
              ky: 'Үй ${houseSize(fp.width, fp.depth)}, кадимки үйдөн алда канча чоң',
              uz: 'Uy ${houseSize(fp.width, fp.depth)}, oddiy uydan ancha katta'),
          undo: undo,
          duration: const Duration(seconds: 6));
    });
    return true;
  }

  /// After an edit that left furniture in a wall, under a stair or outside
  /// the house where it was not before: says how many, and offers to move
  /// them back into a room. Said after whatever the edit itself says.
  bool warnPressed(HouseDocument before) {
    final floorId = floor.id;
    if (!history.present.floors.any((f) => f.id == floorId) ||
        !before.floors.any((f) => f.id == floorId)) {
      return false;
    }
    final was = {for (final f in furniturePressed(before, floorId)) f.id};
    final now = [
      for (final f in furniturePressed(history.present, floorId))
        if (!was.contains(f.id)) f.id
    ];
    if (now.isEmpty) return false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final n = now.length;
      notify(
          tr3(
              '有 $n 件家具被压住了',
              '$n жиһаз қысылып қалды',
              'Мебель оказалась в стене или под лестницей: $n',
              '$n ${n == 1 ? 'piece' : 'pieces'} of furniture caught in the way',
              ky: '$n эмерек кысылып калды',
              uz: '$n ta mebel qisilib qoldi'),
          undo: () => action(
              'MoveFurnitureIn', {'floorId': floorId, 'furnitureIds': now}),
          undoLabel: tr3('挪进房间', 'Бөлмеге жылжыту', 'Передвинуть в комнату',
              'Move into the room',
              ky: 'Бөлмөгө жылдыруу', uz: 'Xonaga surish'),
          duration: const Duration(seconds: 6));
    });
    return true;
  }

  /// After a wall edit that shut a room off with no door into it: names the
  /// room (or says how many), right away, while the wall is still in mind.
  void warnNoDoor(HouseDocument before, DerivedHouse beforeDerived) {
    Set<String> shut(HouseDocument doc, DerivedHouse derived) => {
          for (final r in runChecks(doc, derived))
            if (r.ruleId == 'R04' && r.floorId == floor.id) ...r.objectIds
        };
    final was = shut(before, beforeDerived);
    final now = [
      for (final id in shut(history.present, derived))
        if (!was.contains(id)) id
    ];
    if (now.isEmpty) return;
    final rooms = {for (final r in floor.rooms) r.id: r};
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final room = now.length == 1 ? rooms[now.single] : null;
      final name = room == null ? null : displayRoomName(room);
      final n = now.length;
      notify(
          name != null
              ? tr3('「$name」没有门了', '«$name» есіксіз қалды',
                  '«$name» осталась без двери', '“$name” has no door now',
                  ky: '«$name» эшиксиз калды', uz: '“$name” eshiksiz qoldi')
              : tr3('有 $n 间房没有门了', '$n бөлме есіксіз қалды',
                  'Комнат без двери: $n', '$n rooms have no door now',
                  ky: '$n бөлмө эшиксиз калды',
                  uz: '$n ta xona eshiksiz qoldi'),
          duration: const Duration(seconds: 5));
    });
  }

  Future<String?> ask(String label, String value,
          {bool number = false, String? Function(double value)? check}) =>
      promptText(context,
          title: label,
          initial: value,
          number: number,
          check: check,
          cancel: tr3('取消', 'Болдырмау', 'Отмена', 'Cancel',
              ky: 'Жокко чыгаруу', uz: 'Bekor qilish'),
          ok: tr3('确定', 'Жарайды', 'ОК', 'OK', ky: 'OK', uz: 'OK'));

  /// A length typed in metres; with [range] in millimetres, a figure
  /// outside it is refused in the field with the range.
  Future<int?> length(String label, int value, {(int, int)? range}) async {
    final result = await ask(
        tr3('$label（米）', '$label (м)', '$label (м)', '$label (m)',
            ky: '$label (м)', uz: '$label (m)'),
        (value / 1000).toStringAsFixed(2),
        number: true,
        check: range == null
            ? null
            : (v) => v * 1000 < range.$1 - 0.5 || v * 1000 > range.$2 + 0.5
                ? between(m2dp(range.$1), m2dp(range.$2), unitM)
                : null);
    final parsed = parseNumber(result ?? '');
    if (parsed == null) return null;
    return (parsed * 1000).round();
  }

  /// A floor on top of the house, by a button that says so: empty with
  /// the outer walls, or a copy of the floor under it.
  Future<void> addFloorAbove() async {
    final choice = await showMotionSheet<String>(
        context: context,
        builder: (context) => SafeArea(
                child: ListView(shrinkWrap: true, children: [
              ListTile(
                  contentPadding: tilePad,
                  key: const Key('add-floor-empty'),
                  leading: const Icon(YIcons.room),
                  title: Text(tr3(
                      '空的一层', 'Бос қабат', 'Пустой этаж', 'Empty floor',
                      ky: 'Бош кабат', uz: 'Boʻsh qavat')),
                  subtitle: Text(tr3(
                      '只带外墙，楼下的墙会淡淡地显示出来，照着画',
                      'Тек сыртқы қабырғалар; астыңғы қабаттың қабырғалары бозғылт көрінеді',
                      'Только наружные стены; стены нижнего этажа видны бледно, по ним удобно чертить',
                      'Outer walls only; the floor below shows faintly so you can trace it',
                      ky: 'Сырткы дубалдар гана; астыңкы кабат көмүскө көрүнөт, аны карап чийсеңиз болот',
                      uz: 'Faqat tashqi devorlar; pastki qavat xira koʻrinadi, uni chizib olishingiz mumkin')),
                  onTap: () => Navigator.pop(context, 'AddFloor')),
              ListTile(
                  contentPadding: tilePad,
                  key: const Key('add-floor-copy'),
                  leading: const Icon(YIcons.copy),
                  title: Text(tr3('照楼下复制一层', 'Астыңғы қабатты көшіру',
                      'Скопировать нижний этаж', 'Copy the floor below',
                      ky: 'Астыңкы кабатты көчүрүү',
                      uz: 'Pastki qavatdan nusxa olish')),
                  subtitle: Text(tr3(
                      '房间、墙和门窗照搬，外门变成窗，家具不带',
                      'Бөлмелер, қабырғалар, есік-терезелер көшеді; сыртқы есіктер терезе болады, жиһаз көшпейді',
                      'Комнаты, стены, окна и двери те же; наружные двери станут окнами, мебель не копируется',
                      'Same rooms, walls, windows and doors; outside doors become windows, furniture stays below',
                      ky: 'Бөлмөлөр, дубалдар, терезе-эшиктер көчөт; сырткы эшиктер терезе болот, эмерек көчпөйт',
                      uz: 'Xonalar, devorlar, eshik-derazalar koʻchadi; tashqi eshiklar derazaga aylanadi, mebel koʻchmaydi')),
                  onTap: () => Navigator.pop(context, 'CopyFloor')),
            ])));
    if (choice == null || !mounted) return;
    final before = history.present;
    action(choice, {'floorId': before.floors.last.id});
    if (history.present == before || !mounted) return;
    update(() {
      cancelDrag();
      clearSelection();
      clearWallSelection();
      drawingOrigin = null;
      floorIndex = history.present.floors.length - 1;
      derive();
    });
    final added = tr3(
        '已加上「${displayFloorName(floor.name)}」',
        '«${displayFloorName(floor.name)}» қосылды',
        'Добавлен «${displayFloorName(floor.name)}»',
        'Added “${displayFloorName(floor.name)}”',
        ky: '«${displayFloorName(floor.name)}» кошулду',
        uz: '“${displayFloorName(floor.name)}” qoʻshildi');
    // A copy says how many outside doors came up as windows.
    final below =
        before.floors.last.openings.where((o) => o is! WindowOpening).length;
    final doors = choice == 'CopyFloor'
        ? below - floor.openings.where((o) => o is! WindowOpening).length
        : 0;
    notify(
        doors > 0
            ? '$added${tr3('，$doors 扇外门改成了窗', '; $doors сыртқы есік терезе болды', '; наружных дверей стало окнами: $doors', '; $doors outside ${doors == 1 ? 'door' : 'doors'} became ${doors == 1 ? 'a window' : 'windows'}', ky: '; $doors сырткы эшик терезе болду', uz: '; $doors ta tashqi eshik derazaga aylandi')}'
            : added,
        undo: undo);
  }

  /// Show the card of [opening]; it can also be dragged on the plan.
  void selectOpening(Opening opening) => update(() {
        clearSelection();
        clearWallSelection();
        selectedOpeningId = opening.id;
        panelCollapsed = phoneTools;
      });
}

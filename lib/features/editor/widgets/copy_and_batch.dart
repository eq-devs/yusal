import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import 'package:yusal/features/editor/editor_parts.dart';
import 'package:yusal/features/editor/engine/core/analysis/house_analysis.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/editor/widgets/editor_kit.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/shared/ui/widgets.dart' show confirmDialog;
import 'package:yusal/service/settings/settings.dart';

/// One room fitted out as another, and several doors or windows sized
/// together: each one step, whole or not at all.
extension CopyAndBatchPart on HouseEditorState {
  String get copyRoomLabel => tr3('照这间布置另一间', 'Басқа бөлмені осылай жабдықтау',
      'Обставить другую комнату так же', 'Fit out another room like this',
      ky: 'Башка бөлмөнү ушундай жабдуу', uz: 'Boshqa xonani shunday jihozlash');

  Future<void> copyRoomTo(Room room) async {
    final doc = history.present;
    String? mirror;
    final to = await showDialog<Room>(
        context: context,
        builder: (context) => StatefulBuilder(
            builder: (context, redraw) => SimpleDialog(
                    title: Text(copyRoomLabel),
                    children: [
                      Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 24),
                          child: Wrap(spacing: 8, children: [
                            for (final (key, name) in [
                              (
                                null,
                                tr3('照搬', 'Солай', 'Так же', 'As it is',
                                    ky: 'Ошондой', uz: 'Shunday')
                              ),
                              (
                                'horizontal',
                                tr3('左右对调', 'Солды оңға', 'Слева направо',
                                    'Left to right',
                                    ky: 'Солду оңго', uz: 'Chapdan oʻngga')
                              ),
                              (
                                'vertical',
                                tr3('上下对调', 'Үстін астына', 'Сверху вниз',
                                    'Top to bottom',
                                    ky: 'Үстүн астына', uz: 'Tepadan pastga')
                              ),
                            ])
                              ChoiceChip(
                                  key: ValueKey('copy-mirror-${key ?? 'none'}'),
                                  label: Text(name),
                                  selected: mirror == key,
                                  onSelected: (_) =>
                                      redraw(() => mirror = key)),
                          ])),
                      const SizedBox(height: 8),
                      for (final f in doc.floors)
                        for (final r in f.rooms)
                          if (r.id != room.id)
                            SimpleDialogOption(
                                key: ValueKey('copy-to-${r.id}'),
                                onPressed: () => Navigator.pop(context, r),
                                child: Padding(
                                    padding:
                                        const EdgeInsets.symmetric(vertical: 6),
                                    child: Text(
                                        [
                                          if (doc.floors.length > 1)
                                            displayFloorName(f.name),
                                          displayRoomName(r),
                                        ].join(' · '),
                                        style:
                                            const TextStyle(fontSize: 16)))),
                    ])));
    if (to == null || !mounted) return;
    final args = <String, dynamic>{
      'roomId': room.id,
      'toRoomId': to.id,
      if (mirror != null) 'mirror': mirror,
    };
    CommandResult probe(Map<String, dynamic> a) => executeCommand(
        presentState,
        DesignCommand('CopyRoom', a),
        CommandContext(newId: () => const Uuid().v4(), now: () => ''));
    final first = probe(args);
    if (first is Rejected && first.reason == 'OCCUPIED') {
      final name = displayRoomName(to);
      final yes = await confirmDialog(
          context,
          tr3('换掉「$name」里的东西？', '«$name» ішіндегіні ауыстыру керек пе?',
              'Заменить всё в комнате «$name»?', 'Replace what is in “$name”?',
              ky: '«$name» ичиндегини алмаштырасызбы?',
              uz: '“$name” ichidagini almashtirasizmi?'),
          ok: tr3('换掉', 'Ауыстыру', 'Заменить', 'Replace',
              ky: 'Алмаштыруу', uz: 'Almashtirish'));
      if (!yes || !mounted) return;
      args['replace'] = true;
    }
    // Windows go with the rest where that room has none and a place for
    // them; what was left out is said.
    final index = doc.floors.indexWhere((f) => f.rooms.any((r) => r.id == to.id));
    bool hasWindow(String id, int floor) => derived.floors[floor].openings.any(
        (p) =>
            p.opening is WindowOpening &&
            openingTouches(p, derived.floors[floor].base, id));
    final wanted = hasWindow(room.id, floorIndex) && !hasWindow(to.id, index);
    final all = {...args, 'windows': true};
    final withWindows = wanted && probe(all) is Applied;
    if (action('CopyRoom', withWindows ? all : args) is! Applied) return;
    if (identical(history.present, doc)) {
      notify(tr3('这间房里没有东西可以照搬', 'Бұл бөлмеде көшіретін ештеңе жоқ',
          'В этой комнате нечего копировать',
          'There is nothing in this room to copy',
          ky: 'Бул бөлмөдө көчүрө турган эч нерсе жок',
          uz: 'Bu xonada koʻchiradigan narsa yoʻq'));
      return;
    }
    update(() {
      clearSelection();
      floorIndex = index;
      derive();
      showFurniture = true;
      selectedRoomId = to.id;
    });
    if (wanted && !withWindows) {
      notify(tr3('那间房的外墙放不下同样的窗，窗没抄过去', 'Терезе сыймады, көшірілмеді',
          'Окно туда не помещается и не скопировано',
          'The window has no place there and was left out',
          ky: 'Терезе батпады, көчүрүлгөн жок',
          uz: 'Deraza sigʻmadi, koʻchirilmadi'));
    }
  }

  // ------------------------------------------------ several openings

  List<OpeningPlacement> get pickedPlacements => [
        for (final p in derived.floors[floorIndex].openings)
          if (pickedOpenings.contains(p.opening.id)) p
      ];

  /// Where the picked ones stand, for the plan to mark.
  List<PlanRect> get pickedOpeningAreas => [
        for (final p in pickedPlacements)
          p.axis.dir == AxisDir.H
              ? PlanRect(p.start, p.axis.pos - 150.0, p.end, p.axis.pos + 150.0)
              : PlanRect(p.axis.pos - 150.0, p.start, p.axis.pos + 150.0, p.end)
      ];

  Btn pickOpeningsButton(Opening o) => Btn(
      key: const Key('opening-pick-several'),
      label: tr3('多选', 'Бірнешеуін таңдау', 'Выбрать несколько', 'Pick several',
          ky: 'Бир нечесин тандоо', uz: 'Bir nechtasini tanlash'),
      icon: YIcons.check,
      onPressed: () => update(() {
            clearSelection();
            pickedOpenings.add(o.id);
          }));

  Widget pickedOpeningsCard() {
    final of = [for (final p in pickedPlacements) p.opening];
    final n = of.length;
    final kinds = {for (final o in of) o.kind};
    final mixed = tr3('不一样', 'әртүрлі', 'разные', 'mixed',
        ky: 'ар башка', uz: 'har xil');
    Kv size(String field, String title, int Function(Opening) read) {
      final values = {for (final o in of) read(o)};
      return Kv(
          values.length == 1 ? '${values.first}' : mixed,
          '$title mm', onTap: () async {
        final v = await askMm(title, values.first);
        if (v == null) return;
        action('ResizeOpenings', {
          'openingIds': [for (final o in of) o.id],
          field: v
        });
      });
    }

    return panel(
        title: titleText(tr3('已选 $n 扇门窗', '$n есік-терезе таңдалды',
            'Выбрано: $n', '$n picked',
            ky: '$n эшик-терезе тандалды', uz: '$n ta tanlandi')),
        actions: [
          Btn(
              key: const Key('picked-all'),
              label: tr3('全选同类', 'Түрдестерін таңдау', 'Все такие же',
                  'All of the kind',
                  ky: 'Түрлөштөрүн тандоо', uz: 'Shu turdagilar'),
              short: tr3('同类', 'Түрдес', 'Такие же', 'All alike',
                  ky: 'Түрлөш', uz: 'Shu tur'),
              icon: YIcons.grid,
              onPressed: () => update(() => pickedOpenings.addAll([
                    for (final o in floor.openings)
                      if (kinds.contains(o.kind)) o.id
                  ]))),
          Btn(
              key: const Key('picked-openings-done'),
              label: tr3('完成', 'Дайын', 'Готово', 'Done',
                  ky: 'Даяр', uz: 'Tayyor'),
              short: tr3('完成', 'Дайын', 'Готово', 'Done',
                  ky: 'Даяр', uz: 'Tayyor'),
              icon: YIcons.check,
              onPressed: () => update(clearSelection)),
        ],
        children: [
          KvGrid([
            size('width', tr3('宽', 'Ені', 'Ширина', 'Width', ky: 'Туурасы', uz: 'Eni'),
                (o) => o.width),
            size('height',
                tr3('高', 'Биіктігі', 'Высота', 'Height', ky: 'Бийиктиги', uz: 'Balandligi'),
                (o) => o.height),
            if (!kinds.contains(OpeningKind.door))
              size('sill', tr3('窗台高', 'Терезе алды', 'Подоконник', 'Sill', ky: 'Терезе алды', uz: 'Deraza tokchasi'),
                  (o) => o.sill),
          ]),
        ]);
  }
}

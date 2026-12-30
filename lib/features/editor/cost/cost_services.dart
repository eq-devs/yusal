import 'package:flutter/material.dart';
import 'package:yusal/features/editor/editor_parts.dart';
import 'package:yusal/features/editor/engine/core/analysis/services.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/service/settings/settings.dart';

/// How far each service is drawn: one not finished keeps the usual
/// allowance, one called done counts the drawing alone.
extension CostServicesPart on HouseEditorState {
  String serviceKindName(ServiceKind k) => switch (k) {
        ServiceKind.electric => tr3('电', 'Электр', 'Электрика', 'Electrical',
            ky: 'Электр', uz: 'Elektr'),
        ServiceKind.water =>
          tr3('给水', 'Су', 'Вода', 'Water', ky: 'Суу', uz: 'Suv'),
        ServiceKind.drain => tr3('排水', 'Кәріз', 'Канализация', 'Drains',
            ky: 'Канализация', uz: 'Kanalizatsiya'),
        ServiceKind.heating => tr3('供暖', 'Жылу', 'Отопление', 'Heating',
            ky: 'Жылуулук', uz: 'Isitish'),
      };

  String serviceStateName(ServiceState s) => switch (s) {
        ServiceState.open => tr3('没画完，先估着', 'Сызылып бітпеді, шамамен',
            'Не дорисовано, по оценке', 'Not drawn in full, estimated',
            ky: 'Чийилип бүтө элек, болжолдуу',
            uz: 'Chizib tugallanmagan, taxminiy'),
        ServiceState.done => tr3('画完了，按图算', 'Сызылды, сызба бойынша',
            'Дорисовано, по чертежу', 'Drawn in full, by the drawing',
            ky: 'Чийилди, чийме боюнча', uz: 'Chizildi, chizma boʻyicha'),
        ServiceState.none => tr3('不需要', 'Керек емес', 'Не нужно', 'Not needed',
            ky: 'Керек эмес', uz: 'Kerak emas'),
      };

  List<Widget> serviceRows() {
    final details = history.present.extras.cost.details;
    final changed = estimate.serviceChanged;
    return [
      pageHeading(tr3(
          '水电暖', 'Су, электр, жылу', 'Инженерные сети', 'Water, power and heat',
          ky: 'Суу, электр, жылуулук', uz: 'Suv, elektr, isitish')),
      ...pageRows([
        for (final k in ServiceKind.values)
          factRow(
              serviceKindName(k),
              changed.contains(k)
                  ? tr3(
                      '图改过了，再确认一次',
                      'Сызба өзгерді, қайта растаңыз',
                      'Чертёж изменился, подтвердите снова',
                      'The drawing changed; confirm again',
                      ky: 'Чийме өзгөрдү, кайра ырастаңыз',
                      uz: 'Chizma oʻzgardi, qayta tasdiqlang')
                  : serviceStateName(details.service(k)),
              key: ValueKey('service-${k.name}'),
              onTap: () => chooseService(k)),
        if (details.service(ServiceKind.heating) != ServiceState.none)
          factRow(
              _warmTitle,
              details.warmFloors.isEmpty
                  ? tr3('没有', 'жоқ', 'нет', 'none', ky: 'жок', uz: 'yoʻq')
                  : '${details.warmFloors.length}',
              key: const Key('service-warm'),
              onTap: chooseWarmFloors),
      ]),
    ];
  }

  String get _warmTitle => tr3('铺地暖的房间', 'Еденнен жылытылатын бөлмелер',
      'Комнаты с тёплым полом', 'Rooms with a warm floor',
      ky: 'Полу жылуу бөлмөлөр', uz: 'Poli isitiladigan xonalar');

  Future<void> chooseWarmFloors() async {
    final doc = history.present;
    final warm = {...doc.extras.cost.details.warmFloors};
    final yes = await showDialog<bool>(
        context: context,
        builder: (context) => StatefulBuilder(
            builder: (context, redraw) => AlertDialog(
                    title: Text(_warmTitle),
                    scrollable: true,
                    content: Column(mainAxisSize: MainAxisSize.min, children: [
                      for (final f in doc.floors)
                        for (final r in f.rooms)
                          CheckboxListTile(
                              key: ValueKey('warm-${r.id}'),
                              contentPadding: EdgeInsets.zero,
                              title: Text(displayRoomName(r)),
                              value: warm.contains(r.id),
                              onChanged: (v) => redraw(() =>
                                  v! ? warm.add(r.id) : warm.remove(r.id))),
                    ]),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(context, false),
                          child: Text(cancelText)),
                      FilledButton(
                          key: const Key('warm-ok'),
                          onPressed: () => Navigator.pop(context, true),
                          child: Text(okText)),
                    ])));
    if (yes == true)
      patchCost({
        'warmFloors': [...warm]
      });
  }

  Future<void> chooseService(ServiceKind k) async {
    final now = history.present.extras.cost.details.service(k);
    final v = await showDialog<ServiceState>(
        context: context,
        builder: (context) =>
            SimpleDialog(title: Text(serviceKindName(k)), children: [
              for (final s in ServiceState.values)
                SimpleDialogOption(
                    key: ValueKey('service-state-${s.name}'),
                    onPressed: () => Navigator.pop(context, s),
                    child: Text(serviceStateName(s),
                        style: TextStyle(
                            fontSize: 16,
                            fontWeight:
                                s == now ? FontWeight.w700 : FontWeight.w400))),
            ]));
    if (v == null) return;
    patchCost({
      'services': {
        k.name: ServiceSpec(v,
                mark: v == ServiceState.done
                    ? serviceMark(history.present, k)
                    : '')
            .toJson()
      }
    });
  }
}

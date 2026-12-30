import 'package:yusal/features/editor/engine/core/number_input.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/localization/messages.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/widgets/editor_kit.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/editor/editor_parts.dart';

/// Non-rectangular houses: cut a corner off the footprint (an L shape,
/// several cuts for T or U shapes), on every floor or just this one, and
/// put the rectangle back.
extension OutlineToolPart on HouseEditorState {
  bool get hasOutline =>
      history.present.floors.any((f) => f.outside.isNotEmpty);

  Future<void> cutCornerDialog() async {
    final doc = history.present;
    String m(int mm) => (mm / 1000).toStringAsFixed(2);
    var corner = 'tr';
    var allFloors = true;
    final width = TextEditingController(
        text: m((doc.footprint.width * 0.4 / 100).round() * 100));
    final depth = TextEditingController(
        text: m((doc.footprint.depth * 0.4 / 100).round() * 100));
    String? error;
    await showDialog<void>(
        context: context,
        builder: (context) => StatefulBuilder(builder: (context, setDialog) {
              final t = Tokens.of(context);
              Widget cornerChip(String key, String label, IconData icon) =>
                  ChoiceChip(
                      avatar: Icon(icon, size: 16),
                      label: Text(label),
                      selected: corner == key,
                      onSelected: (_) => setDialog(() => corner = key));
              return AlertDialog(
                  title: Text(tr3(
                      '切掉一个角（L 形房子）',
                      'Бұрышты кесу (L пішінді үй)',
                      'Вырезать угол (Г-образный дом)',
                      'Cut a corner (L-shaped house)',
                      ky: 'Бурчту кесүү (L түрүндөгү үй)',
                      uz: 'Burchakni kesish (L shaklidagi uy)')),
                  content: SizedBox(
                      width: 420,
                      child: SingleChildScrollView(
                          child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                            Text(
                                tr3(
                                    '切口处的门窗要先移走。',
                                    'Кесікке түсетін есік-терезені алдымен алып тастаңыз.',
                                    'Окна и двери, попадающие в вырез, сначала уберите.',
                                    'Remove windows and doors inside the cut first.',
                                    ky: 'Адегенде кесик ичиндеги терезе менен эшиктерди алып салыңыз.',
                                    uz: 'Avval kesim ichidagi deraza va eshiklarni olib tashlang.'),
                                style: TextStyle(fontSize: 12, color: t.muted)),
                            const SizedBox(height: 12),
                            Wrap(spacing: 8, runSpacing: 8, children: [
                              cornerChip(
                                  'tl',
                                  tr3('左上', 'Сол жоғары', 'Левый верхний',
                                      'Top left',
                                      ky: 'Сол жогору', uz: 'Chap yuqori'),
                                  YIcons.arrowNw),
                              cornerChip(
                                  'tr',
                                  tr3('右上', 'Оң жоғары', 'Правый верхний',
                                      'Top right',
                                      ky: 'Оң жогору', uz: 'Oʻng yuqori'),
                                  YIcons.arrowNe),
                              cornerChip(
                                  'bl',
                                  tr3('左下', 'Сол төмен', 'Левый нижний',
                                      'Bottom left',
                                      ky: 'Сол ылдый', uz: 'Chap past'),
                                  YIcons.arrowSw),
                              cornerChip(
                                  'br',
                                  tr3('右下', 'Оң төмен', 'Правый нижний',
                                      'Bottom right',
                                      ky: 'Оң ылдый', uz: 'Oʻng past'),
                                  YIcons.arrowSe),
                            ]),
                            const SizedBox(height: 8),
                            TextField(
                                textInputAction: TextInputAction.next,
                                controller: width,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                        decimal: true),
                                decoration: InputDecoration(
                                    labelText: tr3(
                                        '切掉的宽（米，左右）',
                                        'Кесік ені (м, солдан оңға)',
                                        'Ширина выреза (м, слева направо)',
                                        'Cut width (m, left to right)',
                                        ky: 'Кесиктин туурасы (м, солдон оңго)',
                                        uz: 'Kesim eni (m, chapdan oʻngga)'))),
                            TextField(
                                controller: depth,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                        decimal: true),
                                decoration: InputDecoration(
                                    labelText: tr3(
                                        '切掉的长（米，上下）',
                                        'Кесік ұзындығы (м, төменнен жоғары)',
                                        'Длина выреза (м, по вертикали)',
                                        'Cut length (m, vertical)',
                                        ky: 'Кесиктин узундугу (м, тикесинен)',
                                        uz: 'Kesim uzunligi (m, vertikal)'))),
                            if (doc.floors.length > 1)
                              CheckboxListTile(
                                  contentPadding: EdgeInsets.zero,
                                  value: allFloors,
                                  title: Text(tr3(
                                      '所有楼层都切掉 (取消则只切当前层，形成露台)',
                                      'Барлық қабатта (алып тастасаңыз тек осы қабатта — терраса)',
                                      'На всех этажах (если снять — только на этом этаже, получится терраса)',
                                      'On all floors (untick for this floor only, making a terrace)',
                                      ky:
                                          'Бардык кабаттарда (терраса жасоо үчүн белгини алып, ушул кабатта гана)',
                                      uz:
                                          'Barcha qavatlarda (faqat shu qavat uchun belgini olib tashlang, terrasa hosil boʻladi)')),
                                  onChanged: (v) =>
                                      setDialog(() => allFloors = v ?? true)),
                            if (error != null)
                              Padding(
                                  padding: const EdgeInsets.only(top: 8),
                                  child: Text(coreMessage(error!),
                                      style: TextStyle(color: t.crit))),
                          ]))),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: Text(cancelText)),
                    FilledButton(
                        onPressed: () {
                          final w = parseNumber(width.text);
                          final d = parseNumber(depth.text);
                          if (w == null ||
                              d == null ||
                              !w.isFinite ||
                              !d.isFinite) {
                            setDialog(() => error = enterANumber);
                            return;
                          }
                          final args = <String, dynamic>{
                            'corner': corner,
                            'width': (w * 1000).round(),
                            'depth': (d * 1000).round(),
                            if (!allFloors) 'floorIds': [floor.id],
                          };
                          final result = executeCommand(
                              presentState,
                              DesignCommand('CutOutline', args),
                              CommandContext(
                                  newId: () => const Uuid().v4(),
                                  now: () => 'unused'));
                          if (result is Rejected) {
                            setDialog(() => error = result.message);
                            return;
                          }
                          Navigator.pop(context);
                          if (action('CutOutline', args) is! Applied) {
                            return;
                          }
                          notify(
                              tr3('已切出缺角', 'Бұрыш кесілді', 'Угол вырезан',
                                  'Corner cut',
                                  ky: 'Бурч кесилди', uz: 'Burchak kesildi'),
                              undo: undo);
                        },
                        child: Text(tr3('切掉', 'Кесу', 'Отрезать', 'Cut',
                            ky: 'Кесүү', uz: 'Kesish'))),
                  ]);
            }));
  }

  void restoreOutlineAction() {
    if (action('RestoreOutline', {}) is! Applied) return;
    notify(
        tr3('已恢复矩形外形', 'Тіктөртбұрыш қалпына келді',
            'Прямоугольная форма восстановлена', 'Rectangle restored',
            ky: 'Тик бурчтук калыбына келди', uz: 'Toʻrtburchak tiklandi'),
        undo: undo);
  }
}

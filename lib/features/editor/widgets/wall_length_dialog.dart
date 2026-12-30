import 'package:yusal/features/editor/engine/core/number_input.dart';
import 'package:flutter/material.dart';
import 'package:yusal/service/settings/settings.dart';

typedef WallLengthChoice = ({int length, String direction});

class WallLengthDialog extends StatefulWidget {
  const WallLengthDialog({super.key});
  @override
  State<WallLengthDialog> createState() => _WallLengthDialogState();
}

class _WallLengthDialogState extends State<WallLengthDialog> {
  final controller = TextEditingController(text: '2.00');
  String direction = 'right';
  String? error;
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  void submit() {
    final meters = parseNumber(controller.text);
    if (meters == null || !meters.isFinite || meters < 0.3 || meters > 100) {
      setState(() => error = tr3(
          '请输入 0.30 到 100 米',
          '0,30–100 м аралығында енгізіңіз',
          'Введите значение от 0,30 до 100 м',
          'Enter a value from 0.30 to 100 m',
          ky: '0,30дан 100 мге чейинки маани киргизиңиз',
          uz: '0,30 dan 100 m gacha qiymat kiriting'));
      return;
    }
    Navigator.pop(
        context, (length: (meters * 1000).round(), direction: direction));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
          title: Text(tr3(
              '从起点输入墙长',
              'Бастаудан қабырға ұзындығы',
              'Длина стены от начальной точки',
              'Wall length from the start point',
              ky: 'Башталыш чекитинен дубалдын узундугу',
              uz: 'Boshlanish nuqtasidan devor uzunligi')),
          scrollable: true,
          content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                    controller: controller,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                        labelText: tr3('墙长（米）', 'Қабырға ұзындығы (м)',
                            'Длина стены (м)', 'Wall length (m)',
                            ky: 'Дубалдын узундугу (м)',
                            uz: 'Devor uzunligi (m)'),
                        errorText: error),
                    onSubmitted: (_) => submit()),
                const SizedBox(height: 16),
                Text(tr3('方向', 'Бағыты', 'Направление', 'Direction',
                    ky: 'Багыты', uz: 'Yoʻnalishi')),
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 4, children: [
                  for (final item in {
                    'right': tr3('向右', 'Оңға', 'Вправо', 'Right',
                        ky: 'Оңго', uz: 'Oʻngga'),
                    'up': tr3('向上', 'Жоғары', 'Вверх', 'Up',
                        ky: 'Өйдө', uz: 'Yuqoriga'),
                    'left': tr3('向左', 'Солға', 'Влево', 'Left',
                        ky: 'Солго', uz: 'Chapga'),
                    'down': tr3('向下', 'Төмен', 'Вниз', 'Down',
                        ky: 'Ылдый', uz: 'Pastga')
                  }.entries)
                    ChoiceChip(
                        label: Text(item.value),
                        selected: direction == item.key,
                        onSelected: (_) => setState(() => direction = item.key))
                ])
              ]),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(cancelText)),
            FilledButton(
                onPressed: submit,
                child: Text(tr3(
                    '增加墙', 'Қабырға қосу', 'Добавить стену', 'Add a wall',
                    ky: 'Дубал кошуу', uz: 'Devor qoʻshish')))
          ]);
}

/// Wall thickness with the brick sizes self-builders already use
/// (12 墙 / 18 墙 / 24 墙 / 37 墙, i.e. 120–370 mm) one tap away, plus a
/// free value.
class WallThicknessDialog extends StatefulWidget {
  const WallThicknessDialog({super.key, required this.initial});
  final int initial;
  @override
  State<WallThicknessDialog> createState() => _WallThicknessDialogState();
}

class _WallThicknessDialogState extends State<WallThicknessDialog> {
  late final controller =
      TextEditingController(text: (widget.initial / 1000).toStringAsFixed(2));
  String? error;
  static const presets = {120: '12 墙', 180: '18 墙', 240: '24 墙', 370: '37 墙'};
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  void submit() {
    final meters = parseNumber(controller.text);
    // The engine's limits (DocumentLimits.wall): 60 to 800 mm.
    if (meters == null || !meters.isFinite || meters < 0.06 || meters > 0.8) {
      setState(() => error = tr3(
          '请输入 0.06 到 0.80 米',
          '0,06–0,80 м аралығында енгізіңіз',
          'Введите значение от 0,06 до 0,80 м',
          'Enter a value from 0.06 to 0.80 m',
          ky: '0,06дан 0,80 мге чейинки маани киргизиңиз',
          uz: '0,06 dan 0,80 m gacha qiymat kiriting'));
      return;
    }
    Navigator.pop(context, (meters * 1000).round());
  }

  @override
  Widget build(BuildContext context) {
    final current = ((parseNumber(controller.text) ?? 0) * 1000).round();
    return AlertDialog(
        title: Text(tr3(
            '墙厚', 'Қабырға қалыңдығы', 'Толщина стены', 'Wall thickness',
            ky: 'Дубалдын калыңдыгы', uz: 'Devor qalinligi')),
        scrollable: true,
        content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(spacing: 8, runSpacing: 4, children: [
                for (final entry in presets.entries)
                  ChoiceChip(
                      label: Text(isWestern
                          ? '${entry.key} $unitMm'
                          : '${entry.value} · ${(entry.key / 1000).toStringAsFixed(2)} 米'),
                      selected: current == entry.key,
                      onSelected: (_) => setState(() => controller.text =
                          (entry.key / 1000).toStringAsFixed(2)))
              ]),
              const SizedBox(height: 12),
              TextField(
                  controller: controller,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                      labelText: tr3('墙厚（米）', 'Қабырға қалыңдығы (м)',
                          'Толщина стены (м)', 'Wall thickness (m)',
                          ky: 'Дубалдын калыңдыгы (м)',
                          uz: 'Devor qalinligi (m)'),
                      errorText: error),
                  onChanged: (_) => setState(() => error = null),
                  onSubmitted: (_) => submit()),
            ]),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context), child: Text(cancelText)),
          FilledButton(onPressed: submit, child: Text(okText))
        ]);
  }
}

typedef WallResizeChoice = ({int length, bool keepEnd});

/// A new length for a drawn wall, and which of its ends stays where it
/// is while the other one moves.
class WallResizeDialog extends StatefulWidget {
  const WallResizeDialog(
      {super.key,
      required this.initial,
      required this.vertical,
      required this.keepEnd});
  final int initial;
  final bool vertical;
  final bool keepEnd;
  @override
  State<WallResizeDialog> createState() => _WallResizeDialogState();
}

class _WallResizeDialogState extends State<WallResizeDialog> {
  late final controller =
      TextEditingController(text: (widget.initial / 1000).toStringAsFixed(2));
  late bool keepEnd = widget.keepEnd;
  String? error;
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  void submit() {
    final meters = parseNumber(controller.text);
    if (meters == null || meters < 0.3 || meters > 100) {
      setState(() => error = tr3(
          '请输入 0.30 到 100 米',
          '0,30–100 м аралығында енгізіңіз',
          'Введите значение от 0,30 до 100 м',
          'Enter a value from 0.30 to 100 m',
          ky: '0,30дан 100 мге чейинки маани киргизиңиз',
          uz: '0,30 dan 100 m gacha qiymat kiriting'));
      return;
    }
    Navigator.pop(context, (length: (meters * 1000).round(), keepEnd: keepEnd));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
          title: Text(tr3(
              '墙长', 'Қабырға ұзындығы', 'Длина стены', 'Wall length',
              ky: 'Дубалдын узундугу', uz: 'Devor uzunligi')),
          scrollable: true,
          content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                    controller: controller,
                    autofocus: true,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                        labelText: tr3('墙长（米）', 'Қабырға ұзындығы (м)',
                            'Длина стены (м)', 'Wall length (m)',
                            ky: 'Дубалдын узундугу (м)',
                            uz: 'Devor uzunligi (m)'),
                        helperText: tr3(
                            '可以写 3,6+2,4',
                            '3,6+2,4 деп жазуға болады',
                            'Можно написать 3,6+2,4',
                            'You can type 3.6+2.4',
                            ky: '3.6+2.4 деп жазсаңыз болот',
                            uz: '3.6+2.4 deb yozishingiz mumkin'),
                        errorText: error),
                    onChanged: (_) => setState(() => error = null),
                    onSubmitted: (_) => submit()),
                const SizedBox(height: 16),
                Text(tr3('哪一头不动', 'Қай ұшы орнында қалады',
                    'Какой конец остаётся на месте', 'Which end stays in place',
                    ky: 'Кайсы учу ордунда калат',
                    uz: 'Qaysi uchi joyida qoladi')),
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 4, children: [
                  for (final (end, label) in [
                    (
                      false,
                      widget.vertical
                          ? tr3('下端不动', 'Төменгі ұшы', 'Нижний', 'Bottom',
                              ky: 'Ылдыйкы', uz: 'Pastki')
                          : tr3('左端不动', 'Сол ұшы', 'Левый', 'Left',
                              ky: 'Сол', uz: 'Chap')
                    ),
                    (
                      true,
                      widget.vertical
                          ? tr3('上端不动', 'Жоғарғы ұшы', 'Верхний', 'Top',
                              ky: 'Үстүнкү', uz: 'Yuqori')
                          : tr3('右端不动', 'Оң ұшы', 'Правый', 'Right',
                              ky: 'Оң', uz: 'Oʻng')
                    )
                  ])
                    ChoiceChip(
                        label: Text(label),
                        selected: keepEnd == end,
                        onSelected: (_) => setState(() => keepEnd = end))
                ])
              ]),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(cancelText)),
            FilledButton(onPressed: submit, child: Text(okText))
          ]);
}

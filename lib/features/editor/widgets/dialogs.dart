import 'package:yusal/features/shared/ui/widgets.dart' show confirmAlert;
import 'package:yusal/features/editor/engine/core/number_input.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import 'package:share_plus/share_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/core/commands/delete_axis.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/render2d/floor_plan_painter.dart';
import 'package:yusal/features/editor/widgets/wall_length_dialog.dart';
import 'package:yusal/features/editor/widgets/drawings_page.dart';
import 'package:yusal/features/editor/util/drawing_export.dart';
import 'package:yusal/localization/messages.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/widgets/editor_kit.dart';
import 'package:yusal/features/editor/engine/core/analysis/house_analysis.dart';
import 'package:yusal/features/editor/engine/render2d/furniture_names.dart';
import 'package:yusal/features/editor/engine/core/analysis/build_schedule.dart';
import 'package:yusal/features/shared/motion/motion.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/shared/ui/scope.dart' show pushPage;
import 'package:yusal/service/firebase_setup.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/editor/editor_parts.dart';

/// Option sheets and dialogs of the design tool: settings, grid, footprint, floors, room by size, wall settings, dimensions, export.
extension EditorDialogsPart on HouseEditorState {
  Future<void> settings() async {
    final choice = await showMotionSheet<String>(
        context: context,
        builder: (context) => SafeArea(
                child: ListView(shrinkWrap: true, children: [
              for (final e in {
                'width': tr3('房屋宽度', 'Үйдің ені', 'Ширина дома', 'House width',
                    ky: 'Үйдүн туурасы', uz: 'Uy eni'),
                'depth': tr3(
                    '房屋进深', 'Үйдің тереңдігі', 'Глубина дома', 'House depth',
                    ky: 'Үйдүн тереңдиги', uz: 'Uy chuqurligi'),
                'north': tr3('正北方向', 'Солтүстік бағыты', 'Направление на север',
                    'North direction',
                    ky: 'Түндүк багыты', uz: 'Shimol yoʻnalishi'),
                'flat': tr3('平屋顶', 'Тегіс шатыр', 'Плоская крыша', 'Flat roof',
                    ky: 'Жалпак чатыр', uz: 'Tekis tom'),
                'gable': tr3('双坡屋顶', 'Қос беткейлі шатыр', 'Двускатная крыша',
                    'Gable roof',
                    ky: 'Эки капталдуу чатыр', uz: 'Ikki nishabli tom'),
                'hip': tr3('四坡屋顶', 'Төрт беткейлі шатыр', 'Вальмовая крыша',
                    'Hip roof',
                    ky: 'Төрт капталдуу чатыр', uz: 'Toʻrt nishabli tom'),
                'cut': tr3(
                    '切掉一个角（L 形）',
                    'Бұрышты кесу (L пішін)',
                    'Вырезать угол (Г-образная форма)',
                    'Cut a corner (L shape)',
                    ky: 'Бурчту кесүү (L түрү)',
                    uz: 'Burchakni kesish (L shakli)'),
                if (hasOutline)
                  'restore': tr3('恢复矩形外形', 'Тіктөртбұрышқа қайтару',
                      'Вернуть прямоугольник', 'Back to a rectangle',
                      ky: 'Тик бурчтукка кайтуу', uz: 'Toʻrtburchakka qaytish'),
                'grid': tr3(
                    '编辑网格', 'Торды өзгерту', 'Изменить сетку', 'Edit the grid',
                    ky: 'Торду түзөтүү', uz: 'Toʻrni tahrirlash'),
                'defaults': tr3('默认尺寸', 'Әдепкі өлшемдер',
                    'Размеры по умолчанию', 'Default dimensions',
                    ky: 'Демейки өлчөмдөр', uz: 'Standart oʻlchamlar')
              }.entries)
                ListTile(
                    contentPadding: tilePad,
                    title: Text(e.value),
                    onTap: () => Navigator.pop(context, e.key))
            ])));
    if (choice == 'width' || choice == 'depth') {
      final value = await length(
          choice == 'width'
              ? tr3('房屋宽度', 'Үйдің ені', 'Ширина дома', 'House width',
                  ky: 'Үйдүн туурасы', uz: 'Uy eni')
              : tr3('房屋进深', 'Үйдің тереңдігі', 'Глубина дома', 'House depth',
                  ky: 'Үйдүн тереңдиги', uz: 'Uy chuqurligi'),
          choice == 'width'
              ? history.present.footprint.width
              : history.present.footprint.depth);
      if (value != null) await resizeHouse({choice!: value});
    }
    if (choice == 'flat') {
      final height = await length(
          tr3('女儿墙高度', 'Парапет биіктігі', 'Высота парапета', 'Parapet height',
              ky: 'Парапеттин бийиктиги', uz: 'Parapet balandligi'),
          history.present.roof.parapetHeight ?? 900);
      if (height != null) {
        action('SetRoof', {
          'roof': {'type': 'flat', 'parapetHeight': height}
        });
      }
    }
    if (choice == 'hip') {
      final pitchText = await ask(
          tr3('屋顶坡度（5–60°）', 'Шатыр еңісі (5–60°)', 'Уклон крыши (5–60°)',
              'Roof slope (5–60°)',
              ky: 'Чатырдын жантаюусу (5–60°)', uz: 'Tom nishabi (5–60°)'),
          '${history.present.roof.pitchDeg ?? 25}',
          number: true);
      final pitch = parseNumber(pitchText ?? '')?.round();
      if (pitch == null) return;
      final overhang = await length(
          tr3('屋檐伸出', 'Карниз шығыңқылығы', 'Карнизный свес', 'Eaves overhang',
              ky: 'Карниздин чыгышы', uz: 'Karniz chiqishi'),
          history.present.roof.overhang ?? 500);
      if (overhang == null) return;
      action('SetRoof', {
        'roof': {'type': 'hip', 'pitchDeg': pitch, 'overhang': overhang}
      });
    }
    if (choice == 'gable') {
      final pitchText = await ask(
          tr3('屋顶坡度（5–60°）', 'Шатыр еңісі (5–60°)', 'Уклон крыши (5–60°)',
              'Roof slope (5–60°)',
              ky: 'Чатырдын жантаюусу (5–60°)', uz: 'Tom nishabi (5–60°)'),
          '${history.present.roof.pitchDeg ?? 30}',
          number: true);
      if (pitchText == null) return;
      final pitch = parseNumber(pitchText)?.round();
      if (pitch == null) return;
      final overhang = await length(
          tr3('屋檐伸出', 'Карниз шығыңқылығы', 'Карнизный свес', 'Eaves overhang',
              ky: 'Карниздин чыгышы', uz: 'Karniz chiqishi'),
          history.present.roof.overhang ?? 500);
      if (overhang == null) return;
      if (!mounted) return;
      final direction = await showMotionSheet<String>(
          context: context,
          builder: (context) => SafeArea(
                  child: ListView(shrinkWrap: true, children: [
                ListTile(
                    contentPadding: tilePad,
                    title: Text(tr3('屋脊沿进深方向', 'Жота тереңдік бойымен',
                        'Конёк вдоль глубины', 'Ridge along the depth',
                        ky: 'Кырча тереңдик боюнча',
                        uz: 'Tizma chuqurlik boʻylab')),
                    onTap: () => Navigator.pop(context, 'V')),
                ListTile(
                    contentPadding: tilePad,
                    title: Text(tr3('屋脊沿宽度方向', 'Жота ені бойымен',
                        'Конёк вдоль ширины', 'Ridge along the width',
                        ky: 'Кырча туурасы боюнча', uz: 'Tizma en boʻylab')),
                    onTap: () => Navigator.pop(context, 'H')),
              ])));
      if (direction != null) {
        action('SetRoof', {
          'roof': {
            'type': 'gable',
            'ridgeDir': direction,
            'pitchDeg': pitch,
            'overhang': overhang
          }
        });
      }
    }
    if (choice == 'defaults') {
      final raw =
          jsonDecode(encodeHouse(history.present)) as Map<String, dynamic>;
      final defaults = raw['defaults'] as Map<String, dynamic>;
      final labels = {
        'outerWallThickness': tr3('外墙厚度', 'Сыртқы қабырға қалыңдығы',
            'Толщина наружной стены', 'Outer wall thickness',
            ky: 'Сырткы дубалдын калыңдыгы', uz: 'Tashqi devor qalinligi'),
        'innerWallThickness': tr3('内墙厚度', 'Ішкі қабырға қалыңдығы',
            'Толщина перегородки', 'Partition thickness',
            ky: 'Тосмонун калыңдыгы', uz: 'Toʻsiq qalinligi'),
        'slabThickness': tr3(
            '楼板厚度', 'Плита қалыңдығы', 'Толщина плиты', 'Slab thickness',
            ky: 'Жабуунун калыңдыгы', uz: 'Yopma qalinligi'),
        'stairRiserMax': tr3('楼梯最大步高', 'Баспалдақтың ең үлкен биіктігі',
            'Максимальная высота ступени', 'Maximum step height',
            ky: 'Тепкичтин максималдуу бийиктиги',
            uz: 'Zinaning maksimal balandligi'),
        'stairTread': tr3('楼梯踏步进深', 'Баспалдақ табанының тереңдігі',
            'Глубина проступи лестницы', 'Stair tread depth',
            ky: 'Тепкич басамагынын тереңдиги',
            uz: 'Zina pogʻonasi chuqurligi'),
        'stairWidthMin': tr3('楼梯最小宽度', 'Баспалдақтың ең аз ені',
            'Минимальная ширина лестницы', 'Minimum stair width',
            ky: 'Тепкичтин минималдуу туурасы', uz: 'Zinapoyaning minimal eni'),
        'floorHeight': tr3('默认层高', 'Әдепкі қабат биіктігі',
            'Высота этажа по умолчанию', 'Default floor height',
            ky: 'Кабаттын демейки бийиктиги',
            uz: 'Qavatning standart balandligi'),
        'doorWidth': tr3('默认门宽', 'Әдепкі есік ені', 'Ширина двери по умолчанию',
            'Default door width',
            ky: 'Эшиктин демейки туурасы', uz: 'Eshikning standart eni'),
        'doorHeight': tr3('默认门高', 'Әдепкі есік биіктігі',
            'Высота двери по умолчанию', 'Default door height',
            ky: 'Эшиктин демейки бийиктиги',
            uz: 'Eshikning standart balandligi'),
        'windowWidth': tr3('默认窗宽', 'Әдепкі терезе ені',
            'Ширина окна по умолчанию', 'Default window width',
            ky: 'Терезенин демейки туурасы', uz: 'Derazaning standart eni'),
        'windowHeight': tr3('默认窗高', 'Әдепкі терезе биіктігі',
            'Высота окна по умолчанию', 'Default window height',
            ky: 'Терезенин демейки бийиктиги',
            uz: 'Derazaning standart balandligi'),
        'windowSill': tr3('默认窗台高度', 'Әдепкі терезе алды биіктігі',
            'Высота подоконника по умолчанию', 'Default sill height',
            ky: 'Терезе алдынын демейки бийиктиги',
            uz: 'Deraza tokchasining standart balandligi')
      };
      if (!mounted) return;
      final field = await showMotionSheet<String>(
          context: context,
          builder: (context) => SafeArea(
                  child: ListView(shrinkWrap: true, children: [
                for (final entry in labels.entries)
                  ListTile(
                      contentPadding: tilePad,
                      title: Text(entry.value),
                      subtitle: Text(
                          '${dec(((defaults[entry.key] as int) / 1000).toString())} $unitM'),
                      onTap: () => Navigator.pop(context, entry.key)),
              ])));
      if (field != null) {
        final value = await length(labels[field]!, defaults[field] as int);
        if (value != null) {
          action('SetDefault', {'field': field, 'value': value});
        }
      }
    }
    if (choice == 'north') {
      if (!mounted) return;
      final value = await showMotionSheet<int>(
          context: context,
          builder: (context) => SafeArea(
                  child: ListView(shrinkWrap: true, children: [
                for (final angle in [0, 90, 180, 270])
                  ListTile(
                      contentPadding: tilePad,
                      title: Text(tr3(
                          '正北指向 $angle°',
                          'Солтүстік $angle° бағытта',
                          'Направление на север: $angle°',
                          'North direction: $angle°',
                          ky: 'Түндүк багыты: $angle°',
                          uz: 'Shimol yoʻnalishi: $angle°')),
                      onTap: () => Navigator.pop(context, angle))
              ])));
      if (value != null) action('SetNorthAngle', {'value': value});
    }
    if (choice == 'grid') grid();
    if (choice == 'cut') cutCornerDialog();
    if (choice == 'restore') restoreOutlineAction();
  }

  Future<void> grid() async {
    final selected = await showMotionSheet<Object>(
        context: context,
        builder: (context) => SafeArea(
            child: SizedBox(
                height: 360,
                child: ListView(children: [
                  ListTile(
                      contentPadding: tilePad,
                      title: Text(tr3(
                          '新增竖向分隔线',
                          'Тік бөлу сызығын қосу',
                          'Добавить вертикальную разделительную линию',
                          'Add a vertical dividing line',
                          ky: 'Тик бөлүүчү сызык кошуу',
                          uz: 'Vertikal boʻluvchi chiziq qoʻshish')),
                      onTap: () => Navigator.pop(context, AxisDir.V)),
                  ListTile(
                      contentPadding: tilePad,
                      title: Text(tr3(
                          '新增横向分隔线',
                          'Көлденең бөлу сызығын қосу',
                          'Добавить горизонтальную разделительную линию',
                          'Add a horizontal dividing line',
                          ky: 'Туурасынан бөлүүчү сызык кошуу',
                          uz: 'Gorizontal boʻluvchi chiziq qoʻshish')),
                      onTap: () => Navigator.pop(context, AxisDir.H)),
                  for (final axis
                      in base.axes.all.where((a) => a.kind != 'boundary'))
                    ListTile(
                        contentPadding: tilePad,
                        title: Text(tr3(
                            '${axis.dir == AxisDir.V ? '竖' : '横'}线 · ${(axis.pos / 1000).toStringAsFixed(2)} 米',
                            '${axis.dir == AxisDir.V ? 'Тік' : 'Көлденең'} сызық · ${m2dp(axis.pos)} м',
                            '${axis.dir == AxisDir.V ? 'Вертикальная' : 'Горизонтальная'} линия · ${m2dp(axis.pos)} м',
                            '${axis.dir == AxisDir.V ? 'Vertical' : 'Horizontal'} line · ${m2dp(axis.pos)} m',
                            ky: '${axis.dir == AxisDir.V ? 'Тик' : 'Туурасынан'} сызык · ${m2dp(axis.pos)} м',
                            uz: '${axis.dir == AxisDir.V ? 'Vertikal' : 'Gorizontal'} chiziq · ${m2dp(axis.pos)} m')),
                        onTap: () => Navigator.pop(context, axis))
                ]))));
    if (selected is AxisDir) {
      final value = await length(
          tr3('新分隔线位置', 'Жаңа сызықтың орны', 'Положение новой линии',
              'New line position',
              ky: 'Сызыктын жаңы орду', uz: 'Chiziqning yangi joyi'),
          selected == AxisDir.V
              ? history.present.footprint.width ~/ 2
              : history.present.footprint.depth ~/ 2);
      if (value != null) {
        if (!mounted) return;
        final scope = await showMotionSheet<String>(
            context: context,
            builder: (context) => SafeArea(
                    child: ListView(shrinkWrap: true, children: [
                  ListTile(
                      contentPadding: tilePad,
                      title: Text(tr3(
                          '所有楼层', 'Барлық қабат', 'Все этажи', 'All floors',
                          ky: 'Бардык кабаттар', uz: 'Barcha qavatlar')),
                      onTap: () => Navigator.pop(context, 'global')),
                  ListTile(
                      contentPadding: tilePad,
                      title: Text(tr3('仅本层', 'Тек осы қабат',
                          'Только этот этаж', 'This floor only',
                          ky: 'Ушул кабат гана', uz: 'Faqat shu qavat')),
                      onTap: () => Navigator.pop(context, 'floor')),
                ])));
        if (scope != null) {
          action('AddAxis', {
            'dir': selected,
            'pos': value,
            if (scope == 'floor') 'floorId': floor.id
          });
        }
      }
    }
    if (selected is ResolvedAxis) {
      if (!mounted) return;
      final operation = await showMotionSheet<String>(
        context: context,
        builder: (context) => SafeArea(
            child: ListView(shrinkWrap: true, children: [
          ListTile(
              contentPadding: tilePad,
              title: Text(tr3('修改位置', 'Орнын өзгерту', 'Изменить положение',
                  'Change the position',
                  ky: 'Ордун өзгөртүү', uz: 'Joyini oʻzgartirish')),
              onTap: () => Navigator.pop(context, 'move')),
          if (selected.kind == 'floor')
            ListTile(
                contentPadding: tilePad,
                title: Text(tr3('同步到所有楼层', 'Барлық қабатқа тарату',
                    'Применить ко всем этажам', 'Apply to all floors',
                    ky: 'Бардык кабаттарга колдонуу',
                    uz: 'Barcha qavatlarga qoʻllash')),
                onTap: () => Navigator.pop(context, 'promote')),
          ListTile(
              contentPadding: tilePad,
              title: Text(tr3(
                  '删除分隔线', 'Сызықты жою', 'Удалить линию', 'Delete the line',
                  ky: 'Сызыкты өчүрүү', uz: 'Chiziqni oʻchirish')),
              onTap: () => Navigator.pop(context, 'delete')),
        ])),
      );
      if (operation == 'move') {
        final value = await length(
            tr3('分隔线位置', 'Сызықтың орны', 'Положение линии', 'Line position',
                ky: 'Сызыктын орду', uz: 'Chiziq joyi'),
            selected.pos);
        if (value != null) {
          action('MoveAxis', {'axisId': selected.id, 'pos': value});
        }
      }
      if (operation == 'promote') {
        action('PromoteFloorAxis', {'axisId': selected.id});
      }
      if (operation == 'delete') {
        var result =
            deleteAxis(history.present, selected.id, () => const Uuid().v4());
        if (result.needsResolution && mounted) {
          final resolution = await showDialog<String>(
              context: context,
              builder: (context) => AlertDialog(
                    title: Text(tr3('删除分隔线', 'Сызықты жою', 'Удалить линию',
                        'Delete the line',
                        ky: 'Сызыкты өчүрүү', uz: 'Chiziqni oʻchirish')),
                    content: Text(
                        '${coreMessage(result.message ?? '')}\n${result.hasHosted ? tr3('这条线上的门窗和墙设置将删除。\n', 'Осы сызықтағы есік-терезе мен қабырға баптаулары жойылады.\n', 'Окна, двери и настройки стен на этой линии будут удалены.\n', 'Windows, doors and wall settings on this line will be deleted.\n', ky: 'Бул сызыктагы терезелер, эшиктер жана дубал жөндөөлөрү өчүрүлөт.\n', uz: 'Bu chiziqdagi derazalar, eshiklar va devor sozlamalari oʻchiriladi.\n') : ''}${result.hasStairs ? tr3('受影响的楼梯将删除。\n', 'Әсер ететін баспалдақтар жойылады.\n', 'Затронутые лестницы будут удалены.\n', 'Affected stairs will be deleted.\n', ky: 'Тийиштүү тепкичтер өчүрүлөт.\n', uz: 'Tegishli zinapoyalar oʻchiriladi.\n') : ''}${tr3('请选择合并后保留的房间。', 'Біріктірген соң қалатын бөлмені таңдаңыз.', 'Выберите комнату, которая останется после объединения.', 'Pick the room that stays after merging.', ky: 'Бириктиргенден кийин кала турган бөлмөнү тандаңыз.', uz: 'Birlashtirilgandan keyin qoladigan xonani tanlang.')}'),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: Text(cancelText)),
                      for (final entry in {
                        'mergeRooms': tr3('合并房间', 'Бөлмелерді біріктіру',
                            'Объединить комнаты', 'Merge rooms',
                            ky: 'Бөлмөлөрдү бириктирүү',
                            uz: 'Xonalarni birlashtirish'),
                        'keepLowSide': tr3(
                            '保留左 / 下侧',
                            'Сол / төменгі жағын қалдыру',
                            'Оставить левую / нижнюю сторону',
                            'Keep the left / bottom side',
                            ky: 'Сол / ылдыйкы тарапты калтыруу',
                            uz: 'Chap / pastki tomonni qoldirish'),
                        'keepHighSide': tr3(
                            '保留右 / 上侧',
                            'Оң / жоғарғы жағын қалдыру',
                            'Оставить правую / верхнюю сторону',
                            'Keep the right / top side',
                            ky: 'Оң / үстүнкү тарапты калтыруу',
                            uz: 'Oʻng / yuqori tomonni qoldirish')
                      }.entries)
                        TextButton(
                            onPressed: () => Navigator.pop(context, entry.key),
                            child: Text(entry.value)),
                    ],
                  ));
          if (resolution == null) return;
          result = deleteAxis(
              history.present, selected.id, () => const Uuid().v4(),
              resolution: resolution,
              deleteHostedObjects: true,
              deleteStairs: true);
        }
        if (!mounted) return;
        if (result.document != null) {
          update(() {
            if (editor
                .commit(withExtras(result.document!, history.present.extras))) {
              changed();
            }
          });
        } else {
          notify(result.message ??
              tr3('无法删除分隔线', 'Сызықты жою мүмкін емес', 'Линию нельзя удалить',
                  "This line can't be deleted",
                  ky: 'Бул сызыкты өчүрүүгө болбойт',
                  uz: 'Bu chiziqni oʻchirib boʻlmaydi'));
        }
      }
    }
  }

  Future<void> footprintOptions() async {
    final width = TextEditingController(
        text: (history.present.footprint.width / 1000).toStringAsFixed(2));
    final depth = TextEditingController(
        text: (history.present.footprint.depth / 1000).toStringAsFixed(2));
    String? error;
    await showMotionSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (context) => StatefulBuilder(
            builder: (context, update) => SafeArea(
                child: SingleChildScrollView(
                    child: Padding(
                        padding: EdgeInsets.fromLTRB(20, 20, 20,
                            MediaQuery.viewInsetsOf(context).bottom + 20),
                        child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                  tr3(
                                      '房屋长宽',
                                      'Үйдің ені мен ұзындығы',
                                      'Ширина и длина дома',
                                      'House width and length',
                                      ky: 'Үйдүн туурасы жана узундугу',
                                      uz: 'Uy eni va uzunligi'),
                                  style: const TextStyle(
                                      fontSize: 22,
                                      fontWeight: FontWeight.w600)),
                              Padding(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 12),
                                  child: Text(tr3(
                                      '外形尺寸用于全部楼层。',
                                      'Сыртқы өлшем барлық қабатқа қолданылады.',
                                      'Наружный размер применяется ко всем этажам.',
                                      'The outer size applies to all floors.',
                                      ky: 'Сырткы өлчөм бардык кабаттарга тиешелүү.',
                                      uz: 'Tashqi oʻlcham barcha qavatlarga tegishli.'))),
                              TextField(
                                  textInputAction: TextInputAction.next,
                                  controller: width,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                          decimal: true),
                                  decoration: InputDecoration(
                                      labelText: tr3(
                                          '宽（米，左右方向）',
                                          'Ені (м, солдан оңға)',
                                          'Ширина (м, слева направо)',
                                          'Width (m, left to right)',
                                          ky: 'Туурасы (м, солдон оңго)',
                                          uz: 'Eni (m, chapdan oʻngga)'))),
                              TextField(
                                  controller: depth,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                          decimal: true),
                                  decoration: InputDecoration(
                                      labelText: tr3(
                                          '长（米，上下方向）',
                                          'Ұзындығы (м, төменнен жоғары)',
                                          'Длина (м, снизу вверх)',
                                          'Length (m, bottom to top)',
                                          ky: 'Узундугу (м, ылдыйдан өйдө)',
                                          uz: 'Uzunligi (m, pastdan tepaga)'))),
                              if (error != null)
                                Padding(
                                    padding: const EdgeInsets.only(top: 8),
                                    child: Text(error!,
                                        style: TextStyle(
                                            color: Theme.of(context)
                                                .colorScheme
                                                .error))),
                              const SizedBox(height: 16),
                              FilledButton(
                                  onPressed: () {
                                    final w = parseNumber(width.text);
                                    final d = parseNumber(depth.text);
                                    if (w == null ||
                                        d == null ||
                                        !w.isFinite ||
                                        !d.isFinite ||
                                        w < 3 ||
                                        d < 3 ||
                                        w > 100 ||
                                        d > 100) {
                                      update(() => error = tr3(
                                          '长宽需在 3–100 米之间',
                                          'Өлшем 3–100 м аралығында болуы керек',
                                          'Размер должен быть в пределах 3–100 м',
                                          'Size must be 3–100 m',
                                          ky: 'Өлчөм 3–100 м болушу керек',
                                          uz: 'Oʻlcham 3–100 m boʻlishi kerak'));
                                      return;
                                    }
                                    final args = <String, dynamic>{
                                      'width': (w * 1000).round(),
                                      'depth': (d * 1000).round()
                                    };
                                    final result = executeCommand(
                                        presentState,
                                        DesignCommand('SetFootprintSize', args),
                                        CommandContext(
                                            newId: () => const Uuid().v4(),
                                            now: () => 'unused'));
                                    if (result is Rejected) {
                                      // What is in the way, and the size
                                      // nearest the one typed that works,
                                      // put in the fields to take.
                                      final fp = history.present.footprint;
                                      bool fits(int w, int d) => executeCommand(
                                          presentState,
                                          DesignCommand('SetFootprintSize',
                                              {'width': w, 'depth': d}),
                                          CommandContext(
                                              newId: () => const Uuid().v4(),
                                              now: () => 'unused')) is Applied;
                                      final bw =
                                          HouseEditorState.nearestThatWorks(
                                              fp.width,
                                              args['width'] as int,
                                              (v) => fits(v, fp.depth));
                                      final bd =
                                          HouseEditorState.nearestThatWorks(
                                              fp.depth,
                                              args['depth'] as int,
                                              (v) => fits(bw, v));
                                      final reason =
                                          openingInTheWay(result.objectIds)
                                                  ?.$1 ??
                                              coreMessage(result.message);
                                      final moved =
                                          bw != fp.width || bd != fp.depth;
                                      final most =
                                          '${dec((bw / 1000).toStringAsFixed(2))} × ${dec((bd / 1000).toStringAsFixed(2))} $unitM';
                                      update(() {
                                        error = moved
                                            ? '$reason ${tr3('最多能改到 $most，已填好。', 'Ең көбі $most, толтырылды.', 'Можно до $most, уже подставлено.', 'It can go as far as $most; filled in.', ky: 'Эң көбү $most, толтурулду.', uz: 'Koʻpi bilan $most, toʻldirildi.')}'
                                            : reason;
                                        if (moved) {
                                          width.text = dec(
                                              (bw / 1000).toStringAsFixed(2));
                                          depth.text = dec(
                                              (bd / 1000).toStringAsFixed(2));
                                        }
                                      });
                                      return;
                                    }
                                    Navigator.pop(context);
                                    resizeHouse(args);
                                  },
                                  child: Text(tr3('应用尺寸', 'Өлшемді қолдану',
                                      'Применить размер', 'Apply size',
                                      ky: 'Өлчөмдү колдонуу',
                                      uz: 'Oʻlchamni qoʻllash'))),
                              TextButton.icon(
                                  onPressed: () {
                                    Navigator.pop(context);
                                    update(() {
                                      view3d = false;
                                      tool = EditorTool.resize;
                                      placementHint = null;
                                    });
                                  },
                                  icon: const Icon(YIcons.expand),
                                  label: Text(tr3(
                                      '拖动外边框调整',
                                      'Сыртқы жиекті сүйреп өзгерту',
                                      'Изменить, перетаскивая внешний контур',
                                      'Change by dragging the outline',
                                      ky: 'Контурду сүйрөп өзгөртүү',
                                      uz: 'Konturni surib oʻzgartirish'))),
                              TextButton.icon(
                                  onPressed: () {
                                    Navigator.pop(context);
                                    cutCornerDialog();
                                  },
                                  icon: const Icon(YIcons.crop),
                                  label: Text(tr3(
                                      '切掉一个角（L 形）',
                                      'Бұрышты кесу (L пішін)',
                                      'Вырезать угол (Г-образная форма)',
                                      'Cut a corner (L shape)',
                                      ky: 'Бурчту кесүү (L түрү)',
                                      uz: 'Burchakni kesish (L shakli)'))),
                              // The same plan for a plot whose road or sun
                              // is on the other side.
                              TextButton.icon(
                                  onPressed: () {
                                    Navigator.pop(context);
                                    action('MirrorPlan',
                                        {'direction': 'horizontal'});
                                  },
                                  icon: const Icon(YIcons.flip),
                                  label: Text(tr3(
                                      '整个房子左右翻转',
                                      'Бүкіл үйді оңнан солға аудару',
                                      'Отразить весь дом слева направо',
                                      'Mirror the whole house left to right',
                                      ky: 'Бүт үйдү солдон оңго күзгүдөй чагылдыруу',
                                      uz: 'Butun uyni chapdan oʻngga oynadek aks ettirish'))),
                              TextButton.icon(
                                  onPressed: () {
                                    Navigator.pop(context);
                                    action('MirrorPlan',
                                        {'direction': 'vertical'});
                                  },
                                  icon: const RotatedBox(
                                      quarterTurns: 1,
                                      child: Icon(YIcons.flip)),
                                  label: Text(tr3(
                                      '整个房子上下翻转',
                                      'Бүкіл үйді жоғарыдан төменге аудару',
                                      'Отразить весь дом сверху вниз',
                                      'Mirror the whole house top to bottom',
                                      ky: 'Бүт үйдү үстүдөн ылдый күзгүдөй чагылдыруу',
                                      uz: 'Butun uyni tepadan pastga oynadek aks ettirish'))),
                              if (hasOutline)
                                TextButton.icon(
                                    onPressed: () {
                                      Navigator.pop(context);
                                      restoreOutlineAction();
                                    },
                                    icon: const Icon(YIcons.room),
                                    label: Text(tr3(
                                        '恢复矩形外形',
                                        'Тіктөртбұрышқа қайтару',
                                        'Вернуть прямоугольник',
                                        'Back to a rectangle',
                                        ky: 'Тик бурчтукка кайтуу',
                                        uz: 'Toʻrtburchakka qaytish'))),
                            ]))))));
  }

  /// Everything that can be put into the house, past the row of tools.
  Future<void> moreTools() async {
    final choice = await showMotionSheet<String>(
        context: context,
        isScrollControlled: true,
        builder: (context) => SafeArea(
            child: SizedBox(
                height: math.min(MediaQuery.sizeOf(context).height * 0.7, 500),
                child: ListView(children: [
                  Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                          tr3('更多工具', 'Басқа құралдар', 'Другие инструменты',
                              'More tools',
                              ky: 'Дагы аспаптар', uz: 'Boshqa asboblar'),
                          style: const TextStyle(
                              fontSize: 18, fontWeight: FontWeight.w600))),
                  if (phoneTools)
                    Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                        child: Wrap(spacing: 8, runSpacing: 8, children: [
                          // A tool picked here closes the sheet.
                          for (final w in secondaryToolButtons())
                            Listener(
                                onPointerUp: (_) => Future.microtask(() {
                                      if (context.mounted) {
                                        Navigator.maybePop(context);
                                      }
                                    }),
                                child: w)
                        ])),
                  for (final entry in addChoices.entries)
                    ListTile(
                        contentPadding: tilePad,
                        title: Text(entry.value),
                        onTap: () => Navigator.pop(context, entry.key)),
                ]))));
    if (choice == null || !mounted) return;
    applyAddChoice(choice);
  }

  /// The rest of what the add sheet offers, past its tool tiles.
  Map<String, String> get addChoices => {
        'fit': tr3(
            '恢复画布视角', 'Көріністі қалпына келтіру', 'Сбросить вид', 'Reset view',
            ky: 'Көрүнүштү баштапкы абалга келтирүү',
            uz: 'Koʻrinishni asliga qaytarish'),
        'addRoom': tr3('按尺寸加房间', 'Өлшеммен бөлме қосу',
            'Добавить комнату по размерам', 'Add a room by size',
            ky: 'Өлчөмү боюнча бөлмө кошуу',
            uz: 'Oʻlcham boʻyicha xona qoʻshish'),
        'grid': tr3('网格', 'Тор', 'Сетка', 'Grid', ky: 'Тор', uz: 'Toʻr'),
        'opening': tr3('门窗', 'Есік-терезе', 'Окна и двери', 'Windows and doors',
            ky: 'Терезелер жана эшиктер', uz: 'Derazalar va eshiklar'),
        'stair': tr3('楼梯', 'Баспалдақ', 'Лестница', 'Stairs',
            ky: 'Тепкич', uz: 'Zinapoya'),
        for (final type in RoomType.values) type.name: roomTypeName(type),
        'erase': tr3('擦除', 'Өшіру', 'Стереть', 'Erase',
            ky: 'Өчүргүч', uz: 'Oʻchirgʻich')
      };

  /// Takes up what was picked on the add sheet: `tool:<key>` for a tile,
  /// or one of [addChoices].
  void applyAddChoice(String choice) {
    if (choice.startsWith('tool:')) {
      final key = choice.substring(5);
      if (key == 'stair') return startStairStamp();
      if (key == 'measure') return toggleMeasure(true);
      if (key == 'trace') {
        chooseTrace();
        return;
      }
      return pickTool(() => toolBody(key));
    }
    if (choice == 'fit') {
      canvasTransform.value = Matrix4.identity();
      return;
    }
    if (choice == 'addRoom') {
      addRoomBySize();
      return;
    }
    if (choice == 'stair') return startStairStamp();
    update(() {
      erase = choice == 'erase';
      placementHint = null;
      if (['grid', 'opening', 'stair'].contains(choice)) {
        tool = EditorTool.values.byName(choice);
      } else {
        tool = EditorTool.room;
        if (!erase) brush = RoomType.values.firstWhere((t) => t.name == choice);
      }
    });
  }

  /// "3 rooms", for a floor in the list of the house's levels.
  String roomCount(int n) => tr3('$n 间', '$n бөлме', 'комнат: $n', '$n rooms',
      ky: '$n бөлмө', uz: '$n xona');

  /// One level of the house in the floor list: what it is, what it holds,
  /// and a mark on the one open now.
  Widget houseLevel(BuildContext context,
      {required String key,
      required IconData icon,
      required String title,
      required String value,
      required String choice,
      bool on = false}) {
    final t = Tokens.of(context);
    return ListTile(
        key: ValueKey(key),
        contentPadding: tilePad,
        selected: on,
        selectedColor: t.ink,
        selectedTileColor: t.accent.withValues(alpha: 0.14),
        leading: Icon(icon, size: 22),
        title: Text(title,
            style:
                TextStyle(fontWeight: on ? FontWeight.w700 : FontWeight.w400)),
        trailing: Text(value, style: TextStyle(fontSize: 14, color: t.muted)),
        onTap: () => Navigator.pop(context, choice));
  }

  Future<void> floorOptions() async {
    final choice = await showMotionSheet<String>(
        context: context,
        builder: (context) => SafeArea(
                child: ListView(shrinkWrap: true, children: [
              // On a phone the house is listed here from the top down, as
              // it stands: the roof, the floors, the foundation, the yard.
              if (phone) ...[
                houseLevel(context,
                    key: 'level-roof',
                    icon: YIcons.roof,
                    title: tr3('屋顶', 'Шатыр', 'Крыша', 'Roof',
                        ky: 'Чатыр', uz: 'Tom'),
                    value: switch (history.present.roof.type) {
                      RoofType.flat => tr3('平顶', 'Тегіс', 'Плоская', 'Flat',
                          ky: 'Жалпак', uz: 'Tekis'),
                      RoofType.gable => tr3(
                          '双坡', 'Қос беткейлі', 'Двускатная', 'Gable',
                          ky: 'Эки капталдуу', uz: 'Ikki nishabli'),
                      RoofType.hip => tr3(
                          '四坡', 'Төрт беткейлі', 'Вальмовая', 'Hip',
                          ky: 'Төрт капталдуу', uz: 'Toʻrt nishabli'),
                    },
                    choice: 'roof'),
                for (var i = history.present.floors.length - 1; i >= 0; i--)
                  houseLevel(context,
                      key: 'floor-$i',
                      icon: YIcons.layers,
                      title: displayFloorName(history.present.floors[i].name),
                      value: roomCount(history.present.floors[i].rooms.length),
                      on: i == floorIndex,
                      choice: 'floor:$i'),
                houseLevel(context,
                    key: 'level-foundation',
                    icon: YIcons.foundation,
                    title: tr3('地基', 'Іргетас', 'Фундамент', 'Foundation',
                        ky: 'Пайдубал', uz: 'Poydevor'),
                    value: tr3('条形', 'Таспалы', 'Ленточный', 'Strip',
                        ky: 'Тасмалуу', uz: 'Lentali'),
                    choice: 'tab:det'),
                houseLevel(context,
                    key: 'level-yard',
                    icon: YIcons.fence,
                    title: tr3('院子', 'Аула', 'Участок', 'Yard',
                        ky: 'Короо', uz: 'Hovli'),
                    value: switch (history.present.extras.site) {
                      final s? =>
                        '${dec((s.width / 1000).toStringAsFixed(0))} × ${dec((s.depth / 1000).toStringAsFixed(0))} $unitM',
                      null => '',
                    },
                    on: tab == 'site',
                    choice: 'tab:site'),
                ListTile(
                    key: const Key('add-floor'),
                    contentPadding: tilePad,
                    leading: const Icon(YIcons.add),
                    title: Text(tr3(
                        '加一层', 'Қабат қосу', 'Добавить этаж', 'Add a floor',
                        ky: 'Кабат кошуу', uz: 'Qavat qoʻshish')),
                    onTap: () => Navigator.pop(context, 'above')),
                const Divider(height: 17, indent: 20, endIndent: 20),
              ],
              for (final entry in {
                // On a phone 加一层 above asks empty or copy.
                if (!phone)
                  'AddFloor': tr3('新增空层', 'Бос қабат қосу',
                      'Добавить пустой этаж', 'Add an empty floor',
                      ky: 'Бош кабат кошуу', uz: 'Boʻsh qavat qoʻshish'),
                if (!phone)
                  'CopyFloor': tr3('复制本层', 'Қабатты көшіру', 'Копировать этаж',
                      'Copy the floor',
                      ky: 'Кабатты көчүрүү', uz: 'Qavatdan nusxa olish'),
                'RenameFloor': tr3(
                    '楼层名称', 'Қабат атауы', 'Название этажа', 'Floor name',
                    ky: 'Кабаттын аталышы', uz: 'Qavat nomi'),
                'SetFloorHeight': tr3(
                    '层高', 'Қабат биіктігі', 'Высота этажа', 'Floor height',
                    ky: 'Кабаттын бийиктиги', uz: 'Qavat balandligi'),
                'DeleteFloor': tr3(
                    '删除本层', 'Қабатты жою', 'Удалить этаж', 'Delete the floor',
                    ky: 'Кабатты өчүрүү', uz: 'Qavatni oʻchirish')
              }.entries)
                ListTile(
                    contentPadding: tilePad,
                    title: Text(entry.value),
                    onTap: () => Navigator.pop(context, entry.key))
            ])));
    if (choice == null) return;
    if (choice.startsWith('floor:')) {
      final index = int.parse(choice.substring(6));
      if (index != floorIndex) selectFloor(index);
      // A floor is drawn on the plan, whichever page was open.
      if (tab != 'plan') showTab('plan');
      return;
    }
    if (choice == 'roof') return chooseRoof();
    if (choice.startsWith('tab:')) return showTab(choice.substring(4));
    if (choice == 'above') return addFloorAbove();
    if (choice == 'SetFloorHeight') {
      final value = await length(
          tr3('层高', 'Қабат биіктігі', 'Высота этажа', 'Floor height',
              ky: 'Кабаттын бийиктиги', uz: 'Qavat balandligi'),
          floor.height,
          range: DocumentLimits.floorHeight);
      if (value != null) setFloorHeight(floor.id, value);
    } else if (choice == 'RenameFloor') {
      final value = await ask(
          tr3('楼层名称', 'Қабат атауы', 'Название этажа', 'Floor name',
              ky: 'Кабаттын аталышы', uz: 'Qavat nomi'),
          floor.name);
      if (value != null) action(choice, {'floorId': floor.id, 'value': value});
    } else {
      if (choice == 'DeleteFloor') {
        if (!mounted) return;
        final yes = await confirmAlert(context,
            title: tr3(
                '删除本层及其全部内容？',
                'Қабатты бүкіл ішімен жою керек пе?',
                'Удалить этаж со всем содержимым?',
                'Delete the floor and everything on it?',
                ky: 'Кабатты жана андагы бардык нерсени өчүрөсүзбү?',
                uz: 'Qavat va undagi hamma narsa oʻchirilsinmi?'),
            body: tr3(
                '本层房间和门窗将删除。删除顶层时，下层通向本层的楼梯也会删除。',
                'Қабаттағы бөлмелер мен есік-терезелер жойылады. Жоғарғы қабат жойылса, оған апаратын баспалдақ та жойылады.',
                'Комнаты, окна и двери этажа будут удалены. При удалении верхнего этажа лестница, ведущая на него, тоже удаляется.',
                "The floor's rooms, windows and doors will be deleted. Deleting the top floor also deletes the stairs leading to it.",
                ky: 'Кабаттын бөлмөлөрү, терезелери жана эшиктери өчүрүлөт. Үстүнкү кабатты өчүрсөңүз, ага алып баруучу тепкич да өчүрүлөт.',
                uz: 'Qavatdagi xonalar, derazalar va eshiklar oʻchiriladi. Yuqori qavat oʻchirilsa, unga olib boradigan zinapoya ham oʻchiriladi.'),
            ok: deleteText);
        if (!yes) return;
      }
      final before = history.present;
      final index = floorIndex;
      action(choice, {
        'floorId': floor.id,
        if (choice == 'DeleteFloor') 'deleteStairs': true
      });
      if (history.present == before || !mounted) return;
      update(() {
        cancelDrag();
        clearWallSelection();
        drawingOrigin = null;
        floorIndex = choice == 'DeleteFloor'
            ? math.min(index, history.present.floors.length - 1)
            : index + 1;
        derive();
      });
      notify(
          choice == 'DeleteFloor'
              ? tr3('已删除楼层', 'Қабат жойылды', 'Этаж удалён', 'Floor deleted',
                  ky: 'Кабат өчүрүлдү', uz: 'Qavat oʻchirildi')
              : tr3(
                  '已加上「${displayFloorName(floor.name)}」',
                  '«${displayFloorName(floor.name)}» қосылды',
                  'Добавлен «${displayFloorName(floor.name)}»',
                  'Added “${displayFloorName(floor.name)}”',
                  ky: '«${displayFloorName(floor.name)}» кошулду',
                  uz: '“${displayFloorName(floor.name)}” qoʻshildi'),
          undo: undo);
    }
  }

  /// A room from its use, its size and the corner of the house it goes
  /// in, for those who would rather type than draw.
  Future<void> addRoomBySize() async {
    var type = RoomType.bedroom;
    var corner = 'bl';
    final width = TextEditingController();
    final depth = TextEditingController();
    void fill() {
      width.text = dec('${HouseEditorState.roomSizes[type]!.$1}');
      depth.text = dec('${HouseEditorState.roomSizes[type]!.$2}');
    }

    fill();
    String? error;
    final args = await showMotionSheet<Map<String, dynamic>>(
        context: context,
        isScrollControlled: true,
        builder: (context) => StatefulBuilder(
            builder: (context, update) => SafeArea(
                child: SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(20, 20, 20,
                        MediaQuery.viewInsetsOf(context).bottom + 20),
                    child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                              tr3(
                                  '按尺寸加房间',
                                  'Өлшеммен бөлме қосу',
                                  'Добавить комнату по размерам',
                                  'Add a room by size',
                                  ky: 'Өлчөмү боюнча бөлмө кошуу',
                                  uz: 'Oʻlcham boʻyicha xona qoʻshish'),
                              style: const TextStyle(
                                  fontSize: 20, fontWeight: FontWeight.w600)),
                          const SizedBox(height: 12),
                          Wrap(spacing: 8, runSpacing: 4, children: [
                            for (final t in RoomType.values)
                              ChoiceChip(
                                  key: Key('add-room-${t.name}'),
                                  label: Text(roomTypeName(t)),
                                  selected: type == t,
                                  onSelected: (_) => update(() {
                                        type = t;
                                        fill();
                                      }))
                          ]),
                          Row(children: [
                            Expanded(
                                child: TextField(
                                    textInputAction: TextInputAction.next,
                                    controller: width,
                                    keyboardType:
                                        const TextInputType.numberWithOptions(
                                            decimal: true),
                                    decoration: InputDecoration(
                                        labelText: tr3(
                                            '净宽（米）',
                                            'Таза ені (м)',
                                            'Ширина в свету (м)',
                                            'Clear width (m)',
                                            ky: 'Таза туурасы (м)',
                                            uz: 'Sof eni (m)')))),
                            const SizedBox(width: 12),
                            Expanded(
                                child: TextField(
                                    controller: depth,
                                    keyboardType:
                                        const TextInputType.numberWithOptions(
                                            decimal: true),
                                    decoration: InputDecoration(
                                        labelText: tr3(
                                            '净长（米）',
                                            'Таза ұзындығы (м)',
                                            'Длина в свету (м)',
                                            'Clear length (m)',
                                            ky: 'Таза узундугу (м)',
                                            uz: 'Sof uzunligi (m)')))),
                          ]),
                          const SizedBox(height: 12),
                          Text(tr3('放在房子的哪个角', 'Үйдің қай бұрышына',
                              'В какой угол дома', 'Which corner of the house',
                              ky: 'Үйдүн кайсы бурчу',
                              uz: 'Uyning qaysi burchagi')),
                          const SizedBox(height: 6),
                          Wrap(spacing: 8, runSpacing: 4, children: [
                            for (final c in {
                              'tl': tr3('左上', 'Сол жақ жоғары', 'Слева вверху',
                                  'Top left',
                                  ky: 'Сол жогору', uz: 'Chap yuqori'),
                              'tr': tr3('右上', 'Оң жақ жоғары', 'Справа вверху',
                                  'Top right',
                                  ky: 'Оң жогору', uz: 'Oʻng yuqori'),
                              'bl': tr3('左下', 'Сол жақ төмен', 'Слева внизу',
                                  'Bottom left',
                                  ky: 'Сол ылдый', uz: 'Chap past'),
                              'br': tr3('右下', 'Оң жақ төмен', 'Справа внизу',
                                  'Bottom right',
                                  ky: 'Оң ылдый', uz: 'Oʻng past'),
                            }.entries)
                              ChoiceChip(
                                  key: Key('add-room-${c.key}'),
                                  label: Text(c.value),
                                  selected: corner == c.key,
                                  onSelected: (_) =>
                                      update(() => corner = c.key))
                          ]),
                          if (error != null)
                            Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: Text(error!,
                                    style: TextStyle(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .error))),
                          const SizedBox(height: 16),
                          FilledButton(
                              key: const Key('add-room-go'),
                              onPressed: () {
                                final fp = history.present.footprint;
                                final w =
                                    ((parseNumber(width.text) ?? 0) * 1000)
                                        .round();
                                final d =
                                    ((parseNumber(depth.text) ?? 0) * 1000)
                                        .round();
                                if (w < 300 ||
                                    d < 300 ||
                                    w > fp.width ||
                                    d > fp.depth) {
                                  update(() => error = tr3(
                                      '房间要在 0.3 米到房屋长宽之间',
                                      'Бөлме 0,3 м мен үй өлшемі аралығында болуы керек',
                                      'Комната должна быть от 0,3 м до размеров дома',
                                      'The room must be from 0.3 m up to the house size',
                                      ky: 'Бөлмө 0,3 мден үйдүн өлчөмүнө чейин болушу керек',
                                      uz: 'Xona 0,3 m dan uy oʻlchamigacha boʻlishi kerak'));
                                  return;
                                }
                                final left =
                                    corner.endsWith('l') ? 0 : fp.width - w;
                                final bottom =
                                    corner.startsWith('b') ? 0 : fp.depth - d;
                                Navigator.pop(context, <String, dynamic>{
                                  'w': w,
                                  'd': d,
                                  'left': left,
                                  'bottom': bottom,
                                  'roomType': type,
                                  'corner': corner
                                });
                              },
                              child: Text(tr3('放到图上', 'Сызбаға қою',
                                  'Поставить на план', 'Place on the plan',
                                  ky: 'Планга коюу', uz: 'Rejaga joylash'))),
                        ])))));
    if (args != null && mounted) {
      // Typed sizes are clear sizes, as on the room's own card: the walls
      // around it come on top.
      startStamp(args['roomType'] as RoomType, (args['w'] as int) + stampWalls,
          (args['d'] as int) + stampWalls, args['corner'] as String);
    }
  }

  Future<void> wallSettings({bool directThickness = false}) async {
    if (selectedDrawnAnchor == null) return;
    final choice = directThickness
        ? 'thickness'
        : await showMotionSheet<String>(
            context: context,
            builder: (context) => SafeArea(
                    child: ListView(shrinkWrap: true, children: [
                  ListTile(
                      contentPadding: tilePad,
                      title: Text(tr3('调整墙厚', 'Қалыңдығын өзгерту',
                          'Изменить толщину', 'Change thickness',
                          ky: 'Калыңдыгын өзгөртүү',
                          uz: 'Qalinligini oʻzgartirish')),
                      onTap: () => Navigator.pop(context, 'thickness')),
                  ListTile(
                      contentPadding: tilePad,
                      title: Text(tr3(
                          '恢复默认墙厚',
                          'Әдепкі қалыңдықты қайтару',
                          'Вернуть толщину по умолчанию',
                          'Restore the default thickness',
                          ky: 'Демейки калыңдыкты калыбына келтирүү',
                          uz: 'Standart qalinlikni tiklash')),
                      onTap: () => Navigator.pop(context, 'default'))
                ])));
    if (choice == null) return;
    int? value;
    if (choice == 'thickness') {
      final current = floor.wallOverrides
          .where((w) => w.anchor == selectedDrawnAnchor)
          .firstOrNull;
      final thickness = current is SolidWall
          ? current.value
          : current is ThicknessWall
              ? current.value
              : selectedWall?.thickness.round() ??
                  history.present.defaults.innerWallThickness;
      if (!mounted) return;
      value = await showDialog<int>(
          context: context,
          builder: (_) => WallThicknessDialog(initial: thickness));
      if (value == null || !mounted) return;
    }
    final start = editStart;
    final end = editEnd;
    action('SetWallOverride', {
      'floorId': floor.id,
      'anchor': selectedDrawnAnchor,
      'type': choice,
      if (value != null) 'value': value
    });
    if (start != null && end != null) {
      update(() => refreshWallSelection(start, end));
    }
  }

  /// A figure on the plan was tapped: type the size wanted and say which
  /// wall gives way. The number asked for is the number drawn, wall face
  /// to wall face, so there is nothing to convert.
  Future<void> editDimension(DimensionSpan span) async {
    final fp = history.present.footprint;
    if (span.overall) {
      update(() => editingDimension = span);
      final value = await length(
          span.horizontal
              ? tr3('房屋总宽', 'Үйдің жалпы ені', 'Общая ширина дома',
                  'Overall house width',
                  ky: 'Үйдүн жалпы туурасы', uz: 'Uyning umumiy eni')
              : tr3('房屋总深', 'Үйдің жалпы тереңдігі', 'Общая глубина дома',
                  'Overall house depth',
                  ky: 'Үйдүн жалпы тереңдиги', uz: 'Uyning umumiy chuqurligi'),
          span.length.round(),
          range: (3000, 100000));
      if (mounted) update(() => editingDimension = null);
      if (value != null && mounted) {
        await resizeHouse({span.horizontal ? 'width' : 'depth': value});
      }
      return;
    }
    final walls = wallsOf(base, const FoundationSpec()).where((w) =>
        w.role != WallRole.temporary &&
        w.horizontal != span.horizontal &&
        switch (span.side) {
          'top' => w.rect.top >= fp.depth - 600,
          'bottom' => w.rect.bottom <= 600,
          'left' => w.rect.left <= 600,
          _ => w.rect.right >= fp.width - 600,
        });
    double lo(WallInfo w) => span.horizontal ? w.rect.left : w.rect.bottom;
    double hi(WallInfo w) => span.horizontal ? w.rect.right : w.rect.top;
    if (walls
        .any((w) => (lo(w) - span.a).abs() < 2 && (hi(w) - span.b).abs() < 2)) {
      notify(tr3(
          '这是墙的厚度。点一下墙可以改厚度。',
          'Бұл қабырғаның қалыңдығы. Өзгерту үшін қабырғаны басыңыз.',
          'Это толщина стены. Нажмите на стену, чтобы изменить её.',
          'This is the wall thickness. Tap a wall to change it.',
          ky: 'Бул дубалдын калыңдыгы. Өзгөртүү үчүн дубалды басыңыз.',
          uz: 'Bu devor qalinligi. Oʻzgartirish uchun devorga bosing.'));
      return;
    }
    bool inner(WallInfo w) => w.segment.axis.kind != 'boundary';
    final low =
        walls.where((w) => (hi(w) - span.a).abs() < 2 && inner(w)).firstOrNull;
    final high =
        walls.where((w) => (lo(w) - span.b).abs() < 2 && inner(w)).firstOrNull;
    update(() => editingDimension = span);
    final lowName = span.horizontal
        ? tr3('动左边的墙', 'Сол қабырға жылжиды', 'Двигать левую стену',
            'Move the left wall',
            ky: 'Сол дубалды жылдыруу', uz: 'Chap devorni surish')
        : tr3('动下边的墙', 'Төменгі қабырға жылжиды', 'Двигать нижнюю стену',
            'Move the bottom wall',
            ky: 'Ылдыйкы дубалды жылдыруу', uz: 'Pastki devorni surish');
    final highName = span.horizontal
        ? tr3('动右边的墙', 'Оң қабырға жылжиды', 'Двигать правую стену',
            'Move the right wall',
            ky: 'Оң дубалды жылдыруу', uz: 'Oʻng devorni surish')
        : tr3('动上边的墙', 'Жоғарғы қабырға жылжиды', 'Двигать верхнюю стену',
            'Move the top wall',
            ky: 'Үстүнкү дубалды жылдыруу', uz: 'Yuqori devorni surish');
    final field =
        TextEditingController(text: (span.length / 1000).toStringAsFixed(2));
    field.selection =
        TextSelection(baseOffset: 0, extentOffset: field.text.length);
    var moveHigh = high != null;
    String? error;
    // Walls stand at least 0.30 m apart; a bay is never wider than the house.
    final most = span.horizontal ? fp.width : fp.depth;
    final choice = await showDialog<({int length, bool moveHigh})>(
        context: context,
        builder: (context) => StatefulBuilder(builder: (context, setDialog) {
              void done() {
                final v = parseNumber(field.text);
                final wrong = v == null || !v.isFinite
                    ? enterANumber
                    : v * 1000 < 300 || v * 1000 > most
                        ? between('0.30', m2dp(most), unitM)
                        : null;
                if (wrong != null) {
                  Haptic.error();
                  setDialog(() => error = wrong);
                  return;
                }
                Navigator.pop(
                    context, (length: (v! * 1000).round(), moveHigh: moveHigh));
              }

              return AlertDialog(
                  title: Text(span.horizontal
                      ? tr3(
                          '这一段的净宽（米）',
                          'Осы бөліктің таза ені (м)',
                          'Ширина этого участка в свету (м)',
                          'Clear width of this bay (m)',
                          ky: 'Бул аралыктын таза туурасы (м)',
                          uz: 'Bu oraliqning sof eni (m)')
                      : tr3(
                          '这一段的净深（米）',
                          'Осы бөліктің таза тереңдігі (м)',
                          'Глубина этого участка в свету (м)',
                          'Clear depth of this bay (m)',
                          ky: 'Бул аралыктын таза тереңдиги (м)',
                          uz: 'Bu oraliqning sof chuqurligi (m)')),
                  content: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        TextField(
                            key: const Key('dim-field'),
                            controller: field,
                            autofocus: true,
                            keyboardType: const TextInputType.numberWithOptions(
                                decimal: true),
                            decoration: InputDecoration(errorText: error),
                            onChanged: (_) {
                              if (error != null) setDialog(() => error = null);
                            },
                            onSubmitted: (_) => done()),
                        const SizedBox(height: 12),
                        if (low != null && high != null)
                          Wrap(spacing: 8, children: [
                            ChoiceChip(
                                key: const Key('dim-low'),
                                label: Text(lowName),
                                selected: !moveHigh,
                                onSelected: (_) =>
                                    setDialog(() => moveHigh = false)),
                            ChoiceChip(
                                key: const Key('dim-high'),
                                label: Text(highName),
                                selected: moveHigh,
                                onSelected: (_) =>
                                    setDialog(() => moveHigh = true)),
                          ])
                        else
                          Text(
                              low == null && high == null
                                  ? tr3(
                                      '两边都是外墙，房屋会跟着变大或变小。',
                                      'Екі жағы да сыртқы қабырға, үй өлшемі өзгереді.',
                                      'С обеих сторон наружные стены: изменится размер дома.',
                                      'Outer walls on both sides: the house size will change.',
                                      ky:
                                          'Эки тарабында сырткы дубалдар: үйдүн өлчөмү өзгөрөт.',
                                      uz:
                                          'Ikki tomonda tashqi devorlar: uy oʻlchami oʻzgaradi.')
                                  : (high != null ? highName : lowName),
                              style: TextStyle(
                                  fontSize: 13,
                                  color: Tokens.of(context).muted)),
                      ]),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: Text(cancelText)),
                    FilledButton(
                        key: const Key('dim-ok'),
                        onPressed: done,
                        child: Text(tr3('好了', 'Дайын', 'Готово', 'Done',
                            ky: 'Даяр', uz: 'Tayyor'))),
                  ]);
            }));
    if (mounted) update(() => editingDimension = null);
    if (choice == null || !mounted) return;
    final delta = choice.length - span.length.round();
    if (delta == 0) return;
    if (low == null && high == null) {
      await resizeHouse({
        span.horizontal ? 'width' : 'depth':
            (span.horizontal ? fp.width : fp.depth) + delta
      });
      return;
    }
    final wall = (choice.moveHigh ? high : low)!.segment;
    final along = (wall.start.pos + wall.end.pos) / 2;
    final solid = floor.wallOverrides.whereType<SolidWall>().where((w) {
      final c = resolveAnchor(base.axes, w.anchor).chain!;
      return c.carrier.id == wall.axis.id &&
          c.startPos <= along &&
          c.endPos >= along;
    }).firstOrNull;
    action('MoveDrawnWall', {
      'floorId': floor.id,
      if (solid != null) 'wallId': solid.id,
      if (solid == null) 'anchor': wall.ref.anchor,
      'pos': wall.axis.pos + (choice.moveHigh ? delta : -delta),
    });
  }

  /// A room's clear size, typed: the wall on its right (else its left)
  /// moves for the width and the one above (else below) for the depth;
  /// the neighbour on that side gives or takes the difference. A room
  /// with outer walls on both sides changes the house's size instead.
  Future<void> editRoomSize(Room room) async {
    final stats = roomStats(room, derived.floors[floorIndex], floor.height);
    final width = TextEditingController(
        text: dec((stats.clearWidth / 1000).toStringAsFixed(2)));
    final depth = TextEditingController(
        text: dec((stats.clearDepth / 1000).toStringAsFixed(2)));
    final t = Tokens.of(context);
    final fp = history.present.footprint;
    final errors = <TextEditingController, String?>{};
    final size = await showDialog<(int, int)>(
        context: context,
        builder: (context) => StatefulBuilder(builder: (context, setDialog) {
              // What is wrong with one side, said under it: a room is at least
              // 0.60 m across and never more than the house.
              String? wrong(TextEditingController c, int most) {
                final v = parseNumber(c.text);
                if (v == null || !v.isFinite) return enterANumber;
                if (v < 0.6 || v * 1000 > most) {
                  return between('0.60', m2dp(most), unitM);
                }
                return null;
              }

              void done() {
                setDialog(() {
                  errors[width] = wrong(width, fp.width);
                  errors[depth] = wrong(depth, fp.depth);
                });
                if (errors.values.any((e) => e != null)) {
                  Haptic.error();
                  return;
                }
                final w = parseNumber(width.text)!;
                final d = parseNumber(depth.text)!;
                Navigator.pop(
                    context, ((w * 1000).round(), (d * 1000).round()));
              }

              Widget field(Key key, TextEditingController c, String label) =>
                  TextField(
                      key: key,
                      controller: c,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                          labelText: label,
                          suffixText: unitM,
                          errorText: errors[c]),
                      onChanged: (_) {
                        if (errors[c] != null)
                          setDialog(() => errors[c] = null);
                      },
                      onSubmitted: (_) => done());
              return AlertDialog(
                  title: Text(tr3(
                      '房间大小', 'Бөлме өлшемі', 'Размер комнаты', 'Room size',
                      ky: 'Бөлмөнүн өлчөмү', uz: 'Xona oʻlchami')),
                  content: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        field(
                            const Key('room-size-width'),
                            width,
                            tr3('净宽', 'Таза ені', 'Ширина в свету',
                                'Clear width',
                                ky: 'Таза туурасы', uz: 'Sof eni')),
                        const SizedBox(height: 8),
                        field(
                            const Key('room-size-depth'),
                            depth,
                            tr3('净深', 'Таза тереңдігі', 'Глубина в свету',
                                'Clear depth',
                                ky: 'Таза тереңдиги', uz: 'Sof chuqurligi')),
                        const SizedBox(height: 12),
                        Text(
                            tr3(
                                '隔壁的房间会跟着变大或变小，挡路的门窗会自动挪开。',
                                'Көрші бөлме үлкейеді не кішірейеді, кедергі есік-терезе өзі жылжиды.',
                                'Соседняя комната станет больше или меньше, мешающие окна и двери сдвинутся сами.',
                                'The room next door grows or shrinks, and doors or windows in the way slide aside.',
                                ky: 'Коңшу бөлмө чоңоёт же кичирейет, тоскоол болгон эшик-терезелер өзү жылат.',
                                uz: 'Qoʻshni xona kattalashadi yoki kichrayadi, xalaqit bergan eshik-derazalar oʻzi suriladi.'),
                            style: TextStyle(fontSize: 13, color: t.muted)),
                      ]),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: Text(cancelText)),
                    FilledButton(
                        key: const Key('room-size-ok'),
                        onPressed: done,
                        child: Text(tr3('好了', 'Дайын', 'Готово', 'Done',
                            ky: 'Даяр', uz: 'Tayyor'))),
                  ]);
            }));
    if (size == null || !mounted) return;
    if (size.$1 == stats.clearWidth.round() &&
        size.$2 == stats.clearDepth.round()) {
      return;
    }
    Map<String, double> areas() => {
          for (final r in floor.rooms)
            if (r.id != room.id)
              r.id: roomStats(r, derived.floors[floorIndex], floor.height).area
        };
    final before = areas();
    final args = {
      'floorId': floor.id,
      'roomId': room.id,
      'width': size.$1,
      'depth': size.$2,
    };
    // Tried first: when the room next door would come out too small, say
    // so before anything changes, and let the person decide.
    final trial = executeCommand(
        presentState,
        DesignCommand('ResizeRoom', args),
        CommandContext(newId: () => const Uuid().v4(), now: () => 'unused'));
    if (trial is Rejected) {
      // Refused: say what is in the way, and how far it can go instead.
      final w0 = stats.clearWidth.round();
      final d0 = stats.clearDepth.round();
      bool fits(int w, int d) => executeCommand(
          presentState,
          DesignCommand('ResizeRoom', {...args, 'width': w, 'depth': d}),
          CommandContext(
              newId: () => const Uuid().v4(), now: () => 'unused')) is Applied;
      final w =
          HouseEditorState.nearestThatWorks(w0, size.$1, (v) => fits(v, d0));
      final d =
          HouseEditorState.nearestThatWorks(d0, size.$2, (v) => fits(w, v));
      final blocked = openingInTheWay(trial.objectIds);
      if (blocked != null) flash([blocked.$2], brief: true);
      final reason = blocked?.$1 ?? coreMessage(trial.message);
      if (w == w0 && d == d0) {
        notify(reason);
        return;
      }
      final most = '${dec((w / 1000).toStringAsFixed(2))} × '
          '${dec((d / 1000).toStringAsFixed(2))} $unitM';
      final take = await confirmAlert(context,
          body:
              '$reason\n\n${tr3('最多能改到 $most。', 'Ең көбі: $most.', 'Можно изменить до $most.', 'It can go as far as $most.', ky: 'Эң көбү: $most.', uz: 'Koʻpi bilan: $most.')}',
          cancel: tr3('不改了', 'Өзгертпеймін', 'Не менять', 'Keep as is',
              ky: 'Өзгөртпөйм', uz: 'Oʻzgartirmayman'),
          okKey: const Key('room-size-most'),
          ok: tr3('改成 $most', '$most етіп өзгерту', 'Сделать $most',
              'Make it $most',
              ky: '$most кылуу', uz: '$most qilish'));
      if (!take || !mounted) return;
      args['width'] = w;
      args['depth'] = d;
    }
    if (trial is Applied) {
      final doc = composeDocument(history.present.meta, trial.newState);
      final next = deriveHouse(doc);
      final geometry = {
        for (final g in next.floors[floorIndex].base.roomGeometry) g.id: g
      };
      final shrink = [
        for (final r in floor.rooms)
          if (r.id != room.id &&
              before[r.id] != null &&
              geometry[r.id] != null &&
              before[r.id]! - geometry[r.id]!.clearArea >= 0.1e6)
            '${roomLabel(r)}: ${dec((before[r.id]! / 1e6).toStringAsFixed(1))} → ${dec((geometry[r.id]!.clearArea / 1e6).toStringAsFixed(1))} m²'
      ];
      final was = openIssues;
      final will = issuesOf(doc, next);
      final more = will.crit + will.warn - was.crit - was.warn;
      if (shrink.isNotEmpty && more > 0) {
        final go = await confirmAlert(context,
            title: tr3('旁边的房间会变小', 'Көрші бөлме кішірейеді',
                'Соседние комнаты станут меньше', 'Rooms next door get smaller',
                ky: 'Коңшу бөлмөлөр кичирейет',
                uz: 'Qoʻshni xonalar kichrayadi'),
            body: [
              ...shrink,
              '',
              tr3(
                  '要改的问题会多 $more 个（房间偏窄或偏小）。可以先改，之后随时撤销。',
                  'Түзететін мәселе $more көбейеді (бөлме тар не кіші). Өзгертіп, кейін кез келген уақытта болдырмауға болады.',
                  'Замечаний станет больше на $more (узкие или маленькие комнаты). Можно изменить и в любой момент отменить.',
                  '$more more issues to fix (rooms too narrow or small). You can change it and undo at any time.',
                  ky: 'Оңдоочу маселе $more көбөйөт (бөлмө тар же кичине). Өзгөртүп, каалаган убакта артка кайтарсаңыз болот.',
                  uz: 'Tuzatiladigan muammo $more taga koʻpayadi (xona tor yoki kichik). Oʻzgartirib, istalgan vaqtda bekor qilishingiz mumkin.'),
            ].join('\n'),
            cancel: tr3('不改了', 'Өзгертпеймін', 'Не менять', 'Keep as is',
                ky: 'Өзгөртпөйм', uz: 'Oʻzgartirmayman'),
            okKey: const Key('room-size-anyway'),
            ok: tr3(
                '仍然改', 'Бәрібір өзгерту', 'Всё равно изменить', 'Change anyway',
                ky: 'Баары бир өзгөртүү', uz: 'Baribir oʻzgartirish'));
        if (!go || !mounted) return;
      }
    }
    final result = action('ResizeRoom', args);
    if (result is! Applied) return;
    // Say what happened next door: the room that gave or took the space.
    final after = areas();
    final changes = [
      for (final r in floor.rooms)
        if (before[r.id] != null &&
            after[r.id] != null &&
            (after[r.id]! - before[r.id]!).abs() >= 0.1e6)
          '${roomLabel(r)} ${dec((before[r.id]! / 1e6).toStringAsFixed(1))} → ${dec((after[r.id]! / 1e6).toStringAsFixed(1))} m²'
    ];
    if (changes.isNotEmpty) {
      // What changed next door, with undo; asked first when it hurt.
      notify(changes.join(' · '), undo: undo);
      // And they are marked on the plan, as an issue would be.
      final shrunk = [
        for (final r in floor.rooms)
          if (before[r.id] != null &&
              after[r.id] != null &&
              before[r.id]! - after[r.id]! >= 0.1e6)
            ...derived.floors[floorIndex].base.roomGeometry
                .where((g) => g.id == r.id)
                .expand((g) => g.clearRects)
      ];
      if (shrunk.isNotEmpty) update(() => flash(shrunk));
    }
  }

  DrawingInput drawingInput({bool prices = true}) => DrawingInput(
      prices: prices,
      doc: history.present,
      derived: derived,
      roomName: displayRoomName,
      floorName: displayFloorName,
      openingLabel: openingLabel,
      book: priceBook,
      date: formatDay(DateTime.now()));

  /// The drawing set to look through, with the way to its PDF.
  Future<void> openDrawings() => pushPage<void>(
      context,
      (_) => DrawingsPage(
          sheets: (prices) => drawingSheets(drawingInput(prices: prices)),
          onExport: (prices) => exportDrawings(prices: prices)));

  /// Hands a made file over: downloaded on the web, shared on phones.
  Future<void> sendFile(Uint8List bytes, String mime, String filename) async {
    final file = XFile.fromData(bytes, mimeType: mime, name: filename);
    if (kIsWeb) return file.saveTo(filename);
    if (!mounted) return;
    final box = context.findRenderObject() as RenderBox?;
    await SharePlus.instance.share(ShareParams(
        files: [file],
        // On phones the name given to the file object is ignored.
        fileNameOverrides: [filename],
        sharePositionOrigin:
            box == null ? null : box.localToGlobal(Offset.zero) & box.size));
  }

  /// The drawing set as a PDF, or the current floor's plan as a PNG,
  /// downloaded on the web and shared on phones.
  Future<void> exportDrawings({bool png = false, bool prices = true}) async {
    await save();
    if (!mounted) return;
    final progress = ValueNotifier<String>(tr3(
        '正在准备图纸…',
        'Сызбалар дайындалып жатыр…',
        'Подготовка чертежей…',
        'Preparing drawings…',
        ky: 'Чиймелер даярдалууда…',
        uz: 'Chizmalar tayyorlanmoqda…'));
    final input = drawingInput(prices: prices);
    showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (context) => PopScope(
            canPop: false,
            child: AlertDialog(
                content: Row(children: [
              const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.5)),
              const SizedBox(width: 16),
              Expanded(
                  child: ValueListenableBuilder<String>(
                      valueListenable: progress,
                      builder: (context, text, _) => Text(text))),
            ]))));
    try {
      final bytes = png
          ? await buildPlanPng(input, floorIndex)
          : await buildDrawingPdf(input,
              onProgress: (done, total) => progress.value = tr3(
                  '正在绘制第 $done / $total 张图纸…',
                  '$done / $total сызба салынып жатыр…',
                  'Создаётся чертёж $done / $total…',
                  'Drawing sheet $done / $total…',
                  ky: 'Чийме барагы $done / $total…',
                  uz: 'Chizma varagʻi $done / $total…'));
      final base = exportBaseName(history.present.meta.name);
      final filename = png
          ? '$base ${displayFloorName(floor.name)}.png'
          : '$base ${tr3('图纸', 'сызбалар', 'чертежи', 'drawings', ky: 'чиймелер', uz: 'chizmalar')}.pdf';
      if (mounted) Navigator.of(context, rootNavigator: true).pop();
      await sendFile(bytes, png ? 'image/png' : 'application/pdf', filename);
    } catch (e, s) {
      FirebaseSetup.report(e, s, where: 'drawings.export');
      if (mounted) {
        Navigator.of(context, rootNavigator: true).maybePop();
        notify(tr3(
            '暂时无法生成图纸',
            'Сызбаларды қазір жасау мүмкін емес',
            'Сейчас не удаётся создать чертежи',
            "Can't create drawings right now",
            ky: 'Азыр чиймелерди түзүү мүмкүн эмес',
            uz: 'Hozir chizmalarni yaratib boʻlmaydi'));
      }
    } finally {
      progress.dispose();
    }
  }
}

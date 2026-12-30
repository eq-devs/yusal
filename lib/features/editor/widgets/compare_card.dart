import 'dart:async';
import 'package:flutter/material.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/service/storage/project_store.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/features/editor/widgets/editor_kit.dart';
import 'package:yusal/features/editor/engine/core/analysis/design_summary.dart';
import 'package:yusal/features/shared/motion/motion.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/service/firebase_setup.dart';
import 'package:yusal/service/funnel.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/editor/editor_parts.dart';

/// Schemes side by side, after the drafting page's layout comparison: save
/// a variant of this design, pick any other design, compare the figures.
extension CompareCardPart on HouseEditorState {
  Future<void> loadCompare(String id) async {
    try {
      final doc = await widget.store.openProject(id);
      if (mounted) {
        update(() {
          compareId = id;
          compareDoc = doc;
        });
      }
    } catch (e, s) {
      FirebaseSetup.report(e, s, where: 'compare.open');
      notify(tr3(
          '这个设计无法打开，请检查文件',
          'Жобаны ашу мүмкін емес, файлды тексеріңіз',
          'Не удалось открыть проект, проверьте файл',
          "Couldn't open the design; check the file",
          ky: 'Долбоорду ачуу мүмкүн болбоду; файлды текшериңиз',
          uz: 'Loyihani ochib boʻlmadi; faylni tekshiring'));
    }
  }

  Future<void> chooseCompare() async {
    List<ProjectEntry> others;
    try {
      others = (await widget.store.listProjects())
          .where((p) => p.id != widget.entry.id)
          .toList();
    } catch (e, s) {
      FirebaseSetup.report(e, s, where: 'compare.list');
      others = [];
    }
    if (!mounted) return;
    if (others.isEmpty) {
      notify(tr3(
          '还没有其他设计，可以先“复制为新方案”',
          'Басқа жоба жоқ, алдымен «Жаңа нұсқа ретінде көшіру»',
          'Других проектов пока нет, сначала выберите «Копировать как новый вариант»',
          'No other designs yet; first choose “Copy as a new option”',
          ky: 'Азырынча башка долбоорлор жок; адегенде «Жаңы вариант катары көчүрүү» дегенди тандаңыз',
          uz: 'Hozircha boshqa loyihalar yoʻq; avval “Yangi variant sifatida nusxalash” ni tanlang'));
      return;
    }
    final id = await showMotionSheet<String>(
        context: context,
        builder: (context) => SafeArea(
                child: ListView(shrinkWrap: true, children: [
              for (final p in others)
                ListTile(
                    contentPadding: tilePad,
                    title: Text(p.document.meta.name),
                    subtitle: Text(
                        '${dec((p.document.footprint.width / 1000).toString())} × ${dec((p.document.footprint.depth / 1000).toString())} $unitM'),
                    onTap: () => Navigator.pop(context, p.id))
            ])));
    if (id != null) await loadCompare(id);
  }

  /// Save a copy of this design as a new scheme and continue in it, with
  /// the original set up for comparison.
  Future<void> duplicateAsVariant() async {
    await save();
    final meta = history.present.meta;
    final existing = await widget.store
        .listProjects()
        .then((l) => l.map((p) => p.document.meta.name).toSet())
        .catchError((_) => <String>{});
    var n = 2;
    String name() =>
        '${meta.name} · ${tr3('方案', 'нұсқа', 'вариант', 'option', ky: 'вариант', uz: 'variant')} $n';
    while (existing.contains(name())) {
      n++;
    }
    final now = DateTime.now().toUtc().toIso8601String();
    final copy = composeDocument(
        Meta(name: name(), createdAt: now, updatedAt: now),
        extractDesignState(history.present));
    try {
      final id = await widget.store.createProject(copy);
      Funnel.designCreated(DesignSource.variant);
      if (!mounted) return;
      await Navigator.of(context).pushReplacement(MaterialPageRoute<void>(
          builder: (_) => HouseEditor(
              entry: ProjectEntry(id, copy),
              store: widget.store,
              compareWithId: widget.entry.id)));
    } catch (e, s) {
      FirebaseSetup.report(e, s, where: 'compare.save_variant');
      notify(tr3(
          '无法创建，请检查存储空间',
          'Жасау мүмкін емес, жадты тексеріңіз',
          'Не удалось создать, проверьте свободное место',
          "Couldn't create it; check free storage",
          ky: 'Түзүү мүмкүн болбоду; бош эстутумду текшериңиз',
          uz: 'Yaratib boʻlmadi; boʻsh xotirani tekshiring'));
    }
  }

  Future<void> openCompared() async {
    final id = compareId;
    final doc = compareDoc;
    if (id == null || doc == null) return;
    await save();
    if (!mounted) return;
    await Navigator.of(context).pushReplacement(MaterialPageRoute<void>(
        builder: (_) => HouseEditor(
            entry: ProjectEntry(id, doc),
            store: widget.store,
            compareWithId: widget.entry.id)));
  }

  Widget compareCard() {
    final other = compareDoc;
    final actions = Wrap(spacing: 8, runSpacing: 8, children: [
      Btn(
          label: tr3('复制为新方案', 'Жаңа нұсқа ретінде көшіру',
              'Копировать как новый вариант', 'Copy as a new option',
              ky: 'Жаңы вариант катары көчүрүү',
              uz: 'Yangi variant sifatida nusxalash'),
          icon: YIcons.copy,
          onPressed: duplicateAsVariant),
      Btn(
          label: other == null
              ? tr3('选择要对比的设计', 'Салыстыратын жобаны таңдау',
                  'Выбрать проект для сравнения', 'Pick a design to compare',
                  ky: 'Салыштыруу үчүн долбоор тандаңыз',
                  uz: 'Solishtirish uchun loyiha tanlang')
              : tr3('换一个', 'Басқасын таңдау', 'Выбрать другой', 'Pick another',
                  ky: 'Башкасын тандоо', uz: 'Boshqasini tanlash'),
          icon: YIcons.swap,
          onPressed: chooseCompare),
      if (other != null)
        Btn(
            label: tr3('打开它', 'Соны ашу', 'Открыть его', 'Open it',
                ky: 'Аны ачуу', uz: 'Uni ochish'),
            icon: YIcons.openExternal,
            onPressed: openCompared),
    ]);
    if (other == null) {
      return InfoCard(
          title: tr3('方案对比', 'Нұсқаларды салыстыру', 'Сравнение вариантов',
              'Compare options',
              ky: 'Варианттарды салыштыруу', uz: 'Variantlarni solishtirish'),
          children: [const SizedBox(height: 10), actions]);
    }
    final a = summarizeDesign(history.present, derived,
        nameOf: displayRoomName, floorName: (f) => displayFloorName(f.name));
    final b = summarizeDesign(other, deriveHouse(other),
        nameOf: displayRoomName, floorName: (f) => displayFloorName(f.name));
    String m(double mm) =>
        dec((mm / 1000).toStringAsFixed(mm % 1000 == 0 ? 0 : 1));
    String m2(double mm2) => '${dec((mm2 / 1e6).toStringAsFixed(1))} $unitM2';
    String list(List<String> names) =>
        names.isEmpty ? '—' : names.join(listSep);
    String spans(List<double> s) => s.isEmpty
        ? '—'
        : '${s.map((x) => dec((x / 1000).toStringAsFixed(1))).join(' / ')} $unitM';
    final rooms = <String>{...a.roomAreas.keys, ...b.roomAreas.keys}.toList();
    TableCellData cell(String v, {bool numeric = true}) =>
        TableCellData(v, numeric: numeric);
    final rows = <List<TableCellData>>[
      [
        TableCellData(tr3('入口一侧面宽', 'Кіреберіс жақтағы ені',
            'Ширина со стороны входа', 'Width on the entrance side',
            ky: 'Кире бериш тараптагы туурасы', uz: 'Kirish tomonidagi eni')),
        cell('${m(a.frontWidth)} $unitM'),
        cell('${m(b.frontWidth)} $unitM'),
      ],
      [
        TableCellData(tr3(
            '地块最小宽度（两侧各留 3 m）',
            'Учаскенің ең аз ені (екі жақтан 3 м)',
            'Минимальная ширина участка (по 3 м с каждой стороны)',
            'Minimum plot width (3 m on each side)',
            ky: 'Участоктун минималдуу туурасы (ар тараптан 3 м)',
            uz: 'Uchastkaning minimal eni (har tomondan 3 m)')),
        cell('${m(a.frontWidth + 6000)} $unitM'),
        cell('${m(b.frontWidth + 6000)} $unitM'),
      ],
      [
        TableCellData(tr3('建筑面积 / 外墙长度', 'Құрылыс ауданы / сыртқы қабырға',
            'Общая площадь / наружные стены', 'Total area / outer walls',
            ky: 'Жалпы аянт / сырткы дубалдар',
            uz: 'Umumiy maydon / tashqi devorlar')),
        cell('${m2(a.buildingArea)} / ${m(a.exteriorLength)} $unitM'),
        cell('${m2(b.buildingArea)} / ${m(b.exteriorLength)} $unitM'),
      ],
      for (final r in rooms)
        [
          TableCellData(r),
          cell(a.roomAreas[r] == null ? '—' : m2(a.roomAreas[r]!)),
          cell(b.roomAreas[r] == null ? '—' : m2(b.roomAreas[r]!)),
        ],
      [
        TableCellData(tr3('屋面板跨度', 'Жабын плитасының аралығы',
            'Пролёт плиты покрытия', 'Roof slab span',
            ky: 'Чатыр жабуусунун аралыгы', uz: 'Tom yopmasi oraligʻi')),
        cell(spans(a.spans)),
        cell(spans(b.spans)),
      ],
      [
        TableCellData(tr3(
            '卧室怎么进', 'Жатын бөлмеге кіру', 'Вход в спальни', 'Bedroom access',
            ky: 'Уктоочу бөлмөгө кирүү', uz: 'Yotoqxonaga kirish')),
        cell(
            a.bedroomsThroughLiving.isEmpty
                ? tr3('全部不穿过客厅', 'Қонақ бөлме арқылы емес', 'Не через гостиную',
                    'Not through the living room',
                    ky: 'Мейманкана аркылуу эмес', uz: 'Mehmonxona orqali emas')
                : '${list(a.bedroomsThroughLiving)} ${tr3('要穿过客厅', '— қонақ бөлме арқылы', '— через гостиную', '— through the living room', ky: '— мейманкана аркылуу', uz: '— mehmonxona orqali')}',
            numeric: false),
        cell(
            b.bedroomsThroughLiving.isEmpty
                ? tr3('全部不穿过客厅', 'Қонақ бөлме арқылы емес', 'Не через гостиную',
                    'Not through the living room',
                    ky: 'Мейманкана аркылуу эмес', uz: 'Mehmonxona orqali emas')
                : '${list(b.bedroomsThroughLiving)} ${tr3('要穿过客厅', '— қонақ бөлме арқылы', '— через гостиную', '— through the living room', ky: '— мейманкана аркылуу', uz: '— mehmonxona orqali')}',
            numeric: false),
      ],
      [
        TableCellData(tr3(
            '朝后院 / 露台的房间',
            'Аула / террасаға қарайтын бөлмелер',
            'Комнаты с окнами на задний двор / террасу',
            'Rooms with windows on the backyard / terrace',
            ky: 'Терезеси арткы короо / террасага караган бөлмөлөр',
            uz: 'Derazasi orqa hovli / terrasaga qaragan xonalar')),
        cell(list(a.backRooms), numeric: false),
        cell(list(b.backRooms), numeric: false),
      ],
      [
        TableCellData(tr3(
            '临街立面', 'Көше жақ қасбет', 'Уличный фасад', 'Street facade',
            ky: 'Көчө фасады', uz: 'Koʻcha fasadi')),
        cell(list(a.frontRooms), numeric: false),
        cell(list(b.frontRooms), numeric: false),
      ],
    ];
    return InfoCard(
        title: tr3('方案对比', 'Нұсқаларды салыстыру', 'Сравнение вариантов',
            'Compare options',
            ky: 'Варианттарды салыштыруу', uz: 'Variantlarni solishtirish'),
        children: [
          const SizedBox(height: 8),
          PlainTable(header: [
            '',
            history.present.meta.name,
            other.meta.name,
          ], highlightColumn: 1, rows: rows),
          const SizedBox(height: 10),
          actions,
        ]);
  }
}

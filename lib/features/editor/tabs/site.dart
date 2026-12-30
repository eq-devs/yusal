import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import 'package:yusal/features/shared/ui/widgets.dart' show confirmAlert;
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/widgets/editor_kit.dart';
import 'package:yusal/features/editor/engine/core/commands/extras_commands.dart';
import 'package:yusal/features/editor/engine/core/analysis/site_analysis.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';
import 'package:yusal/features/editor/engine/render2d/site_plan_painter.dart';
import 'package:yusal/features/shared/motion/motion.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/editor/editor_parts.dart';

/// The plot: where the house stands, the fence and gate, outbuildings,
/// the garden and the well, with the usual distances checked. Tap to
/// select, drag to move; the card edits sizes and names.
extension SiteTabPart on HouseEditorState {
  /// The plot as drawn, with the piece being dragged moved.
  SitePlan displaySite(SitePlan site) {
    final draft = siteDraft;
    if (draft == null) return site;
    if (selectedSiteId == '@house') {
      return site.copyWith(houseX: draft.x, houseY: draft.y);
    }
    return site.copyWith(items: [
      for (final i in site.items)
        i.id == selectedSiteId ? i.copyWith(x: draft.x, y: draft.y) : i
    ]);
  }

  String siteItemName(SiteItem i) => i.label ?? siteName(i.kind);

  /// The house or item under [p] (canvas pixels), buildings before areas.
  String? siteHit(SiteView v, Offset p) {
    final site = v.site;
    final w = v.world(p);
    final ordered = [
      ...site.items
    ]..sort((a, b) => (siteBuildings.contains(b.kind) || b.kind == SiteKind.gate
            ? 1
            : 0)
        .compareTo(
            siteBuildings.contains(a.kind) || a.kind == SiteKind.gate ? 1 : 0));
    final grow = 10 / v.scale;
    for (final i in ordered) {
      if (w.dx >= i.x - grow &&
          w.dx <= i.right + grow &&
          w.dy >= i.y - grow &&
          w.dy <= i.top + grow &&
          (siteBuildings.contains(i.kind) || i.kind == SiteKind.gate)) {
        return i.id;
      }
    }
    final house = houseOnPlot(history.present, site);
    if (house.contains(w.dx, w.dy)) return '@house';
    for (final i in ordered) {
      if (itemRect(i).contains(w.dx, w.dy)) return i.id;
    }
    return null;
  }

  Future<void> addSiteItem() async {
    final kind = await showMotionSheet<SiteKind>(
        context: context,
        builder: (context) => SafeArea(
                child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                        tr3('添加到院子', 'Аулаға қосу', 'Добавить во двор',
                            'Add to the yard',
                            ky: 'Короого кошуу', uz: 'Hovliga qoʻshish'),
                        style: const TextStyle(
                            fontSize: 18, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 12),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      for (final k in SiteKind.values)
                        Btn(
                            label: siteName(k),
                            icon: siteIcon(k),
                            onPressed: () => Navigator.pop(context, k)),
                    ]),
                  ]),
            )));
    if (kind == null || !mounted) return;
    final doc = history.present;
    final site = doc.extras.site ??
        defaultSitePlan(doc.footprint.width, doc.footprint.depth);
    final size = siteDefaults[kind]!;
    final house = houseOnPlot(doc, site);
    // Gates go on the street; the rest behind the house, at the advised
    // distance when there is one, else staggered so they do not stack.
    final gap = houseGaps[kind];
    final x = kind == SiteKind.gate
        ? (house.left + house.right) / 2 - size.$1 / 2 + 3000
        : (site.width - size.$1) / 2;
    final y = kind == SiteKind.gate
        ? 0.0
        : math.min(
            site.depth - size.$2 - 1000.0,
            house.top +
                (gap?.toDouble() ?? 3000 + 2500.0 * (site.items.length % 4)));
    final id = const Uuid().v4();
    action('AddSiteItem', {
      'id': id,
      'kind': kind,
      'x': (x / 100).round() * 100,
      'y': (math.max(0.0, y) / 100).round() * 100,
    });
    update(() => selectedSiteId = id);
  }

  Widget siteTab(bool wide) {
    final t = Tokens.of(context);
    final doc = history.present;
    final saved = doc.extras.site;
    if (saved == null) {
      return page([
        InfoCard(
            title: tr3(
                '宅基地与院子', 'Учаске және аула', 'Участок и двор', 'Site and yard',
                ky: 'Участок жана короо', uz: 'Uchastka va hovli'),
            children: [
              const SizedBox(height: 12),
              Align(
                  alignment: Alignment.centerLeft,
                  child: Btn(
                      label: tr3('设置宅基地', 'Учаскені баптау',
                          'Настроить участок', 'Set up the site',
                          ky: 'Участокту даярдоо', uz: 'Uchastkani sozlash'),
                      icon: YIcons.fence,
                      primary: true,
                      onPressed: () async {
                        final d = defaultSitePlan(
                            doc.footprint.width, doc.footprint.depth);
                        final w = await length(
                            tr3(
                                '宅基地宽 (临街)',
                                'Учаске ені (көше жақ)',
                                'Ширина участка (вдоль улицы)',
                                'Plot width (along the street)',
                                ky: 'Участоктун туурасы (көчө боюнча)',
                                uz: 'Uchastka eni (koʻcha boʻylab)'),
                            d.width);
                        if (w == null || !mounted) return;
                        final dd = await length(
                            tr3('宅基地进深', 'Учаске тереңдігі', 'Глубина участка',
                                'Plot depth',
                                ky: 'Участоктун тереңдиги',
                                uz: 'Uchastka chuqurligi'),
                            d.depth);
                        if (dd == null) return;
                        action('SetSite', {
                          'width': w,
                          'depth': dd,
                          'houseX': math.max(
                              0, ((w - doc.footprint.width) / 2).round()),
                          'houseY': math.min(
                              5000, math.max(0, dd - doc.footprint.depth)),
                        });
                      })),
            ]),
      ]);
    }
    final site = displaySite(saved);
    final checks = siteChecks(doc, nameOf: siteItemName);
    Widget sized(Widget child) => wide
        ? SizedBox(
            height: math.max(420.0, MediaQuery.sizeOf(context).height - 190),
            child: child)
        : AspectRatio(aspectRatio: 0.92, child: child);
    final canvas = Sheet(child: sized(LayoutBuilder(builder: (context, c) {
      final size = Size(c.maxWidth, c.maxHeight);
      final view = SiteView(site, size);
      return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (d) => update(() {
                selectedSiteId = siteHit(view, d.localPosition);
                siteHighlights = [];
              }),
          onPanStart: (d) {
            final hit = siteHit(view, d.localPosition);
            if (hit == null) return;
            final w = view.world(d.localPosition);
            final at = hit == '@house'
                ? Offset(saved.houseX.toDouble(), saved.houseY.toDouble())
                : saved.items
                    .where((i) => i.id == hit)
                    .map((i) => Offset(i.x.toDouble(), i.y.toDouble()))
                    .first;
            update(() {
              selectedSiteId = hit;
              siteDown = w - at;
              siteDraft = null;
            });
          },
          onPanUpdate: (d) {
            final grab = siteDown;
            if (grab == null) return;
            final w = view.world(d.localPosition) - grab;
            update(() => siteDraft =
                (x: (w.dx / 100).round() * 100, y: (w.dy / 100).round() * 100));
          },
          onPanEnd: (_) {
            final draft = siteDraft;
            final id = selectedSiteId;
            update(() {
              siteDraft = null;
              siteDown = null;
            });
            if (draft == null || id == null) return;
            if (id == '@house') {
              action('SetSite', {'houseX': draft.x, 'houseY': draft.y});
            } else {
              action('UpdateSiteItem',
                  {'siteItemId': id, 'x': draft.x, 'y': draft.y});
            }
          },
          child: CustomPaint(
              size: size,
              painter: SitePlanPainter(
                  doc: doc,
                  site: site,
                  tokens: t,
                  selected: selectedSiteId,
                  highlights: siteHighlights,
                  pulse: pulse)));
    })));
    final selectedItem =
        saved.items.where((i) => i.id == selectedSiteId).firstOrNull;
    Widget itemCard(SiteItem i) => InfoCard(
            titleWidget: Row(children: [
              Icon(siteIcon(i.kind), size: 18, color: t.ink),
              const SizedBox(width: 6),
              Flexible(
                  child: Text(siteItemName(i),
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w700))),
            ]),
            trailing: IconButton(
                tooltip: closeText,
                visualDensity: VisualDensity.compact,
                onPressed: () => update(() => selectedSiteId = null),
                icon: const Icon(YIcons.close, size: 18)),
            children: [
              KvGrid([
                Kv(
                    '${m2dp(i.width)} × ${m2dp(i.depth)}',
                    tr3('宽 × 深 (米)', 'Ені × тереңдігі (м)',
                        'Ширина × глубина (м)', 'Width × depth (m)',
                        ky: 'Туурасы × тереңдиги (м)',
                        uz: 'Eni × chuqurligi (m)'), onTap: () async {
                  final w = await length(
                      tr3('宽', 'Ені', 'Ширина', 'Width',
                          ky: 'Туурасы', uz: 'Eni'),
                      i.width);
                  if (w == null || !mounted) return;
                  final d = await length(
                      tr3('深', 'Тереңдігі', 'Глубина', 'Depth',
                          ky: 'Тереңдиги', uz: 'Chuqurligi'),
                      i.depth);
                  if (d == null) return;
                  action('UpdateSiteItem',
                      {'siteItemId': i.id, 'width': w, 'depth': d});
                }),
                Kv(
                    '${dec((i.width * i.depth / 1e6).toStringAsFixed(1))} $unitM2',
                    tr3('面积', 'Аудан', 'Площадь', 'Area',
                        ky: 'Аянт', uz: 'Maydon')),
                Kv(
                    '${m2dp(i.x)}, ${m2dp(i.y)}',
                    tr3(
                        '离左边界、离街道 (米)',
                        'Сол шекарадан, көшеден (м)',
                        'От левой границы, от улицы (м)',
                        'From the left boundary, from the street (m)',
                        ky: 'Сол чектен, көчөдөн (м)',
                        uz: 'Chap chegaradan, koʻchadan (m)'), onTap: () async {
                  final x = await length(
                      tr3('离左边界', 'Сол шекарадан', 'От левой границы',
                          'From the left boundary',
                          ky: 'Сол чектен', uz: 'Chap chegaradan'),
                      i.x);
                  if (x == null || !mounted) return;
                  final y = await length(
                      tr3('离街道', 'Көшеден', 'От улицы', 'From the street',
                          ky: 'Көчөдөн', uz: 'Koʻchadan'),
                      i.y);
                  if (y == null) return;
                  action(
                      'UpdateSiteItem', {'siteItemId': i.id, 'x': x, 'y': y});
                }),
              ]),
              Wrap(spacing: 8, runSpacing: 8, children: [
                Btn(
                    label: tr3(
                        '转 90°', '90° бұру', 'Повернуть на 90°', 'Rotate 90°',
                        ky: '90° буруу', uz: '90° burish'),
                    icon: YIcons.rotate,
                    onPressed: () =>
                        action('RotateSiteItem', {'siteItemId': i.id})),
                Btn(
                    label: tr3('名称', 'Атауы', 'Наименование', 'Name',
                        ky: 'Аталышы', uz: 'Nomi'),
                    icon: YIcons.edit,
                    onPressed: () async {
                      final v = await askText(
                          tr3('名称', 'Атауы', 'Наименование', 'Name',
                              ky: 'Аталышы', uz: 'Nomi'),
                          siteItemName(i));
                      if (v != null) {
                        action('UpdateSiteItem', {
                          'siteItemId': i.id,
                          'label': v.trim() == siteName(i.kind) ? '' : v.trim()
                        });
                      }
                    }),
                Btn(
                    label: deleteText,
                    icon: YIcons.delete,
                    danger: true,
                    onPressed: () {
                      update(() => selectedSiteId = null);
                      action('DeleteSiteItem', {'siteItemId': i.id});
                    }),
              ]),
            ]);
    final house = houseOnPlot(doc, saved);
    final plotCard = InfoCard(
        title: tr3('宅基地', 'Учаске', 'Участок', 'Site',
            ky: 'Участок', uz: 'Uchastka'),
        trailing: IconButton(
            tooltip: tr3(
                '删除宅基地', 'Учаскені жою', 'Удалить участок', 'Delete the site',
                ky: 'Участокту өчүрүү', uz: 'Uchastkani oʻchirish'),
            visualDensity: VisualDensity.compact,
            onPressed: () async {
              final ok = await confirmAlert(context,
                  body: tr3(
                      '删除宅基地和院子里的全部设施？可以撤销。',
                      'Учаске мен ауладағы барлық нысанды жою керек пе? Болдырмауға болады.',
                      'Удалить участок и все объекты во дворе? Действие можно отменить.',
                      'Delete the site and everything in the yard? You can undo this.',
                      ky: 'Участокту жана короодогу бардык нерсени өчүрөсүзбү? Муну артка кайтарса болот.',
                      uz: 'Uchastka va hovlidagi hamma narsa oʻchirilsinmi? Buni bekor qilish mumkin.'),
                  ok: deleteText);
              if (ok) {
                update(() => selectedSiteId = null);
                action('ClearSite', {});
              }
            },
            icon: const Icon(YIcons.delete, size: 18)),
        children: [
          KvGrid([
            Kv(
                '${m2dp(saved.width)} × ${m2dp(saved.depth)}',
                tr3('宽 × 进深 (米)', 'Ені × тереңдігі (м)', 'Ширина × глубина (м)',
                    'Width × depth (m)',
                    ky: 'Туурасы × тереңдиги (м)',
                    uz: 'Eni × chuqurligi (m)'), onTap: () async {
              final w = await length(
                  tr3(
                      '宅基地宽 (临街)',
                      'Учаске ені (көше жақ)',
                      'Ширина участка (вдоль улицы)',
                      'Plot width (along the street)',
                      ky: 'Участоктун туурасы (көчө боюнча)',
                      uz: 'Uchastka eni (koʻcha boʻylab)'),
                  saved.width);
              if (w == null || !mounted) return;
              final d = await length(
                  tr3('宅基地进深', 'Учаске тереңдігі', 'Глубина участка',
                      'Plot depth',
                      ky: 'Участоктун тереңдиги', uz: 'Uchastka chuqurligi'),
                  saved.depth);
              if (d == null) return;
              action('SetSite', {'width': w, 'depth': d});
            }),
            Kv('${dec((saved.width * saved.depth / 1e6).toStringAsFixed(0))} $unitM2 · ${dec((saved.width * saved.depth / 1e6 / 666.7).toStringAsFixed(2))} ${tr3('亩', 'му', 'му', 'mu', ky: 'му', uz: 'mu')}',
                tr3('占地', 'Аудан', 'Площадь', 'Area', ky: 'Аянт', uz: 'Maydon')),
            Kv(
                '${m2dp(house.left)}, ${m2dp(house.bottom)}',
                tr3(
                    '房子离左边界、离街道 (米)',
                    'Үй сол шекарадан, көшеден (м)',
                    'Дом: от левой границы, от улицы (м)',
                    'House: from the left boundary, from the street (m)',
                    ky: 'Үй: сол чектен, көчөдөн (м)',
                    uz: 'Uy: chap chegaradan, koʻchadan (m)'), onTap: () async {
              final x = await length(
                  tr3('房子离左边界', 'Үй сол шекарадан', 'Дом от левой границы',
                      'House from the left boundary',
                      ky: 'Үй сол чектен', uz: 'Uy chap chegaradan'),
                  saved.houseX);
              if (x == null || !mounted) return;
              final y = await length(
                  tr3('房子离街道', 'Үй көшеден', 'Дом от улицы',
                      'House from the street',
                      ky: 'Үй көчөдөн', uz: 'Uy koʻchadan'),
                  saved.houseY);
              if (y == null) return;
              action('SetSite', {'houseX': x, 'houseY': y});
            }),
            Kv(
                '${dec(siteBuildings.fold(0.0, (s, k) => s + (siteAreas(saved)[k] ?? 0)).toStringAsFixed(1))} $unitM2',
                tr3('附属建筑面积', 'Қосалқы құрылыс ауданы',
                    'Площадь вспомогательных построек', 'Outbuilding area',
                    ky: 'Курулуштун аянты', uz: 'Bino maydoni')),
          ]),
          Wrap(spacing: 8, runSpacing: 8, children: [
            Btn(
                label: tr3(
                    '添加设施', 'Нысан қосу', 'Добавить объект', 'Add an item',
                    ky: 'Нерсе кошуу', uz: 'Element qoʻshish'),
                icon: YIcons.add,
                primary: true,
                onPressed: addSiteItem),
            PillToggle(
                label: tr3('院墙', 'Қоршау', 'Забор', 'Fence',
                    ky: 'Тосмо', uz: 'Panjara'),
                selected: saved.fence,
                onChanged: (v) => action('SetSite', {'fence': v})),
          ]),
        ]);
    final checkCard = InfoCard(
        title:
            '${tr3('院子检查', 'Аула тексеруі', 'Проверка двора', 'Yard check', ky: 'Короону текшерүү', uz: 'Hovlini tekshirish')} · ${checks.length}',
        children: [
          if (checks.isEmpty)
            Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                    tr3('没有发现问题', 'Мәселе табылмады', 'Проблем не найдено',
                        'No problems found',
                        ky: 'Көйгөй табылган жок', uz: 'Muammo topilmadi'),
                    style: TextStyle(color: t.muted))),
          for (final c in checks)
            InkWell(
                onTap: () => locateOnSite(c.areas),
                child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                              width: 4,
                              height: 36,
                              margin: const EdgeInsets.only(right: 10),
                              decoration: BoxDecoration(
                                  color: levelColor(
                                      t, Level.values[c.level.index]),
                                  borderRadius: BorderRadius.circular(2))),
                          Expanded(
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                Text(
                                    tr3(c.title.$1, c.title.$2, c.title.$3,
                                        c.title.$4,
                                        ky: c.title.$5, uz: c.title.$6),
                                    style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600)),
                                Text(
                                    tr3(c.text.$1, c.text.$2, c.text.$3,
                                        c.text.$4,
                                        ky: c.text.$5, uz: c.text.$6),
                                    style: TextStyle(
                                        fontSize: 12,
                                        height: 1.45,
                                        color: t.muted)),
                              ])),
                        ]))),
          Note(tr3(
              '间距是乡村宅基地的常见建议 (厕所离房子 12 m、澡堂 8 m、水井离厕所和化粪池 20 m 等)，不代表当地审批要求。',
              'Арақашықтықтар — ауыл учаскесіне әдеттегі ұсыныс (дәретхана үйден 12 м, монша 8 м, құдық дәретхана мен септиктен 20 м т.б.), жергілікті рұқсат талабы емес.',
              'Расстояния — типовые рекомендации для сельского участка (туалет — 12 м от дома, баня — 8 м, колодец — 20 м от туалета и септика и т. д.), а не требования местных органов согласования.',
              'Distances are typical recommendations for a rural plot (toilet 12 m from the house, bathhouse 8 m, well 20 m from the toilet and septic tank, and so on), not requirements of your local approval authority.',
              ky: 'Аралыктар айылдык участок үчүн адаттагы сунуштар (даараткана үйдөн 12 м, мончо 8 м, кудук даараткана менен септиктен 20 м ж.б.), жергиликтүү бекитүүчү органдын талаптары эмес.',
              uz: 'Masofalar qishloq uchastkasi uchun odatiy tavsiyalar (hojatxona uydan 12 m, hammom 8 m, quduq hojatxona va septikdan 20 m va h.k.), mahalliy tasdiqlovchi organ talablari emas.')),
        ]);
    final side = [
      if (selectedItem != null) itemCard(selectedItem),
      if (selectedSiteId == '@house')
        InfoCard(
            title: doc.meta.name,
            subtitle: tr3(
                '拖动房子可在宅基地上移动，或点位置输入。',
                'Үйді сүйреп жылжытыңыз немесе орнын басып енгізіңіз.',
                'Перетащите дом, чтобы переместить его, или нажмите на положение и введите значения.',
                'Drag the house to move it, or tap the position and enter values.',
                ky: 'Үйдү жылдыруу үчүн сүйрөңүз же ордун басып, маанилерди киргизиңиз.',
                uz: 'Uyni surish uchun suring yoki joylashuviga bosib, qiymatlarni kiriting.'),
            children: const []),
      plotCard,
      checkCard,
    ];
    if (!wide) {
      return page([
        canvas,
        Text(
            tr3(
                '点选房子或设施，拖动移动。',
                'Үйді не нысанды таңдап, сүйреп жылжытыңыз.',
                'Выберите дом или объект и перетащите его.',
                'Pick the house or an item and drag it.',
                ky: 'Үйдү же нерсени тандап, сүйрөңүз.',
                uz: 'Uy yoki elementni tanlab, suring.'),
            style: TextStyle(fontSize: 12, color: t.muted)),
        ...side
      ]);
    }
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(
          child: ListView(padding: const EdgeInsets.all(12), children: [
        canvas,
        const SizedBox(height: 8),
        Text(
            tr3(
                '点选房子或设施，拖动移动。',
                'Үйді не нысанды таңдап, сүйреп жылжытыңыз.',
                'Выберите дом или объект и перетащите его.',
                'Pick the house or an item and drag it.',
                ky: 'Үйдү же нерсени тандап, сүйрөңүз.',
                uz: 'Uy yoki elementni tanlab, suring.'),
            style: TextStyle(fontSize: 12, color: t.muted)),
      ])),
      SizedBox(
          width: 380,
          child: ListView(padding: const EdgeInsets.all(12), children: [
            for (final w in side) ...[w, const SizedBox(height: 12)]
          ])),
    ]);
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:yusal/constant/theme.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/engine/core/analysis/design_summary.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/render2d/floor_plan_painter.dart';
import 'package:yusal/features/editor/engine/render2d/furniture_names.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';
import 'package:yusal/features/editor/repository/price_repository.dart';
import 'package:yusal/features/projects/pages/house_home.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/shared/motion/motion.dart';
import 'package:yusal/features/shell/widgets/my_home.dart' show sizeLine;
import 'package:yusal/features/shell/widgets/my_house.dart';
import 'package:yusal/localization/l10n.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/storage/project_store.dart';

/// Two of my designs side by side: their plans, what each costs, how big
/// it is and how it is laid out. The other one can be changed or opened.
class ComparePage extends ConsumerStatefulWidget {
  const ComparePage({super.key, required this.list, required this.first});
  final DesignList list;

  /// The design it was opened from, on the left.
  final ProjectEntry first;

  @override
  ConsumerState<ComparePage> createState() => _ComparePageState();
}

class _ComparePageState extends ConsumerState<ComparePage> {
  late String? _otherId = _others.firstOrNull?.id;

  List<ProjectEntry> get _others => [
        for (final p in widget.list.projects)
          if (p.id != widget.first.id) p
      ];

  Future<void> _swap() async {
    final id = await showMotionSheet<String>(
        context: context,
        builder: (context) => SafeArea(
                child: ListView(shrinkWrap: true, children: [
              for (final p in _others)
                ListTile(
                    key: Key('compare-pick-${p.id}'),
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: YSpace.gutter),
                    title: Text(p.document.meta.name),
                    subtitle: Text(sizeLine(p.document)),
                    trailing:
                        p.id == _otherId ? const Icon(YIcons.check) : null,
                    onTap: () => Navigator.pop(context, p.id))
            ])));
    if (id != null && mounted) setState(() => _otherId = id);
  }

  @override
  Widget build(BuildContext context) {
    watchLang(context);
    final t = YTokens.of(context);
    final others = _others;
    final other =
        others.where((p) => p.id == _otherId).firstOrNull ?? others.firstOrNull;
    final a = _Side.of(widget.first.document, ref);
    final b = other == null ? null : _Side.of(other.document, ref);
    String m(double mm) =>
        '${dec((mm / 1000).toStringAsFixed(mm % 1000 == 0 ? 0 : 1))} $unitM';
    String through(_Side s) => s.summary.bedroomsThroughLiving.isEmpty
        ? tr3('全部不穿过客厅', 'Қонақ бөлме арқылы емес', 'Не через гостиную',
            'Not through the living room',
            ky: 'Мейманкана аркылуу эмес', uz: 'Mehmonxona orqali emas')
        : tr3('要穿过客厅', 'Қонақ бөлме арқылы', 'Через гостиную',
            'Through the living room',
            ky: 'Мейманкана аркылуу', uz: 'Mehmonxona orqali');
    String count(int n) =>
        tr3('$n 间', '$n бөлме', 'Комнат: $n', n == 1 ? '1 room' : '$n rooms',
            ky: '$n бөлмө', uz: '$n xona');

    /// One figure of both; [better] says which side to mark, when the
    /// two differ and one is plainly the better.
    Widget row(String key, String label, String Function(_Side) value,
        {int Function(_Side, _Side)? better}) {
      final mark = b == null || better == null ? 0 : better(a, b);
      Widget cell(_Side? s, bool good) => Expanded(
          child: Text(s == null ? '—' : value(s),
              style: YText.bodyStrong.copyWith(
                  color: good ? t.ok : t.ink, fontFeatures: YText.tabular)));
      return Padding(
          key: Key('compare-$key'),
          padding: const EdgeInsets.symmetric(vertical: 12),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: YText.caption.copyWith(color: t.muted)),
            const SizedBox(height: 2),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              cell(a, mark < 0),
              const SizedBox(width: 16),
              cell(b, mark > 0),
            ]),
          ]));
    }

    Widget plan(ProjectEntry? p) => Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          AspectRatio(
              aspectRatio: 1.1,
              child: DecoratedBox(
                  decoration: BoxDecoration(
                      color: t.surface,
                      borderRadius: BorderRadius.circular(YRadius.card)),
                  child: p == null
                      ? null
                      : Padding(
                          padding: const EdgeInsets.all(12),
                          child: _Plan(doc: p.document)))),
          const SizedBox(height: 8),
          Text(p?.document.meta.name ?? '—',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: YText.body.copyWith(color: t.ink)),
        ]));

    return Scaffold(
        appBar: AppBar(
            title: Text(tr3('方案对比', 'Нұсқаларды салыстыру',
                'Сравнение вариантов', 'Compare options',
                ky: 'Варианттарды салыштыруу',
                uz: 'Variantlarni solishtirish'))),
        body: ListView(
            padding:
                const EdgeInsets.fromLTRB(YSpace.gutter, 8, YSpace.gutter, 24),
            children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                plan(widget.first),
                const SizedBox(width: 16),
                plan(other),
              ]),
              const SizedBox(height: 8),
              row(
                  'cost',
                  tr3('造价', 'Құны', 'Стоимость', 'Cost',
                      ky: 'Баасы', uz: 'Narxi'),
                  (s) => s.total == null
                      ? '—'
                      : '≈ ${shortAmount(s.total!)} ${currencySymbol(s.currency)}',
                  // Totals in two currencies are not comparable.
                  better: (x, y) => x.total == null ||
                          y.total == null ||
                          x.currency != y.currency
                      ? 0
                      : x.total!.compareTo(y.total!)),
              Divider(height: 1, color: t.line),
              row(
                  'area',
                  tr3('建筑面积', 'Құрылыс ауданы', 'Общая площадь', 'Total area',
                      ky: 'Жалпы аянт', uz: 'Umumiy maydon'),
                  (s) =>
                      '${dec((s.summary.buildingArea / 1e6).toStringAsFixed(0))} $unitM2'),
              Divider(height: 1, color: t.line),
              row(
                  'walls',
                  tr3('外墙长度', 'Сыртқы қабырға', 'Наружные стены', 'Outer walls',
                      ky: 'Сырткы дубалдар', uz: 'Tashqi devorlar'),
                  (s) => m(s.summary.exteriorLength)),
              Divider(height: 1, color: t.line),
              row(
                  'front',
                  tr3('入口一侧面宽', 'Кіреберіс жақтағы ені',
                      'Ширина со стороны входа', 'Width on the entrance side',
                      ky: 'Кире бериш тараптагы туурасы',
                      uz: 'Kirish tomonidagi eni'),
                  (s) => m(s.summary.frontWidth)),
              Divider(height: 1, color: t.line),
              row(
                  'bedrooms',
                  tr3('卧室怎么进', 'Жатын бөлмеге кіру', 'Вход в спальни',
                      'Bedroom access',
                      ky: 'Уктоочу бөлмөгө кирүү', uz: 'Yotoqxonaga kirish'),
                  through,
                  better: (x, y) =>
                      (x.summary.bedroomsThroughLiving.isEmpty ? 0 : 1) -
                      (y.summary.bedroomsThroughLiving.isEmpty ? 0 : 1)),
              Divider(height: 1, color: t.line),
              row(
                  'back',
                  tr3('朝后院的房间', 'Аулаға қарайтын бөлмелер',
                      'Комнаты с окнами во двор', 'Rooms facing the backyard',
                      ky: 'Короого караган бөлмөлөр',
                      uz: 'Hovliga qaragan xonalar'),
                  (s) => count(s.summary.backRooms.length)),
            ]),
        bottomNavigationBar: other == null
            ? null
            : SafeArea(
                minimum: const EdgeInsets.fromLTRB(
                    YSpace.gutter, 8, YSpace.gutter, 12),
                child: Row(children: [
                  if (others.length > 1) ...[
                    Expanded(
                        child: OutlinedButton(
                            key: const Key('compare-swap'),
                            style: OutlinedButton.styleFrom(
                                minimumSize: const Size(0, 52)),
                            onPressed: _swap,
                            child: Text(tr3(
                                '换一个', 'Басқасы', 'Другой', 'Another',
                                ky: 'Башкасы', uz: 'Boshqasi')))),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                      child: FilledButton(
                          key: const Key('compare-open'),
                          style: FilledButton.styleFrom(
                              minimumSize: const Size(0, 52)),
                          onPressed: () {
                            Navigator.of(context).pop();
                            widget.list.open(other);
                          },
                          child: Text(tr3(
                              '打开它', 'Соны ашу', 'Открыть его', 'Open it',
                              ky: 'Аны ачуу', uz: 'Uni ochish')))),
                ])));
  }
}

/// What one design brings to the comparison, worked out once a build.
class _Side {
  const _Side(this.summary, this.total, this.currency);
  final DesignSummary summary;
  final double? total;
  final Currency currency;

  static _Side of(HouseDocument doc, WidgetRef ref) {
    final book = priceBookOf(ref, doc.extras.cost, languageCurrency);
    final e = HouseFigures.of(doc, book: book)?.estimate;
    return _Side(
        summarizeDesign(doc, deriveHouse(doc), nameOf: roomLabel),
        e == null || e.total <= 0 ? null : e.total,
        e?.currency ?? languageCurrency);
  }
}

/// The ground floor's plan, small and without its words.
class _Plan extends StatelessWidget {
  const _Plan({required this.doc});
  final HouseDocument doc;

  @override
  Widget build(BuildContext context) {
    final floor = deriveHouse(doc).floors.first;
    final rooms = doc.floors.first.rooms;
    final w = doc.footprint.width.toDouble();
    final d = doc.footprint.depth.toDouble();
    // Drawn at the size the painter keeps its margins for, then fitted.
    return FittedBox(
        child: SizedBox.fromSize(
            size: w >= d
                ? Size(512, 96 + 416 * d / w)
                : Size(96 + 416 * w / d, 512),
            child: CustomPaint(
                painter: FloorPlanPainter(floor.base, const {},
                    {for (final r in rooms) r.id: roomColors[r.type]!},
                    openings: floor.openings,
                    stairs: floor.stairs,
                    showDimensions: false,
                    tokens: Tokens.of(context),
                    northAngleDeg: doc.footprint.northAngleDeg))));
  }
}

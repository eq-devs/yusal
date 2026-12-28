import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/editor_parts.dart';
import 'package:yusal/features/editor/engine/core/analysis/block_layout.dart';
import 'package:yusal/features/editor/engine/core/analysis/house_analysis.dart';
import 'package:yusal/features/editor/engine/core/analysis/linear_cut.dart';
import 'package:yusal/features/editor/engine/core/analysis/roof_sheets.dart';
import 'package:yusal/features/editor/engine/core/analysis/roof_timber.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/editor/widgets/editor_kit.dart';
import 'package:yusal/service/settings/settings.dart';

const _figures = [FontFeature.tabularFigures()];

/// The drawings under a product: every sheet on its slope, every length on
/// its bar, every block in its wall. They show the same plans the list is
/// bought by.
extension CostLayoutsPart on HouseEditorState {
  String _m(num mm) => '${dec((mm / 1000).toStringAsFixed(2))} $unitM';
  String get _times => '×';

  Widget _cap(String text, {Key? key}) => Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Text(text,
          key: key,
          style: TextStyle(
              fontSize: 14,
              color: Tokens.of(context).muted,
              fontFeatures: _figures)));

  /// Chooses one of [names]; [what] remembers it.
  Widget _pick(String what, List<String> names, int at) => names.length < 2
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: fadeRow([
            for (final (i, n) in names.indexed)
              Btn(
                  key: ValueKey('$what-$i'),
                  label: n,
                  selected: i == at,
                  onPressed: () => update(() => costSeen[what] = i))
          ]));

  int _seen(String what, int count) =>
      count == 0 ? 0 : (costSeen[what] ?? 0).clamp(0, count - 1);

  /// The roof's sheets: a slope at a time, and what to order by length.
  List<Widget> sheetLayout() {
    final plan = roofSheets(history.present);
    if (plan == null || plan.count == 0) return const [];
    final t = Tokens.of(context);
    final at = _seen('face', plan.faces.length);
    final f = plan.faces[at];
    final cut = f.sheets.where((s) => s.cut).length;
    return [
      pageHeading(tr3('排版', 'Орналасуы', 'Раскладка', 'Layout',
          ky: 'Жайгашуусу', uz: 'Joylashuvi')),
      _pick('face', [
        for (final (i, x) in plan.faces.indexed)
          '${i + 1} · ${houseSideName(x.face.side)} ${x.sheets.length}'
      ], at),
      _Drawing(
          key: const Key('layout-sheets'),
          width: f.face.width,
          height: f.face.rise,
          label: tr3(
              '${houseSideName(f.face.side)}坡面，${f.sheets.length} 张，其中 $cut 张要裁',
              '${houseSideName(f.face.side)} беткейі, ${f.sheets.length} парақ, $cut кесіледі',
              'Скат: ${houseSideName(f.face.side)}, листов ${f.sheets.length}, с подрезкой $cut',
              '${houseSideName(f.face.side)} slope, ${f.sheets.length} sheets, $cut to trim',
              ky: '${houseSideName(f.face.side)} бети, ${f.sheets.length} барак, $cut кесилет',
              uz: '${houseSideName(f.face.side)} nishab, ${f.sheets.length} list, $cut kesiladi'),
          paint: (c, map, scale) {
            final outline = Path();
            for (final p in f.face.pieces) {
              outline.addPolygon([for (final q in p) map(q.u, q.v)], true);
            }
            c
              ..drawPath(outline, Paint()..color = softFill(t))
              ..save()
              ..clipPath(outline);
            for (final s in f.sheets) {
              final r = Rect.fromPoints(
                  map(s.u, s.v), map(s.u + s.width, s.v + s.length));
              if (s.cut) _hatch(c, r, t.line);
              c.drawRect(
                  r,
                  Paint()
                    ..style = PaintingStyle.stroke
                    ..color = t.muted);
            }
            c.restore();
            for (final h in f.face.holes) {
              c.drawPath(
                  Path()..addPolygon([for (final q in h) map(q.u, q.v)], true),
                  Paint()..color = t.panel);
            }
            c.drawPath(
                outline,
                Paint()
                  ..style = PaintingStyle.stroke
                  ..strokeWidth = 1.5
                  ..color = t.ink);
            // Numbers only where they can be read.
            for (final s in f.sheets) {
              final r = Rect.fromPoints(
                  map(s.u, s.v), map(s.u + s.width, s.v + s.length));
              if (r.width < 16 || r.height < 14) continue;
              _write(c, '${s.number}', r.center, t.ink);
            }
          }),
      if (cut > 0) _hatchKey(tr3('要裁', 'кесіледі', 'подрезать', 'to trim',
          ky: 'кесилет', uz: 'kesiladi')),
      for (final e in plan.order.entries)
        factRow(_m(e.key), '$_times ${e.value}'),
      factRow(
          tr3('搭接', 'Айқасу', 'Нахлёсты', 'Laps', ky: 'Кайчылаш', uz: 'Ustma-ust'),
          '${dec(plan.lapped.toStringAsFixed(1))} $unitM2'),
      factRow(tr3('裁掉', 'Кесілетіні', 'Обрезки', 'Cut away', ky: 'Кесилгени', uz: 'Kesib tashlanadi'),
          '${dec(plan.wasted.toStringAsFixed(1))} $unitM2'),
    ];
  }

  String timberName(String key) => switch (key) {
        'rafter' => tr3('椽子', 'Сырғауыл', 'Стропила', 'Rafters',
            ky: 'Устундар', uz: 'Stropila'),
        'hip' => tr3('脊檩和斜梁', 'Жота мен қыр бөренелері',
            'Конёк и накосные', 'Ridge and hips',
            ky: 'Кыр жана жантайма устундар', uz: 'Konyok va qirralar'),
        'plate' => tr3('檐檩', 'Мауэрлат', 'Мауэрлат', 'Wall plates',
            ky: 'Мауэрлат', uz: 'Mauerlat'),
        'counter' => tr3('顺水条', 'Контробрешётка', 'Контробрешётка',
            'Counter battens',
            ky: 'Контробрешётка', uz: 'Kontrobreshyotka'),
        _ => tr3('挂瓦条', 'Обрешётка', 'Обрешётка', 'Battens',
            ky: 'Обрешётка', uz: 'Obreshyotka'),
      };

  /// How to saw the roof's timber: bars cut the same way are one row.
  List<Widget> timberLayout() {
    final roof = roofTimber(history.present);
    if (roof == null || roof.groups.isEmpty) return const [];
    final t = Tokens.of(context);
    final at = _seen('timber', roof.groups.length);
    final g = roof.groups[at];
    final ways = <String, (CutBar, int)>{};
    for (final b in g.plan.bars) {
      final way = '${b.stock}:${b.cuts.map((c) => c.length).join(',')}';
      ways[way] = (b, (ways[way]?.$2 ?? 0) + 1);
    }
    final longest = g.plan.bars.fold(0, (m, b) => math.max(m, b.stock));
    // The pieces that could not be cut, by length: said, never joined.
    final odd = <int, int>{};
    for (final n in g.plan.impossible) {
      odd[n.length] = (odd[n.length] ?? 0) + 1;
    }
    return [
      pageHeading(tr3('下料', 'Кесу', 'Раскрой', 'Cutting',
          ky: 'Кесүү', uz: 'Kesish')),
      _pick('timber', [
        for (final x in roof.groups) '${timberName(x.key)} ${x.section}'
      ], at),
      for (final (b, n) in ways.values)
        Semantics(
            label:
                '$n $_times ${_m(b.stock)}: ${b.cuts.map((c) => _m(c.length)).join(' + ')}',
            excludeSemantics: true,
            child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(children: [
                  SizedBox(
                      width: MediaQuery.textScalerOf(context).scale(44),
                      child: Text('$n $_times',
                          style: TextStyle(
                              fontSize: 15,
                              color: t.ink,
                              fontFeatures: _figures))),
                  Expanded(
                      child: SizedBox(
                          height: 30,
                          child: CustomPaint(
                              painter: _BarPainter(b, longest, t,
                                  MediaQuery.textScalerOf(context))))),
                ]))),
      for (final e in g.plan.order.entries)
        factRow(_m(e.key), '$_times ${e.value}'),
      if (g.plan.offcut > 0)
        factRow(tr3('还能用的余料', 'Жарайтын қалдық', 'Годные остатки',
            'Offcuts to keep', ky: 'Жарай турган калдык', uz: 'Yaroqli qoldiq'),
            _m(g.plan.offcut)),
      for (final e in odd.entries)
        warnLine(tr3(
            '${e.value} 根长 ${_m(e.key)}，现有长度做不出。请订更长的料，或让设计师定接头。',
            '${e.value} дана ${_m(e.key)}: бұл ұзындықтан шықпайды. Ұзынырақ ағаш алыңыз не жалғауды жобалаушы шешсін.',
            '${e.value} шт. по ${_m(e.key)}: из этой длины не выходит. Закажите длиннее или решите стык с проектировщиком.',
            '${e.value} pieces of ${_m(e.key)} do not come out of this stock. Order longer, or have the designer settle a joint.',
            ky: '${e.value} даана ${_m(e.key)}: бул узундуктан чыкпайт. Узунураак алыңыз же туташууну долбоорчу чечсин.',
            uz: '${e.value} dona ${_m(e.key)}: bu uzunlikdan chiqmaydi. Uzunroq oling yoki ulashni loyihachi hal qilsin.')),
      if (!g.plan.proven && g.plan.feasible)
        _cap(tr3('这样切够用，不一定是最省的。', 'Бұлай кесу жетеді, бірақ ең үнемдісі болмауы мүмкін.',
            'Такого раскроя хватает; возможно, есть экономнее.',
            'This cutting is enough; a thriftier one may exist.',
            ky: 'Мындай кесүү жетет, бирок эң үнөмдүүсү болбошу мүмкүн.',
            uz: 'Bunday kesish yetadi; balki tejamlirogʻi bordir.')),
    ];
  }

  /// A wall laid block by block; [key] says which block the page is about.
  List<Widget> blockLayout(String key) {
    final doc = history.present;
    final cost = doc.extras.cost;
    final unit = switch (key) {
      'blockAerated' => MasonryUnit.aerated,
      'blockCinder' => MasonryUnit.cinder,
      _ => MasonryUnit.brick,
    };
    final walls = [
      for (final outside in [true, false])
        if ((outside ? cost.outerUnit : cost.innerUnit) == unit)
          for (final w in laidWallsOf(doc, derived, exterior: outside))
            (outside, w)
    ];
    if (walls.isEmpty) return const [];
    final at = _seen('wall', walls.length);
    final ref = walls[at].$2.wall.segment.ref;
    final lay = wallLayout(doc, derived, ref);
    if (lay == null) return const [];
    final t = Tokens.of(context);
    return [
      pageHeading(tr3('排砖', 'Қалау', 'Кладка', 'Laying', ky: 'Калоо', uz: 'Terish')),
      _pick('wall', [
        for (final (i, (outside, w)) in walls.indexed)
          '${outside ? tr3('外', 'сырт', 'нар.', 'out', ky: 'сырт', uz: 'tash') : tr3('内', 'іш', 'вн.', 'in', ky: 'ич', uz: 'ich')} ${i + 1} · ${_m(w.length)}'
      ], at),
      _Drawing(
          key: const Key('layout-blocks'),
          width: lay.length,
          height: lay.height,
          label: tr3(
              '整块 ${lay.whole}，切块 ${lay.cut}',
              'бүтін ${lay.whole}, кесілген ${lay.cut}',
              'целых ${lay.whole}, резаных ${lay.cut}',
              '${lay.whole} whole, ${lay.cut} cut',
              ky: 'бүтүн ${lay.whole}, кесилген ${lay.cut}',
              uz: 'butun ${lay.whole}, kesilgan ${lay.cut}'),
          paint: (c, map, scale) {
            final edge = Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = math.min(1, scale * 40)
              ..color = t.muted;
            for (final course in lay.courses) {
              for (final b in course.blocks) {
                final r = Rect.fromPoints(map(b.u, course.z),
                    map(b.u + b.length, course.z + course.height));
                c.drawRect(r, Paint()..color = softFill(t));
                if (!b.whole) _hatch(c, r, t.muted);
                c.drawRect(r, edge);
              }
            }
          }),
      if (lay.cut > 0) _hatchKey(tr3('切块', 'кесілген', 'резаные', 'cut',
          ky: 'кесилген', uz: 'kesilgan')),
      factRow(tr3('整块', 'Бүтін', 'Целые', 'Whole', ky: 'Бүтүн', uz: 'Butun'),
          '${lay.whole * lay.leaves}'),
      factRow(tr3('切块', 'Кесілген', 'Резаные', 'Cut', ky: 'Кесилген', uz: 'Kesilgan'),
          '${lay.cut * lay.leaves}'),
      factRow(
          tr3('这面墙要拆用', 'Осы қабырғаға кетеді', 'Уйдёт на эту стену',
              'This wall takes', ky: 'Бул дубалга кетет', uz: 'Bu devorga ketadi'),
          '${lay.mothers} ${unitName('pcs')}'),
    ];
  }

  Widget _hatchKey(String name) {
    final t = Tokens.of(context);
    return Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Row(children: [
          SizedBox(
              width: 20,
              height: 14,
              child: CustomPaint(painter: _HatchPainter(t.muted))),
          const SizedBox(width: 8),
          Text(name, style: TextStyle(fontSize: 14, color: t.muted)),
        ]));
  }
}

void _hatch(Canvas c, Rect r, Color color) {
  final p = Paint()
    ..color = color
    ..strokeWidth = 1;
  c
    ..save()
    ..clipRect(r);
  for (var x = r.left - r.height; x < r.right; x += 6) {
    c.drawLine(Offset(x, r.bottom), Offset(x + r.height, r.top), p);
  }
  c.restore();
}

void _write(Canvas c, String text, Offset at, Color color, [TextScaler? s]) {
  final p = TextPainter(
      text: TextSpan(
          text: text,
          style: TextStyle(
              fontFamily: fontBody,
              fontFamilyFallback: bodyFallback,
              fontSize: 11,
              color: color,
              fontFeatures: _figures)),
      textScaler: s ?? TextScaler.noScaling,
      textDirection: TextDirection.ltr)
    ..layout();
  p
    ..paint(c, at - Offset(p.width / 2, p.height / 2))
    ..dispose();
}

class _HatchPainter extends CustomPainter {
  const _HatchPainter(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    _hatch(canvas, Offset.zero & size, color);
    canvas.drawRect(
        Offset.zero & size,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = color);
  }

  @override
  bool shouldRepaint(_HatchPainter old) => old.color != color;
}

typedef _Paint = void Function(
    Canvas c, Offset Function(double u, double v) map, double scale);

/// A flat thing [width] × [height] mm, drawn to the width there is, its
/// bottom down; two fingers bring it nearer.
class _Drawing extends StatelessWidget {
  const _Drawing(
      {super.key,
      required this.width,
      required this.height,
      required this.label,
      required this.paint});
  final double width;
  final double height;
  final String label;
  final _Paint paint;
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        if (width <= 0 || height <= 0) return const SizedBox.shrink();
        final scale = math.min(c.maxWidth / width, 320 / height);
        return Semantics(
            image: true,
            label: label,
            child: SizedBox(
                height: height * scale + 4,
                child: InteractiveViewer(
                    maxScale: 8,
                    // A page of rows scrolls under one finger.
                    panEnabled: false,
                    child: CustomPaint(
                        size: Size(c.maxWidth, height * scale + 4),
                        painter: _FlatPainter(this, scale)))));
      });
}

class _FlatPainter extends CustomPainter {
  _FlatPainter(this.d, this.scale);
  final _Drawing d;
  final double scale;
  @override
  void paint(Canvas canvas, Size size) {
    final left = (size.width - d.width * scale) / 2;
    d.paint(
        canvas,
        (u, v) => Offset(left + u * scale, size.height - 2 - v * scale),
        scale);
  }

  @override
  bool shouldRepaint(_FlatPainter old) => true;
}

class _BarPainter extends CustomPainter {
  _BarPainter(this.bar, this.longest, this.t, this.scaler);
  final CutBar bar;
  final int longest;
  final Tokens t;
  final TextScaler scaler;
  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / longest;
    final whole = Rect.fromLTWH(0, 0, bar.stock * k, size.height);
    // What is left after the cuts.
    _hatch(canvas, whole, t.line);
    for (final c in bar.cuts) {
      final r = Rect.fromLTWH(c.at * k, 0, c.length * k, size.height);
      canvas
        ..drawRect(r, Paint()..color = t.panel)
        ..drawRect(r, Paint()..color = softFill(t))
        ..drawRect(
            r,
            Paint()
              ..style = PaintingStyle.stroke
              ..color = t.muted);
      final text = dec((c.length / 1000).toStringAsFixed(2));
      if (r.width > scaler.scale(30)) {
        _write(canvas, text, r.center, t.ink, scaler);
      }
    }
    canvas.drawRect(
        whole,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = t.ink);
  }

  @override
  bool shouldRepaint(_BarPainter old) =>
      old.bar != bar || old.t != t || old.longest != longest;
}

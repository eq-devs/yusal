import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:yusal/features/editor/cost/goods_picture.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/service/haptics/haptic.dart';

/// What the price pages are set in: each stage has its own ground and ink,
/// and on it pictures of what is bought, big numbers and no boxes.

const stageFigures = [FontFeature.tabularFigures()];

/// The colours of a price page.
@immutable
class StageLook {
  const StageLook(this.bg, this.ink);
  final Color bg;
  final Color ink;

  Color get soft => Color.lerp(ink, bg, 0.2)!;
  Color get line => Color.lerp(bg, ink, 0.2)!;
  bool get dark => bg.computeLuminance() < 0.3;

  static StageLook of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<StageScope>()!.look;

  /// The whole house, on a table in the dark.
  static const home = StageLook(Color(0xff191614), Color(0xfffbf6ee));

  /// The numbers of the stages on it.
  static const point = Color(0xffff8a3d);

  /// By the key of the stage: earth, clay, plaster, sky, evening, water,
  /// tile, grass.
  static const stages = {
    'prep': StageLook(Color(0xffd9c08c), Color(0xff2a200d)),
    'found': StageLook(Color(0xff5b3a27), Color(0xfffdf1e4)),
    'walls': StageLook(Color(0xffe4ddd0), Color(0xff221f1a)),
    'roof': StageLook(Color(0xffa9c3d3), Color(0xff11212b)),
    'openings': StageLook(Color(0xff1f2742), Color(0xfff1f2fb)),
    'mep': StageLook(Color(0xff15393d), Color(0xffecf6f4)),
    'finish': StageLook(Color(0xffdba58a), Color(0xff2e170d)),
    'site': StageLook(Color(0xffb7c795), Color(0xff1d2610)),
  };
}

class StageScope extends InheritedWidget {
  const StageScope({super.key, required this.look, required super.child});
  final StageLook look;
  @override
  bool updateShouldNotify(StageScope old) => old.look != look;
}

/// Words so large that a row can no longer hold them side by side.
bool stageLarge(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(1) > 1.3;

/// One thing a stage takes: bought, or done for a price.
@immutable
class StageItem {
  const StageItem(
      {required this.id,
      required this.product,
      this.detail = '',
      required this.name,
      this.note = '',
      required this.count,
      required this.unit,
      required this.amount,
      required this.money,
      this.priced = true,
      this.done = false,
      this.group = '',
      this.uses = const {},
      this.onTap});
  final String id;

  /// The key of the product, or of the line it is.
  final String product;
  final String detail;
  final String name;
  final String note;
  final String count;
  final String unit;
  final double amount;

  /// [amount] as it is written, or that nobody has a price for it.
  final String money;
  final bool priced;

  /// All of it is bought.
  final bool done;

  /// The heading it stands under, and the lines of the estimate it is for.
  final String group;
  final Set<String> uses;
  final VoidCallback? onTap;
}

/// The three numbers of a size: 600×200×270.
List<int> sizesOf(String detail) => [
      for (final m in RegExp(r'\d+').allMatches(detail)) int.parse(m.group(0)!)
    ];

/// The picture of [product], or null where there is none.
String? goodsPhoto(String product, [String detail = '']) {
  final size = sizesOf(detail);
  int at(int i) => i < size.length ? size[i] : 0;
  return switch (product) {
    'concrete' => 'concrete',
    'rebar' => at(0) >= 12
        ? 'bar12'
        : at(0) >= 8
            ? 'bar8'
            : 'bar6',
    'tieWire' => 'wire',
    'gravel' => 'gravel',
    'formBoard' => 'form',
    'xps' => 'xps',
    'bitumenRoll' || 'roofRoll' => 'bitumen',
    'blockAerated' => at(2) >= 200 ? 'block270' : 'block120',
    'glue' => 'glue',
    'sand' => 'sand',
    'crushedStone' => 'stone',
    'insulation' => 'insul',
    'adhesive' => 'adhesive',
    'dowel' || 'timberBracket' => 'dowel',
    'mesh' => 'mesh',
    'render' => 'render',
    'timber' => at(1) >= 200 || size.isEmpty
        ? 'beam'
        : at(0) <= 30
            ? 'board'
            : 'timber',
    'roofMembrane' || 'vaporBarrier' || 'sealTape' => 'membrane',
    'roofSheet' || 'profiledSheet' || 'seamSheet' => 'sheet',
    'facadePaint' => 'facade',
    'ridgeCap' || 'vergeTrim' || 'valley' => 'ridge',
    'gutter' => 'gutter',
    'downpipe' || 'drainPipe' => 'drain',
    'screw' || 'roofNails' => 'screw',
    'woodProtect' => 'protect',
    'wool' => 'wool',
    'window' => at(0) < 900
        ? 'win06'
        : at(0) < 1350
            ? 'win12'
            : at(0) < 1650
                ? 'win15'
                : at(0) < 2000
                    ? 'win17'
                    : 'win24',
    'doorEntry' || 'doorOuter' => 'entry',
    'doorInt' => 'doorin',
    'foam' => 'foam',
    'plaster' => 'plaster',
    'putty' => 'putty',
    'primer' => 'primer',
    'paint' => 'paint',
    'screed' => 'screed',
    'tile' => 'tile',
    'tileGlue' => 'tileGlue',
    'laminate' => 'laminate',
    'skirting' => 'skirting',
    'waterPipe' => 'pipe',
    'heatPipe' => 'heat',
    'cable' => 'cable',
    'radiator' => 'radiator',
    'boiler' => 'boiler',
    'elecPoint' => 'outlet',
    'sanitary' => 'toilet',
    'blind' => 'stairs2',
    'stair' => 'stairs',
    _ => null,
  };
}

/// The picture of what is bought. Its name stands beside it.
class StagePhoto extends StatelessWidget {
  const StagePhoto(this.product, {super.key, this.detail = '', this.size = 72});
  final String product;
  final String detail;
  final double size;

  @override
  Widget build(BuildContext context) =>
      GoodsPicture(product, detail: detail, size: size);
}

/// The press of anything on these pages: felt at once.
class StageTap extends StatelessWidget {
  const StageTap({super.key, this.onTap, required this.child, this.radius = 14});
  final VoidCallback? onTap;
  final Widget child;
  final double radius;

  @override
  Widget build(BuildContext context) => onTap == null
      ? child
      : Semantics(
          button: true,
          child: InkWell(
              borderRadius: BorderRadius.circular(radius),
              onTap: () {
                Haptic.tick();
                onTap!();
              },
              child: child));
}

/// A number and its unit, the number as large as it matters.
class StageCount extends StatelessWidget {
  const StageCount(this.item, {super.key, this.size = 20, this.unitSize = 14});
  final StageItem item;
  final double size;
  final double unitSize;

  @override
  Widget build(BuildContext context) => FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerStart,
      child: Text.rich(
          TextSpan(children: [
            TextSpan(
                text: item.count,
                style: TextStyle(
                    fontSize: size,
                    fontWeight: FontWeight.w700,
                    letterSpacing: size > 26 ? -0.02 * size : 0)),
            TextSpan(text: '\u00a0${item.unit}', style: TextStyle(fontSize: unitSize)),
          ]),
          maxLines: 1,
          style: TextStyle(
              height: 1.2,
              color: StageLook.of(context).ink,
              fontFeatures: stageFigures)));
}

class _Money extends StatelessWidget {
  const _Money(this.item, {this.strong = false});
  final StageItem item;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final k = StageLook.of(context);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      if (item.done) ...[
        Icon(YIcons.checkCircle, size: 15, color: k.ink),
        const SizedBox(width: 4),
      ] else if (!item.priced) ...[
        Icon(YIcons.warning, size: 14, color: k.ink),
        const SizedBox(width: 4),
      ],
      Flexible(
          child: Text(item.money,
              style: TextStyle(
                  fontSize: strong ? 16 : 14,
                  fontWeight:
                      strong || !item.priced ? FontWeight.w600 : FontWeight.w400,
                  color: strong || !item.priced ? k.ink : k.soft,
                  fontFeatures: stageFigures))),
    ]);
  }
}

/// A name in a narrow place: it goes on to the next line between words and
/// gets smaller before a word is broken in two.
class StageWords extends StatelessWidget {
  const StageWords(this.text,
      {super.key, required this.style, this.align = TextAlign.start});
  final String text;
  final TextStyle style;
  final TextAlign align;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
      builder: (context, box) => Text(text,
          textAlign: align,
          style: style.copyWith(
              fontSize: style.fontSize! *
                  wordFit(
                      text,
                      DefaultTextStyle.of(context).style.merge(style),
                      MediaQuery.textScalerOf(context),
                      box.maxWidth))));
}

/// How much smaller [text] is written for its longest word to go into
/// [width] whole.
double wordFit(String text, TextStyle style, TextScaler scaler, double width) {
  var longest = 0.0;
  for (final word in text.split(RegExp(r'[ \-]'))) {
    final p = TextPainter(
        text: TextSpan(text: word, style: style),
        textScaler: scaler,
        textDirection: TextDirection.ltr)
      ..layout();
    longest = math.max(longest, p.width + 1);
    p.dispose();
  }
  return longest > width ? math.max(0.7, width / longest) : 1;
}

/// Picture, name and size, how many, how much.
class StageRow extends StatelessWidget {
  const StageRow(this.item, {super.key, this.picture = true});
  final StageItem item;
  final bool picture;

  @override
  Widget build(BuildContext context) {
    final k = StageLook.of(context);
    final large = stageLarge(context);
    final words = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          StageWords(item.name,
              style: TextStyle(
                  fontSize: 16,
                  height: 1.25,
                  fontWeight: FontWeight.w600,
                  color: k.ink)),
          if (item.note.isNotEmpty)
            Text(item.note, style: TextStyle(fontSize: 14, color: k.soft)),
          if (large) ...[
            StageCount(item),
            _Money(item),
          ],
        ]);
    return StageTap(
        key: ValueKey('stage-item-${item.id}'),
        onTap: item.onTap,
        child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 74),
            child: Padding(
                padding: EdgeInsetsDirectional.only(
                    start: picture ? 10 : 20, end: 20, top: 2, bottom: 2),
                child: Row(children: [
                  if (picture) ...[
                    StagePhoto(item.product, detail: item.detail),
                    const SizedBox(width: 8),
                  ],
                  Expanded(child: words),
                  if (!large) ...[
                    const SizedBox(width: 10),
                    Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        mainAxisSize: MainAxisSize.min,
                        children: [StageCount(item), _Money(item)]),
                  ],
                ]))));
  }
}

/// The few things a stage is really about, large, two beside each other.
class StageTiles extends StatelessWidget {
  const StageTiles(this.items, {super.key, this.size = 150});
  final List<StageItem> items;
  final double size;

  @override
  Widget build(BuildContext context) {
    final k = StageLook.of(context);
    if (items.length == 1 || stageLarge(context)) {
      return Column(children: [for (final i in items) StageRow(i)]);
    }
    return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: LayoutBuilder(builder: (context, box) {
          final wide = box.maxWidth / 2;
          return Wrap(runSpacing: 22, children: [
            for (final i in items)
              SizedBox(
                  width: wide,
                  child: StageTap(
                      key: ValueKey('stage-item-${i.id}'),
                      onTap: i.onTap,
                      child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Center(
                                    child: StagePhoto(i.product,
                                        detail: i.detail,
                                        size: math.min(size, wide - 12))),
                                StageCount(i, size: 32, unitSize: 16),
                                StageWords(i.name,
                                    style: TextStyle(
                                        fontSize: 16,
                                        height: 1.25,
                                        fontWeight: FontWeight.w600,
                                        color: k.ink)),
                                if (i.note.isNotEmpty)
                                  Text(i.note,
                                      style: TextStyle(
                                          fontSize: 14, color: k.soft)),
                                const SizedBox(height: 4),
                                _Money(i, strong: true),
                              ])))),
          ]);
        }));
  }
}

/// The small things, three beside each other.
class StageThree extends StatelessWidget {
  const StageThree(this.items, {super.key});
  final List<StageItem> items;

  @override
  Widget build(BuildContext context) {
    final k = StageLook.of(context);
    if (items.length < 3 || stageLarge(context)) {
      return Column(children: [for (final i in items) StageRow(i)]);
    }
    return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: LayoutBuilder(builder: (context, box) {
          final wide = box.maxWidth / 3;
          return Wrap(runSpacing: 18, children: [
            for (final i in items)
              SizedBox(
                  width: wide,
                  child: StageTap(
                      key: ValueKey('stage-item-${i.id}'),
                      onTap: i.onTap,
                      child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: Column(children: [
                            StagePhoto(i.product,
                                detail: i.detail, size: 84),
                            StageCount(i),
                            StageWords(i.name,
                                align: TextAlign.center,
                                style: TextStyle(
                                    fontSize: 15,
                                    height: 1.2,
                                    fontWeight: FontWeight.w600,
                                    color: k.ink)),
                            if (i.note.isNotEmpty)
                              Text(i.note,
                                  textAlign: TextAlign.center,
                                  style:
                                      TextStyle(fontSize: 13.5, color: k.soft)),
                            _Money(i),
                          ])))),
          ]);
        }));
  }
}

/// What a wall or a floor is made up of, each thing beside its own layer.
/// The picture is only drawn for the layers it shows.
class StageLayers extends StatelessWidget {
  const StageLayers(this.items, {super.key, required this.picture});
  final List<StageItem> items;
  final String picture;

  /// Where each layer is in its picture, from the top, of 180 across; and
  /// how high the picture is.
  static const _at = {
    'ground': (
      350.0,
      {
        'concrete': 58.0,
        'xps': 109.0,
        'bitumenRoll': 155.0,
        'sand': 200.0,
        'crushedStone': 252.0
      }
    ),
    'wallin': (
      350.0,
      {'plaster': 109.0, 'primer': 172.0, 'putty': 235.0, 'paint': 298.0}
    ),
    'wallout': (
      470.0,
      {
        'adhesive': 113.0,
        'insulation': 174.0,
        'dowel': 234.0,
        'mesh': 293.0,
        'render': 353.0,
        'facadePaint': 412.0
      }
    ),
  };

  /// The order the layers of [picture] lie in.
  static List<String> order(String picture) => _at[picture]!.$2.keys.toList();

  @override
  Widget build(BuildContext context) {
    final k = StageLook.of(context);
    final (high, places) = _at[picture]!;
    final got = {for (final i in items) i.product};
    final whole = items.length == places.length &&
        got.length == places.length &&
        got.containsAll(places.keys);
    if (!whole || stageLarge(context)) {
      return Column(children: [for (final i in items) StageRow(i)]);
    }
    return LayoutBuilder(builder: (context, box) {
      final wide = math.min(190.0, box.maxWidth * 0.46);
      final s = wide / 180;
      final ys = places.values.toList();
      return SizedBox(
          height: high * s + 6,
          child: Stack(children: [
            Positioned(
                left: 14,
                top: 0,
                width: wide,
                height: high * s,
                child: Image.asset('assets/goods/$picture.webp',
                    excludeFromSemantics: true,
                    fit: BoxFit.fill)),
            for (final (n, y) in ys.indexed)
              if (items.firstWhere((i) => i.product == places.keys.elementAt(n))
                  case final i)
                Positioned(
                    left: 14 + wide + 2,
                    right: 12,
                    top: y * s -
                        (n + 1 < ys.length ? ys[n + 1] - y : y - ys[n - 1]) *
                            s /
                            2,
                    height: (n + 1 < ys.length ? ys[n + 1] - y : y - ys[n - 1]) *
                        s,
                    child: StageTap(
                        key: ValueKey('stage-item-${i.id}'),
                        onTap: i.onTap,
                        child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            child: Center(
                                child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: SizedBox(
                                        width: box.maxWidth - wide - 44,
                                        child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              FittedBox(
                                                  fit: BoxFit.scaleDown,
                                                  child: Text(i.name,
                                                  maxLines: 1,
                                                  style: TextStyle(
                                                      fontSize: 15,
                                                      height: 1.25,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      color: k.ink))),
                                              Row(
                                                  mainAxisAlignment:
                                                      MainAxisAlignment
                                                          .spaceBetween,
                                                  children: [
                                                    Flexible(
                                                        child: StageCount(i,
                                                            size: 18)),
                                                    const SizedBox(width: 6),
                                                    Flexible(
                                                        child: FittedBox(
                                                            fit: BoxFit
                                                                .scaleDown,
                                                            child: _Money(i))),
                                                  ]),
                                            ]))))))),
          ]));
    });
  }
}

/// A heading and what is under it in all.
class StageHead extends StatelessWidget {
  const StageHead(this.text, {super.key, this.sum = ''});
  final String text;
  final String sum;

  @override
  Widget build(BuildContext context) {
    final k = StageLook.of(context);
    return Padding(
        padding: const EdgeInsets.fromLTRB(20, 34, 20, 10),
        child: Semantics(
            header: true,
            child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.end,
                spacing: 12,
                children: [
                  Text(text,
                      style: TextStyle(
                          fontSize: 20,
                          height: 1.25,
                          fontWeight: FontWeight.w700,
                          color: k.ink)),
                  if (sum.isNotEmpty)
                    Text(sum,
                        style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                            color: k.ink,
                            fontFeatures: stageFigures)),
                ])));
  }
}

/// Something to know about a page, that opens.
class StageNotice extends StatelessWidget {
  const StageNotice(
      {super.key,
      required this.icon,
      required this.text,
      this.value = '',
      required this.onTap});
  final IconData icon;
  final String text;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final k = StageLook.of(context);
    final style =
        TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: k.ink);
    return Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
        child: Material(
            color: Color.lerp(k.bg, k.ink, 0.12),
            borderRadius: BorderRadius.circular(14),
            clipBehavior: Clip.antiAlias,
            child: StageTap(
                onTap: onTap,
                child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 8),
                        child: Row(children: [
                          Icon(icon, size: 18, color: k.ink),
                          const SizedBox(width: 10),
                          Expanded(
                              child: Wrap(
                                  alignment: WrapAlignment.spaceBetween,
                                  spacing: 10,
                                  children: [
                                Text(text, style: style),
                                if (value.isNotEmpty)
                                  Text(value,
                                      style: style.copyWith(
                                          fontFeatures: stageFigures)),
                              ])),
                          const SizedBox(width: 6),
                          Icon(YIcons.chevronRight, size: 16, color: k.soft),
                        ]))))));
  }
}

/// A line of a page with its value, that may open.
class StageFact extends StatelessWidget {
  const StageFact(this.name, this.value,
      {super.key, this.onTap, this.strong = false, this.action});
  final String name;
  final String value;
  final VoidCallback? onTap;
  final bool strong;

  /// Stands after the name.
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final k = StageLook.of(context);
    return StageTap(
        onTap: onTap,
        radius: 8,
        child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Row(children: [
              Expanded(
                  child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 12,
                      children: [
                    Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 12,
                        children: [
                          Text(name,
                              style: TextStyle(
                                  fontSize: strong ? 20 : 16,
                                  fontWeight: strong
                                      ? FontWeight.w700
                                      : FontWeight.w400,
                                  color: k.ink)),
                          if (action != null) action!,
                        ]),
                    if (value.isNotEmpty)
                      Text(value,
                          style: TextStyle(
                              fontSize: strong ? 26 : 17,
                              fontWeight:
                                  strong ? FontWeight.w700 : FontWeight.w600,
                              color: k.ink,
                              fontFeatures: stageFigures)),
                  ])),
              if (onTap != null) ...[
                const SizedBox(width: 6),
                Icon(YIcons.chevronRight, size: 16, color: k.soft),
              ],
            ])));
  }
}

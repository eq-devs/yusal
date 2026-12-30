import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/shared/motion/motion.dart';

/// The pieces the quotation is set in: lines between rows, no boxes.
const quoteFigures = [FontFeature.tabularFigures()];

/// Said in the colour of what is pointed out, dark enough to be read.
Color quoteAccent(Tokens t) => t.dark ? t.accent : const Color(0xffB24705);

bool _large(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(1) > 1.3;

/// One line of the quotation: what, how many, how much.
class QuoteRow extends StatelessWidget {
  const QuoteRow(
      {super.key,
      required this.name,
      this.note = '',
      this.number,
      this.share,
      this.amount = '',
      this.value = '',
      this.onTap,
      this.on,
      this.faint = false,
      this.low = false,
      this.more = false,
      this.less = false,
      this.warn = false,
      this.arrow = false,
      this.icon});
  final String name;
  final String note;

  /// The stage's number, the same as on the house.
  final int? number;

  /// How long its bar is, 0 to 1.
  final double? share;
  final String amount;
  final String value;
  final VoidCallback? onTap;

  /// Whether it is picked, where one of the rows can be.
  final bool? on;
  final bool faint;

  /// A line under the rows, of what they do not list.
  final bool low;

  /// Asks for the rest of the rows.
  final bool more;
  final bool less;
  final bool warn;
  final bool arrow;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final large = _large(context);
    final ink = on ?? false
        ? quoteAccent(t)
        : more
            ? quoteAccent(t)
            : faint || low
                ? t.muted
                : t.ink;
    final title = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(name,
              style: TextStyle(
                  fontSize: 16,
                  height: 1.25,
                  fontWeight: more || (on ?? false)
                      ? FontWeight.w600
                      : FontWeight.w400,
                  color: ink)),
          if (note.isNotEmpty)
            Text(note,
                style: TextStyle(
                    fontSize: 13,
                    height: 1.25,
                    color: t.muted,
                    fontFeatures: quoteFigures)),
        ]);
    final figures = [
      if (share != null && !large)
        ExcludeSemantics(
            child: SizedBox(
                width: MediaQuery.sizeOf(context).width < 350 ? 40 : 64,
                height: 6,
                child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: FractionallySizedBox(
                        widthFactor: share!.clamp(0.02, 1.0),
                        child: DecoratedBox(
                            decoration: BoxDecoration(
                                color: Tokens.mix(t.ink, 0.3, t.bg),
                                borderRadius: BorderRadius.circular(3)),
                            child: const SizedBox.expand()))))),
      if (amount.isNotEmpty)
        Text(amount,
            style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: faint ? t.muted : t.ink,
                fontFeatures: quoteFigures)),
      if (value.isNotEmpty)
        ConstrainedBox(
            constraints: BoxConstraints(minWidth: large ? 0 : 68),
            child: Text(value,
                textAlign: TextAlign.end,
                style: TextStyle(
                    fontSize: faint ? 14 : 16,
                    fontWeight:
                        number != null && !faint ? FontWeight.w600 : FontWeight.w400,
                    color: warn
                        ? t.warnText
                        : less
                            ? t.ok
                            : faint
                                ? t.muted
                                : t.ink,
                    fontFeatures: quoteFigures))),
      if (icon != null) Icon(icon, size: 16, color: t.muted),
      if (arrow) Icon(YIcons.chevronRight, size: 16, color: t.muted),
    ];
    return MergeSemantics(
        child: Semantics(
            button: onTap != null,
            selected: on,
            child: InkWell(
                onTap: onTap == null
                    ? null
                    : () {
                        Haptic.tick();
                        onTap!();
                      },
                child: DecoratedBox(
                    decoration: BoxDecoration(
                        border: low
                            ? null
                            : Border(bottom: BorderSide(color: t.line))),
                    child: ConstrainedBox(
                        constraints: BoxConstraints(
                            minHeight: onTap != null || !low ? 46 : 36),
                        child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 5),
                            child: Row(children: [
                              if (number != null) ...[
                                QuoteNumber(number!, faint: faint),
                                const SizedBox(width: 12),
                              ],
                              Expanded(
                                  child: large
                                      ? Wrap(
                                          alignment: WrapAlignment.spaceBetween,
                                          crossAxisAlignment:
                                              WrapCrossAlignment.center,
                                          spacing: 12,
                                          children: [
                                              title,
                                              Wrap(
                                                  spacing: 12,
                                                  crossAxisAlignment:
                                                      WrapCrossAlignment.center,
                                                  children: figures),
                                            ])
                                      : Row(children: [
                                          Expanded(child: title),
                                          for (final f in figures) ...[
                                            const SizedBox(width: 12),
                                            f
                                          ],
                                        ])),
                            ])))))));
  }
}

/// A stage's number in its circle.
class QuoteNumber extends StatelessWidget {
  const QuoteNumber(this.number, {super.key, this.faint = false});
  final int number;
  final bool faint;

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.5);
    final size = scaler.scale(24);
    return Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: faint ? t.line : t.muted, width: 1.5)),
        child: Text('$number',
            textScaler: scaler,
            style: TextStyle(
                fontSize: 13,
                height: 1,
                fontWeight: FontWeight.w600,
                color: faint ? t.muted : t.ink,
                fontFeatures: quoteFigures)));
  }
}

/// Two readings of the same total.
class QuoteTabs extends StatelessWidget {
  const QuoteTabs(
      {super.key,
      required this.at,
      required this.names,
      required this.keys,
      required this.onChanged});
  final int at;
  final List<String> names;
  final List<String> keys;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return DecoratedBox(
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: t.line))),
        child: Wrap(spacing: 22, children: [
          for (final (i, name) in names.indexed)
            Semantics(
                button: true,
                selected: at == i,
                child: InkWell(
                    key: ValueKey(keys[i]),
                    onTap: at == i
                        ? null
                        : () {
                            Haptic.tick();
                            onChanged(i);
                          },
                    child: AnimatedContainer(
                        duration: Motion.reduced(context)
                            ? Duration.zero
                            : Motion.fast,
                        constraints:
                            const BoxConstraints(minHeight: 44, minWidth: 44),
                        padding: const EdgeInsets.only(top: 11, bottom: 9),
                        decoration: BoxDecoration(
                            border: Border(
                                bottom: BorderSide(
                                    width: 2,
                                    color: at == i
                                        ? t.ink
                                        : t.ink.withValues(alpha: 0)))),
                        child: Text(name,
                            style: TextStyle(
                                fontSize: 16,
                                height: 1.25,
                                fontWeight:
                                    at == i ? FontWeight.w600 : FontWeight.w400,
                                color: at == i ? t.ink : t.muted))))),
        ]));
  }
}

/// Something to know about the whole of it, that opens.
class QuoteNotice extends StatelessWidget {
  const QuoteNotice(
      {super.key,
      required this.icon,
      required this.text,
      this.value = '',
      this.less = false,
      this.warn = false,
      required this.onTap});
  final IconData icon;
  final String text;
  final String value;
  final bool less;
  final bool warn;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 4),
        child: Semantics(
            button: true,
            child: Material(
                color: Tokens.mix(warn ? t.warn : t.ink,
                    warn ? (t.dark ? 0.2 : 0.14) : 0.06, t.bg),
                borderRadius: BorderRadius.circular(14),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                    onTap: () {
                      Haptic.tick();
                      onTap();
                    },
                    child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 8),
                            child: Row(children: [
                              Icon(icon,
                                  size: 18, color: warn ? t.warnText : t.ink),
                              const SizedBox(width: 10),
                              Expanded(
                                  child: Wrap(
                                      alignment: WrapAlignment.spaceBetween,
                                      spacing: 10,
                                      children: [
                                    Text(text,
                                        style: TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.w600,
                                            color: t.ink)),
                                    if (value.isNotEmpty)
                                      Text(value,
                                          style: TextStyle(
                                              fontSize: 16,
                                              fontWeight: FontWeight.w600,
                                              color: less ? t.ok : t.ink,
                                              fontFeatures: quoteFigures)),
                                  ])),
                              const SizedBox(width: 6),
                              Icon(YIcons.chevronRight,
                                  size: 16, color: t.muted),
                            ])))))));
  }
}

/// The rows under the house. Each page is read from where it was left, and
/// says how far it is read.
class QuotePage extends StatefulWidget {
  const QuotePage(
      {super.key,
      required this.start,
      required this.onRead,
      this.goTo,
      required this.padding,
      required this.children});
  final double start;
  final ValueChanged<double> onRead;

  /// Told to when the rows are to come into sight from under the house.
  final Listenable? goTo;
  final EdgeInsets padding;
  final List<Widget> children;

  @override
  State<QuotePage> createState() => _QuotePageState();
}

class _QuotePageState extends State<QuotePage> {
  late final _at = ScrollController(
      initialScrollOffset: widget.start, keepScrollOffset: false);

  @override
  void initState() {
    super.initState();
    _at.addListener(_say);
    widget.goTo?.addListener(_go);
    WidgetsBinding.instance.addPostFrameCallback((_) => _say());
  }

  void _say() {
    if (mounted && _at.hasClients) widget.onRead(_at.offset);
  }

  void _go() {
    if (!mounted || !_at.hasClients) return;
    final to = math.min(_at.position.maxScrollExtent,
        _at.position.viewportDimension * 0.45);
    if (Motion.reduced(context)) {
      _at.jumpTo(to);
    } else {
      _at.animateTo(to, duration: Motion.enter, curve: Curves.easeOutCubic);
    }
  }

  @override
  void dispose() {
    widget.goTo?.removeListener(_go);
    _at.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListView(
      key: const PageStorageKey('quote-rows'),
      controller: _at,
      padding: widget.padding,
      children: widget.children);
}

typedef QuoteStop = ({String id, int number, String name, double amount, String said});

/// The whole price in one line: a length for each stage, as long as what it
/// costs, in the order they are built. A finger along it builds the house.
class QuoteRail extends StatelessWidget {
  const QuoteRail(
      {super.key,
      required this.stops,
      required this.at,
      required this.label,
      required this.whole,
      required this.onChanged});
  static const height = 50.0;

  /// What is paid little for is still wide enough to be found.
  static const least = 14.0;
  static const _side = 20.0;
  final List<QuoteStop> stops;

  /// The stage the house is built up to; -1 for the whole of it.
  final int at;
  final String label;

  /// How the whole of it is read out.
  final String whole;
  final ValueChanged<int> onChanged;

  /// Where each stage begins and ends along [width].
  static List<(double, double)> spans(List<double> amounts, double width) {
    if (amounts.isEmpty) return const [];
    final all = amounts.fold(0.0, (s, v) => s + math.max(0.0, v));
    final floor = math.min(least, width / amounts.length);
    final free = width - floor * amounts.length;
    var x = 0.0;
    return [
      for (final v in amounts)
        (
          x,
          x += floor +
              (all <= 0 ? free / amounts.length : free * math.max(0.0, v) / all)
        )
    ];
  }

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    if (stops.isEmpty) return const SizedBox.shrink();
    final here = at < 0 ? null : stops[at];
    void to(int i) {
      final next = i.clamp(0, stops.length - 1);
      if (next == at) return;
      Haptic.tick();
      onChanged(next);
    }

    final still = Motion.reduced(context);
    return ColoredBox(
        color: t.bg,
        child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: _side),
            child: Semantics(
                container: true,
                slider: true,
                label: label,
                value: here == null ? whole : '${here.name}, ${here.said}',
                increasedValue:
                    at + 1 < stops.length ? stops[at + 1].name : null,
                decreasedValue: at > 0 ? stops[at - 1].name : null,
                onIncrease: at + 1 < stops.length ? () => to(at + 1) : null,
                onDecrease: at > 0 ? () => to(at - 1) : null,
                child: ExcludeSemantics(
                    child: LayoutBuilder(builder: (context, c) {
                  final parts =
                      spans([for (final s in stops) s.amount], c.maxWidth);
                  int of(Offset p) {
                    final i = parts.indexWhere((s) => p.dx < s.$2);
                    return i < 0 ? stops.length - 1 : i;
                  }

                  return GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapUp: (d) => to(of(d.localPosition)),
                      onHorizontalDragStart: (d) => to(of(d.localPosition)),
                      onHorizontalDragUpdate: (d) => to(of(d.localPosition)),
                      child: Stack(children: [
                        for (final (i, s) in stops.indexed) ...[
                          Positioned(
                              key: ValueKey('rail-${s.id}'),
                              left: parts[i].$1,
                              width: math.max(0, parts[i].$2 - parts[i].$1 - 2),
                              top: i == at ? 6 : 9,
                              height: i == at ? 18 : 12,
                              child: AnimatedContainer(
                                  duration:
                                      still ? Duration.zero : Motion.fast,
                                  decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(3),
                                      color: i == at
                                          ? t.accent
                                          : at < 0 || i < at
                                              ? Tokens.mix(t.ink, 0.42, t.bg)
                                              : Tokens.mix(
                                                  t.ink, 0.14, t.bg)))),
                          if (parts[i].$2 - parts[i].$1 >= least)
                            Positioned(
                                left: parts[i].$1,
                                width: parts[i].$2 - parts[i].$1 - 2,
                                top: 28,
                                child: Text('${s.number}',
                                    textAlign: TextAlign.center,
                                    maxLines: 1,
                                    softWrap: false,
                                    overflow: TextOverflow.visible,
                                    textScaler: MediaQuery.textScalerOf(context)
                                        .clamp(maxScaleFactor: 1.2),
                                    style: TextStyle(
                                        fontSize: 13,
                                        height: 1.1,
                                        fontWeight: i == at
                                            ? FontWeight.w700
                                            : FontWeight.w400,
                                        color: i == at ? t.ink : t.muted,
                                        fontFeatures: quoteFigures))),
                        ],
                      ]));
                })))));
  }
}

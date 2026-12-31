import 'dart:math' as math;
import 'package:yusal/features/shared/ui/surfaces.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/shared/motion/motion.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/editor/engine/core/number_input.dart';
import 'package:yusal/service/settings/settings.dart';

/// Small building blocks shared by every editor screen: segmented switches,
/// a tab strip, cards, value grids, pills. One look for all of them: soft
/// fills with no outline, and selection in ink. The accent is kept for the
/// screen's main action.

/// Side padding of a row on a sheet.
const tilePad = EdgeInsets.symmetric(horizontal: 20);

/// The soft fill of a control at rest.
Color softFill(Tokens t) => Tokens.mix(t.ink, t.dark ? 0.10 : 0.055, t.panel);

class Seg<T> extends StatelessWidget {
  const Seg(
      {super.key,
      required this.value,
      required this.items,
      required this.onChanged,
      this.label,
      this.notes,
      this.fill = false});
  final T value;
  final List<(T, String)> items;

  /// What each choice comes to, said small under its name, in the order
  /// of [items]; an empty one is left out.
  final List<String>? notes;
  final ValueChanged<T> onChanged;
  final String? label;

  /// Equal segments over the whole width, a finger tall.
  final bool fill;
  @override
  Widget build(BuildContext context) => fill
      ? LayoutBuilder(
          builder: (context, c) =>
              _build(context, (c.maxWidth - 6) / items.length))
      : _build(context, null);

  /// The text scale for [text]'s longest word to fit in [width], rather
  /// than be broken in the middle: the reader's own, or less.
  static TextScaler _fitting(
      BuildContext context, String text, TextStyle style, double width) {
    final scaler = MediaQuery.textScalerOf(context);
    final word = TextPainter(
        text: TextSpan(
            text: text,
            style: DefaultTextStyle.of(context)
                .style
                .merge(style)
                .copyWith(fontWeight: FontWeight.w700)),
        textScaler: scaler,
        textDirection: TextDirection.ltr)
      ..layout();
    final need = word.minIntrinsicWidth;
    word.dispose();
    return need <= width
        ? scaler
        : TextScaler.linear(scaler.scale(style.fontSize!) /
            style.fontSize! *
            (width - 2) /
            need);
  }

  Widget _build(BuildContext context, double? width) {
    final t = Tokens.of(context);
    return Semantics(
        label: label,
        container: true,
        child: DecoratedBox(
            decoration: BoxDecoration(
                color: softFill(t), borderRadius: BorderRadius.circular(12)),
            // The track is a shallow well and the thumb sits raised in it,
            // so the choice reads as lifted out of the row.
            child: InnerShadow(
            color: Colors.black.withValues(alpha: t.dark ? 0.35 : 0.10),
            borderRadius: BorderRadius.circular(12),
            child: Padding(
            padding: const EdgeInsets.all(3),
            // One thumb slides to the chosen segment.
            child: ThumbRow(
                selected: items.indexWhere((e) => e.$1 == value),
                color: t.panel,
                radius: 9,
                shadow: Colors.black.withValues(alpha: t.dark ? 0.3 : 0.08),
                children: [
              for (final (i, (v, text)) in items.indexed)
                Semantics(
                    button: true,
                    selected: v == value,
                    child: SizedBox(
                        width: width,
                        child: Material(
                            color: Colors.transparent,
                            child: InkWell(
                                borderRadius: BorderRadius.circular(9),
                                onTap: () {
                                  if (v != value) {
                                    Haptic.tick();
                                  }
                                  onChanged(v);
                                },
                                child: Padding(
                                    padding: width == null
                                        ? const EdgeInsets.symmetric(
                                            horizontal: 12, vertical: 6)
                                        : const EdgeInsets.symmetric(
                                            horizontal: 6, vertical: 11),
                                    // Under the button's own text style.
                                    child: Builder(builder: (context) {
                                      final style = TextStyle(
                                          fontSize: 13,
                                          height: 1.2,
                                          color: v == value ? t.ink : t.muted,
                                          fontWeight: v == value
                                              ? FontWeight.w700
                                              : FontWeight.w500);
                                      final name = Text(text,
                                          textAlign: width == null
                                              ? null
                                              : TextAlign.center,
                                          textScaler: width == null
                                              ? null
                                              : _fitting(context, text, style,
                                                  width - 12),
                                          style: style);
                                      final note = notes == null ||
                                              i >= notes!.length
                                          ? ''
                                          : notes![i];
                                      if (note.isEmpty) return name;
                                      return Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            name,
                                            const SizedBox(height: 2),
                                            FittedBox(
                                                fit: BoxFit.scaleDown,
                                                child: Text(note,
                                                    maxLines: 1,
                                                    style: TextStyle(
                                                        fontSize: 12,
                                                        height: 1.2,
                                                        color: t.muted,
                                                        fontFeatures: const [
                                                          FontFeature
                                                              .tabularFigures()
                                                        ]))),
                                          ]);
                                    }))))))
            ])))));
  }
}

/// Sticky strip of page tabs; the current one sits on a sheet with an
/// amber underline. When the tabs do not fit, the edge they continue past
/// fades out, and the chosen tab is brought into view.
class TabStrip extends StatefulWidget {
  const TabStrip(
      {super.key,
      required this.tabs,
      required this.current,
      required this.onSelect});
  final List<(String, String)> tabs;
  final String current;
  final ValueChanged<String> onSelect;
  @override
  State<TabStrip> createState() => _TabStripState();
}

class _TabStripState extends State<TabStrip> {
  final _scroll = ScrollController();
  final _keys = <String, GlobalKey>{};
  bool _before = false;
  bool _after = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_edges);
    // Opened on a tab further along, the strip starts there.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = mounted ? _keys[widget.current]?.currentContext : null;
      if (target != null) Scrollable.ensureVisible(target, alignment: 0.5);
      _edges();
    });
  }

  @override
  void didUpdateWidget(TabStrip old) {
    super.didUpdateWidget(old);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (old.current != widget.current) {
        final target = _keys[widget.current]?.currentContext;
        if (target != null) {
          Scrollable.ensureVisible(target,
              alignment: 0.5, duration: const Duration(milliseconds: 180));
        }
      }
      _edges();
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _edges() {
    if (!mounted || !_scroll.hasClients) return;
    final p = _scroll.position;
    final before = p.extentBefore > 2;
    final after = p.extentAfter > 2;
    if (before != _before || after != _after) {
      setState(() {
        _before = before;
        _after = after;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final tabs = widget.tabs;
    final current = widget.current;
    Widget fade(bool show, Alignment from, Alignment to) => IgnorePointer(
        child: AnimatedOpacity(
            opacity: show ? 1 : 0,
            duration: const Duration(milliseconds: 150),
            child: Container(
                width: 28,
                decoration: BoxDecoration(
                    gradient: LinearGradient(
                        begin: from,
                        end: to,
                        colors: [t.bg, t.bg.withValues(alpha: 0)])))));
    return Container(
        decoration: BoxDecoration(
            color: t.bg, border: Border(bottom: BorderSide(color: t.line))),
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Stack(children: [
          SingleChildScrollView(
              controller: _scroll,
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                for (final (key, label) in tabs)
                  Padding(
                      key: _keys.putIfAbsent(key, GlobalKey.new),
                      padding: const EdgeInsets.only(right: 4),
                      child: Semantics(
                          selected: key == current,
                          button: true,
                          child: Material(
                              color: key == current ? t.ink : Colors.transparent,
                              borderRadius: BorderRadius.circular(999),
                              child: InkWell(
                                  key: ValueKey('tab-$key'),
                                  borderRadius: BorderRadius.circular(999),
                                  onTap: () => widget.onSelect(key),
                                  child: Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 12, vertical: 8),
                                      child: Text(label,
                                          style: TextStyle(
                                              fontSize: 14,
                                              color: key == current
                                                  ? t.panel
                                                  : t.muted,
                                              fontWeight:
                                                  key == current ? FontWeight.w700 : FontWeight.w500)))))))
              ])),
          Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              child:
                  fade(_before, Alignment.centerLeft, Alignment.centerRight)),
          Positioned(
              right: 0,
              top: 0,
              bottom: 0,
              child: fade(_after, Alignment.centerRight, Alignment.centerLeft)),
        ]));
  }
}

/// A card: white with a hairline, like the cards of the platform pages.
class Sheet extends StatelessWidget {
  const Sheet({super.key, required this.child, this.padding});
  final Widget child;
  final EdgeInsets? padding;
  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Container(
        padding: padding,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
            color: t.panel,
            border: Border.all(color: t.line),
            borderRadius: BorderRadius.circular(20)),
        child: child);
  }
}

/// A titled card: heading, optional muted subtitle, then content.
class InfoCard extends StatelessWidget {
  const InfoCard(
      {super.key,
      this.title,
      this.titleWidget,
      this.subtitle,
      this.trailing,
      required this.children});
  final String? title;
  final String? subtitle;
  final Widget? titleWidget;
  final Widget? trailing;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Sheet(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (title != null || titleWidget != null)
            Row(children: [
              Expanded(
                  child: titleWidget ??
                      Text(title!,
                          style: const TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w700))),
              if (trailing != null) trailing!
            ]),
          if (subtitle != null)
            Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(subtitle!,
                    style: TextStyle(fontSize: 12, color: t.muted))),
          ...children
        ]));
  }
}

/// One value in a [KvGrid]: big monospace figure over a muted label.
class Kv {
  const Kv(this.value, this.label, {this.onTap, this.color});
  final String value;
  final String label;
  final VoidCallback? onTap;
  final Color? color;
}

class KvGrid extends StatelessWidget {
  const KvGrid(this.items, {super.key, this.minWidth = 130});
  final List<Kv> items;
  final double minWidth;
  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: LayoutBuilder(builder: (context, c) {
          final columns =
              math.max(1, ((c.maxWidth + 14) / (minWidth + 14)).floor());
          final width = (c.maxWidth - 14 * (columns - 1)) / columns;
          return Wrap(spacing: 14, runSpacing: 8, children: [
            for (final item in items)
              SizedBox(
                  width: width,
                  child: InkWell(
                      onTap: item.onTap,
                      borderRadius: BorderRadius.circular(6),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(children: [
                              Flexible(
                                  child: Text(item.value,
                                      style: mono(
                                          size: 15,
                                          weight: FontWeight.w600,
                                          color: item.color ?? t.ink))),
                              if (item.onTap != null)
                                Padding(
                                    padding: const EdgeInsets.only(left: 4),
                                    child: Icon(YIcons.edit,
                                        size: 13, color: t.muted))
                            ]),
                            Text(item.label,
                                style: TextStyle(fontSize: 12, color: t.muted))
                          ])))
          ]);
        }));
  }
}

/// Round pill used for layer toggles and modes: a soft fill, ink when on.
class PillToggle extends StatelessWidget {
  const PillToggle(
      {super.key,
      required this.label,
      required this.selected,
      required this.onChanged,
      this.checkbox = true,
      this.icon,
      this.tooltip});
  final String label;
  final bool selected;
  final bool checkbox;
  final IconData? icon;
  final String? tooltip;
  final ValueChanged<bool> onChanged;
  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final fg = selected ? t.panel : t.ink;
    void toggle() {
      Haptic.tick();
      onChanged(!selected);
    }

    // Read once, by its name (the words inside are not read again), and
    // pressed over a finger's room: the pill keeps its look.
    final pill = fingerRoom(
        onTap: toggle,
        semantics: (room) => Semantics(
            button: true,
            toggled: selected,
            label: tooltip ?? label,
            onTap: toggle,
            excludeSemantics: true,
            child: room),
        child: Material(
            color: selected ? t.ink : softFill(t),
            shape: const StadiumBorder(),
            child: InkWell(
                customBorder: const StadiumBorder(),
                onTap: () {
                  Haptic.tick();
                  onChanged(!selected);
                },
                child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
                    // In a narrow column (a phone on its side) a long name
                    // takes a second line instead of running out of the
                    // pill; in a scrolling row it keeps one.
                    child: LayoutBuilder(builder: (context, c) {
                      final text = Text(label,
                          maxLines: c.hasBoundedWidth ? 2 : 1,
                          style: TextStyle(
                              fontSize: 13,
                              color: fg,
                              fontWeight: selected
                                  ? FontWeight.w600
                                  : FontWeight.w500));
                      return Row(mainAxisSize: MainAxisSize.min, children: [
                        if (icon != null) ...[
                          Icon(icon, size: 16, color: fg),
                          const SizedBox(width: 6)
                        ],
                        if (c.hasBoundedWidth) Flexible(child: text) else text
                      ]);
                    })))));
    return tooltip == null
        ? pill
        : Tooltip(message: tooltip, excludeFromSemantics: true, child: pill);
  }
}

/// [child], pressed over a finger's room (`yTouch` tall) while it takes
/// only its own: the few points above and below it that it lacks take the
/// tap too, and nothing around it moves.
/// [semantics] wraps the whole room, so a screen reader finds it at that
/// size too.
Widget fingerRoom(
        {required VoidCallback? onTap,
        required Widget child,
        Widget Function(Widget room)? semantics}) =>
    Reach(
        over: const EdgeInsets.symmetric(vertical: _fingerPad),
        child: (semantics ?? (w) => w)(GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: onTap,
            child: Padding(
                padding: const EdgeInsets.symmetric(vertical: _fingerPad),
                child: child))));

/// What a 34 to 36 pt pill lacks of `yTouch`, on each side.
const _fingerPad = 5.0;

/// Compact button: a soft pill; the main one is the accent.
class Btn extends StatelessWidget {
  const Btn(
      {super.key,
      required this.label,
      this.short,
      this.onPressed,
      this.icon,
      this.tooltip,
      this.danger = false,
      this.selected = false,
      this.primary = false});
  final String label;

  /// One word for it, where it stands on the phone's bar under its icon.
  final String? short;
  final VoidCallback? onPressed;
  final IconData? icon;
  final String? tooltip;
  final bool danger;

  /// The chosen one of a row of choices: ink, as every selection is.
  final bool selected;
  final bool primary;
  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final color = onPressed == null
        ? t.muted.withValues(alpha: 0.5)
        : danger
            ? t.crit
            : selected
                ? t.panel
                : primary
                    ? t.accentInk
                    : t.ink;
    // A tool gives under the finger and springs back, lit where it was
    // touched: the drafting table answers every press.
    final button = Pressable(
        enabled: onPressed != null,
        scale: 0.93,
        tilt: false,
        borderRadius: const BorderRadius.all(Radius.circular(999)),
        child: Material(
        color: selected
            ? t.ink
            : primary
                ? t.accent
                : softFill(t),
        shape: const StadiumBorder(),
        child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: onPressed,
            child: label.isEmpty && icon != null
                ? Center(child: Icon(icon, size: 17, color: color))
                : Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      if (icon != null) ...[
                        Icon(icon, size: 16, color: color),
                        if (label.isNotEmpty) const SizedBox(width: 6)
                      ],
                      if (label.isNotEmpty)
                        Flexible(
                            child: Text(label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                    color: color)))
                    ])))));
    // Read once, by its name: the words inside are not read again.
    Widget read(Widget child) => Semantics(
        button: true,
        enabled: onPressed != null,
        selected: selected,
        label: tooltip ?? label,
        onTap: onPressed,
        excludeSemantics: true,
        child: child);
    final reached = label.isEmpty && icon != null
        ? read(button)
        : fingerRoom(onTap: onPressed, semantics: read, child: button);
    return tooltip == null
        ? reached
        : Tooltip(message: tooltip, excludeFromSemantics: true, child: reached);
  }
}

enum Level { crit, warn, chk, ok }

Color levelColor(Tokens t, Level l) => switch (l) {
      Level.crit => t.crit,
      Level.warn => t.warnText,
      Level.chk => t.chk,
      Level.ok => t.ok
    };

class TagPill extends StatelessWidget {
  const TagPill(this.text, this.color, {super.key});
  final String text;
  final Color color;
  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
        decoration: BoxDecoration(
            color: Tokens.mix(color, 0.16, t.panel),
            borderRadius: BorderRadius.circular(999)),
        child: Text(text,
            style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.4,
                color: color)));
  }
}

/// Muted side note with a left rule.
class Note extends StatelessWidget {
  const Note(this.text, {super.key, this.color});
  final String text;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Container(
        margin: const EdgeInsets.only(top: 12),
        padding: const EdgeInsets.only(left: 10),
        decoration: BoxDecoration(
            border: Border(left: BorderSide(color: color ?? t.line, width: 3))),
        child: Text(text,
            style: TextStyle(fontSize: 12, height: 1.5, color: t.muted)));
  }
}

/// A plain data table: muted header, hairline rows, monospace numbers.
class TableCellData {
  const TableCellData(this.text,
      {this.numeric = false,
      this.muted = false,
      this.bold = false,
      this.color,
      this.onTap,
      this.highlight = false});
  final String text;
  final bool numeric;
  final bool muted;
  final bool bold;
  final bool highlight;
  final Color? color;
  final VoidCallback? onTap;
}

class PlainTable extends StatelessWidget {
  const PlainTable(
      {super.key, this.header, required this.rows, this.highlightColumn});
  final List<String>? header;
  final List<List<TableCellData>> rows;
  final int? highlightColumn;
  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    var wrap = 220.0;
    TextStyle styleOf(TableCellData d, {bool head = false}) => head
        ? TextStyle(
            fontSize: 12,
            color: t.muted,
            fontWeight: FontWeight.w500,
            letterSpacing: 0.4)
        : d.numeric
            ? mono(
                weight: d.bold ? FontWeight.w600 : FontWeight.w400,
                color: d.color ?? (d.muted ? t.muted : t.ink))
            : TextStyle(
                fontSize: 13,
                fontWeight: d.bold ? FontWeight.w700 : FontWeight.w400,
                color: d.color ?? (d.muted ? t.muted : t.ink));
    Widget cell(TableCellData d, int column, {bool head = false}) {
      final style = styleOf(d, head: head);
      // Words wrap so tables fit phones; figures stay on one line.
      Widget text = d.numeric || head
          ? Text(d.text,
              style: style, textAlign: d.numeric ? TextAlign.right : null)
          : ConstrainedBox(
              constraints: BoxConstraints(maxWidth: wrap),
              child: Text(d.text, style: style));
      if (d.onTap != null) {
        text = Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment:
                d.numeric ? MainAxisAlignment.end : MainAxisAlignment.start,
            children: [
              Flexible(child: text),
              const SizedBox(width: 4),
              Icon(YIcons.edit, size: 12, color: t.muted)
            ]);
      }
      final highlight = d.highlight || column == highlightColumn;
      return Material(
          color: highlight
              ? Tokens.mix(t.accent, 0.12, t.panel)
              : Colors.transparent,
          child: InkWell(
              onTap: d.onTap,
              child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                  child: Align(
                      alignment: d.numeric
                          ? Alignment.centerRight
                          : Alignment.centerLeft,
                      widthFactor: 1,
                      child: text))));
    }

    final columns = math.max(header?.length ?? 0,
        rows.fold<int>(0, (m, r) => math.max(m, r.length)));
    final border = BorderSide(color: t.line);
    return LayoutBuilder(builder: (context, c) {
      // Text columns wrap at under half the width so two fit a phone.
      if (c.maxWidth.isFinite) wrap = (c.maxWidth * 0.42).clamp(110.0, 220.0);
      // A name and up to three figures fit a phone: the name column takes
      // what the figures leave and wraps, so nothing hides off the side
      // (a table scrolled sideways cut the names off on the left).
      final fits = c.maxWidth.isFinite && columns <= 4;
      if (fits) wrap = c.maxWidth;
      // The narrowest the column [i] can be with no word or figure cut.
      double least(int i) {
        var most = 0.0;
        void measure(TableCellData d, {bool head = false}) {
          final p = TextPainter(
              text: TextSpan(
                  text: d.text,
                  style: DefaultTextStyle.of(context)
                      .style
                      .merge(styleOf(d, head: head))),
              textScaler: MediaQuery.textScalerOf(context),
              textDirection: Directionality.of(context))
            ..layout();
          final text = d.numeric ? p.maxIntrinsicWidth : p.minIntrinsicWidth;
          p.dispose();
          // With the cell's sides and, where it can be edited, the pencil.
          most = math.max(
              most, text.ceilToDouble() + 17 + (d.onTap == null ? 0 : 16));
        }

        if (header != null && i < header!.length) {
          measure(TableCellData(header![i]), head: true);
        }
        for (final row in rows) {
          if (i < row.length) measure(row[i]);
        }
        return most;
      }

      // The name keeps its longest word whole and four tenths of the width;
      // figures that leave it less go under it.
      final name = fits && columns > 0
          ? math.max(least(0), c.maxWidth * 0.4)
          : 0.0;
      if (fits &&
          columns > 1 &&
          name + [for (var i = 1; i < columns; i++) least(i)].reduce((a, b) => a + b) >
              c.maxWidth) {
        return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final row in rows)
                DecoratedBox(
                    decoration: BoxDecoration(border: Border(bottom: border)),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (row.isNotEmpty) cell(row.first, 0),
                          Wrap(children: [
                            for (var i = 1; i < row.length; i++)
                              Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    if (header != null &&
                                        i < header!.length &&
                                        header![i].isNotEmpty)
                                      Padding(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 8),
                                          child: Text(header![i],
                                              style: styleOf(row[i],
                                                  head: true))),
                                    cell(row[i], i),
                                  ]),
                          ]),
                        ])),
            ]);
      }
      final table = Table(
          columnWidths: fits
              ? {
                  0: MaxColumnWidth(
                      FixedColumnWidth(name), const FlexColumnWidth())
                }
              : null,
          defaultColumnWidth: fits
              ? const IntrinsicColumnWidth()
              : const IntrinsicColumnWidth(flex: 1),
                  defaultVerticalAlignment: TableCellVerticalAlignment.middle,
                  border: TableBorder(horizontalInside: border, bottom: border),
                  children: [
                    if (header != null)
                      TableRow(children: [
                        for (var i = 0; i < columns; i++)
                          cell(
                              TableCellData(
                                  i < header!.length ? header![i] : ''),
                              i,
                              head: true)
                      ]),
                    for (final row in rows)
                      TableRow(children: [
                        for (var i = 0; i < columns; i++)
                          cell(
                              i < row.length ? row[i] : const TableCellData(''),
                              i)
                      ])
                  ]);
      if (fits) return table;
      return _SidewaysHint(
          child: ConstrainedBox(
              constraints: BoxConstraints(
                  minWidth: c.maxWidth.isFinite ? c.maxWidth : 0),
              child: table));
    });
  }
}

/// Said under a field whose figure cannot be read.
String get enterANumber => tr3(
    '请输入数字', 'Сан енгізіңіз', 'Введите число', 'Enter a number',
    ky: 'Сан киргизиңиз', uz: 'Son kiriting');

/// Said under a figure outside what fits, with the range in [unit].
String between(String low, String high, String unit) => tr3(
    '要在 $low 到 $high $unit之间',
    '$low – $high $unit аралығында болуы керек',
    'Нужно от $low до $high $unit',
    'Must be $low–$high $unit',
    ky: '$low – $high $unit аралыгында болушу керек',
    uz: '$low – $high $unit oraligʻida boʻlishi kerak');

/// One value typed on a sheet that rises over the keyboard, returning the
/// edited text, or null when cancelled.
///
/// With [number], [reads] (by default [parseNumber]) must make a figure
/// of what was typed before the sheet lets it go: anything else stays in
/// the field with [enterANumber] under it, so a slip is never taken for
/// an answer and dropped. Nothing typed always leaves; callers read that
/// as "no value".
Future<String?> promptText(BuildContext context,
    {required String title,
    required String initial,
    required String cancel,
    required String ok,
    bool number = false,
    bool multiline = false,
    int? maxLength,
    String? suffix,
    double? Function(String text)? reads,
    String? Function(double value)? check,
    String? note,
    Widget Function(double? value)? live}) {
  return showMotionSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
          child: Padding(
              padding: EdgeInsets.fromLTRB(
                  20, 0, 20, MediaQuery.viewInsetsOf(context).bottom + 16),
              child: _PromptField(
                  title: title,
                  initial: initial,
                  cancel: cancel,
                  ok: ok,
                  multiline: multiline,
                  maxLength: maxLength,
                  suffix: suffix,
                  reads: number ? reads ?? parseNumber : null,
                  check: check,
                  note: note,
                  live: live))));
}

class _PromptField extends StatefulWidget {
  const _PromptField(
      {required this.title,
      required this.initial,
      required this.cancel,
      required this.ok,
      required this.multiline,
      required this.maxLength,
      required this.suffix,
      required this.reads,
      this.check,
      this.note,
      this.live});
  final String title;
  final String initial;
  final String cancel;
  final String ok;
  final bool multiline;

  /// Typing stops here; null for no limit.
  final int? maxLength;
  final String? suffix;

  /// Null for words; for a figure, what reads it.
  final double? Function(String text)? reads;

  /// What stood there before, under the title.
  final String? note;

  /// What the figure would do, as it is typed; it gets null while there is
  /// nothing to read.
  final Widget Function(double? value)? live;

  /// For a figure that reads, what is wrong with it; null when it fits.
  final String? Function(double value)? check;

  @override
  State<_PromptField> createState() => _PromptFieldState();
}

class _PromptFieldState extends State<_PromptField> {
  late final _text = TextEditingController(text: widget.initial)
    ..selection =
        TextSelection(baseOffset: 0, extentOffset: widget.initial.length);

  /// Sent with a figure that could not be read, until it can be.
  bool _refused = false;

  /// What is wrong with a figure that reads but does not fit.
  String? _problem;

  /// An amount as it will be kept, under a field where it is written
  /// otherwise (`1,200` → 1 200, `30万` → 300 000); null when it reads as
  /// typed.
  String? get _reading {
    if (widget.reads != parseAmount) return null;
    final text = _text.text.trim();
    final value = parseAmount(text);
    if (value == null || RegExp(r'^\d+$').hasMatch(text)) return null;
    return '= ${groupDigits(value.round())}';
  }

  bool get _readable {
    final reads = widget.reads;
    if (reads == null || _text.text.trim().isEmpty) return true;
    final value = reads(_text.text);
    return value != null && value.isFinite;
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  String? get _wrong {
    final reads = widget.reads;
    final check = widget.check;
    if (reads == null || check == null || _text.text.trim().isEmpty) {
      return null;
    }
    final value = reads(_text.text);
    return value == null || !value.isFinite ? null : check(value);
  }

  void _send() {
    if (_readable && _wrong == null) {
      Navigator.pop(context, _text.text);
      return;
    }
    Haptic.error();
    setState(() {
      _refused = !_readable;
      _problem = _wrong;
    });
  }

  @override
  Widget build(BuildContext context) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.title,
                style:
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            if (widget.note case final note?)
              Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(note,
                      style: TextStyle(
                          fontSize: 14, color: Tokens.of(context).muted))),
            const SizedBox(height: 14),
            TextField(
                controller: _text,
                autofocus: true,
                minLines: widget.multiline ? 3 : 1,
                maxLines: widget.multiline ? 8 : 1,
                inputFormatters: [
                  if (widget.maxLength != null)
                    LengthLimitingTextInputFormatter(widget.maxLength)
                ],
                keyboardType: widget.reads != null
                    ? const TextInputType.numberWithOptions(decimal: true)
                    : widget.multiline
                        ? TextInputType.multiline
                        : TextInputType.text,
                decoration: InputDecoration(
                    suffixText: widget.suffix,
                    errorText: _refused ? enterANumber : _problem,
                    helperText: _reading),
                // Put right, the field stops saying so at once; an amount
                // written with separators or words shows how it is read.
                onChanged: (_) => setState(() {
                  if (_refused && _readable) _refused = false;
                  if (_problem != null && _wrong == null) _problem = null;
                }),
                onSubmitted: widget.multiline ? null : (_) => _send()),
            if (widget.live case final live?) ...[
              const SizedBox(height: 12),
              Semantics(
                  liveRegion: true,
                  child: live(_readable && _text.text.trim().isNotEmpty
                      ? widget.reads?.call(_text.text)
                      : null)),
            ],
            const SizedBox(height: 16),
            Row(children: [
              Expanded(
                  child: OutlinedButton(
                      onPressed: () => Navigator.pop(context),
                      child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(widget.cancel, maxLines: 1)))),
              const SizedBox(width: 12),
              Expanded(
                  child:
                      FilledButton(
                          onPressed: _send,
                          // Smaller rather than broken inside the word.
                          child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(widget.ok, maxLines: 1))))
            ])
          ]);
}

/// Horizontal bars for one series: a label, a bar from a shared baseline
/// with a rounded data end, and the value at its tip. Hovering or a long
/// press shows the row as a tooltip.
class ShareBars extends StatelessWidget {
  const ShareBars(this.items, {super.key, this.labelWidth = 116});
  final List<(String label, double value, String text)> items;
  final double labelWidth;
  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    // The accent darkened one step at night to stay inside the dark band.
    final color = t.dark ? const Color(0xffCF8020) : t.accent;
    final top = items.fold(0.0, (m, i) => math.max(m, i.$2));
    final valueStyle = mono(size: 12, color: t.ink);
    var reserve = 0.0;
    for (final i in items) {
      final p = TextPainter(
          text: TextSpan(text: i.$3, style: valueStyle),
          textScaler: MediaQuery.textScalerOf(context),
          textDirection: TextDirection.ltr)
        ..layout();
      reserve = math.max(reserve, p.width + 10);
    }
    return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(children: [
          for (final (n, (label, value, text)) in items.indexed)
            Tooltip(
                message: '$label · $text',
                child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(children: [
                      SizedBox(
                          width: labelWidth,
                          child: Text(label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 12, color: t.muted))),
                      Expanded(
                          child: LayoutBuilder(
                              builder: (context, c) => Row(children: [
                                    // Each bar grows out to its length,
                                    // one a little after the one above.
                                    TweenAnimationBuilder<double>(
                                        tween: Tween(begin: 0, end: 1),
                                        duration: MediaQuery
                                                    .maybeDisableAnimationsOf(
                                                        context) ??
                                                false
                                            ? Duration.zero
                                            : Duration(
                                                milliseconds:
                                                    420 + 70 * math.min(n, 8)),
                                        curve: Interval(
                                            math.min(n, 8) * 70 /
                                                (420 + 70 * math.min(n, 8)),
                                            1,
                                            curve: Curves.easeOutCubic),
                                        builder: (context, grow, _) => Container(
                                        width: top <= 0
                                            ? 0
                                            : math.max(
                                                value > 0 ? 2.0 : 0.0,
                                                (c.maxWidth - reserve) *
                                                    grow *
                                                    value /
                                                    top),
                                        height: 10,
                                        decoration: BoxDecoration(
                                            color: color,
                                            borderRadius:
                                                const BorderRadius.horizontal(
                                                    right:
                                                        Radius.circular(4))))),
                                    const SizedBox(width: 6),
                                    // Flexible: a value measured a fraction
                                    // of a pixel wider than reserved (other
                                    // glyphs, larger text) must not overflow
                                    // the row.
                                    Flexible(
                                        child: Text(text,
                                            maxLines: 1,
                                            softWrap: false,
                                            overflow: TextOverflow.visible,
                                            style: valueStyle)),
                                  ]))),
                    ])))
        ]));
  }
}

/// A table wider than the page scrolls sideways; a bar under it says so
/// while there is more to the side (nothing shows when it all fits).
class _SidewaysHint extends StatefulWidget {
  const _SidewaysHint({required this.child});
  final Widget child;
  @override
  State<_SidewaysHint> createState() => _SidewaysHintState();
}

class _SidewaysHintState extends State<_SidewaysHint> {
  final controller = ScrollController();
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scrollbar(
      controller: controller,
      thumbVisibility: true,
      child: SingleChildScrollView(
          controller: controller,
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.only(bottom: 6),
          child: widget.child));
}

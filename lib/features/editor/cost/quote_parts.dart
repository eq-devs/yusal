import 'package:flutter/material.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/service/haptics/haptic.dart';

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

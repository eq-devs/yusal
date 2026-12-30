import 'dart:async';

import 'package:flutter/material.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/features/shared/motion/motion.dart';
import 'package:yusal/constant/theme.dart';
import 'package:yusal/features/shared/brand/yicon.dart';

/// Parts of the design system that several pages share. Sizes, radii and
/// colours come from `theme.dart`; nothing here has its own palette.

/// Pill-shaped search field with a clear button. One look for every list.
class SearchField extends StatelessWidget {
  const SearchField(
      {super.key,
      required this.controller,
      required this.hint,
      required this.onChanged,
      this.focusNode,
      this.inBar = false,
      this.autofocus = false});
  final TextEditingController controller;
  final FocusNode? focusNode;

  /// In a page's top bar: as low as its buttons, and the bar's own close
  /// button clears it.
  final bool inBar;
  final String hint;
  final ValueChanged<String> onChanged;

  /// Opens the keyboard at once (a field that appeared on request).
  final bool autofocus;
  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    return ListenableBuilder(
        listenable: controller,
        builder: (context, _) => Material(
            color: t.surface,
            shape: const StadiumBorder(),
            child: Row(children: [
              const SizedBox(width: YSpace.lg),
              YusalIcon(YIcon.search, color: t.muted, size: 22),
              const SizedBox(width: YSpace.sm),
              Expanded(
                  child: TextField(
                      controller: controller,
                      focusNode: focusNode,
                      onChanged: onChanged,
                      autofocus: autofocus,
                      textInputAction: TextInputAction.search,
                      decoration: InputDecoration(
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          filled: false,
                          hintText: hint,
                          contentPadding: EdgeInsets.symmetric(
                              vertical: inBar ? 10 : 14)))),
              if (inBar || controller.text.isEmpty)
                const SizedBox(width: YSpace.lg)
              else
                IconButton(
                    tooltip: tr3('清除', 'Тазалау', 'Очистить', 'Clear',
                        ky: 'Тазалоо', uz: 'Tozalash'),
                    icon: const Icon(YIcons.close, size: 20),
                    onPressed: () {
                      controller.clear();
                      onChanged('');
                    }),
            ])));
  }
}

/// One of a few choices side by side: an ink pill that slides to the chosen
/// one, on a soft track. The one look of such a choice outside the design
/// tool, instead of Material's SegmentedButton.
class Segments<T> extends StatelessWidget {
  const Segments(
      {super.key,
      required this.value,
      required this.items,
      required this.onChanged,
      this.fill = false,
      this.onPaper = false});
  final T value;
  final List<(T, String)> items;
  final ValueChanged<T> onChanged;

  /// Equal shares of the whole width.
  final bool fill;

  /// Over a drawing: light in both themes, as [IconAction] is there.
  final bool onPaper;

  static const _inset = 3.0;
  static const _rim = EdgeInsets.symmetric(vertical: _inset);

  @override
  Widget build(BuildContext context) => fill
      ? LayoutBuilder(
          builder: (context, c) =>
              _row(context, (c.maxWidth - 2 * _inset) / items.length))
      : _row(context, null);

  Widget _row(BuildContext context, double? width) {
    final t = onPaper ? YTokens.light : YTokens.of(context);
    return DecoratedBox(
        decoration: ShapeDecoration(
            color: onPaper ? t.onImage : t.surface,
            shape: const StadiumBorder(),
            shadows: onPaper ? t.softShadow : null),
        child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: _inset),
            // A choice is pressed over the whole height of the track, a
            // finger's room; its pill, and the ink of a press, keep
            // [_inset] off the rim.
            child: ThumbRow(
                selected: items.indexWhere((e) => e.$1 == value),
                color: t.ink,
                radius: YRadius.pill,
                shadow: Colors.transparent,
                inset: _rim,
                children: [
                  for (final (v, text) in items)
                    Semantics(
                        button: true,
                        selected: v == value,
                        inMutuallyExclusiveGroup: true,
                        child: Material(
                            type: MaterialType.transparency,
                            child: InkWell(
                                customBorder:
                                    const _Inside(StadiumBorder(), _rim),
                                onTap: () {
                                  if (v == value) return;
                                  Haptic.tick();
                                  onChanged(v);
                                },
                                child: Container(
                                    width: width,
                                    constraints:
                                        const BoxConstraints(minHeight: yTouch),
                                    alignment:
                                        width == null ? null : Alignment.center,
                                    padding: EdgeInsets.symmetric(
                                        horizontal:
                                            width == null ? YSpace.lg : 4,
                                        vertical: _inset),
                                    child: Center(
                                        widthFactor: 1,
                                        heightFactor: 1,
                                        child: FittedBox(
                                            fit: BoxFit.scaleDown,
                                            child: Text(text,
                                                maxLines: 1,
                                                style: YText.label.copyWith(
                                                    fontWeight: FontWeight.w600,
                                                    color: v == value
                                                        ? t.bg
                                                        : t.ink))))))))
                ])));
  }
}

/// [shape] drawn [by] inside the box it is given: what is pressed can be
/// bigger than what is seen.
class _Inside extends ShapeBorder {
  const _Inside(this.shape, this.by);
  final ShapeBorder shape;
  final EdgeInsets by;

  @override
  EdgeInsetsGeometry get dimensions => shape.dimensions.add(by);

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      shape.getInnerPath(by.deflateRect(rect), textDirection: textDirection);

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) =>
      shape.getOuterPath(by.deflateRect(rect), textDirection: textDirection);

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) =>
      shape.paint(canvas, by.deflateRect(rect), textDirection: textDirection);

  @override
  ShapeBorder scale(double t) => _Inside(shape.scale(t), by * t);
}

/// Figures side by side with a hairline between them: what a house costs,
/// how big it is, what others said. The same row on My home, on a house's
/// page and on the profile.
class FigureRow extends StatelessWidget {
  const FigureRow({super.key, required this.children, this.flex = const []});
  final List<Figure> children;

  /// Shares of the width, one per figure; equal when empty.
  final List<int> flex;

  @override
  Widget build(BuildContext context) => IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final (i, child) in children.indexed) ...[
          if (i > 0)
            VerticalDivider(
                width: 1,
                color: YTokens.of(context).line,
                indent: 8,
                endIndent: 8),
          Expanded(flex: flex.isEmpty ? 1 : flex[i], child: child),
        ],
      ]));
}

/// One figure with what it counts; [onTap] opens it.
class Figure extends StatelessWidget {
  const Figure(
      {super.key,
      required this.value,
      required this.label,
      this.icon,
      this.onTap,
      this.hot = false,
      this.small = false});
  final String value;
  final String label;

  /// Stands in for the figure where there is none yet, only a way to it.
  final IconData? icon;

  /// Something to look at soon.
  final bool hot;

  /// Where four or more share the row.
  final bool small;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    final style = (small ? YText.heading : YText.title)
        .copyWith(color: hot ? t.crit : t.ink, fontFeatures: YText.tabular);
    return Semantics(
        button: onTap != null,
        label: '$value $label'.trim(),
        excludeSemantics: true,
        child: InkWell(
            borderRadius: BorderRadius.circular(YRadius.control),
            onTap: onTap,
            child: Padding(
                padding: const EdgeInsets.all(8),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      // A long amount shrinks to fit its column.
                      FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.centerStart,
                          child: icon == null
                              ? Text(value, maxLines: 1, style: style)
                              : SizedBox(
                                  height: MediaQuery.textScalerOf(context)
                                      .scale(YFont.title * 1.2),
                                  child: Icon(icon, size: 22, color: t.ink))),
                      Text(label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: YText.caption.copyWith(color: t.muted)),
                    ]))));
  }
}

/// A field's character count, shown only when the end is near: until then
/// it is a number nobody asked for.
Widget? countNearLimit(BuildContext context,
        {required int currentLength,
        required int? maxLength,
        required bool isFocused}) =>
    maxLength == null || currentLength < maxLength * 0.8
        ? null
        : Text('$currentLength/$maxLength',
            style: YText.caption.copyWith(color: YTokens.of(context).muted));

/// A group of rows on one rounded surface, with an optional caption above:
/// the inset grouped list of a settings screen.
class SettingsGroup extends StatelessWidget {
  const SettingsGroup({super.key, this.title, required this.children});
  final String? title;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (title != null)
        Padding(
            padding:
                const EdgeInsets.fromLTRB(0, YSpace.xxl, YSpace.xs, YSpace.xs),
            child: Semantics(
                header: true,
                child: Text(title!,
                    style: YText.labelStrong.copyWith(color: t.muted)))),
      // Flat on the page, a hairline between rows: no card inside it.
      _InGroup(
          child: Material(
              type: MaterialType.transparency,
              child: Column(children: [
                for (final (i, child) in children.indexed) ...[
                  if (i > 0) Divider(height: 1, color: t.line),
                  child,
                ],
              ]))),
    ]);
  }
}

/// Marks the rows of a [SettingsGroup]: they stand on the page's own
/// margin, in words alone.
class _InGroup extends InheritedWidget {
  const _InGroup({required super.child});
  @override
  bool updateShouldNotify(_InGroup old) => false;
}

/// One row of a [SettingsGroup]: icon, title, an optional current value
/// and a chevron when it leads somewhere.
class SettingsRow extends StatelessWidget {
  const SettingsRow(
      {super.key,
      required this.icon,
      required this.title,
      this.subtitle,
      this.value,
      this.onTap,
      this.danger = false,
      this.trailing,
      this.tint});
  final IconData icon;

  /// A colour of its own for the icon, on a small tile: in a long list
  /// of settings the eye finds a row by its colour before its words.
  final Color? tint;
  final String title;
  final String? subtitle;
  final String? value;
  final VoidCallback? onTap;
  final bool danger;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    final color = danger ? t.crit : t.ink;
    final grouped =
        context.dependOnInheritedWidgetOfExactType<_InGroup>() != null;
    return InkWell(
        onTap: onTap,
        child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: grouped ? 56 : 52),
            child: Padding(
                padding: const EdgeInsets.symmetric(vertical: YSpace.sm),
                child: Row(children: [
                  if (grouped)
                    const SizedBox.shrink()
                  else if (tint case final tint?)
                    ExcludeSemantics(
                        child: Container(
                            width: 30,
                            height: 30,
                            decoration: BoxDecoration(
                                color: tint,
                                borderRadius:
                                    BorderRadius.circular(YRadius.row)),
                            child: Icon(icon, size: 18, color: t.card)))
                  else
                    Icon(icon, size: 22, color: danger ? t.crit : t.muted),
                  if (!grouped)
                    SizedBox(width: tint == null ? YSpace.lg - 2 : YSpace.md),
                  Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                        Text(title, style: YText.body.copyWith(color: color)),
                        if (subtitle != null)
                          Text(subtitle!,
                              style: YText.caption.copyWith(color: t.muted)),
                      ])),
                  if (value != null) ...[
                    const SizedBox(width: YSpace.sm),
                    // Sized to its text and pinned to the right edge.
                    ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 160),
                        child: Text(value!,
                            maxLines: 1,
                            textAlign: TextAlign.end,
                            overflow: TextOverflow.ellipsis,
                            style: YText.label.copyWith(color: t.muted))),
                  ],
                  if (trailing != null)
                    trailing!
                  else if (onTap != null && !danger) ...[
                    const SizedBox(width: YSpace.xs),
                    Icon(YIcons.chevronRight, size: 20, color: t.faint),
                  ],
                ]))));
  }
}

/// A grey block standing in for content that is loading. It breathes
/// slowly so a waiting page reads as working, not frozen; with reduce
/// motion on it stays still.
class Skeleton extends StatefulWidget {
  const Skeleton(
      {super.key, this.width, this.height = 14, this.radius = YRadius.row});
  final double? width;
  final double height;
  final double radius;
  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton> with TickerProviderStateMixin {
  /// The block keeps its place from the first frame and stays clear until
  /// the wait is worth marking (motion rule 12): an answer that comes at
  /// once is not preceded by a flash of grey.
  Timer? _patience;
  bool _shown = false;

  AnimationController? _arrive;
  AnimationController? _breath;
  Animation<double>? _opacity;

  @override
  void initState() {
    super.initState();
    _patience = Timer(Motion.patience, () {
      if (!mounted) return;
      setState(() => _shown = true);
      _move();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _move();
  }

  /// Starts and stops the block's motion: none before it shows, and none
  /// when the system asks for less.
  void _move() {
    if (!_shown || Motion.reduced(context)) {
      _arrive?.dispose();
      _breath?.dispose();
      _arrive = null;
      _breath = null;
      _opacity = null;
      return;
    }
    if (_breath != null) return;
    final arrive = _arrive =
        AnimationController(vsync: this, duration: Motion.fadeIn)..forward();
    final breath =
        _breath = AnimationController(vsync: this, duration: Motion.breath)
          ..repeat(reverse: true);
    // It comes up from clear, slowly at first, into its breathing.
    _opacity = AnimationMin<double>(
        CurvedAnimation(parent: arrive, curve: Curves.easeIn),
        Tween<double>(begin: 1, end: 0.45)
            .animate(CurvedAnimation(parent: breath, curve: Curves.easeInOut)));
  }

  @override
  void dispose() {
    _patience?.cancel();
    _arrive?.dispose();
    _breath?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    final block = Container(
        width: widget.width,
        height: widget.height,
        decoration: _shown
            ? BoxDecoration(
                color: t.surface,
                borderRadius: BorderRadius.circular(widget.radius))
            : null);
    final opacity = _opacity;
    if (opacity == null) return block;
    // The block breathes, and a band of light crosses it with each
    // breath: something is on its way, the page is not stuck.
    return FadeTransition(
        opacity: opacity,
        child: AnimatedBuilder(
            animation: _breath!,
            builder: (context, _) {
              final x = -1.6 + 3.2 * _breath!.value;
              return Container(
                  width: widget.width,
                  height: widget.height,
                  decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(widget.radius),
                      gradient: LinearGradient(
                          begin: Alignment(x - 0.6, 0),
                          end: Alignment(x + 0.6, 0),
                          colors: [
                            t.surface,
                            Color.lerp(t.surface, t.card, 0.9)!,
                            t.surface,
                          ])));
            }));
  }
}

/// One loading row: an optional avatar and two lines of text.
class SkeletonRow extends StatelessWidget {
  const SkeletonRow({super.key, this.avatar = false, this.avatarSize = 48});
  final bool avatar;
  final double avatarSize;
  @override
  Widget build(BuildContext context) => Row(children: [
        if (avatar) ...[
          Skeleton(
              width: avatarSize, height: avatarSize, radius: avatarSize / 2),
          const SizedBox(width: YSpace.md),
        ],
        const Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          FractionallySizedBox(widthFactor: 0.7, child: Skeleton(height: 16)),
          SizedBox(height: YSpace.sm),
          FractionallySizedBox(widthFactor: 0.45, child: Skeleton()),
        ])),
      ]);
}

/// The outline of a list while it loads: [count] rows shaped like the
/// cards that will replace them, so the page does not jump.
class SkeletonList extends StatelessWidget {
  const SkeletonList(
      {super.key,
      this.count = 3,
      this.cover = 0,
      this.avatar = false,
      this.avatarSize = 48,
      this.padding = EdgeInsets.zero});
  final int count;

  /// Height of a picture above each row's text; 0 for none.
  final double cover;
  final bool avatar;
  final double avatarSize;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) => Semantics(
      label: tr3('加载中', 'Жүктелуде', 'Загрузка', 'Loading',
          ky: 'Жүктөлүүдө', uz: 'Yuklanmoqda'),
      child: ExcludeSemantics(
          child: Padding(
              padding: padding,
              child: Column(children: [
                for (var i = 0; i < count; i++)
                  Padding(
                      padding: const EdgeInsets.only(bottom: YSpace.xxl),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (cover > 0) ...[
                              Skeleton(
                                  height: cover,
                                  width: double.infinity,
                                  radius: YRadius.card),
                              const SizedBox(height: YSpace.md),
                            ],
                            SkeletonRow(avatar: avatar, avatarSize: avatarSize),
                          ])),
              ]))));
}

/// A whole page while it loads: the app bar with its back button, then the
/// outline of a detail page, so a pushed route is never a blank screen
/// with a spinner. [cover] is the height of a picture on top; 0 for none.
class SkeletonPage extends StatelessWidget {
  const SkeletonPage({super.key, this.cover = 0, this.avatar = false});
  final double cover;
  final bool avatar;
  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(),
      body: SafeArea(
          top: false,
          child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: SingleChildScrollView(
                      physics: const NeverScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(
                          YSpace.xl, YSpace.sm, YSpace.xl, YSpace.xxxl),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (cover > 0) ...[
                              Skeleton(
                                  height: cover,
                                  width: double.infinity,
                                  radius: YRadius.card),
                              const SizedBox(height: YSpace.xl),
                            ],
                            const FractionallySizedBox(
                                widthFactor: 0.6, child: Skeleton(height: 24)),
                            const SizedBox(height: YSpace.md),
                            const FractionallySizedBox(
                                widthFactor: 0.85, child: Skeleton()),
                            const SizedBox(height: YSpace.sm),
                            const FractionallySizedBox(
                                widthFactor: 0.4, child: Skeleton()),
                            const SizedBox(height: YSpace.xxxl),
                            SkeletonList(count: 4, avatar: avatar),
                          ]))))));
}

/// Round icon button on a solid backing, for controls that sit on a
/// picture or a drawing and must stay visible in both themes.
class IconAction extends StatelessWidget {
  const IconAction(
      {super.key,
      required this.icon,
      required this.label,
      required this.onPressed,
      this.color,
      this.backing = true,
      this.onPaper = false});
  final Widget icon;

  /// Read by screen readers and shown on long press.
  final String label;
  final VoidCallback? onPressed;
  final Color? color;

  /// False once the bar has a solid background of its own.
  final bool backing;

  /// Over a drawing: paper is light at night too, so the button is a light
  /// disc with a shadow of its own in both themes.
  final bool onPaper;
  @override
  Widget build(BuildContext context) {
    final t = onPaper ? YTokens.light : YTokens.of(context);
    return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: IconButton(
            tooltip: label,
            onPressed: onPressed,
            style: IconButton.styleFrom(
                backgroundColor: backing ? t.onImage : Colors.transparent,
                foregroundColor: color ?? t.ink,
                elevation: onPaper ? 3 : 0,
                shadowColor: t.shadow,
                minimumSize: const Size(40, 40),
                padding: EdgeInsets.zero),
            icon: icon));
  }
}

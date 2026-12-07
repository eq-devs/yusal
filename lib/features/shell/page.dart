import 'package:yusal/features/voice/widgets/voice_overlay.dart' show VoiceSlot;
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:motor/motor.dart' as motor;
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/features/backup/page.dart';
import 'package:yusal/features/home/page.dart';
import 'package:yusal/features/me/page.dart';
import 'package:yusal/features/projects/page.dart';
import 'package:yusal/features/shell/command_palette.dart';
import 'package:yusal/constant/theme.dart';
import 'package:yusal/features/shared/ui/widgets.dart' show Frost, glassAlpha;
import 'package:yusal/features/shared/ui/scope.dart';
import 'package:yusal/features/shared/ui/shell_nav.dart';
import 'package:yusal/features/shared/motion/motion.dart';
import 'package:yusal/features/voice/actions/nav.dart';
import 'package:yusal/features/voice/state/screen.dart';
import 'package:yusal/features/shared/brand/brand.dart';
import 'package:yusal/features/shared/brand/yicon.dart';

/// The app shell: Discover, My houses and Me. Discover shows the houses
/// people shared; My houses holds my own designs. The design tool keeps
/// the drafting look; everything else uses the platform look.
class PlatformShell extends StatefulWidget {
  const PlatformShell({super.key, this.initialTab = 0});
  final int initialTab;
  @override
  State<PlatformShell> createState() => _PlatformShellState();
}

class _PlatformShellState extends State<PlatformShell>
    with VoiceScreen
    implements ShellTabs {
  late int tab = widget.initialTab;

  @override
  String get screenId =>
      'shell.${const ['explore', 'houses', 'me'][tab]}';

  @override
  void goTab(int i) => setState(() => tab = i);

  /// The bar tucks into a smaller, icon-only pill while the reader scrolls
  /// down a page, and opens again on the way back up or near the top.
  bool compact = false;

  /// Each tab's main list, so tapping the open tab again goes back to the
  /// top.
  final scrollers = [for (var i = 0; i < 3; i++) ScrollController()];
  final reload = ReloadNotifier();
  final newDesign = ReloadNotifier();

  // Local designs belong to an account: another account signing in on
  // this device lists its own.
  Listenable? _changes;
  String? _account;
  void _onAccount() {
    final id = context.session.currentAccount?.id;
    if (id != _account) {
      // Rebuilt too: the bar keeps a place for the assistant's orb only
      // for someone signed in, and the account is often restored after
      // the first frame.
      setState(() {
        _account = id;
        compact = false;
      });
      reload.bump();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final changes = context.session.changes;
    if (!identical(changes, _changes)) {
      _changes?.removeListener(_onAccount);
      _changes = changes..addListener(_onAccount);
      _account = context.session.currentAccount?.id;
    }
  }

  @override
  void dispose() {
    _changes?.removeListener(_onAccount);
    reload.dispose();
    newDesign.dispose();
    for (final c in scrollers) {
      c.dispose();
    }
    super.dispose();
  }

  bool _onScroll(ScrollUpdateNotification n) {
    if (n.metrics.axis != Axis.vertical) return false;
    // The bounce at either end is not a change of direction: toggling the
    // bar there relaid the page mid-bounce and threw the list back up.
    if (n.metrics.outOfRange) return false;
    final delta = n.scrollDelta ?? 0;
    final next = n.metrics.pixels <= 48
        ? false
        : delta > 4
            ? true
            : delta < -4
                ? false
                : compact;
    if (next != compact) setState(() => compact = next);
    return false;
  }

  /// Switches tab with a tick; on the open tab, scrolls it back to the top.
  void _select(int i) {
    if (i == tab) {
      final c = scrollers[i];
      if (!c.hasClients) return;
      HapticFeedback.selectionClick();
      for (final position in c.positions) {
        if (position.pixels <= 0) continue;
        position.animateTo(0, duration: Motion.slow, curve: Motion.settle);
      }
      if (compact) setState(() => compact = false);
      return;
    }
    HapticFeedback.selectionClick();
    setState(() {
      tab = i;
      compact = false;
    });
  }

  static MediaQueryData _withBar(MediaQueryData data, bool wide) {
    if (wide) return data;
    final bottom = math.max(data.padding.bottom, ShellBar.safeMinimum) +
        ShellBar.extent;
    // viewPadding too: a page's floating button is placed by it, and
    // without the bar in it the button sits under the bar.
    return data.copyWith(
        padding: data.padding.copyWith(bottom: bottom),
        viewPadding: data.viewPadding.copyWith(bottom: bottom));
  }

  /// Keeps the pages' state when the window crosses the wide breakpoint
  /// and the navigation moves between the bottom bar and the side rail.
  final _pagesKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    watchLang(context);
    final drafting = Theme.of(context);
    final destinations = [
      (
        const YusalIcon(YIcon.discover, mono: true),
        const YusalIcon(YIcon.discover),
        tr3('发现', 'Шолу', 'Обзор', 'Discover', ky: 'Ачылыштар', uz: 'Kashf qilish')
      ),
      (
        const YusalMarkIcon(),
        // Selected, the tab becomes the three-colour Yusal mark.
        const YusalMarkIcon(selected: true),
        tr3('我的房子', 'Үйлерім', 'Мои дома', 'My houses', ky: 'Үйлөрүм', uz: 'Uylarim')
      ),
      (
        const YusalIcon(YIcon.profile, mono: true),
        const YusalIcon(YIcon.profile),
        tr3('我的', 'Менің', 'Профиль', 'Profile', ky: 'Профиль', uz: 'Profil')
      ),
    ];
    void select(int i) => _select(i);
    // Each tab is its own entrance: its first rows rise in once.
    Widget page(int i, Widget child) => StaggerScope(
        child: PrimaryScrollController(controller: scrollers[i], child: child));
    void openNew() {
      setState(() => tab = ShellTab.houses);
      // Let the houses tab build before opening its picker.
      WidgetsBinding.instance.addPostFrameCallback((_) => newDesign.bump());
    }

    // ⌘K / Ctrl+K: the command palette, for a keyboard (web, desktop, a
    // tablet's keyboard). Everything in it is also a visible control.
    void palette(BuildContext context) => showCommandPalette(
        context,
        shellCommands(context,
            go: (i) {
              if (i != tab) _select(i);
            },
            newDesign: openNew));
    return PlatformReload(
        notifier: reload,
        child: Builder(
            builder: (context) => CallbackShortcuts(
                bindings: {
                  for (final k in paletteShortcuts) k: () => palette(context)
                },
                child: Focus(
                    autofocus: true,
                    child: ShellNav(
            go: (i) => setState(() => tab = i),
            drafting: drafting,
            newDesign: openNew,
            child: PlatformTheme(child: Builder(builder: (context) {
              final t = YTokens.of(context);
              // Phones get the bottom bar; tablets and desktop a side rail,
              // so three icons are not spread across a wide window.
              final wide = MediaQuery.sizeOf(context).width >= yWide;
              final pages =
                  MotionIndexedStack(key: _pagesKey, index: tab, children: [
                page(ShellTab.explore, const HomePage()),
                page(
                    ShellTab.houses,
                    ProjectsPage(
                        drafting: drafting,
                        reload: reload,
                        createRequest: newDesign)),
                page(ShellTab.me, const MePage()),
              ]);
              return Scaffold(
                  // The bar floats over the pages, which scroll under its
                  // glass; the scaffold reports its height as padding.
                  extendBody: !wide,
                  body: Column(children: [
                    Expanded(
                        // This reads the shell's MediaQuery, from above the scaffold, so
                        // the keyboard inset the scaffold already took off
                        // has to go again: otherwise each page's own
                        // scaffold shrinks for the keyboard a second time
                        // and the page is cut off under its search field.
                        // That MediaQuery also lacks the floating bar, so
                        // its room is added to the bottom padding here, at
                        // the bar's open height: lists end above the bar,
                        // and folding the bar does not relay the pages.
                        child: MediaQuery(
                            data: _withBar(
                                MediaQuery.of(context)
                                    .removeViewInsets(removeBottom: true),
                                wide),
                            child: wide
                                ? Row(children: [
                                    SafeArea(
                                        right: false,
                                        child: NavigationRail(
                                            key: const Key('shell-rail'),
                                            selectedIndex: tab,
                                            onDestinationSelected: select,
                                            labelType:
                                                NavigationRailLabelType.all,
                                            groupAlignment: -0.9,
                                            minWidth: 88,
                                            trailing: const Padding(
                                                padding:
                                                    EdgeInsets.only(top: 12),
                                                child: VoiceSlot(size: 52)),
                                            destinations: [
                                              for (final (icon, selected, label)
                                                  in destinations)
                                                NavigationRailDestination(
                                                    icon: icon,
                                                    selectedIcon: selected,
                                                    label: Text(label)),
                                            ])),
                                    VerticalDivider(width: 1, color: t.line),
                                    Expanded(child: pages),
                                  ])
                                : NotificationListener<
                                        ScrollUpdateNotification>(
                                    onNotification: _onScroll, child: pages))),
                  ]),
                  bottomNavigationBar: wide
                      ? null
                      : ValueListenableBuilder(
                          valueListenable: VoiceSlot.revision,
                          builder: (context, _, __) => ShellBar(
                              key: const Key('shell-bar'),
                              selected: tab,
                              compact: compact,
                              onSelect: select,
                              destinations: destinations)));
            })))))));
  }
}

/// ANT's floating tab bar: the sections in one frosted pill and Me apart on
/// the right, so "me" never reads as one more section. The open tab sits
/// on a soft ink highlight (the accent is kept for each screen's main
/// action). While the page scrolls down the bar folds into a smaller,
/// icon-only pill on a spring, and opens again on the way back up.
class ShellBar extends StatelessWidget {
  const ShellBar(
      {super.key,
      required this.selected,
      required this.compact,
      required this.onSelect,
      required this.destinations});
  final int selected;
  final bool compact;
  final ValueChanged<int> onSelect;
  final List<(Widget, Widget, String)> destinations;

  /// The bar's open height and the gap under it, above the safe area.
  static const double extent = 64 + 4;

  /// The least room kept under the bar where the screen has no safe area.
  static const double safeMinimum = 8;

  static const motor.Motion _fold =
      motor.CupertinoMotion.smooth(duration: Duration(milliseconds: 420));

  @override
  Widget build(BuildContext context) {
    // With the assistant, its orb takes the place at the right end and Me
    // joins the other sections; without it Me keeps that place.
    final voice = VoiceSlot.wanted();
    final sections = voice ? destinations.length : destinations.length - 1;
    return SafeArea(
        top: false,
        minimum: const EdgeInsets.only(bottom: safeMinimum),
        // Very large system text would break the pill; labels top out a
        // little above normal and fit themselves from there.
        child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.2,
            child: motor.SingleMotionBuilder(
                motion: _fold,
                value: compact && !Motion.reduced(context) ? 1.0 : 0.0,
                builder: (context, value, _) {
                  final t = value.clamp(0.0, 1.0);
                  final height = lerpDouble(64, 50, t)!;
                  final side = lerpDouble(16, 40, t)!;
                  return Padding(
                      padding: EdgeInsets.fromLTRB(side, 0, side, 4),
                      child: Row(children: [
                        Expanded(
                            child: _GlassPill(
                                height: height,
                                child: _ScrubRow(
                                    count: sections,
                                    selected: selected,
                                    fold: t,
                                    onSelect: onSelect,
                                    children: [
                                      for (var i = 0; i < sections; i++)
                                        ShellBarTab(
                                            icon: destinations[i].$1,
                                            activeIcon: destinations[i].$2,
                                            label: destinations[i].$3,
                                            selected: selected == i,
                                            highlight: false,
                                            fold: t,
                                            onTap: () => onSelect(i)),
                                    ]))),
                        const SizedBox(width: 10),
                        if (voice)
                          VoiceSlot(size: lerpDouble(52, 44, t)!)
                        else
                          _GlassPill(
                              height: height,
                              width: lerpDouble(72, 50, t),
                              child: Row(children: [
                                ShellBarTab(
                                    icon: destinations[sections].$1,
                                    activeIcon: destinations[sections].$2,
                                    label: destinations[sections].$3,
                                    selected: selected == sections,
                                    fold: t,
                                    onTap: () => onSelect(sections)),
                              ])),
                      ]));
                })));
  }
}

class _GlassPill extends StatelessWidget {
  const _GlassPill({required this.child, required this.height, this.width});
  final Widget child;
  final double height;
  final double? width;
  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    return DecoratedBox(
        decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(YRadius.pill),
            boxShadow: [
              BoxShadow(
                  color: t.shadow, blurRadius: 24, offset: const Offset(0, 8)),
            ]),
        child: ClipRRect(
            borderRadius: BorderRadius.circular(YRadius.pill),
            child: Frost(
                sigma: 18,
                child: Container(
                    width: width,
                    height: height,
                    decoration: BoxDecoration(
                        color: t.elevated.withValues(
                            alpha: glassAlpha(context, t.dark ? 0.82 : 0.86)),
                        borderRadius: BorderRadius.circular(YRadius.pill),
                        border:
                            Border.all(color: t.line.withValues(alpha: 0.6))),
                    child: child))));
  }
}

/// The sections of the bar under one lens: the soft ink highlight slides
/// to the open tab on a spring instead of jumping, and a finger that
/// presses the bar and slides along it carries the lens with it, switching
/// tab as it crosses each one (the tabs still answer a plain tap).
class _ScrubRow extends StatelessWidget {
  const _ScrubRow(
      {required this.count,
      required this.selected,
      required this.fold,
      required this.onSelect,
      required this.children});
  final int count;
  final int selected;
  final double fold;
  final ValueChanged<int> onSelect;
  final List<Widget> children;

  static const motor.Motion _slide =
      motor.CupertinoMotion.snappy(duration: Duration(milliseconds: 380));

  void _scrub(BuildContext context, Offset global) {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    final x = box.globalToLocal(global).dx;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    var i = (x / box.size.width * count).floor().clamp(0, count - 1);
    if (rtl) i = count - 1 - i;
    if (i != selected) onSelect(i);
  }

  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    final inBar = selected >= 0 && selected < count;
    Widget lens(double at) => Align(
        alignment: AlignmentDirectional(
            count < 2 ? 0 : -1 + 2 * at / (count - 1), 0),
        child: FractionallySizedBox(
            widthFactor: 1 / count,
            heightFactor: 1,
            child: Padding(
                padding: EdgeInsets.all(lerpDouble(5, 4, fold)!),
                child: DecoratedBox(
                    decoration: ShapeDecoration(
                        color: t.ink.withValues(alpha: t.dark ? 0.12 : 0.07),
                        shape: const StadiumBorder())))));
    return GestureDetector(
        behavior: HitTestBehavior.translucent,
        onHorizontalDragUpdate: (d) => _scrub(context, d.globalPosition),
        child: Stack(children: [
          Positioned.fill(
              child: IgnorePointer(
                  child: AnimatedOpacity(
                      // Me open in its own pill: the lens is not here.
                      opacity: inBar ? 1 : 0,
                      duration: Motion.fast,
                      child: Motion.reduced(context)
                          ? lens(selected.clamp(0, count - 1).toDouble())
                          : motor.SingleMotionBuilder(
                              motion: _slide,
                              value:
                                  selected.clamp(0, count - 1).toDouble(),
                              builder: (context, at, _) => lens(at))))),
          Row(children: children),
        ]));
  }
}

/// One place in [ShellBar]: its icon, and a label that folds away.
class ShellBarTab extends StatelessWidget {
  const ShellBarTab(
      {super.key,
      required this.icon,
      required this.activeIcon,
      required this.label,
      required this.selected,
      required this.fold,
      required this.onTap,
      this.highlight = true});
  final Widget icon;
  final Widget activeIcon;
  final String label;
  final bool selected;

  /// False where the row draws one sliding highlight for all its tabs.
  final bool highlight;

  /// 0 open, 1 folded to icons only.
  final double fold;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    final color = selected ? t.ink : t.muted;
    final open = 1 - fold;
    return Expanded(
        child: Semantics(
            button: true,
            selected: selected,
            label: label,
            excludeSemantics: true,
            child: InkWell(
                onTap: onTap,
                customBorder: const StadiumBorder(),
                child: Container(
                    margin: EdgeInsets.all(lerpDouble(5, 4, fold)!),
                    decoration: ShapeDecoration(
                        color: selected && highlight
                            ? t.ink.withValues(alpha: t.dark ? 0.12 : 0.07)
                            : Colors.transparent,
                        shape: const StadiumBorder()),
                    child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          // The icon of the tab just opened lands with
                          // the small bounce of a choice taken.
                          PopOnActive(
                              active: selected,
                              child: IconTheme.merge(
                                  data: IconThemeData(color: color, size: 22),
                                  child: selected ? activeIcon : icon)),
                          // The label fades first, then gives back its
                          // height so the icons settle in the middle.
                          ClipRect(
                              child: Align(
                                  alignment: Alignment.topCenter,
                                  heightFactor: open,
                                  child: Opacity(
                                      opacity: (1 - fold * 1.8).clamp(0.0, 1.0),
                                      child: Padding(
                                          padding: const EdgeInsets.fromLTRB(
                                              3, 3, 3, 0),
                                          child: Text(label,
                                              maxLines: 1,
                                              softWrap: false,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                  fontSize: YFont.tab,
                                                  letterSpacing: -0.2,
                                                  fontWeight: selected
                                                      ? FontWeight.w700
                                                      : FontWeight.w600,
                                                  color: color)))))),
                        ])))));
  }
}

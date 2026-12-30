import 'package:yusal/features/voice/widgets/voice_overlay.dart' show VoiceSlot;
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:motor/motor.dart' as motor;
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/features/backup/page.dart';
import 'package:yusal/features/home/page.dart';
import 'package:yusal/features/me/page.dart';
import 'package:yusal/features/me/pages/intro.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/features/projects/page.dart';
import 'package:yusal/features/shell/command_palette.dart';
import 'package:yusal/features/shell/widgets/my_home.dart';
import 'package:yusal/features/projects/pages/house_home.dart';
import 'package:yusal/constant/theme.dart';
import 'package:yusal/features/shared/ui/widgets.dart'
    show Frost, frostedGlass, glassAlpha;
import 'package:yusal/features/shared/ui/scope.dart';
import 'package:yusal/features/shared/ui/shell_nav.dart';
import 'package:yusal/features/shared/motion/motion.dart';
import 'package:yusal/features/voice/actions/nav.dart';
import 'package:yusal/features/voice/state/screen.dart';
import 'package:yusal/features/shared/brand/brand.dart';
import 'package:yusal/features/shared/brand/yicon.dart';

/// The app shell: My home and Discover. My home holds my own designs;
/// Discover shows the houses people shared. Me opens from the avatar at
/// the top of either. The design tool keeps the drafting look; everything
/// else uses the platform look.
class PlatformShell extends StatefulWidget {
  const PlatformShell({super.key, this.initialTab = 0});
  final int initialTab;

  /// Whether the first launch opens on the welcome; tests of other pages
  /// turn it off.
  static bool welcome = true;
  @override
  State<PlatformShell> createState() => _PlatformShellState();
}

class _PlatformShellState extends State<PlatformShell>
    with VoiceScreen
    implements ShellTabs {
  late int tab = widget.initialTab;

  @override
  String get screenId => 'shell.${const ['houses', 'explore'][tab]}';

  @override
  void goTab(int i) => setState(() => tab = i);

  @override
  void openMe() => ShellNav.maybeOf(_navContext ?? context)?.openMe?.call();

  /// A context under the shell's [ShellNav], for [openMe].
  BuildContext? _navContext;

  /// The bar tucks into a smaller, icon-only pill while the reader scrolls
  /// down a page, and opens again on the way back up or near the top.
  /// Only the bar listens: folding it rebuilds nothing of the pages.
  final _compact = ValueNotifier(false);

  /// Each tab's main list, so tapping the open tab again goes back to the
  /// top.
  final scrollers = [for (var i = 0; i < 2; i++) ScrollController()];
  final reload = ReloadNotifier();
  final newDesign = ReloadNotifier();
  final _housesKey = GlobalKey();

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
      setState(() => _account = id);
      _compact.value = false;
      reload.bump();
    }
  }

  static const _welcomeSeen = 'welcome-seen';

  @override
  void initState() {
    super.initState();
    if (PlatformShell.welcome) _welcome();
  }

  /// The very first launch opens on the welcome, once; its last button
  /// starts a design, a skip leaves it on My home.
  Future<void> _welcome() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_welcomeSeen) ?? false) return;
    await prefs.setBool(_welcomeSeen, true);
    if (!mounted) return;
    final start = await pushPage<bool>(context, (_) => const IntroPage());
    if (start == true && mounted) _openNew();
  }

  /// My houses, with the ways to start a design open over it.
  void _openNew() {
    setState(() => tab = ShellTab.houses);
    // Let the houses tab build before opening its picker.
    WidgetsBinding.instance.addPostFrameCallback((_) => newDesign.bump());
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
    _compact.dispose();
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
                : _compact.value;
    _compact.value = next;
    return false;
  }

  /// Switches tab with a tick; on the open tab, scrolls it back to the top.
  void _select(int i) {
    if (i == tab) {
      final c = scrollers[i];
      if (!c.hasClients) return;
      Haptic.tick();
      for (final position in c.positions) {
        if (position.pixels <= 0) continue;
        position.animateTo(0, duration: Motion.slow, curve: Motion.settle);
      }
      _compact.value = false;
      return;
    }
    Haptic.tick();
    setState(() => tab = i);
    _compact.value = false;
  }

  static MediaQueryData _withBar(MediaQueryData data, bool wide) {
    if (wide) return data;
    final bottom =
        math.max(data.padding.bottom, ShellBar.safeMinimum) + ShellBar.extent;
    // viewPadding too: a page's floating button is placed by it, and
    // without the bar in it the button sits under the bar.
    return data.copyWith(
        padding: data.padding.copyWith(bottom: bottom),
        viewPadding: data.viewPadding.copyWith(bottom: bottom));
  }

  /// My houses, over the shell: every design, to open, arrange or remove.
  /// The shell's list reads storage again when it closes.
  Future<void> _openHouses(BuildContext context, ThemeData drafting) async {
    await pushPage<void>(
        context, (_) => ProjectsPage(drafting: drafting, reload: reload));
    reload.bump();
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
        const YusalMarkIcon(),
        // Selected, the tab becomes the three-colour Üisal mark.
        const YusalMarkIcon(selected: true),
        tr3('我的家', 'Үйім', 'Мой дом', 'My home', ky: 'Үйүм', uz: 'Uyim')
      ),
      (
        const YusalIcon(YIcon.discover, mono: true),
        const YusalIcon(YIcon.discover),
        tr3('发现', 'Шолу', 'Обзор', 'Discover',
            ky: 'Ачылыштар', uz: 'Kashf qilish')
      ),
    ];
    void select(int i) => _select(i);
    // Each tab is its own entrance: its first rows rise in once.
    Widget page(int i, Widget child) => StaggerScope(
        child: PrimaryScrollController(controller: scrollers[i], child: child));
    void openNew() => _openNew();

    // ⌘K / Ctrl+K: the command palette, for a keyboard (web, desktop, a
    // tablet's keyboard). Everything in it is also a visible control.
    void palette(BuildContext context) => showCommandPalette(
        context,
        shellCommands(context, go: (i) {
          if (i != tab) _select(i);
        }, newDesign: openNew, openMe: openMe));
    // Me on a sheet over the shell. Its links to a tab close it first.
    // Shown from the navigator itself, so the sheet takes the app's theme
    // as it is now and not a copy of the page's: switched to night on the
    // sheet, the sheet goes dark with the page.
    void pushMe(BuildContext context) => showMotionSheet<void>(
        context: Navigator.of(context).context,
        isScrollControlled: true,
        builder: (route) => ShellNav(
            go: (i) {
              Navigator.of(route).popUntil((r) => r.isFirst);
              _select(i);
            },
            drafting: drafting,
            palette: palette,
            newDesign: () {
              Navigator.of(route).popUntil((r) => r.isFirst);
              openNew();
            },
            child: const MeSheet()));
    return PlatformReload(
        notifier: reload,
        child: Builder(
            builder: (context) => CallbackShortcuts(
                    bindings: {
                      for (final k in paletteShortcuts)
                        k: () => palette(context)
                    },
                    child: Focus(
                        autofocus: true,
                        child: ShellNav(
                            go: (i) => setState(() => tab = i),
                            drafting: drafting,
                            palette: palette,
                            newDesign: openNew,
                            openMe: () => pushMe(_navContext ?? context),
                            // One list of my designs for the whole shell: the home page
                            // shows my house, My houses manages them all.
                            child: PlatformTheme(
                                child: HouseHome(
                                    key: _housesKey,
                                    store: context.projectStore,
                                    reload: reload,
                                    createRequest: newDesign,
                                    signIn: requireLogin,
                                    builder: (context, list) {
                                      _navContext = context;
                                      final t = YTokens.of(context);
                                      // Phones get the bottom bar; tablets and desktop a side rail,
                                      // so three icons are not spread across a wide window.
                                      final wide =
                                          MediaQuery.sizeOf(context).width >=
                                              yWide;
                                      final pages = MotionIndexedStack(
                                          key: _pagesKey,
                                          index: tab,
                                          children: [
                                            page(
                                                ShellTab.houses,
                                                MyHome(
                                                    list: list,
                                                    onAllHouses: () =>
                                                        _openHouses(context,
                                                            drafting))),
                                            page(ShellTab.explore,
                                                const HomePage()),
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
                                                            .removeViewInsets(
                                                                removeBottom:
                                                                    true),
                                                        wide),
                                                    child: wide
                                                        ? Row(children: [
                                                            SafeArea(
                                                                right: false,
                                                                child: NavigationRail(
                                                                    key: const Key(
                                                                        'shell-rail'),
                                                                    selectedIndex:
                                                                        tab,
                                                                    onDestinationSelected:
                                                                        select,
                                                                    labelType:
                                                                        NavigationRailLabelType
                                                                            .all,
                                                                    groupAlignment:
                                                                        -0.9,
                                                                    minWidth:
                                                                        88,
                                                                    trailing: const Padding(
                                                                        padding: EdgeInsets.only(
                                                                            top:
                                                                                12),
                                                                        child: VoiceSlot(
                                                                            size:
                                                                                52)),
                                                                    destinations: [
                                                                      for (final (
                                                                            icon,
                                                                            selected,
                                                                            label
                                                                          )
                                                                          in destinations)
                                                                        NavigationRailDestination(
                                                                            icon:
                                                                                icon,
                                                                            selectedIcon:
                                                                                selected,
                                                                            label:
                                                                                Text(label)),
                                                                    ])),
                                                            VerticalDivider(
                                                                width: 1,
                                                                color: t.line),
                                                            Expanded(
                                                                child: pages),
                                                          ])
                                                        : NotificationListener<
                                                                ScrollUpdateNotification>(
                                                            onNotification:
                                                                _onScroll,
                                                            child: pages))),
                                          ]),
                                          bottomNavigationBar: wide
                                              ? null
                                              : ListenableBuilder(
                                                  listenable: Listenable.merge([
                                                    VoiceSlot.revision,
                                                    _compact
                                                  ]),
                                                  builder: (context, _) =>
                                                      ShellBar(
                                                          key: const Key(
                                                              'shell-bar'),
                                                          selected: tab,
                                                          compact:
                                                              _compact.value,
                                                          onSelect: select,
                                                          destinations:
                                                              destinations)));
                                    })))))));
  }
}

/// ANT's floating tab bar: the sections in one frosted pill and the
/// assistant's orb apart on the right, so it never reads as one more
/// section. The open tab sits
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
  static const double extent = 58 + 4;

  /// The least room kept under the bar where the screen has no safe area.
  static const double safeMinimum = 8;

  static const motor.Motion _fold =
      motor.CupertinoMotion.smooth(duration: Duration(milliseconds: 420));

  @override
  Widget build(BuildContext context) {
    // Signed in, the assistant's orb sits at the right end.
    final voice = VoiceSlot.wanted();
    final sections = destinations.length;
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
                  final height = lerpDouble(58, 48, t)!;
                  final side = lerpDouble(28, 56, t)!;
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
                        if (voice) ...[
                          const SizedBox(width: 10),
                          VoiceSlot(size: lerpDouble(52, 44, t)!, beside: true),
                        ],
                      ]));
                })));
  }
}

/// The bar's material, after liquid glass: the page shows through a deep
/// blur, a bright line runs along the top edge where light would catch
/// the rim, and the rim itself fades from light to nothing. With reduce
/// transparency on it is a plain raised surface.
class _GlassPill extends StatelessWidget {
  const _GlassPill({required this.child, required this.height});
  final Widget child;
  final double height;
  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    final glass = frostedGlass(context, small: true);
    return DecoratedBox(
        decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(YRadius.pill),
            // Flat: one quiet shadow lifts the bar off the page, no more.
            boxShadow: [
              if (glass)
                BoxShadow(
                    color: t.shadow.withValues(alpha: t.shadow.a * 1.3),
                    blurRadius: 28,
                    spreadRadius: -4,
                    offset: const Offset(0, 12)),
              BoxShadow(
                  color: t.shadow, blurRadius: 6, offset: const Offset(0, 2)),
            ]),
        child: ClipRRect(
            borderRadius: BorderRadius.circular(YRadius.pill),
            child: Frost(
                sigma: 26,
                small: true,
                child: CustomPaint(
                    foregroundPainter:
                        glass ? _RimPainter(dark: t.dark, line: t.line) : null,
                    child: Container(
                        height: height,
                        decoration: BoxDecoration(
                            gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  t.elevated.withValues(
                                      alpha: glassAlpha(
                                          context, t.dark ? 0.66 : 0.74,
                                          small: true)),
                                  t.elevated.withValues(
                                      alpha: glassAlpha(
                                          context, t.dark ? 0.52 : 0.58,
                                          small: true)),
                                ]),
                            borderRadius: BorderRadius.circular(YRadius.pill),
                            border: glass ? null : Border.all(color: t.line)),
                        child: child)))));
  }
}

/// The glass's rim: a gradient hairline, brightest at the top, and a
/// soft highlight just inside the upper edge.
class _RimPainter extends CustomPainter {
  const _RimPainter({required this.dark, required this.line});
  final bool dark;
  final Color line;
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final shape =
        RRect.fromRectAndRadius(rect, Radius.circular(size.height / 2));
    final bright = YTokens.glint.withValues(alpha: dark ? 0.34 : 0.95);
    canvas
      ..drawRRect(
          shape.deflate(0.5),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1
            ..shader = LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [bright, line.withValues(alpha: 0.5)])
                .createShader(rect))
      ..save()
      ..clipRRect(shape)
      ..drawRRect(
          shape.deflate(1.5).shift(const Offset(0, 1.5)),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2)
            ..shader = LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.center,
                colors: [
                  YTokens.glint.withValues(alpha: dark ? 0.16 : 0.6),
                  YTokens.glint.withValues(alpha: 0),
                ]).createShader(rect))
      ..restore();
  }

  @override
  bool shouldRepaint(_RimPainter old) => old.dark != dark || old.line != line;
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
    // The lens is a drop: it stretches while it travels and narrows
    // again as it lands.
    Widget lens(double at) {
      final away = (at - selected.clamp(0, count - 1)).abs().clamp(0.0, 1.0);
      final stretch = 1 + 0.45 * math.sin(away * math.pi);
      return Align(
          alignment: AlignmentDirectional(
              count < 2 ? 0 : -1 + 2 * at / (count - 1), 0),
          child: FractionallySizedBox(
              widthFactor: math.min(1, stretch / count),
              heightFactor: 1 - 0.12 * math.sin(away * math.pi),
              child: Padding(
                  padding: EdgeInsets.all(lerpDouble(5, 4, fold)!),
                  child: DecoratedBox(
                      decoration: ShapeDecoration(
                          color: t.ink.withValues(alpha: t.dark ? 0.14 : 0.08),
                          shape: const StadiumBorder())))));
    }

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
                              value: selected.clamp(0, count - 1).toDouble(),
                              builder: (context, at, _) => lens(at))))),
          Row(children: children),
        ]));
  }
}

/// One place in [ShellBar]: its icon alone. The name is still read out by
/// a screen reader and shown on touch and hold.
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

  /// 0 open, 1 folded smaller.
  final double fold;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    final color = selected ? t.ink : t.muted;
    return Expanded(
        child: Tooltip(
            message: label,
            excludeFromSemantics: true,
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
                        alignment: Alignment.center,
                        decoration: ShapeDecoration(
                            color: selected && highlight
                                ? t.ink.withValues(alpha: t.dark ? 0.14 : 0.08)
                                : Colors.transparent,
                            shape: const StadiumBorder()),
                        // The icon of the tab just opened lands with the
                        // small bounce of a choice taken, and sits a
                        // little larger than the others.
                        child: PopOnActive(
                            active: selected,
                            child: AnimatedScale(
                                scale: selected ? 1.12 : 1,
                                duration: Motion.base,
                                curve: Motion.settle,
                                child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconTheme.merge(
                                          data: IconThemeData(
                                              color: color,
                                              size: lerpDouble(24, 23, fold)),
                                          child: selected ? activeIcon : icon),
                                      // The open bar names its tabs; folded
                                      // small while reading, the icons do.
                                      Flexible(
                                          child: ClipRect(
                                              child: Align(
                                                  alignment:
                                                      AlignmentDirectional
                                                          .centerStart,
                                                  widthFactor: 1 - fold,
                                                  child: Opacity(
                                                      opacity: 1 - fold,
                                                      child: Padding(
                                                          padding:
                                                              const EdgeInsetsDirectional.only(
                                                                  start: 6),
                                                          child: Text(label,
                                                              maxLines: 1,
                                                              softWrap: false,
                                                              overflow:
                                                                  TextOverflow
                                                                      .fade,
                                                              textScaler:
                                                                  MediaQuery.textScalerOf(context).clamp(
                                                                      maxScaleFactor:
                                                                          1.2),
                                                              style: YText
                                                                  .labelStrong
                                                                  .copyWith(
                                                                      color:
                                                                          color))))))),
                                    ]))))))));
  }
}

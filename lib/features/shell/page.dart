import 'package:yusal/features/voice/widgets/voice_overlay.dart' show VoiceSlot;
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/features/backup/page.dart';
import 'package:yusal/features/home/page.dart';
import 'package:yusal/features/me/page.dart';
import 'package:yusal/features/projects/page.dart';
import 'package:yusal/features/shell/command_palette.dart';
import 'package:yusal/features/shell/widgets/glass_pill.dart';
import 'package:yusal/features/shell/widgets/home_board.dart';
import 'package:yusal/features/shell/widgets/home_capsule.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/constant/theme.dart';
import 'package:yusal/features/shared/ui/scope.dart';
import 'package:yusal/features/shared/ui/shell_nav.dart';
import 'package:yusal/features/shared/motion/motion.dart';
import 'package:yusal/features/voice/actions/nav.dart';
import 'package:yusal/features/voice/state/screen.dart';
import 'package:yusal/features/shared/brand/brand.dart';
import 'package:yusal/features/shared/brand/yicon.dart';

/// The app shell: home, My houses and Me. On a phone home is one page (my
/// house and what it is opened for, then the houses people shared) under
/// two floating controls: notices and my profile at the top, the
/// assistant at the bottom. A wide window keeps a side rail and Discover
/// as its first page. The design tool keeps the drafting look; everything
/// else uses the platform look.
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
      // Rebuilt too: the floating corner shows whose notices and profile
      // these are, and the account is often restored after the first
      // frame.
      setState(() => _account = id);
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
      return;
    }
    HapticFeedback.selectionClick();
    setState(() => tab = i);
  }

  /// The room the floating controls take at the bottom of a phone, and
  /// the least kept under them where the screen has no safe area.
  static const double _floatExtent = 56 + 8;
  static const double _floatSafeMinimum = 8;

  static MediaQueryData _withFloat(MediaQueryData data, bool wide) {
    if (wide) return data;
    final bottom =
        math.max(data.padding.bottom, _floatSafeMinimum) + _floatExtent;
    // viewPadding too: a page's floating button is placed by it, and
    // without this room in it the button sits under the controls.
    return data.copyWith(
        padding: data.padding.copyWith(bottom: bottom),
        viewPadding: data.viewPadding.copyWith(bottom: bottom));
  }

  /// Keeps the pages' state when the window crosses the wide breakpoint
  /// and the navigation moves between the bottom bar and the side rail.
  final _pagesKey = GlobalKey();
  final _housesKey = GlobalKey();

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
        // Selected, the tab becomes the three-colour Üisal mark.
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
    // The ways to start a design open over whatever page is in front.
    void openNew() => newDesign.bump();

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
            palette: palette,
            newDesign: openNew,
            child: PlatformTheme(child: Builder(builder: (context) {
              final t = YTokens.of(context);
              // Phones get the bottom bar; tablets and desktop a side rail,
              // so three icons are not spread across a wide window.
              final wide = MediaQuery.sizeOf(context).width >= yWide;
              // One list of my designs for the whole shell: the home page
              // shows the house, My houses manages them all.
              return HouseHome(
                  key: _housesKey,
                  store: context.projectStore,
                  reload: reload,
                  createRequest: newDesign,
                  builder: (context, list) {
                    final pages = MotionIndexedStack(
                        key: _pagesKey,
                        index: tab,
                        children: [
                          page(
                              ShellTab.explore,
                              // A phone's home is one page: my house and
                              // what it is opened for, then Discover.
                              wide
                                  ? const HomePage()
                                  : HomePage(
                                      lead: HomeBoard(
                                          list: list,
                                          onAllHouses: () =>
                                              _select(ShellTab.houses)))),
                          page(
                              ShellTab.houses,
                              ProjectsPage(
                                  drafting: drafting,
                                  reload: reload,
                                  list: list)),
                          page(ShellTab.me, const MePage()),
                        ]);
                    final inset = MediaQuery.paddingOf(context);
                    return PopScope(
                        // Back from My houses or Me returns home first.
                        canPop: wide || tab == ShellTab.explore,
                        onPopInvokedWithResult: (popped, _) {
                          if (!popped) _select(ShellTab.explore);
                        },
                        child: Scaffold(
                            body: Stack(children: [
                          Positioned.fill(
                              // The pages read the shell's MediaQuery, from
                              // above the scaffold, so the keyboard inset
                              // the scaffold already took off has to go
                              // again: otherwise each page's own scaffold
                              // shrinks for the keyboard a second time and
                              // the page is cut off under its search field.
                              // On a phone the room of the floating
                              // controls is added to the bottom padding:
                              // lists end above them.
                              child: MediaQuery(
                                  data: _withFloat(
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
                                                      NavigationRailLabelType
                                                          .all,
                                                  groupAlignment: -0.9,
                                                  minWidth: 88,
                                                  trailing: const Padding(
                                                      padding: EdgeInsets.only(
                                                          top: 12),
                                                      child:
                                                          VoiceSlot(size: 52)),
                                                  destinations: [
                                                    for (final (
                                                          icon,
                                                          selected,
                                                          label
                                                        ) in destinations)
                                                      NavigationRailDestination(
                                                          icon: icon,
                                                          selectedIcon:
                                                              selected,
                                                          label: Text(label)),
                                                  ])),
                                          VerticalDivider(
                                              width: 1, color: t.line),
                                          Expanded(child: pages),
                                        ])
                                      : pages)),
                          if (!wide) ...[
                            // The floating layer of a phone: notices and
                            // my profile at the top, the assistant at the
                            // bottom, and the way home from another page.
                            // Two corners, two meanings: me on the left,
                            // what is new on the right.
                            if (tab == ShellTab.explore) ...[
                              PositionedDirectional(
                                  top: inset.top + 8,
                                  start: 12,
                                  child: HomeProfile(
                                      onTap: () => _select(ShellTab.me))),
                              PositionedDirectional(
                                  top: inset.top + 8,
                                  end: 12,
                                  child: const HomeCapsule(
                                      key: Key('shell-capsule'))),
                            ] else
                              PositionedDirectional(
                                  start: 16,
                                  bottom: math.max(
                                          inset.bottom, _floatSafeMinimum) +
                                      4,
                                  child: _HomePill(
                                      onTap: () => _select(ShellTab.explore))),
                            PositionedDirectional(
                                end: 16,
                                bottom:
                                    math.max(inset.bottom, _floatSafeMinimum) +
                                        4,
                                child: const VoiceSlot(size: 56)),
                          ],
                        ])));
                  });
            })))))));
  }
}

/// The way back to the home page from My houses or Me, where the tab bar
/// used to be: one glass pill at the bottom, across from the assistant.
class _HomePill extends StatelessWidget {
  const _HomePill({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    final label = tr3('首页', 'Басты', 'Главная', 'Home',
        ky: 'Башкы бет', uz: 'Bosh sahifa');
    return MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.3,
        child: GlassPill(
            height: 56,
            child: Semantics(
                button: true,
                label: label,
                excludeSemantics: true,
                child: InkWell(
                    key: const Key('shell-home'),
                    customBorder: const StadiumBorder(),
                    onTap: onTap,
                    child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(YIcons.chevronLeft, size: 20, color: t.ink),
                          const SizedBox(width: 4),
                          const YusalMarkIcon(selected: true),
                          const SizedBox(width: 8),
                          Text(label,
                              style: YText.labelStrong.copyWith(color: t.ink)),
                        ]))))));
  }
}

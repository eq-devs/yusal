import 'package:flutter/material.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/shared/ui/scope.dart';
import 'package:yusal/features/shared/ui/widgets.dart' show Avatar;
import 'package:yusal/service/settings/settings.dart';

/// Tabs of the app shell, in order: my own houses first, then the houses
/// people shared. Me is not a tab: it opens from the avatar at the top of
/// either page.
abstract final class ShellTab {
  static const houses = 0;
  static const explore = 1;
}

/// Lets pages switch shell tabs (e.g. "＋ → design" opens My houses) and
/// open the design tool with its own drafting look.
class ShellNav extends InheritedWidget {
  const ShellNav(
      {super.key,
      required this.go,
      required this.drafting,
      required this.newDesign,
      this.openMe,
      this.palette,
      required super.child});
  final void Function(int tab) go;
  final ThemeData drafting;

  /// Opens My houses with the template picker for a new design.
  final VoidCallback newDesign;

  /// Opens Me over the shell: the person, their settings and posts.
  final VoidCallback? openMe;

  /// Opens the list of everything the app can do, to search and run:
  /// the keyboard's ⌘K, given to a finger.
  final void Function(BuildContext context)? palette;

  static ShellNav? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<ShellNav>();

  @override
  bool updateShouldNotify(ShellNav old) => false;
}

/// The way to Me at the top of a main page: the person's initial, or the
/// profile glyph before they sign in. [mark] puts what is new on it.
class MeButton extends StatelessWidget {
  const MeButton({super.key, this.mark});
  final Widget Function(Widget child)? mark;

  @override
  Widget build(BuildContext context) {
    final open = ShellNav.maybeOf(context)?.openMe;
    if (open == null) return const SizedBox.shrink();
    return OnChange(builder: (context) {
      final name = context.session.currentAccount?.displayName;
      final face =
          name == null ? const Icon(YIcons.profile) : Avatar(name, size: 32);
      return IconButton(
          key: const Key('me-button'),
          tooltip: tr3('我的', 'Менің', 'Профиль', 'Profile',
              ky: 'Профиль', uz: 'Profil'),
          onPressed: open,
          // A low header would squeeze the round face inside the padding.
          padding: EdgeInsets.zero,
          icon: mark?.call(face) ?? face);
    });
  }
}

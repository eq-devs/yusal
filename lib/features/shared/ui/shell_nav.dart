import 'package:flutter/material.dart';

/// Tabs of the app shell, in order.
abstract final class ShellTab {
  static const explore = 0;
  static const houses = 1;
  static const me = 2;
}

/// Lets pages switch shell tabs (e.g. "＋ → design" opens My houses) and
/// open the design tool with its own drafting look.
class ShellNav extends InheritedWidget {
  const ShellNav(
      {super.key,
      required this.go,
      required this.drafting,
      required this.newDesign,
      this.palette,
      required super.child});
  final void Function(int tab) go;
  final ThemeData drafting;

  /// Opens My houses with the template picker for a new design.
  final VoidCallback newDesign;

  /// Opens the list of everything the app can do, to search and run:
  /// the keyboard's ⌘K, given to a finger.
  final void Function(BuildContext context)? palette;

  static ShellNav? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<ShellNav>();

  @override
  bool updateShouldNotify(ShellNav old) => false;
}

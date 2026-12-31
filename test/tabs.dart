import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/service/settings/settings.dart';

const _pro = {'qty', 'build', 'det', 'heat'};

/// Turns on the editor's professional pages, as its switch does.
Future<void> showProPages(WidgetTester t) async {
  final editor = find.byType(HouseEditor);
  ProviderScope.containerOf(t.element(editor.first))
      .read(settingsProvider.notifier)
      .setPro(true);
  await t.pumpAndSettle();
}

/// Opens the issue list: from the hint on the plan when it shows, else
/// from "design check" in the editor's menu.
Future<void> openIssues(WidgetTester t) async {
  final hint = find.byKey(const Key('plan-issues'));
  if (hint.evaluate().isNotEmpty) {
    await t.tap(hint.first);
    return;
  }
  final phoneMore = find.byKey(const Key('editor-more'));
  if (phoneMore.evaluate().isNotEmpty) {
    await t.tap(phoneMore);
  } else {
    await t.tap(find.byType(PopupMenuButton<String>).first);
  }
  await t.pumpAndSettle();
  final checks = find.byKey(const ValueKey('more-checks'));
  await t.ensureVisible(checks);
  await t.pumpAndSettle();
  await t.tap(checks);
}

const _groups = {
  'draw': ['plan', 'site', 'iss'],
  'view': ['ext', 'walk'],
  'build': ['cost', 'qty', 'build', 'det', 'heat'],
};

/// Opens an editor page. On a phone the plan and the 3D view are the two
/// halves of the bottom switch, and every other page is in "more"; wide
/// screens open the page's group first when its button is not on screen
/// (the short-screen bar keeps all ten in one row).
Future<void> openTab(WidgetTester t, String key) async {
  if (key == 'iss') return openIssues(t);
  if (_pro.contains(key)) await showProPages(t);
  final page = find.byKey(ValueKey('tab-$key'));
  if (page.evaluate().isNotEmpty) {
    await t.ensureVisible(page);
    await t.tap(page);
    return;
  }
  final group = find.byKey(ValueKey(
      'group-${_groups.entries.firstWhere((e) => e.value.contains(key)).key}'));
  if (group.evaluate().isNotEmpty) {
    await t.ensureVisible(group);
    await t.tap(group);
    await t.pumpAndSettle();
    await t.ensureVisible(page);
    await t.tap(page);
    return;
  }
  // The phone layout. Walking inside has the whole screen: its way out
  // comes first, back to 3D.
  final out = find.byKey(const Key('walk-close'));
  if (out.evaluate().isNotEmpty) {
    await t.tap(out);
    await t.pumpAndSettle();
    if (key == 'ext') return;
  }
  // The plan, 3D and the cost are the switch at the top; walking inside
  // is a button of the 3D bar.
  const switched = {
    'plan': 'quick-2d',
    'ext': 'quick-3d',
    'walk': 'quick-3d',
    'cost': 'quick-cost'
  };
  if (switched[key] case final to?) {
    final half = find.byKey(ValueKey(to));
    if (half.evaluate().isEmpty) {
      // Another page is open over the drawing: back returns to the plan.
      await t.tap(find.byType(BackButton));
      await t.pumpAndSettle();
      if (key == 'plan') return;
    }
    await t.tap(half);
    if (key == 'walk') {
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('quick-walk')));
    }
    return;
  }
  // The cost scrolls with its bar.
  await t.ensureVisible(find.byKey(const Key('editor-more')));
  await t.pumpAndSettle();
  await t.tap(find.byKey(const Key('editor-more')));
  await t.pumpAndSettle();
  await t.ensureVisible(page);
  await t.pumpAndSettle();
  await t.tap(page);
}

/// Opens one of the five things on the phone's plan bar, then a choice in
/// its panel when one is named.
Future<void> openPanel(WidgetTester t, String bar, [String? choice]) async {
  for (final key in [bar, if (choice != null) choice]) {
    await t.ensureVisible(find.byKey(ValueKey(key)));
    await t.pumpAndSettle();
    await t.tap(find.byKey(ValueKey(key)));
    await t.pumpAndSettle();
  }
}

// T43, T46: what the questions accept can be drawn, and a new house is
// named in the app's language.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/commands/house_layout.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/projects/pages/house_home.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/storage/project_store.dart';

import 'storage_test.dart' show MemoryFiles;

void main() {
  tearDown(() => appLang = AppLang.zh);

  test('a small two-floor house is never laid out without stairs that fit',
      () {
    var n = 0;
    final plans = housePlans(
        const HouseBrief(width: 8000, depth: 6000, floors: 2, bedrooms: 2),
        name: '',
        timestamp: '2026-12-25T00:00:00Z',
        newId: () => 'p${n++}');
    for (final p in plans) {
      final d = deriveHouse(p.document);
      expect(d.floors.any((f) => f.stairs.isNotEmpty), isTrue);
      expect(d.floors.every((f) => f.stairs.every((s) => s.fits)), isTrue);
    }
  });

  Future<(ProjectStore, DesignList)> mount(WidgetTester t,
      {Future<bool> Function(BuildContext)? gate}) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final store = ProjectStore(fileSystem: MemoryFiles());
    late DesignList list;
    await t.pumpWidget(ProviderScope(
        child: MaterialApp(
            home: HouseHome(
                store: store,
                signIn: gate,
                builder: (context, l) {
                  list = l;
                  return const Scaffold(body: SizedBox.expand());
                }))));
    await t.pumpAndSettle();
    addTearDown(() async {
      await t.pumpWidget(const ProviderScope(child: SizedBox.shrink()));
      await t.pumpAndSettle();
    });
    return (store, list);
  }

  testWidgets(
      'a wish too big to draw, or two floors with no room for stairs, is '
      'turned down in the questions before anyone signs in', (t) async {
    var asked = 0;
    final (_, list) = await mount(t, gate: (_) async {
      asked++;
      return false;
    });
    list.createFromTemplate('wizard');
    await t.pumpAndSettle();
    final fields = find.byType(TextField);
    await t.enterText(fields.at(0), '35');
    await t.enterText(fields.at(1), '30');
    await t.ensureVisible(find.byKey(const Key('wizard-go')));
    await t.tap(find.byKey(const Key('wizard-go')));
    await t.pump();
    expect(find.text('长宽需在 4–30 米之间'), findsOneWidget);
    await t.enterText(fields.at(0), '7');
    await t.enterText(fields.at(1), '6');
    await t.tap(find.byKey(const Key('wizard-floors-2')));
    await t.tap(find.byKey(const Key('wizard-bedrooms-1')));
    await t.pump();
    await t.ensureVisible(find.byKey(const Key('wizard-go')));
    await t.tap(find.byKey(const Key('wizard-go')));
    await t.pump();
    expect(find.textContaining('放不下楼梯'), findsOneWidget);
    expect(asked, 0);
    expect(t.takeException(), isNull);
  });

  testWidgets('too many bedrooms for the house are said under its drawing',
      (t) async {
    final (_, list) = await mount(t);
    list.createFromTemplate('wizard');
    await t.pumpAndSettle();
    final fields = find.byType(TextField);
    await t.enterText(fields.at(0), '10');
    await t.enterText(fields.at(1), '8');
    await t.tap(find.byKey(const Key('wizard-bedrooms-4')));
    await t.pump();
    expect(find.byKey(const Key('wish-small-rooms')), findsOneWidget);
  });

  testWidgets('a house from a template is named in the app language',
      (t) async {
    appLang = AppLang.ru;
    final (store, list) = await mount(t);
    // Opens the design: not waited on, it stays open.
    list.createFromTemplate('three');
    await t.pumpAndSettle();
    final names = [
      for (final p in await store.listProjects()) p.document.meta.name
    ];
    expect(names, ['Один этаж, три комнаты']);
  });
}

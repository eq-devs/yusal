import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/editor/widgets/editor_kit.dart';
import 'package:yusal/service/storage/project_store.dart';

import 'storage_test.dart' show MemoryFiles;
import 'tabs.dart';

/// What can be changed on the details page, the quantities page and the
/// issue list, by the document it leaves.
void main() {
  Future<HouseEditorState> mount(WidgetTester t, String tab) async {
    // Tall enough for every card: the pages build only what is on screen.
    t.view.physicalSize = const Size(1280, 6000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    var id = 0;
    final doc = createKazakhTemplate('2026-10-01T00:00:00Z', () => 'id${id++}',
        names: const {
          'b1': '卧室 1',
          'b2': '卧室 2',
          'cor': '走廊',
          'ent': '门厅',
          'boil': '锅炉房'
        });
    final store = ProjectStore(fileSystem: MemoryFiles());
    final project = await store.createProject(doc);
    await t.pumpWidget(ProviderScope(
        child: MaterialApp(
            home:
                HouseEditor(entry: ProjectEntry(project, doc), store: store))));
    await t.pumpAndSettle();
    addTearDown(() async {
      await t.pumpWidget(const ProviderScope(child: SizedBox.shrink()));
      await t.pumpAndSettle();
    });
    await openTab(t, tab);
    await t.pumpAndSettle();
    return t.state<HouseEditorState>(find.byType(HouseEditor));
  }

  Future<void> tap(WidgetTester t, Finder what) async {
    await t.ensureVisible(what);
    await t.pumpAndSettle();
    await t.tap(what);
    await t.pumpAndSettle();
  }

  testWidgets('the layers of the outer wall are added, moved and taken away',
      (t) async {
    final editor = await mount(t, 'det');
    List<Layer> layers() => editor.history.present.extras.wallLayers;
    final before = layers();
    await tap(t, find.text('添加一层').first);
    expect(layers(), hasLength(before.length + 1));
    await tap(t, find.byTooltip('上移').at(1));
    expect(layers()[0].name, before[1].name);
    expect(layers()[1].name, before[0].name);
    await tap(t, find.byTooltip('删除这一层').first);
    expect(layers().first.name, before[0].name);
    await tap(t, find.byTooltip('恢复默认构造').first);
    expect([for (final l in layers()) l.name],
        [for (final l in defaultWallLayers) l.name]);
    expect(t.takeException(), isNull);
  });

  testWidgets('the foundation changes its type and takes sleeves', (t) async {
    final editor = await mount(t, 'det');
    HouseExtras extras() => editor.history.present.extras;
    final sleeves = extras().sleeves.length;
    await tap(
        t,
        find
            .byWidgetPredicate((w) => w is Btn && w.label.startsWith('+ '))
            .first);
    expect(extras().sleeves, hasLength(sleeves + 1));
    expect(editor.showFoundation, isTrue);
    final type = extras().foundation.type;
    await tap(t, find.textContaining('点此更换'));
    expect(extras().foundation.type, isNot(type));
    expect(t.takeException(), isNull);
  });

  testWidgets('a note is written anew, and the same words are no note',
      (t) async {
    final editor = await mount(t, 'det');
    String? note() => editor.history.present.extras.notes['windows'];
    Future<void> write(String from, String to) async {
      await tap(t, find.text(from));
      await t.enterText(find.byType(TextField), to);
      await tap(t, find.text('确定'));
    }

    const usual = '建议 PVC 多腔型材配双中空 (三玻) 玻璃。';
    await write(usual, '木窗');
    expect(note(), '木窗');
    await write('木窗', usual);
    expect(note(), isNull);
    expect(find.text(usual), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('a window in the schedule changes its sill and its kind',
      (t) async {
    final editor = await mount(t, 'qty');
    Opening opening(String id) => editor.history.present.floors
        .expand((f) => f.openings)
        .firstWhere((o) => o.id == id);
    final window = editor.derived.floors.first.openings
        .map((p) => p.opening)
        .firstWhere((o) => o is WindowOpening);
    await tap(t, find.text('${window.sill}').first);
    await t.enterText(find.byType(TextField), '${window.sill + 50}');
    await tap(t, find.text('确定'));
    expect(opening(window.id).sill, window.sill + 50);
    await tap(t, find.text('窗').first);
    await tap(t, find.widgetWithText(ListTile, '推拉门'));
    expect(opening(window.id), isA<SlidingOpening>());
    expect(t.takeException(), isNull);
  });

  testWidgets('an own issue is marked in a room, changed and deleted',
      (t) async {
    final editor = await mount(t, 'iss');
    List<UserIssue> own() => editor.history.present.extras.issues;
    await tap(t, find.text('添加问题'));
    await tap(t, find.widgetWithText(ChoiceChip, '严重'));
    await t.enterText(find.byType(TextField).first, '确认冻深');
    await tap(t, find.byType(DropdownButtonFormField<String?>));
    await tap(t, find.text('走廊').last);
    await tap(t, find.text('保存'));
    expect(own().single.level, IssueLevel.crit);
    expect(own().single.areas, isNotEmpty);
    await tap(t, find.text('编辑'));
    await t.enterText(find.byType(TextField).first, '问冻深');
    await tap(t, find.text('保存'));
    expect(own().single.title, '问冻深');
    expect(own().single.areas, isNotEmpty, reason: 'the old place is kept');
    await tap(t, find.text('删除').first);
    expect(own(), isEmpty);
    expect(t.takeException(), isNull);
  });
}

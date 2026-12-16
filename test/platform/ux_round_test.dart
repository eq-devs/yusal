import '../support/shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:yusal/app.dart' show HouseApp;
import 'package:yusal/features/projects/page.dart';
import 'package:yusal/features/backup/page.dart' show PlatformReload;
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/features/editor/engine/core/commands/room_commands.dart';
import 'package:yusal/features/editor/page.dart';
import '../support/mock/mock_backend.dart';
import '../support/mock/mock_clock.dart';
import 'package:yusal/features/shared/model/models.dart';
import 'package:yusal/features/shared/ui/components.dart';
import 'package:yusal/features/home/pages/publish_post.dart';
import 'package:yusal/constant/theme.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/shared/ui/widgets.dart';
import 'package:yusal/service/storage/project_store.dart';
import '../storage_test.dart' show MemoryFiles;
import 'explore_test.dart' show launch;
import 'package:yusal/features/shared/brand/yicon.dart';

/// WCAG contrast ratio of two opaque colours.
double contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

const phone = Size(390, 844);

/// A house of mine in the local store, so "My houses" has a card.
Future<void> addDesign(WidgetTester t, ProjectStore store) async {
  var id = 0;
  await store.createProject(createHouse(
      name: '我的测试设计',
      width: 10000,
      depth: 13000,
      columns: 1,
      rows: 1,
      timestamp: '2026-11-04T00:00:00Z',
      newId: () => 'ux_${id++}'));
  // The shell reads my designs once for its home page and My houses: a
  // design put in the store behind its back is announced, as a restored
  // backup is.
  final reload = find.byType(PlatformReload);
  if (reload.evaluate().isNotEmpty) {
    t.widget<PlatformReload>(reload).notifier.bump();
    await t.pumpAndSettle();
  }
}

void main() {
  tearDown(() {
    appLang = AppLang.zh;
    appTheme = ThemeChoice.auto;
  });

  group('contrast', () {
    test('text on any fill of either theme reaches 4.5 : 1', () {
      for (final t in [YTokens.light, YTokens.night]) {
        for (final fill in [t.ink, t.accent, t.ok, t.crit, t.info]) {
          expect(contrast(onFill(fill), fill), greaterThanOrEqualTo(4.5),
              reason: 'onFill on $fill (${t.dark ? 'night' : 'day'})');
        }
        expect(contrast(t.ink, t.bg), greaterThanOrEqualTo(4.5));
        expect(contrast(t.muted, t.bg), greaterThanOrEqualTo(4.5));
        expect(contrast(t.muted, t.card), greaterThanOrEqualTo(4.5));
        expect(contrast(t.accentInk, t.accent), greaterThanOrEqualTo(4.5));
      }
    });

    test('status and accent text reaches 4.5 : 1 on every surface', () {
      for (final t in [YTokens.light, YTokens.night]) {
        final theme = t.dark ? 'night' : 'day';
        for (final text in [t.ok, t.warn, t.crit, t.info, t.accentText]) {
          for (final under in [t.bg, t.surface, t.card, t.elevated]) {
            expect(contrast(text, under), greaterThanOrEqualTo(4.5),
                reason: '$text on $under ($theme)');
          }
          // An unfilled StatusPill: the text over its own tint on the
          // soft surface, the darkest place a pill sits by day.
          final pill = Color.alphaBlend(
              text.withValues(alpha: t.dark ? 0.16 : 0.08), t.surface);
          expect(contrast(text, pill), greaterThanOrEqualTo(4.5),
              reason: '$text on its pill ($theme)');
        }
        final scheme = buildPlatformTheme(t).colorScheme;
        expect(contrast(scheme.onError, scheme.error),
            greaterThanOrEqualTo(4.5),
            reason: 'onError ($theme)');
      }
    });

    test('warning text in the design tool reaches 4.5 : 1', () {
      for (final t in [Tokens.light, Tokens.night]) {
        for (final under in [t.bg, t.panel]) {
          expect(contrast(t.warnText, under), greaterThanOrEqualTo(4.5),
              reason: 'warnText on $under (${t.dark ? 'night' : 'day'})');
        }
      }
    });

    testWidgets('a filled pill is readable at night', (t) async {
      await t.pumpWidget(MaterialApp(
          theme: buildPlatformTheme(YTokens.night),
          home: Builder(
              builder: (context) => Scaffold(
                  body: StatusPill('求点评',
                      color: YTokens.of(context).ink, filled: true)))));
      final text = t.widget<Text>(find.text('求点评'));
      expect(contrast(text.style!.color!, YTokens.night.ink),
          greaterThanOrEqualTo(4.5));
    });
  });

  testWidgets('pills and settings rows are at least 44 px tall to touch',
      (t) async {
    await t.pumpWidget(MaterialApp(
        theme: buildPlatformTheme(YTokens.light),
        home: Scaffold(
            body: Column(children: [
          Row(children: [
            FilterPill(label: '地区', selected: false, onTap: () {}),
          ]),
          SettingsGroup(children: [
            SettingsRow(icon: YIcons.globe, title: '语言', onTap: () {}),
          ]),
        ]))));
    expect(t.getSize(find.byType(FilterPill)).height,
        greaterThanOrEqualTo(yTouch));
    expect(t.getSize(find.byType(SettingsRow)).height,
        greaterThanOrEqualTo(yTouch));
  });

  for (final lang in AppLang.values) {
    testWidgets('system texts follow the app language ($lang)', (t) async {
      await launch(t, route: '/h/post_aigerim', size: phone);
      ProviderScope.containerOf(t.element(find.byType(HouseApp)))
          .read(settingsProvider.notifier)
          .setLang(lang);
      await t.pumpAndSettle();
      final l =
          MaterialLocalizations.of(t.element(find.byType(Scaffold).first));
      expect(
          l.backButtonTooltip,
          switch (lang) {
            AppLang.zh => '返回',
            AppLang.ru => 'Назад',
            AppLang.kk => 'Артқа',
            AppLang.en => 'Back',
            AppLang.ky => 'Артка',
            AppLang.uz => 'Orqaga',
          });
    });
  }

  group('My houses', () {
    testWidgets('a design shows Continue and Share on its card',
        (t) async {
      final (_, store) = await launch(t, size: phone);
      await addDesign(t, store);
      await openShellTab(t, 1);
      // The home page behind shows the same house: look in My houses.
      expect(
          find.descendant(
              of: find.byType(ProjectsPage),
              matching: find.text('我的测试设计')),
          findsOneWidget);
      expect(find.text('继续设计'), findsOneWidget);
      expect(find.text('分享作品'), findsOneWidget);
      // One title, no second drafting header.
      // (the home page behind has a button of the same name)
      expect(
          find.descendant(
              of: find.byType(ProjectsPage), matching: find.text('我的房子')),
          findsOneWidget);
      expect(find.text('自建房设计工具'), findsNothing);

      await t.tap(find.byTooltip('项目操作'));
      await t.pumpAndSettle();
      expect(find.text('导出设计文件'), findsOneWidget);
      expect(find.text('删除设计'), findsOneWidget);
      await t.tap(find.text('发布作品'));
      await t.pumpAndSettle();
      expect(find.byType(PublishPostPage), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('with no designs the example is offered', (t) async {
      await launch(t, size: phone);
      await openShellTab(t, 1);
      expect(find.byKey(const Key('designs-empty')), findsOneWidget);
      expect(find.byKey(const Key('designs-new')), findsOneWidget);
      // The home page behind offers the example too: look in My houses.
      expect(
          find.descendant(
              of: find.byType(ProjectsPage), matching: find.text('打开这个示例')),
          findsOneWidget);
    });

    testWidgets('the list and the new-design dialog are in Russian', (t) async {
      appLang = AppLang.ru;
      final (_, store) = await launch(t, size: phone, lang: AppLang.ru);
      await addDesign(t, store);
      await openShellTab(t, 1);
      expect(find.text('Мои проекты'), findsOneWidget);
      expect(find.text('Продолжить'), findsOneWidget);
      expect(find.text('Поделиться'), findsOneWidget);
      await t.tap(find.byKey(const Key('designs-new')));
      await t.pumpAndSettle();
      // The ways to start, then the one that asks for a size.
      await t.tap(find.text('Начать с размеров'));
      await t.pumpAndSettle();
      expect(find.text('Название проекта'), findsOneWidget);
      expect(find.text('Ширина (слева направо)'), findsOneWidget);
      // Nothing Kazakh is left in the dialog.
      expect(find.textContaining('Жоба'), findsNothing);
      await t.tap(find.text('Отмена'));
      await t.pumpAndSettle();
      // The other ways to start are one sheet away, in Russian too.
      await t.tap(find.byKey(const Key('designs-template')));
      await t.pumpAndSettle();
      expect(find.text('С чего начнём?'), findsOneWidget);
      expect(find.text('Нарисовать контур'), findsOneWidget);
      expect(find.text('Казахский сельский дом'), findsOneWidget);
      expect(find.textContaining('Үлгі'), findsNothing);
      expect(t.takeException(), isNull);
    });

    testWidgets('deleting a design asks first and removes it', (t) async {
      final (_, store) = await launch(t, size: phone);
      await addDesign(t, store);
      await openShellTab(t, 1);
      await t.tap(find.byTooltip('项目操作'));
      await t.pumpAndSettle();
      await t.tap(find.text('删除设计'));
      await t.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect((await store.listProjects()).length, 1);
      await t.tap(find.widgetWithText(FilledButton, '删除'));
      await t.pumpAndSettle();
      expect(await store.listProjects(), isEmpty);
      expect(find.byKey(const Key('designs-empty')), findsOneWidget);
    });
  });

  testWidgets(
      'on a phone the design tool keeps language and theme in its menu, '
      'and all three languages can be chosen', (t) async {
    t.view.physicalSize = phone;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    var id = 0;
    final doc = createHouse(
        name: '手机上的设计',
        width: 10000,
        depth: 13000,
        columns: 1,
        rows: 1,
        timestamp: '2026-11-04T00:00:00Z',
        newId: () => 'ed_${id++}');
    final store = ProjectStore(fileSystem: MemoryFiles());
    final pid = await store.createProject(doc);
    await t.pumpWidget(ProviderScope(
        child: MaterialApp(
            home: HouseEditor(entry: ProjectEntry(pid, doc), store: store))));
    await t.pumpAndSettle();
    // The two switches no longer sit in the header's scrolling row.
    expect(find.text('Қазақша'), findsNothing);
    expect(find.text('Русский'), findsNothing);
    await t.tap(find.byTooltip('更多操作'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.textContaining('语言'));
    await t.pumpAndSettle();
    await t.tap(find.textContaining('语言'));
    await t.pumpAndSettle();
    for (final name in ['Қазақша', 'Русский', '中文']) {
      expect(find.text(name), findsOneWidget);
    }
    await t.tap(find.text('Русский'));
    await t.pumpAndSettle();
    expect(appLang, AppLang.ru);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox.shrink());
    await t.pumpAndSettle();
  });

  test('demo content is written in the language the app starts in', () async {
    appLang = AppLang.ru;
    final ru = _backend();
    expect((await ru.post('post_aigerim'))!.title,
        'Одноэтажный кирпичный дом для родителей');
    appLang = AppLang.kk;
    final kk = _backend();
    expect((await kk.post('post_aigerim'))!.title,
        'Ата-анама арналған бір қабатты кірпіш үй');
    appLang = AppLang.zh;
    final zh = _backend();
    expect((await zh.post('post_aigerim'))!.title, '给父母盖的一层砖房');
    // No Chinese is left in any Russian title, story or name.
    final cjk = RegExp('[一-鿿]');
    for (final p in await ru.feed(const FeedFilter())) {
      expect(cjk.hasMatch(p.title + p.story), isFalse, reason: p.title);
    }
  });
}

MockBackend _backend() => MockBackend(
    clock: MockClock(DateTime.utc(2026, 11, 3, 9)),
    latency: Duration.zero,
    autoReviewDelay: Duration.zero);

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:share_plus_platform_interface/share_plus_platform_interface.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/commands/house_templates.dart';
import 'package:yusal/features/editor/engine/core/document/extras_planning.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/editor/tabs/builder_link.dart';
import 'package:yusal/features/editor/repository/share_repository.dart';
import 'package:yusal/features/editor/widgets/builder_links_page.dart';
import 'package:yusal/service/api/api_client.dart';
import 'package:yusal/service/api/api_failure.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/storage/project_store.dart';

import 'storage_test.dart' show MemoryFiles;
import 'support/mock/mock_backend.dart';
import 'support/mock/mock_seed.dart';
import 'support/test_scope.dart';

/// The links kept in memory, as yusal-api keeps them.
class FakeShares implements ShareRepository {
  final made = <BuilderLink>[];
  final sent = <List<ShareLine>>[];
  final revoked = <String>[];
  ApiFailure? failure;

  @override
  Future<BuilderLink> create(
      {required String projectId,
      required String name,
      required String summary,
      required String currency,
      required String lang,
      required String designUpdatedAt,
      required List<ShareLine> lines,
      List<int>? picture,
      List<int>? plan}) async {
    if (failure != null) throw failure!;
    sent.add(lines);
    final link = BuilderLink(
        id: 's${made.length}',
        token: 'token${made.length}',
        name: name,
        lines: lines.length,
        createdAt: DateTime.utc(2026, 12, 20),
        designUpdatedAt: designUpdatedAt,
        revoked: false,
        opens: 0,
        quotes: const []);
    made.insert(0, link);
    return link;
  }

  @override
  Future<List<BuilderLink>> links(String projectId) async {
    if (failure != null) throw failure!;
    return [...made];
  }

  @override
  Future<void> revoke(String id) async {
    revoked.add(id);
    final i = made.indexWhere((l) => l.id == id);
    made[i] = _with(made[i], revoked: true);
  }

  /// A builder opens link [i] and answers.
  void answer(int i, BuilderQuote q) =>
      made[i] = _with(made[i], opens: 3, quotes: [...made[i].quotes, q]);

  static BuilderLink _with(BuilderLink l,
          {bool? revoked, int? opens, List<BuilderQuote>? quotes}) =>
      BuilderLink(
          id: l.id,
          token: l.token,
          name: l.name,
          lines: l.lines,
          createdAt: l.createdAt,
          designUpdatedAt: l.designUpdatedAt,
          revoked: revoked ?? l.revoked,
          opens: opens ?? l.opens,
          quotes: quotes ?? l.quotes);
}

/// The phone's share sheet, keeping what it was handed.
class FakeShareSheet extends SharePlatform {
  String? text;
  @override
  Future<ShareResult> share(ShareParams params) async {
    text = params.text;
    return const ShareResult('', ShareResultStatus.success);
  }
}

void main() {
  setUp(() => appLang = AppLang.en);
  tearDown(() => appLang = AppLang.zh);

  test('a builder is asked for one price per line of the estimate', () {
    var n = 0;
    final doc =
        createTemplate('three', '2026-11-15T00:00:00Z', () => 'id${n++}');
    final e = estimateCost(doc, deriveHouse(doc), currency: Currency.kzt);
    final lines = builderLines(e);
    expect(lines, isNotEmpty);
    expect({for (final l in lines) l.key}.length, lines.length);
    expect(lines.every((l) => l.name.isNotEmpty && l.quantity > 0), isTrue);
    // Every key is one the estimate takes a price for.
    final keys = {for (final l in e.lines) l.key};
    expect(lines.every((l) => keys.contains(l.key)), isTrue);
  });

  test('a house whose name is long is still sent', () async {
    late Map<String, dynamic> sent;
    final api = ApiClient('https://api.test', client: MockClient((r) async {
      sent = jsonDecode(r.body) as Map<String, dynamic>;
      return http.Response(
          jsonEncode({'success': true, 'data': <String, Object>{'created_at': '2026-12-20T00:00:00Z'}}), 200);
    }));
    await HttpShareRepository(api).create(
        projectId: 'p',
        name: '🏠' * 81,
        summary: '',
        currency: 'kzt',
        lang: 'en',
        designUpdatedAt: '',
        lines: [(key: 'custom', name: 'x' * 200, quantity: 1, unit: 'm')]);
    expect((sent['name'] as String).runes, hasLength(maxShareName));
    expect(sent['name'], startsWith('🏠🏠'));
    expect(((sent['lines'] as List).single as Map)['name'],
        hasLength(maxShareName));
    expect(shareName('Дом'), 'Дом');
  });

  group('in the design tool', () {
    late FakeShares shares;
    late ProjectStore store;
    late String id;
    late FakeShareSheet sheet;

    Future<void> mount(WidgetTester t, {bool signedIn = true}) async {
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final old = SharePlatform.instance;
      SharePlatform.instance = sheet = FakeShareSheet();
      addTearDown(() => SharePlatform.instance = old);
      final b = MockBackend(latency: Duration.zero);
      if (signedIn) b.signInAs(SeedIds.mason);
      shares = FakeShares();
      store = ProjectStore(fileSystem: MemoryFiles());
      var n = 0;
      final doc =
          createTemplate('three', '2026-11-15T00:00:00Z', () => 'id${n++}');
      id = await store.createProject(doc);
      await t.pumpWidget(TestScope(
          repos: b,
          store: store,
          extra: [shareRepositoryProvider.overrideWithValue(shares)],
          child: MaterialApp(
              home: HouseEditor(
                  entry: ProjectEntry(id, doc),
                  store: store,
                  initialTab: 'cost'))));
      await t.pumpAndSettle();
    }

    Future<void> open(WidgetTester t) async {
      await t.tap(find.byKey(const Key('editor-more')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('more-exports')));
      await t.pumpAndSettle();
      // From the cost the sheet asks who it is for; the builder's link is
      // among the other ways of sending the house.
      await t.ensureVisible(find.byKey(const Key('send-more')));
      await t.tap(find.byKey(const Key('send-more')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('more-link')));
      await t.pumpAndSettle();
    }

    Future<void> end(WidgetTester t) async {
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox.shrink());
      await t.pumpAndSettle();
    }

    final erlan = BuilderQuote(
        id: 'q1',
        name: 'Erlan',
        total: 24100000,
        priced: 2,
        prices: const {'concrete': 41000, 'gone': 5},
        note: 'Without the roof',
        updatedAt: DateTime.utc(2026, 12, 21));

    testWidgets('the house is sent as a link, once for the same house',
        (t) async {
      await mount(t);
      await open(t);
      expect(find.byType(BuilderLinksPage), findsOneWidget);
      await t.tap(find.byKey(const Key('builder-link-send')));
      await t.pumpAndSettle();
      expect(shares.sent, hasLength(1));
      expect(shares.sent.single, isNotEmpty);
      expect(sheet.text, contains('/h/token0'));
      // The page now shows the link's state, and sending again sends the
      // same link: the house has not changed.
      expect(find.byKey(const Key('builder-link-opens')), findsOneWidget);
      await t.tap(find.byKey(const Key('builder-link-send')));
      await t.pumpAndSettle();
      expect(shares.sent, hasLength(1));
      await end(t);
    });

    testWidgets("a builder's prices go into the estimate in one step",
        (t) async {
      await mount(t);
      await open(t);
      await t.tap(find.byKey(const Key('builder-link-send')));
      await t.pumpAndSettle();
      shares.answer(0, erlan);
      await t.tap(find.byKey(const Key('builder-link-send')));
      await t.pumpAndSettle();
      expect(find.text('Erlan'), findsOneWidget);
      expect(find.textContaining('24 100 000'), findsOneWidget);
      expect(find.textContaining('2 of ${shares.made[0].lines} priced'),
          findsOneWidget);
      expect(find.text('Without the roof'), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('builder-answer-use-q1')));
      await t.pumpAndSettle();
      // Back on the estimate, with the builder's price in the design; a
      // price for a line the house does not have is left out.
      expect(find.byType(BuilderLinksPage), findsNothing);
      expect(find.text('Prices from Erlan set'), findsOneWidget);
      await t.pump(const Duration(seconds: 5));
      await t.pumpAndSettle();
      final saved = await store.openProject(id);
      expect(saved.extras.cost.prices, {'concrete': 41000});
      await end(t);
    });

    testWidgets('the link is switched off after a yes', (t) async {
      await mount(t);
      await open(t);
      await t.tap(find.byKey(const Key('builder-link-send')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('builder-link-off')));
      await t.pumpAndSettle();
      await t.tap(find.text('Switch off').last);
      await t.pumpAndSettle();
      expect(shares.revoked, ['s0']);
      expect(find.byKey(const Key('builder-link-off')), findsNothing);
      await end(t);
    });

    testWidgets('a link that could not be made says so and sends nothing',
        (t) async {
      await mount(t);
      await open(t);
      shares.failure = const ApiFailure(ApiCodes.network);
      await t.tap(find.byKey(const Key('builder-link-send')));
      await t.pumpAndSettle();
      expect(sheet.text, isNull);
      expect(find.byType(BuilderLinksPage), findsOneWidget);
      await end(t);
    });

    testWidgets('a list that does not load can be asked for again', (t) async {
      await mount(t);
      shares.failure = const ApiFailure(ApiCodes.network);
      await open(t);
      expect(find.byKey(const Key('builder-links-retry')), findsOneWidget);
      shares.failure = null;
      await t.tap(find.byKey(const Key('builder-links-retry')));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('builder-link-send')), findsOneWidget);
      await end(t);
    });
  });

  for (final lang in [AppLang.ru, AppLang.kk, AppLang.en]) {
    testWidgets('320 wide, text x2, $lang: no overflow', (t) async {
      appLang = lang;
      t.view.physicalSize = const Size(320, 640);
      t.view.devicePixelRatio = 1;
      t.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(t.view.reset);
      addTearDown(t.platformDispatcher.clearAllTestValues);
      final shares = FakeShares();
      await shares.create(
          projectId: 'p',
          name: 'House',
          summary: '',
          currency: 'kzt',
          lang: lang.name,
          designUpdatedAt: 'now',
          lines: const [
            (key: 'concrete', name: 'Concrete', quantity: 1, unit: 'm3')
          ]);
      shares.answer(
          0,
          BuilderQuote(
              id: 'q1',
              name: 'A builder with a very long name that goes on and on',
              total: 124100000,
              priced: 1,
              prices: const {'concrete': 41000},
              note: 'A long note about what is and is not included ' * 4,
              updatedAt: DateTime.utc(2026, 12, 21)));
      Future<void> show() async {
        await t.pumpWidget(TestScope(
            repos: MockBackend(latency: Duration.zero)..signInAs(SeedIds.mason),
            extra: [shareRepositoryProvider.overrideWithValue(shares)],
            child: MaterialApp(
                home: BuilderLinksPage(
                    projectId: 'p',
                    currency: '₸',
                    onSend: (_, __) async {},
                    onUse: (_) {}))));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
      }

      await show();
      expect(
          find.byKey(const ValueKey('builder-answer-use-q1')), findsOneWidget);
      // And with nothing sent yet.
      shares.made.clear();
      await t.pumpWidget(const SizedBox.shrink());
      await show();
      expect(find.byKey(const Key('builder-link-send')), findsOneWidget);
    });
  }
}

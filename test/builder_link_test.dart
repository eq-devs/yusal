import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:share_plus_platform_interface/share_plus_platform_interface.dart';
import 'package:yusal/features/editor/engine/core/analysis/builder_prices.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/heat_loss.dart';
import 'package:yusal/features/editor/engine/core/commands/house_templates.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';
import 'package:yusal/features/editor/editor_parts.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/editor/repository/share_repository.dart';
import 'package:yusal/features/editor/widgets/builder_links_page.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/service/api/api_client.dart';
import 'package:yusal/service/api/api_failure.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/storage/project_store.dart';

import 'funnel_test.dart' show names, recordEvents;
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
      required String fingerprint,
      required String seismic,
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
        fingerprint: fingerprint,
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
          fingerprint: l.fingerprint,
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
    final derived = deriveHouse(doc);
    final e = estimateCost(doc, derived, currency: Currency.kzt);
    final lines = builderLines(e, doc, heatLoss(doc, derived));
    // Each says what it is, where the house has decided it.
    String? spec(String key) => lines.firstWhere((l) => l.key == key).spec;
    expect(spec('boiler'), contains('kW'));
    expect(spec('wallIns'), contains('100 mm'));
    expect(spec('masonryExt'), contains('×'));
    expect(spec('concrete'), contains('for estimating, not calculated'));
    expect(spec('gutter'), isEmpty);
    // What the line takes and nothing another line is asked for.
    expect(spec('groundFloor'), contains('100 mm'));
    expect(spec('groundFloor'), isNot(contains('Laminate')));
    expect(spec('groundFloor'), isNot(contains('underfloor')));
    expect(spec('floorScreed'), contains('50 mm'));
    for (final part in ['plaster', 'putty', 'paint', 'laminate']) {
      expect(spec('finishArea'), contains(buyName(part)), reason: part);
    }
    expect(spec('atticIns'), contains('150 mm'));
    // Nothing to decide about digging and a lorry.
    for (final key in ['excavation', 'delivery', 'scaffold', 'formwork']) {
      expect(spec(key), isNull, reason: key);
    }
    // The next builder is told as much, though the prices are now mine.
    final priced = withExtras(
        doc,
        doc.extras.copyWith(
            cost: doc.extras.cost
                .copyWith(prices: {for (final l in e.lines) l.key: 5000})));
    for (final l in builderLines(
        estimateCost(priced, derived, currency: Currency.kzt),
        priced,
        heatLoss(priced, derived))) {
      if (l.key == 'floorScreed') continue;
      expect(l.spec, spec(l.key), reason: l.key);
    }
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
        fingerprint: '',
        seismic: 'y' * 300,
        lines: [
          (key: 'custom', name: 'x' * 200, quantity: 1, unit: 'm', spec: 'z' * 400)
        ]);
    expect(sent['seismic'], hasLength(maxShareSummary));
    expect(((sent['lines'] as List).single as Map)['spec'],
        hasLength(maxShareSpec));
    expect((sent['name'] as String).runes, hasLength(maxShareName));
    expect(sent['name'], startsWith('🏠🏠'));
    expect(((sent['lines'] as List).single as Map)['name'],
        hasLength(maxShareName));
    expect(shareName('Дом'), 'Дом');
  });

  test('what is priced reaches the builder whole, in every language', () {
    addTearDown(() => appLang = AppLang.zh);
    for (final kind in ['three', 'two']) {
      var n = 0;
      final doc = createTemplate(kind, 'x', () => 'i${n++}');
      final derived = deriveHouse(doc);
      final e = estimateCost(doc, derived, currency: Currency.kzt);
      for (final lang in AppLang.values) {
        appLang = lang;
        for (final l in builderLines(e, doc, heatLoss(doc, derived))) {
          expect((l.spec ?? '').runes.length, lessThanOrEqualTo(maxShareSpec),
              reason: '$kind ${lang.name} ${l.key}: ${l.spec}');
        }
      }
    }
  });

  test('an answer is in the money of its link', () {
    final link = builderLinkFrom({
      'id': 'l',
      'token': 't',
      'currency': 'cny',
      'created_at': '2026-12-20T00:00:00Z',
      'quotes': [
        {'id': 'q', 'updated_at': '2026-12-20T00:00:00Z'}
      ]
    });
    expect(link.quotes.single.currency, Currency.cny);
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
        covers: BuilderCovers.materials,
        phone: '+7 700 000 00 00',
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
      expect(find.textContaining('24\u00a0100\u00a0000'), findsOneWidget);
      expect(find.textContaining('2 of ${shares.made[0].lines} priced'),
          findsOneWidget);
      expect(find.text('Without the roof'), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('builder-answer-use-q1')));
      await t.pumpAndSettle();
      // Back on the estimate, with the builder's price in the design; a
      // price for a line the house does not have is left out.
      expect(find.byType(BuilderLinksPage), findsNothing);
      expect(find.text('Prices from Erlan set: 1 / 2'), findsOneWidget);
      await t.pump(const Duration(seconds: 5));
      await t.pumpAndSettle();
      final saved = await store.openProject(id);
      expect(saved.extras.cost.prices, {'concrete': 41000});
      await end(t);
    });

    BuilderQuote quote(BuilderCovers? covers, {Currency? currency}) =>
        BuilderQuote(
        currency: currency,
        id: 'q1',
        name: 'Erlan',
        total: 1,
        priced: 1,
        prices: const {'windows': 51000},
        note: '',
        covers: covers,
        updatedAt: DateTime.utc(2026, 12, 21));

    Future<void> answered(WidgetTester t, BuilderCovers? covers,
        {Currency? currency}) async {
      await mount(t);
      await open(t);
      await t.tap(find.byKey(const Key('builder-link-send')));
      await t.pumpAndSettle();
      shares.answer(0, quote(covers, currency: currency));
      await t.tap(find.byKey(const Key('builder-link-send')));
      await t.pumpAndSettle();
    }

    for (final (covers, check) in <(BuilderCovers, void Function(CostSpec c))>[
      (BuilderCovers.labour, (c) {
        expect(c.labourPrices, {'windows': 51000});
        expect(c.prices, isEmpty);
      }),
      (BuilderCovers.all, (c) {
        expect(c.prices, {'windows': 51000});
        expect(c.installedPrices, ['windows']);
      }),
    ]) {
      testWidgets('${covers.name}: set as meant, and undo puts all of it back',
          (t) async {
        await answered(t, covers);
        final before = (await store.openProject(id)).extras.cost.toJson();
        await t.tap(find.byKey(const ValueKey('builder-answer-use-q1')));
        await t.pumpAndSettle();
        final state = t.state<HouseEditorState>(find.byType(HouseEditor));
        check(state.history.present.extras.cost);
        await t.tap(find.text('Undo'));
        await t.pump();
        expect(state.history.present.extras.cost.toJson(), before);
        for (var i = 0; i < 3; i++) {
          await t.pump(const Duration(seconds: 5));
          await t.pumpAndSettle();
        }
        await end(t);
      });
    }

    testWidgets('a link, an answer and its use are counted once each',
        (t) async {
      SharedPreferences.setMockInitialValues({});
      final seen = recordEvents();
      await answered(t, BuilderCovers.materials);
      // The link was sent a second time and the answer is read again.
      await t.tap(find.byKey(const ValueKey('builder-answer-use-q1')));
      await t.pumpAndSettle();
      final state = t.state<HouseEditorState>(find.byType(HouseEditor));
      unawaited(state.openBuilderLinks());
      await t.pumpAndSettle();
      expect([
        for (final e in names(seen))
          if (e.startsWith('builder')) e
      ], [
        'builder_link_created',
        'builder_price_received',
        'builder_prices_used',
      ]);
      await t.pump(const Duration(seconds: 5));
      await end(t);
    });

    testWidgets('the same prices taken again are not counted again', (t) async {
      SharedPreferences.setMockInitialValues({});
      final seen = recordEvents();
      await answered(t, BuilderCovers.materials);
      final use = find.byKey(const ValueKey('builder-answer-use-q1'));
      await t.tap(use);
      await t.pumpAndSettle();
      final state = t.state<HouseEditorState>(find.byType(HouseEditor));
      unawaited(state.openBuilderLinks());
      await t.pumpAndSettle();
      await t.tap(use);
      await t.pumpAndSettle();
      expect(names(seen).where((e) => e == 'builder_prices_used'), hasLength(1));
      await t.pump(const Duration(seconds: 5));
      await end(t);
    });

    testWidgets('an answer that does not say what it covers is only read',
        (t) async {
      await answered(t, null);
      final use = find.byKey(const ValueKey('builder-answer-use-q1'));
      expect(t.widget<OutlinedButton>(use).onPressed, isNull);
      expect(find.textContaining("doesn't say what the prices include"),
          findsOneWidget);
      await end(t);
    });

    testWidgets('prices in other money are read, never put in', (t) async {
      await answered(t, BuilderCovers.all, currency: Currency.cny);
      final state = t.state<HouseEditorState>(find.byType(HouseEditor, skipOffstage: false));
      expect(state.estimate.currency, Currency.kzt);
      final use = find.byKey(const ValueKey('builder-answer-use-q1'));
      expect(t.widget<OutlinedButton>(use).onPressed, isNull);
      expect(find.text('¥\u00a01'), findsOneWidget);
      expect(find.textContaining('different currencies'), findsOneWidget);
      state.useBuilderPrices(quote(BuilderCovers.all, currency: Currency.cny));
      expect(state.history.present.extras.cost.prices, isEmpty);
      await end(t);
    });

    testWidgets('an answer for the house before a change says so', (t) async {
      await answered(t, BuilderCovers.materials);
      final old = find.byKey(const ValueKey('builder-answer-old-q1'));
      // Taking its prices does not change the house.
      expect(old, findsNothing);
      await t.tap(find.byKey(const ValueKey('builder-answer-use-q1')));
      await t.pumpAndSettle();
      final state = t.state<HouseEditorState>(find.byType(HouseEditor));
      unawaited(state.openBuilderLinks());
      await t.pumpAndSettle();
      expect(old, findsNothing);
      Navigator.of(t.element(find.byType(BuilderLinksPage))).pop();
      await t.pumpAndSettle();
      final wider = state.editor.run('SetFootprintSize', {'width': 14000});
      state.editor.commitState((wider as Applied).newState);
      await t.pumpAndSettle();
      unawaited(state.openBuilderLinks());
      await t.pumpAndSettle();
      expect(old, findsOneWidget);
      await t.pump(const Duration(seconds: 5));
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
          fingerprint: 'old',
          seismic: '',
          lines: const [
            (key: 'concrete', name: 'Concrete', quantity: 1, unit: 'm3', spec: '')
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
                    currency: Currency.kzt,
                    fingerprint: 'now',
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

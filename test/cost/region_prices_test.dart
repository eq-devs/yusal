// What choosing a region did to the prices is said as it is: how many of
// its prices the estimate uses, and that the rest are examples.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/features/editor/cost/region_prices.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/house_estimate.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/editor/repository/price_repository.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/shared/ui/toast.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/storage/project_store.dart';

import '../storage_test.dart' show MemoryFiles;
import '../ui_shots/editor_shots_test.dart' show loadFont;

class _Prices implements PriceRepository {
  _Prices(this.answer);
  final PriceBook? answer;
  @override
  Future<PriceBook?> book(String region, Currency currency) async => answer;
  @override
  Future<void> report(String r, Currency c, List<PriceReport> p) async {}
}

PriceBook _book(Map<String, bool> prices, {Map<String, bool>? labour}) {
  Map<String, PriceQuote> side(Map<String, bool> of) => {
        for (final e in of.entries)
          e.key: PriceQuote(5000,
              source: 'stat', date: '2026-12-01', regional: e.value)
      };
  return PriceBook(
      region: 'almaty',
      currency: Currency.kzt,
      prices: side(prices),
      labour: side(labour ?? {}));
}

void main() {
  // Not inside a test: word of a new font comes late and asks for a frame
  // after the test has ended.
  setUpAll(() => loadFont('Inter', [
        for (final w in [400, 500, 600, 700]) 'assets/fonts/Inter-$w.otf'
      ]));

  var n = 0;
  final plain =
      createKazakhTemplate('2026-12-31T00:00:00Z', () => 'r${n++}');
  final doc = withExtras(
      plain,
      plain.extras.copyWith(
          cost: plain.extras.cost
              .copyWith(region: () => 'almaty', currency: Currency.kzt)));
  String said(PriceBook? book) => regionPricesNote('almaty', book,
      houseEstimate(doc, book: book, currency: Currency.kzt));

  setUp(() => appLang = AppLang.zh);
  tearDown(() => appLang = AppLang.zh);

  test('only prices the house uses are counted', () {
    // Nothing in this house is made of the last one.
    expect(said(_book({'rebar': true, 'windows': true, 'noSuch': true})),
        '阿拉木图：已用 2 种本地价，其余是示例价');
    expect(said(_book({'rebar': true}, labour: {'noSuch': true})),
        '阿拉木图：已用 1 种本地价，其余是示例价');
    expect(said(_book({'rebar': true}, labour: {'masonryExt': true})),
        '阿拉木图：已用 2 种本地价，其余是示例价');
  });

  test('the country standing in for the city is not called local', () {
    expect(said(_book({'rebar': true, 'windows': false})),
        '阿拉木图：已用 1 种本地价，其余不是本地价');
    expect(said(_book({'rebar': false, 'windows': false})),
        '阿拉木图：价目表用上了 2 种价格，其余是示例价');
  });

  test('none, or none read, is said so', () {
    expect(said(_book({})), '阿拉木图：还没有本地价，先用示例价');
    expect(said(_book({'noSuch': true})), '阿拉木图：还没有本地价，先用示例价');
    expect(said(null), '阿拉木图：没取到价格，先用示例价');
    appLang = AppLang.en;
    expect(said(_book({'rebar': true})),
        'Almaty: 1 local price, the rest are examples');
  });

  test('in Russian the word follows the count', () {
    appLang = AppLang.ru;
    expect(said(_book({'rebar': true})),
        'Алматы: 1 местная цена, остальные примерные');
    expect(said(_book({'rebar': true, 'windows': true})),
        'Алматы: 2 местные цены, остальные примерные');
  });

  testWidgets('it is read whole at 320 and 160%', (t) async {
    t.view.physicalSize = const Size(320, 568);
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(t.view.reset);
    late BuildContext page;
    await t.pumpWidget(MaterialApp(
        theme: buildTheme(Tokens.light),
        home: Scaffold(body: Builder(builder: (context) {
          page = context;
          return const SizedBox.expand();
        }))));
    for (final lang in AppLang.values) {
      appLang = lang;
      for (final book in [
        null,
        _book({}),
        _book({'rebar': true, 'windows': true}),
        _book({'rebar': true, 'windows': false}),
        _book({'rebar': false, 'windows': false}),
      ]) {
        final text = said(book);
        showToast(page, text);
        await t.pump();
        await t.pump(const Duration(seconds: 1));
        final p = t.renderObject<RenderParagraph>(find.descendant(
            of: find.text(text), matching: find.byType(RichText)));
        expect(p.didExceedMaxLines, isFalse, reason: text);
      }
    }
    await t.pump(const Duration(seconds: 20));
    await t.pumpAndSettle();
  });

  for (final (what, answer, words) in [
    ('some', _book({'rebar': true}), '阿拉木图：已用 1 种本地价，其余是示例价'),
    ('none', _book({}), '阿拉木图：还没有本地价，先用示例价'),
    ('no answer', null, '阿拉木图：没取到价格，先用示例价'),
  ]) {
    testWidgets('the next step asks for the region and answers: $what',
        (t) async {
      SharedPreferences.setMockInitialValues({'voice-intro-seen': true});
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(ProviderScope(
          overrides: [
            priceRepositoryProvider.overrideWithValue(_Prices(answer))
          ],
          child: MaterialApp(
              home: HouseEditor(
                  entry: ProjectEntry('project', plain),
                  store: ProjectStore(fileSystem: MemoryFiles()),
                  initialTab: 'next'))));
      await t.pumpAndSettle();
      expect(find.byType(SimpleDialog), findsOneWidget);
      await t.tap(find.text('阿拉木图'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      expect(find.textContaining(words), findsOneWidget);
      // On the cost it changed, not on the page of settings.
      expect(find.byKey(const Key('work-sheet')), findsOneWidget);
      expect(find.text('单价和算法'), findsNothing);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox.shrink());
      await t.pumpAndSettle();
    });
  }
}

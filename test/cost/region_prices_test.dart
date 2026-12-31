// What choosing a region did to the prices is said as it is: how many of
// its prices the estimate uses, and that the rest are examples.
import 'package:flutter/material.dart';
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
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/storage/project_store.dart';

import '../storage_test.dart' show MemoryFiles;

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
        '阿拉木图：已用 1 种本地价，其余是全国价或示例价');
    expect(said(_book({'rebar': false, 'windows': false})),
        '阿拉木图：价目表用上了 2 种价格，其余是示例价');
  });

  test('none, or none read, is said so', () {
    expect(said(_book({})), '阿拉木图：还没有本地价，先用示例价');
    expect(said(_book({'noSuch': true})), '阿拉木图：还没有本地价，先用示例价');
    expect(said(null), '阿拉木图：没取到价格，先用示例价');
    appLang = AppLang.en;
    expect(said(_book({'rebar': true})),
        'Almaty: 1 local price used, the rest are examples');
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
      expect(find.byKey(const Key('cost-total')), findsOneWidget);
      expect(find.text('单价和算法'), findsNothing);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox.shrink());
      await t.pumpAndSettle();
    });
  }
}

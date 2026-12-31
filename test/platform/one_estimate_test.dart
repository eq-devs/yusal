import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/app.dart';
import 'package:yusal/features/editor/editor_parts.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/house_estimate.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/model/left_out.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/editor/repository/price_repository.dart';
import 'package:yusal/features/shared/ui/components.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/storage/project_store.dart';

import '../storage_test.dart' show MemoryFiles;
import '../support/mock/mock_backend.dart';
import '../support/test_scope.dart';

class _Prices implements PriceRepository {
  /// Dear enough to show in the short sum of the home page.
  static const almaty = PriceBook(
      region: 'almaty',
      currency: Currency.kzt,
      prices: {'windows': PriceQuote(900000), 'finishArea': PriceQuote(90000)});
  @override
  Future<PriceBook?> book(String region, Currency currency) async =>
      region == 'almaty' && currency == Currency.kzt ? almaty : null;
  @override
  Future<void> report(String r, Currency c, List<PriceReport> p) async {}
}

void main() {
  var n = 0;
  final plain =
      createKazakhTemplate('2026-12-29T00:00:00Z', () => 'one${n++}');
  final doc = withExtras(
      plain,
      plain.extras.copyWith(
          cost: plain.extras.cost
              .copyWith(region: () => 'almaty', currency: Currency.kzt)));

  test('one design, list and currency are worked out once', () {
    CostEstimate at(PriceBook? book, [Currency c = Currency.kzt]) =>
        houseEstimate(doc, book: book, currency: c);
    expect(identical(at(null), at(null)), isTrue);
    expect(identical(at(null), at(_Prices.almaty)), isFalse);
    expect(at(_Prices.almaty).total, greaterThan(at(null).total));
  });

  testWidgets('the home page and the cost page say one sum', (t) async {
    SharedPreferences.setMockInitialValues({'voice-intro-seen': true});
    appLang = AppLang.zh;
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final store = ProjectStore(fileSystem: MemoryFiles());
    await store.createProject(doc);
    final app = testApp(MockBackend(latency: Duration.zero), store: store) as ProviderScope;
    await t.pumpWidget(ProviderScope(overrides: [
      ...app.overrides,
      priceRepositoryProvider.overrideWithValue(_Prices()),
    ], child: const HouseApp()));
    await t.pumpAndSettle();
    final shown = t.widget<Figure>(find.byKey(const Key('home-price'))).value;
    await t.tap(find.byKey(const Key('home-price')));
    await t.pumpAndSettle();
    final editor = t.state<HouseEditorState>(find.byType(HouseEditor));
    final e = editor.estimate;
    // Prices of it are examples: both say the same rounded sum.
    expect(e.examplesInTotal, isTrue);
    expect(shown, contains(roughFigures(e.total)));
    expect(shown, headlineTotal(e, (v) => editor.costCash(v, e.currency)));
    expect(
        t
            .widget<Text>(find.descendant(
                of: find.byKey(const ValueKey('quick-cost')),
                matching: find.byType(Text)))
            .data,
        headlineTotal(e, (v) => editor.costShort(v, e.currency)));
    expect(e.coverage(PriceSource.region), greaterThan(0));
    await t.pumpWidget(const SizedBox.shrink());
    await t.pumpAndSettle();
  });
}

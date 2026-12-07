import 'package:flutter/material.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/home/page.dart';
import 'package:yusal/features/home/widgets/discover.dart';
import 'package:yusal/features/home/widgets/house_card.dart';
import 'package:yusal/features/shared/model/models.dart';
import 'package:yusal/service/settings/settings.dart';
import 'home_loading_test.dart' show CountingBackend, mount;

class _Picks extends CountingBackend {
  FeedFilter? last;
  @override
  Future<List<HousePost>> feed(FeedFilter filter) async {
    last = filter;
    final posts = await super.feed(filter);
    return [
      for (final (i, p) in posts.indexed) i < 3 ? p.copyWith(featured: true) : p
    ];
  }
}

void main() {
  testWidgets('bento tiles narrow the feed, one at a time', (t) async {
    final backend = _Picks();
    await mount(t, backend);
    expect(find.byType(BentoEntries), findsOneWidget);
    await t.tap(find.byKey(const Key('bento-feedback')));
    await t.pumpAndSettle();
    expect(backend.last!.askingFeedback, isTrue);
    await t.tap(find.byKey(const Key('bento-builders')));
    await t.pumpAndSettle();
    expect(backend.last!.openForBuilders, isTrue);
    expect(backend.last!.askingFeedback, isFalse);
    await t.tap(find.byKey(const Key('bento-builders')));
    await t.pumpAndSettle();
    expect(backend.last!.openForBuilders, isFalse);
    expect(t.takeException(), isNull);
  });

  testWidgets('editors picks: a swipe settles on the next house', (t) async {
    await mount(t, _Picks());
    final rail = find.byKey(const Key('featured-rail'));
    await t.scrollUntilVisible(rail, 200,
        scrollable: find.byType(Scrollable).first);
    final pages = t.widget<PageView>(rail).controller!;
    expect(pages.page, 0);
    await t.fling(rail, const Offset(-200, 0), 800);
    await t.pumpAndSettle();
    expect(pages.page, 1);
    expect(t.takeException(), isNull);
  });

  for (final lang in [AppLang.zh, AppLang.ru]) {
    testWidgets('phone grid: two staggered columns fit, $lang at large text',
        (t) async {
      addTearDown(() => HomePage.grid = false);
      await mount(t, _Picks(), width: 360, lang: lang, scale: 1.5);
      expect(find.byType(SliverMasonryGrid), findsNothing);
      final toggle = find.byKey(const Key('feed-layout'));
      await t.ensureVisible(toggle);
      await t.pumpAndSettle();
      await t.tap(toggle);
      await t.pumpAndSettle();
      expect(find.byType(SliverMasonryGrid), findsOneWidget);
      await t.scrollUntilVisible(find.byType(HouseCard).first, 200,
          scrollable: find.byType(Scrollable).first);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('wide screens stagger the feed in columns', (t) async {
    await mount(t, _Picks(), width: 1000);
    expect(find.byType(SliverMasonryGrid), findsOneWidget);
    expect(find.byKey(const Key('feed-layout')), findsNothing);
    expect(t.takeException(), isNull);
  });
}

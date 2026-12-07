import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/home/page.dart';
import 'package:yusal/features/home/pages/post.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/features/home/widgets/critiques.dart';
import 'package:yusal/features/home/widgets/discover.dart';
import 'package:yusal/features/home/widgets/house_card.dart';
import 'package:yusal/features/shared/model/models.dart';
import 'package:yusal/service/settings/settings.dart';
import '../support/mock/mock_seed.dart';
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

/// Fifty houses, to have more than two pages of them.
class _Many extends CountingBackend {
  final pages = <int>[];
  @override
  Future<List<HousePost>> feed(FeedFilter filter) async {
    pages.add(filter.page);
    final one = (await super.feed(const FeedFilter())).first;
    final all = [
      for (var i = 0; i < 50; i++)
        HousePost(
            id: i == 0 ? one.id : 'many-$i',
            ownerId: one.ownerId,
            projectId: one.projectId,
            snapshotId: '',
            title: 'House number $i',
            story: '',
            region: one.region,
            createdAt: one.createdAt,
            updatedAt: one.updatedAt)
    ];
    return all
        .skip((filter.page - 1) * filter.pageSize)
        .take(filter.pageSize)
        .toList();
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

  testWidgets('a hot tag narrows the houses on screen, and lets go', (t) async {
    await mount(t, _Picks());
    final tags = find.byKey(const Key('hot-tags'));
    await t.scrollUntilVisible(tags, 200,
        scrollable: find.byType(Scrollable).first);
    final first = find
        .descendant(of: tags, matching: find.byType(GestureDetector))
        .first;
    final tag = (t.widget(first).key! as ValueKey<String>)
        .value
        .substring('hot-tag-'.length);
    await t.tap(first);
    await t.pumpAndSettle();
    final shown = t.widgetList<HouseCard>(
        find.byType(HouseCard, skipOffstage: false));
    expect(shown, isNotEmpty);
    expect(shown.every((c) => c.post.tags.contains(tag)), isTrue);
    await t.tap(first);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  });

  testWidgets('comments open over the feed at half height, then full',
      (t) async {
    await mount(t, _Picks());
    final count = find.byWidgetPredicate((w) =>
        w.key is ValueKey<String> &&
        (w.key! as ValueKey<String>).value.startsWith('card-comments-'));
    await t.scrollUntilVisible(count.first, 200,
        scrollable: find.byType(Scrollable).first);
    await t.pumpAndSettle();
    await t.tap(count.first);
    await t.pumpAndSettle();
    final sheet = find.byKey(const Key('critique-sheet'));
    expect(sheet, findsOneWidget);
    final half = t.getSize(sheet).height;
    expect(half, closeTo(550, 60));
    await t.drag(sheet, const Offset(0, -300));
    await t.pumpAndSettle();
    expect(t.getSize(sheet).height, greaterThan(half + 200));
    expect(t.takeException(), isNull);
  });

  testWidgets('the feed fetches its next page near the end, then stops',
      (t) async {
    final backend = _Many();
    await mount(t, backend);
    expect(backend.pages.toSet(), {1});
    final list = find.byType(Scrollable).first;
    await t.scrollUntilVisible(find.text('House number 30'), 600,
        scrollable: list, maxScrolls: 200);
    await t.pumpAndSettle();
    expect(backend.pages, containsAll([1, 2]));
    await t.scrollUntilVisible(find.text('House number 49'), 600,
        scrollable: list, maxScrolls: 200);
    await t.pumpAndSettle();
    // Fifty houses are three pages; the short third one ends the list.
    expect(backend.pages.toSet(), {1, 2, 3});
    expect(find.byKey(const Key('feed-more')), findsNothing);
    expect(t.takeException(), isNull);
  });

  test('an @ being typed is found at the caret, and only there', () {
    String? at(String text, [int? caret]) => mentionAt(TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: caret ?? text.length)));
    expect(at('@'), '');
    expect(at('nice roof @Er'), 'Er');
    expect(at('nice roof @Er', 4), isNull);
    expect(at('mail me at a@b'), isNull);
    expect(at('@Erlan thanks'), isNull);
    expect(at('no name here'), isNull);
  });

  testWidgets('typing in search offers matching titles; a tap searches',
      (t) async {
    final backend = _Picks();
    await mount(t, backend);
    await t.tap(find.byKey(const Key('explore-search')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('search-suggestions')), findsNothing);
    final title = (await backend.feed(const FeedFilter())).first.title;
    await t.enterText(find.byType(TextField).first, title.substring(0, 3));
    await t.pump(const Duration(milliseconds: 400));
    await t.pumpAndSettle();
    final offers = find.byKey(const Key('search-suggestions'));
    expect(offers, findsOneWidget);
    await t.tap(find.descendant(of: offers, matching: find.text(title)));
    await t.pumpAndSettle();
    expect(backend.last!.query, title);
    // Offered again the next time the field opens empty.
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList('recent-searches'), [title]);
    expect(t.takeException(), isNull);
  });

  testWidgets('an @ in a comment offers the people of the house', (t) async {
    final backend = _Picks()..signInAs(SeedIds.mason);
    await mount(t, backend);
    final card = find.byType(HouseCard).first;
    await t.scrollUntilVisible(card, 200,
        scrollable: find.byType(Scrollable).first);
    final post = t.widget<HouseCard>(card).post;
    final author = backend.accounts[post.ownerId]!.displayName;
    unawaited(Navigator.of(t.element(card)).push(MaterialPageRoute<void>(
        builder: (_) => PostPage(postId: post.id))));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('post-comment')));
    await t.pumpAndSettle();
    final field = find.byKey(const Key('critique-text'));
    expect(find.byKey(const Key('mention-choices')), findsNothing);
    await t.enterText(field, 'Nice roof @');
    await t.pumpAndSettle();
    final choices = find.byKey(const Key('mention-choices'));
    expect(choices, findsOneWidget);
    await t.tap(find.descendant(of: choices, matching: find.text(author)));
    await t.pumpAndSettle();
    expect(t.widget<TextField>(field).controller!.text,
        'Nice roof @$author ');
    expect(find.byKey(const Key('mention-choices')), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('wide screens stagger the feed in columns', (t) async {
    await mount(t, _Picks(), width: 1000);
    expect(find.byType(SliverMasonryGrid), findsOneWidget);
    expect(find.byKey(const Key('feed-layout')), findsNothing);
    expect(t.takeException(), isNull);
  });
}

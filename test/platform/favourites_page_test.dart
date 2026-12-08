import 'package:flutter/material.dart';
import '../support/test_scope.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/service/settings/settings.dart';
import '../support/mock/mock_backend.dart';
import '../support/mock/mock_seed.dart';
import 'package:yusal/features/me/page.dart';
import 'package:yusal/service/storage/project_store.dart';
import '../storage_test.dart' show MemoryFiles;

void main() {
  testWidgets('a house I hearted shows up under 我的 › 收藏', (t) async {
    appLang = AppLang.zh;
    final b = MockBackend(latency: Duration.zero)..signInAs(SeedIds.roofTeam);
    await b.toggleLike('post_aigerim');
    await t.pumpWidget(TestScope(
        repos: b,
        store: ProjectStore(fileSystem: MemoryFiles()),
        child: const MaterialApp(home: FavouritesPage())));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('fav-house-post_aigerim')), findsOneWidget);
    expect(find.text('把喜欢的房子收藏起来'), findsNothing);
  });

  testWidgets('with nothing saved, the page says where to save from',
      (t) async {
    appLang = AppLang.zh;
    final b = MockBackend(latency: Duration.zero)..signInAs(SeedIds.roofTeam);
    for (final id in await b.likedPosts()) {
      await b.toggleLike(id);
    }
    await t.pumpWidget(TestScope(
        repos: b,
        store: ProjectStore(fileSystem: MemoryFiles()),
        child: const MaterialApp(home: FavouritesPage())));
    await t.pumpAndSettle();
    expect(find.text('把喜欢的房子收藏起来'), findsOneWidget);
    // Opened on its own, nothing hands it the feed: no button to it.
    expect(find.byKey(const Key('fav-empty-browse')), findsNothing);
  });

  testWidgets('with nothing saved, the empty page leads back to the feed',
      (t) async {
    appLang = AppLang.zh;
    final b = MockBackend(latency: Duration.zero)..signInAs(SeedIds.roofTeam);
    for (final id in await b.likedPosts()) {
      await b.toggleLike(id);
    }
    var browsed = 0;
    await t.pumpWidget(TestScope(
        repos: b,
        store: ProjectStore(fileSystem: MemoryFiles()),
        child: MaterialApp(
            home: Builder(
                builder: (context) => TextButton(
                    onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                            builder: (_) =>
                                FavouritesPage(onBrowse: () => browsed++))),
                    child: const Text('open'))))));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('fav-empty-browse')));
    await t.pumpAndSettle();
    expect(browsed, 1);
    expect(find.byType(FavouritesPage), findsNothing);
    expect(t.takeException(), isNull);
  });
}

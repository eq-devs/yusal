// What the pages wait for from the server, on a connection where one
// answer takes [_trip] and a picture [_picture]: each page's list comes
// after one trip, however many houses it has, and a picture seen once is
// not downloaded again.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/home/page.dart';
import 'package:yusal/features/home/state/feed.dart';
import 'package:yusal/features/home/widgets/house_card.dart';
import 'package:yusal/features/shared/ui/components.dart';
import 'package:yusal/features/shared/model/models.dart';
import 'package:yusal/service/storage/local_cache.dart';
import 'package:yusal/service/storage/picture_cache.dart';

import 'package:yusal/service/storage/project_store.dart';

import 'http_backend_test.dart' show FakeApi;
import 'storage_test.dart' show MemoryFiles;
import 'support/mock/mock_backend.dart';
import 'support/test_scope.dart';

const _trip = Duration(milliseconds: 40);
const _picture = Duration(milliseconds: 80);
const _count = 20;

http.Response _ok(Object? data) => http.Response(
    jsonEncode({'success': true, 'data': data, 'msg': '', 'code': ''}), 200,
    headers: {'content-type': 'application/json; charset=utf-8'});

/// [FakeApi] with [_count] liked houses, over a slow connection.
class _Slow extends FakeApi {
  _Slow({this.full = true});

  /// Whether the server knows `liked-posts?full=true`.
  final bool full;
  final asked = <String>[];

  static Map<String, dynamic> house(String id) => {
        'id': id,
        'owner_id': 'u2',
        'snapshot_id': 's$id',
        'title': 'House $id',
        'created_at': '2026-11-05T10:00:00Z',
        'updated_at': '2026-11-05T10:00:00Z',
      };

  @override
  Future<http.Response> handle(http.Request r) async {
    final path = r.url.path;
    asked.add(path);
    await Future<void>.delayed(path.endsWith('/preview') ? _picture : _trip);
    final houses = [for (var i = 0; i < _count; i++) house('h$i')];
    if (path.endsWith('/preview')) {
      return http.Response.bytes(utf8.encode(path), 200);
    }
    return switch (path) {
      '/client/me/liked-posts' => _ok(
          full && r.url.queryParameters['full'] == 'true'
              ? houses
              : [for (final h in houses) h['id']]),
      '/client/me/posts' => _ok(houses),
      '/client/posts' => _ok({'items': houses}),
      '/client/blocks' => _ok(['u9']),
      _ when path.startsWith('/client/posts/h') => _ok(house(path.split('/').last)),
      _ => super.handle(r),
    };
  }
}

Future<TestHttp> _open(_Slow api) async {
  SharedPreferences.setMockInitialValues({});
  final backend =
      TestHttp('https://api.test', client: MockClient(api.handle));
  await backend.auth.signInWithProvider('google', 'id-token');
  api.asked.clear();
  return backend;
}

/// A server that has not answered yet, on a phone that kept its last feed.
class _Waiting extends MockBackend {
  _Waiting() : super(latency: Duration.zero);
  final answer = Completer<void>();
  @override
  Future<List<HousePost>?> keptFeed(FeedFilter f) => super.feed(f);
  @override
  Future<Set<String>?> keptBlocked() async => {};
  @override
  Future<List<HousePost>> feed(FeedFilter f) async {
    await answer.future;
    return super.feed(f);
  }
}

void main() {
  testWidgets('Discover shows the last feed while the server is asked',
      (t) async {
    final b = _Waiting();
    await t.pumpWidget(TestScope(
        repos: b,
        store: ProjectStore(fileSystem: MemoryFiles()),
        child: MaterialApp(
            theme: buildTheme(Tokens.light), home: const HomePage())));
    await t.pump(const Duration(seconds: 1));
    await t.pump(const Duration(seconds: 1));
    expect(find.byType(HouseCard), findsWidgets);
    expect(find.byType(SkeletonList), findsNothing);
    b.answer.complete();
    await t.pumpAndSettle();
    expect(find.byType(HouseCard), findsWidgets);
  });

  late Directory dir;
  setUpAll(() async {
    dir = await Directory.systemTemp.createTemp('yusal_net');
    LocalCache.openIn(dir.path);
    PictureCache.openIn(dir.path);
  });
  tearDownAll(() => dir.delete(recursive: true));
  setUp(() async {
    await LocalCache.clear();
    await PictureCache.clear();
  });

  Future<int> timed(String what, Future<void> Function() run) async {
    final clock = Stopwatch()..start();
    await run();
    // ignore: avoid_print
    print('$what: ${clock.elapsedMilliseconds} ms');
    return clock.elapsedMilliseconds;
  }

  test('favourites come in one answer', () async {
    final api = _Slow();
    final b = await _open(api);
    late List<HousePost> list;
    await timed('favourites, $_count houses',
        () async => list = await b.posts.likedHouses());
    expect([for (final p in list) p.id], [for (var i = 0; i < _count; i++) 'h$i']);
    expect(api.asked, ['/client/me/liked-posts']);
  });

  test('a server that sends ids alone is asked for all at once', () async {
    final api = _Slow(full: false);
    final b = await _open(api);
    late List<HousePost> list;
    final ms = await timed('favourites, old server',
        () async => list = await b.posts.likedHouses());
    expect(list, hasLength(_count));
    expect(ms, lessThan(_trip.inMilliseconds * _count ~/ 2));
  });

  test('my houses and one house do not wait for pictures', () async {
    final api = _Slow();
    final b = await _open(api);
    await timed('my houses', () async {
      expect(await b.posts.myPosts(), hasLength(_count));
    });
    expect(api.asked, ['/client/me/posts']);
    await timed('one house', () async {
      expect((await b.posts.post('h1'))!.preview, isNull);
    });
  });

  test('a picture seen once is not downloaded again', () async {
    final api = _Slow();
    final b = await _open(api);
    await b.posts.myPosts();
    final first = await b.posts.postPreview('h3');
    // It is written to the phone behind the answer.
    for (var i = 0; i < 200 && await PictureCache.read('sh3') == null; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(await PictureCache.read('sh3'), first);
    // The app starts again.
    final later = TestHttp('https://api.test', client: MockClient(api.handle));
    await later.api.loadSession();
    await later.posts.myPosts();
    api.asked.clear();
    await timed('a picture seen before', () async {
      expect(await later.posts.postPreview('h3'), first);
    });
    expect(api.asked, isEmpty);
    // Signed out, none stays on the phone.
    await later.auth.signOut();
    expect(await PictureCache.read('sh3'), isNull);
  });

  test('past the limit the oldest pictures go', () async {
    for (var i = 0; i < PictureCache.kept + 2; i++) {
      await PictureCache.write('${1000 + i}', Uint8List.fromList([1]));
    }
    expect(await PictureCache.read('1001'), isNull);
    expect(await PictureCache.read('1002'), isNotNull);
  });

  group('Discover on a cold start', () {
    const query = (null, FeedSort.newest, '', false, false, 0, null);
    ProviderContainer container(TestHttp b) {
      final c = ProviderContainer(overrides: b.overrides);
      addTearDown(c.dispose);
      return c;
    }

    test('shows the last feed until the server answers', () async {
      final api = _Slow();
      final b = await _open(api);
      expect(await container(b).read(keptFeedProvider(query).future), isNull);
      await container(b).read(feedProvider(query).future);
      await pumpEventQueue();
      // Once the server has answered, the kept one is not shown again.
      expect(await container(b).read(keptFeedProvider(query).future), isNull);

      final later =
          TestHttp('https://api.test', client: MockClient(api.handle));
      await later.api.loadSession();
      api.asked.clear();
      await timed('last feed', () async {
        final kept =
            await container(later).read(keptFeedProvider(query).future);
        expect(kept!.$1, hasLength(_count));
      });
      expect(api.asked, isEmpty);
    });

    test('without the blocked accounts', () async {
      final api = _Slow();
      final b = await _open(api);
      await b.posts.feed(const FeedFilter());
      await pumpEventQueue();
      final later =
          TestHttp('https://api.test', client: MockClient(api.handle));
      await later.api.loadSession();
      // Not known whom: nothing is shown.
      expect(
          await container(later).read(keptFeedProvider(query).future), isNull);
      await LocalCache.write('${later.api.currentId}/blocked', ['u9']);
      expect(await container(later).read(keptFeedProvider(query).future),
          isNotNull);
      await later.moderation.block('u2');
      expect(
          await container(later).read(keptFeedProvider(query).future), isNull);
    });
  });
}

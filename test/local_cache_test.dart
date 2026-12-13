import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/features/shared/model/models.dart';
import 'package:yusal/service/api/api_failure.dart';
import 'package:yusal/service/storage/local_cache.dart';

import 'http_backend_test.dart' show FakeApi;
import 'support/test_scope.dart';

void main() {
  late Directory dir;
  setUpAll(() async {
    dir = await Directory.systemTemp.createTemp('yusal_cache');
    LocalCache.openIn(dir.path);
  });
  tearDownAll(() => dir.delete(recursive: true));

  test('my houses show offline from what the server last sent', () async {
    SharedPreferences.setMockInitialValues({});
    final api = FakeApi();
    var down = false;
    final backend = TestHttp('https://api.test',
        client: MockClient((r) async {
      if (down && r.url.path == '/client/me/posts') {
        throw http.ClientException('offline');
      }
      return api.handle(r);
    }));
    await backend.auth.signInWithProvider('google', 'id-token');

    final online = await backend.posts.myPosts();
    expect(online.single.title, '两层砖房');
    await Future<void>.delayed(Duration.zero); // the cache write

    down = true;
    final offline = await backend.posts.myPosts();
    expect(offline.single.id, online.single.id);
    expect(offline.single.likeCount, 3);

    // Signed out, nothing stays.
    await backend.auth.signOut();
    await backend.auth.signInWithProvider('google', 'id-token');
    await expectLater(backend.posts.myPosts(),
        throwsA(isA<ApiFailure>().having((e) => e.code, 'code', ApiCodes.network)));
  });

  test('the feed opens offline on what the server last sent', () async {
    SharedPreferences.setMockInitialValues({});
    final api = FakeApi();
    var down = false;
    final backend = TestHttp('https://api.test',
        client: MockClient((r) async {
      if (down && r.url.path == '/client/posts') {
        throw http.ClientException('offline');
      }
      return api.handle(r);
    }));

    final online = await backend.posts.feed(const FeedFilter());
    await Future<void>.delayed(Duration.zero); // the cache write

    down = true;
    final offline = await backend.posts.feed(const FeedFilter());
    expect(offline.single.id, online.single.id);
    // A search is not kept: offline it still says so.
    await expectLater(backend.posts.feed(const FeedFilter(query: '砖')),
        throwsA(isA<ApiFailure>().having((e) => e.code, 'code', ApiCodes.network)));
  });
}

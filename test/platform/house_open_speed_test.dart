// Opening someone's house from the feed: every read the page needs leaves
// at once, so the page fills after one trip to the server, not a chain of
// them.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/home/pages/post.dart';
import 'package:yusal/features/shared/model/models.dart';
import 'package:yusal/features/shared/ui/scope.dart';
import 'package:yusal/service/storage/project_store.dart';

import '../storage_test.dart' show MemoryFiles;
import '../support/test_scope.dart';

const _trip = Duration(milliseconds: 400);

const _post = {
  'id': 'p1',
  'owner_id': 'u1',
  'snapshot_id': 's1',
  'title': 'Brick house',
  'story': 'Two floors of brick.',
  'region': 'almaty',
  'area': 120.5,
  'floors': 2,
  'rooms': 4,
  'tags': [],
  'open_for_builders': false,
  'focus': [],
  'show_build': false,
  'status': 'published',
  'like_count': 3,
  'comment_count': 1,
  'rating_sum': 0,
  'rating_count': 0,
  'reuse_count': 0,
  'created_at': '2026-11-05T10:00:00Z',
  'updated_at': '2026-11-05T10:00:00Z',
};

http.Response _ok(Object? data, {Map<String, String> headers = const {}}) =>
    http.Response(
        jsonEncode({'success': true, 'data': data, 'msg': '', 'code': ''}), 200,
        headers: {
          'content-type': 'application/json; charset=utf-8',
          ...headers
        });

void main() {
  testWidgets('a house from the feed fills after one trip to the server',
      (t) async {
    final asked = <(Duration, String)>[];
    final repos = TestHttp('https://api.test', client: MockClient((r) async {
      asked.add((t.binding.clock.now().difference(_start), r.url.path));
      await Future<void>.delayed(_trip);
      return switch (r.url.path) {
        '/client/posts/p1' => _ok(_post),
        '/client/posts/p1/preview' => http.Response('', 404),
        '/client/posts/p1/comments' => _ok([
            {
              'id': 'c1',
              'post_id': 'p1',
              'author_id': 'u2',
              'text': 'Nice roof',
              'created_at': '2026-11-05T11:00:00Z',
            }
          ]),
        '/client/snapshots/s1' => _ok({
            'id': 's1',
            'owner_id': 'u1',
            'design_updated_at': '2026-11-05T10:00:00Z',
            'extracted_at': '2026-11-05T10:00:00Z',
          }),
        final a when a.startsWith('/client/accounts/') => _ok({
            'id': a.split('/').last,
            'display_name': 'Person ${a.split('/').last}',
            'status': 'active',
            'providers': [],
            'created_at': '2026-11-05T10:00:00Z',
          }),
        _ => http.Response('', 404),
      };
    }));
    final list = await _feedPost(repos);
    await t.pumpWidget(TestScope(
        repos: repos,
        store: ProjectStore(fileSystem: MemoryFiles()),
        child: MaterialApp(
            theme: buildTheme(Tokens.light),
            home: Builder(
                builder: (context) => TextButton(
                    onPressed: () => pushPage<void>(
                        context, (_) => PostPage(postId: 'p1', preview: list)),
                    child: const Text('open'))))));
    asked.clear();
    _start = t.binding.clock.now();
    await t.tap(find.text('open'));
    var waited = Duration.zero;
    while (find.text('Nice roof').evaluate().isEmpty &&
        waited < const Duration(seconds: 5)) {
      await t.pump(const Duration(milliseconds: 50));
      waited += const Duration(milliseconds: 50);
    }
    expect(find.text('Nice roof'), findsOneWidget);
    expect(waited, lessThan(_trip * 2),
        reason: 'the reads the page needs should not wait for each other');
    final paths = [for (final (_, path) in asked) path];
    expect(paths.toSet(), hasLength(paths.length),
        reason: 'nothing is downloaded twice');
    for (final path in [
      '/client/posts/p1',
      '/client/posts/p1/comments',
      '/client/snapshots/s1',
      '/client/accounts/u1',
    ]) {
      expect(asked.firstWhere((a) => a.$2 == path).$1, lessThan(_trip),
          reason: '$path leaves at the tap');
    }
    // The commenter's name, asked for once the comment is there.
    await t.pump(_trip);
    await t.pumpAndSettle();
  });
}

var _start = DateTime(2026);

/// The post as the feed has it (no thumbnail yet).
Future<HousePost> _feedPost(TestHttp repos) async => HousePost(
    id: 'p1',
    ownerId: 'u1',
    projectId: '',
    snapshotId: 's1',
    title: 'Brick house',
    story: 'Two floors of brick.',
    region: 'almaty',
    createdAt: DateTime.utc(2026, 11, 5, 10),
    updatedAt: DateTime.utc(2026, 11, 5, 10));

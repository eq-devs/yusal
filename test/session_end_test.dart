// An answer that comes after its session ended, or that was read before a
// write, never reaches the screen.
import 'dart:async';
import 'dart:collection';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/features/home/repository/post_repository.dart';
import 'package:yusal/service/api/api_client.dart';
import 'package:yusal/service/api/api_failure.dart';
import 'package:yusal/service/api/session_store.dart';

class _Session implements SessionStore {
  @override
  Future<StoredSession?> read() async =>
      const StoredSession(refresh: 'rA', access: 'aA', account: _ana);
  @override
  Future<void> saveTokens(String? access, String? refresh) async {}
  @override
  Future<void> saveAccount(Map<String, dynamic> account) async {}
  @override
  Future<void> clear() async {}
}

const _ana = {
  'id': 'ana',
  'display_name': 'Ana',
  'created_at': '2026-01-01T00:00:00Z'
};
const _bolat = {
  'id': 'bolat',
  'display_name': 'Bolat',
  'created_at': '2026-01-01T00:00:00Z'
};

http.Response _ok(Object? data) =>
    http.Response(jsonEncode({'success': true, 'data': data}), 200);

http.Response _fail(int status, String code) =>
    http.Response(jsonEncode({'success': false, 'code': code}), status);

ApiClient _client(Future<http.Response> Function(http.Request) answer) =>
    ApiClient('https://api.test',
        session: _Session(), client: MockClient(answer));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('a list asked for after a write is not the one read before it',
      () async {
    var saved = 'old';
    var reads = 0;
    final slow = Completer<void>();
    final api = _client((r) async {
      if (r.method != 'GET') {
        saved = 'new';
        return _ok(null);
      }
      final answer = saved;
      if (++reads == 1) await slow.future;
      return _ok(answer);
    });
    final before = api.request('GET', '/client/x');
    await pumpEventQueue();
    await api.request('POST', '/client/x');
    final after = api.request('GET', '/client/x');
    final same = api.request('GET', '/client/x');
    slow.complete();
    expect(await before, 'old');
    expect(await after, 'new');
    expect(await same, 'new');
    expect(reads, 2, reason: 'reads asked for together still share one');
  });

  for (final next in [null, _bolat]) {
    test(
        'a late account of someone who signed out '
        '${next == null ? 'signs nobody in' : 'does not replace the next one'}',
        () async {
      final slow = Completer<void>();
      final api = _client((r) async {
        if (r.url.path == '/auth/refresh') {
          return _ok({'access_token': 'aA2', 'refresh_token': 'rA2'});
        }
        await slow.future;
        return _ok(_ana);
      });
      await api.loadSession();
      final sync = api.syncSession();
      final list = api.request('GET', '/client/mine');
      final refused = expectLater(list, throwsA(isA<ApiFailure>()));
      await pumpEventQueue();
      await api.forget();
      if (next != null) {
        api
          ..takeTokens({'access_token': 'aB', 'refresh_token': 'rB'})
          ..setMe(next);
      }
      // No background retry outlives the test.
      api.retryDelays = const [];
      slow.complete();
      await sync;
      await refused;
      expect(api.currentId, next?['id']);
    });
  }

  for (final (code, gone) in [
    ('ACCOUNT_DELETED', ['ana']),
    ('ACCOUNT_DISABLED', <String>[]),
  ]) {
    test('$code on the next start signs out, and says who is gone: $gone',
        () async {
      final api = _client((r) async => _fail(403, code));
      final told = <String>[];
      api.onAccountDeleted = (id) async => told.add(id);
      await api.loadSession();
      await api.syncSession();
      expect(api.currentId, isNull);
      expect(told, gone);
    });
  }

  test('killed while saving a refresh, the phone keeps the new session',
      () async {
    final disk = _Keystore({'access_token': 'a1', 'refresh_token': 'r1'});
    FlutterSecureStorage.setMockInitialValues(disk);
    await expectLater(const SessionStore().saveTokens('a2', 'r2'),
        throwsA(isA<PlatformException>()));
    expect(disk['refresh_token'], 'r2');
  });

  test('a keystore that will not save does not fail what the user did',
      () async {
    final api = ApiClient('https://api.test', session: _Locked(),
        client: MockClient((r) async {
      if (r.url.path == '/auth/refresh') {
        return _ok({'access_token': 'a2', 'refresh_token': 'r2'});
      }
      return r.headers['Authorization'] == 'Bearer a2'
          ? _ok('done')
          : _fail(401, 'UNAUTHORIZED');
    }));
    await api.loadSession();
    expect(await api.request('POST', '/client/x'), 'done');
  });

  test('a picture that failed to load once is asked for again', () async {
    final answers = [429, 200];
    final posts = HttpPostRepository(_client((r) async {
      final status = answers.removeAt(0);
      return http.Response.bytes([1, 2, 3], status);
    }));
    expect(await posts.postPreview('p'), null);
    expect(await posts.postPreview('p'), [1, 2, 3]);
  });

  test('a house without a picture is asked for once', () async {
    var asked = 0;
    final posts = HttpPostRepository(_client((r) async {
      asked++;
      return _fail(404, 'NOT_FOUND');
    }));
    expect(await posts.postPreview('p'), null);
    expect(await posts.postPreview('p'), null);
    expect(asked, 1);
  });
}

class _Locked extends _Session {
  @override
  Future<void> saveTokens(String? access, String? refresh) async =>
      throw PlatformException(code: 'locked');
}

/// A keystore whose app is killed after one write.
class _Keystore extends MapBase<String, String> {
  _Keystore(this._kept);
  final Map<String, String> _kept;
  var _written = false;

  @override
  void operator []=(String key, String value) {
    if (_written) throw PlatformException(code: 'killed');
    _written = true;
    _kept[key] = value;
  }

  @override
  String? operator [](Object? key) => _kept[key];
  @override
  Iterable<String> get keys => _kept.keys;
  @override
  String? remove(Object? key) => _kept.remove(key);
  @override
  void clear() => _kept.clear();
}

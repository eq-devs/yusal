import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart'
    show ChangeNotifier, Listenable, compute, visibleForTesting;
import 'package:flutter/services.dart' show PlatformException;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import 'package:yusal/service/api/api_failure.dart';
import 'package:yusal/service/api/http_client.dart'
    if (dart.library.io) 'package:yusal/service/api/http_client_io.dart';
import 'package:yusal/service/api/account_json.dart';
import 'package:yusal/service/api/session_store.dart';
import 'package:yusal/service/firebase_setup.dart';
import 'package:yusal/features/shared/model/models.dart';

/// The connection to the Go backend (`eq-devs/yusal-api`): requests and
/// their retries, the tokens, and the signed-in account. Each feature's repository keeps its own paths and caches.
///
/// Each feature's `Http…Repository` takes this client and calls [request]
/// and [write] on it, so they all share one session.
/// The backend (yusal-api on the PS.kz server), and the address builders'
/// links are made with. An own domain is built in with
/// `--dart-define=API_BASE_URL=https://NAME` once the server answers on it
/// (yusal-api `deploy/README.md`, "Own domain"); links already sent keep
/// opening on the address they have.
const apiBaseUrl = String.fromEnvironment('API_BASE_URL',
    defaultValue: 'https://yusal.46-247-41-216.sslip.io');

/// A backend with its own clock (the in-memory test fake). Screens read the
/// time through it so tests can move time forward.
abstract interface class ClockSource {
  DateTime get now;
}

/// Fires whenever any data behind the repositories changes.
abstract interface class ChangeSource {
  Listenable get changes;
}

/// What every screen may ask of the backend session: who is signed in, and
/// when anything changed. The app's backend and the test fake both are one.
abstract interface class Session implements ChangeSource {
  Account? get currentAccount;
}

class ApiClient implements Session {
  /// The one client of the app; its session is read before the first frame.
  static final app = ApiClient(apiBaseUrl);

  ApiClient(this.baseUrl,
      {http.Client? client,
      this.timeout = const Duration(seconds: 45),
      this.session = const SessionStore()})
      : _http = client ?? keptClient();

  /// Where the tokens and the signed-in account live between launches.
  final SessionStore session;

  final _changes = ChangeNotifier();
  @override
  Listenable get changes => _changes;

  /// The signed-in account, as the server last sent it.
  Account? _me;

  /// The signed-in account's id.
  String? get currentId => _me?.id;

  @override
  Account? get currentAccount => _me == null || _me!.deleted ? null : _me;

  /// Tells every listening screen that something changed.
  void notify() {
    // ignore: invalid_use_of_visible_for_testing_member, invalid_use_of_protected_member
    _changes.notifyListeners();
  }

  /// e.g. `https://api.example.com`, no trailing slash.
  final String baseUrl;
  final http.Client _http;

  /// How long one request may take before it fails as a network error, so a
  /// server that stops answering mid-request never leaves a spinner forever.
  final Duration timeout;

  /// The refresh in flight, shared by every request that got a 401 at once.
  Future<bool>? _refreshing;

  String? accessToken;
  String? _refresh;

  /// Counts the sessions that ended on this client, so an answer can tell
  /// whether the account that asked is still here.
  int _session = 0;

  // ───────────────────────────── transport ─────────────────────────────

  /// [headers], when given, is called with the headers of the answer that
  /// is decoded (lower-case names), for the few calls that read one.
  Future<dynamic> request(String method, String path,
      {Object? body,
      List<int>? bytes,
      Map<String, String>? query,
      bool auth = true,
      Duration? limit,
      void Function(Map<String, String> headers)? headers}) async {
    final session = _session;
    dynamic mine(dynamic data) {
      if (!auth || session == _session) return data;
      // Signed out, or into another account, while this was on its way: the
      // answer is about someone who is gone, so no screen or cache gets it.
      throw const ApiFailure(ApiCodes.network, 'the session ended');
    }

    // One key for this write, kept across the resend after a refresh and
    // every retry, so the server acts on it once.
    final key = _writeKey(method, auth);
    var res = await sendRaw(method, path,
        body: body,
        bytes: bytes,
        query: query,
        auth: auth,
        limit: limit,
        idempotencyKey: key);
    if (res.statusCode == 401 &&
        auth &&
        _refresh != null &&
        session == _session) {
      if (await _refreshShared()) {
        res = await sendRaw(method, path,
            body: body,
            bytes: bytes,
            query: query,
            auth: auth,
            limit: limit,
            idempotencyKey: key);
        final data = mine(_decodeSeeingRole(res));
        headers?.call(res.headers);
        return data;
      }
    }
    headers?.call(res.headers);
    final json = await _parseLarge(res);
    return auth
        ? mine(_decodeSeeingRole(res, json))
        : ApiClient.decode(res, json: json);
  }

  /// Bodies at least this long are read on another isolate.
  static const _largeBody = 32 * 1024;

  /// [res]'s JSON, read away from the screen's thread when the body is
  /// large (a list of backups carries whole houses): decoded in place it
  /// held up frames, often while a sheet was sliding in. Null for a small
  /// body or one that is not JSON, which [decode] reads (or refuses) itself.
  static Future<Object?> _parseLarge(http.Response res) async {
    final bytes = res.bodyBytes;
    if (bytes.length < _largeBody) return null;
    try {
      return await compute(_parseJson, bytes);
    } on FormatException {
      // Not JSON: decode answers it as the failure it is.
      return null;
    }
  }

  static Object? _parseJson(Uint8List bytes) => jsonDecode(utf8.decode(bytes));

  /// A refresh token is spent once exchanged (the server ends the session
  /// if it sees one again), so every caller shares the refresh in flight.
  Future<bool> _refreshShared() =>
      _refreshing ??= _refreshTokens().whenComplete(() => _refreshing = null);

  /// A 403 FORBIDDEN means the role the app knows is out of date (granted
  /// or revoked since it was read): read the account again so the screens
  /// match what the server allows.
  dynamic _decodeSeeingRole(http.Response res, [Object? json]) {
    if (res.statusCode == 403) {
      try {
        return ApiClient.decode(res, json: json);
      } on ApiFailure catch (e) {
        if (e.code == ApiCodes.forbidden) refreshAccount();
        rethrow;
      }
    }
    return ApiClient.decode(res, json: json);
  }

  Future<void>? _readingAccount;

  /// Reads the signed-in account (its role among it) from the server again
  /// and tells the screens. Never throws; one read at a time.
  Future<void> refreshAccount() {
    if (_refresh == null) return Future.value();
    return _readingAccount ??= () async {
      try {
        setMe(await request('GET', '/client/auth/me') as Map<String, dynamic>);
        notify();
      } on ApiFailure {
        // Offline or signed out meanwhile: the next read tries again.
      }
    }()
        .whenComplete(() => _readingAccount = null);
  }

  /// Ends this session on the server, so a copied refresh token stops
  /// working too. Best effort: offline, the token still expires.
  Future<void> logout() async {
    final token = _refresh;
    if (token == null) return;
    try {
      await sendRaw('POST', '/auth/logout',
          body: {'refresh_token': token}, auth: false);
    } on ApiFailure {
      // Offline.
    }
  }

  /// GETs in flight by URL and token, so screens that ask for the same
  /// thing at once (a badge and a list, two pages in the stack) share one
  /// request instead of each sending its own.
  final _inflight = <String, Future<http.Response>>{};

  /// Waits before each retry of a read that lost its connection.
  static const _retryBackoff = [
    Duration(milliseconds: 300),
    Duration(milliseconds: 1200),
  ];

  /// A fresh `Idempotency-Key` for a signed-in write, null for a read.
  static String? _writeKey(String method, bool auth) =>
      method != 'GET' && auth ? const Uuid().v4() : null;

  /// [bytes] is a raw body (a recording), sent instead of a JSON [body].
  /// [limit] replaces [timeout] for a write that is known to be slow.
  /// [idempotencyKey] names one write across its retries; a signed-in
  /// write without one gets its own.
  Future<http.Response> sendRaw(String method, String path,
      {Object? body,
      List<int>? bytes,
      Map<String, String>? query,
      bool auth = true,
      Duration? limit,
      String? idempotencyKey}) {
    final uri = Uri.parse('$baseUrl$path').replace(
        queryParameters: query == null || query.isEmpty ? null : query);
    final token = auth ? accessToken : null;
    if (method != 'GET') {
      final key = idempotencyKey ?? _writeKey(method, auth);
      Future<http.Response> once() =>
          _sendOnce(method, uri, token, body, limit ?? timeout,
              bytes: bytes, idempotencyKey: key);
      // A keyed write is safe to send again: the server replays its first
      // answer instead of acting twice. Recordings are not resent.
      // Reads begun before this write ended may not know of it: one asked
      // for from here on is sent anew instead of sharing theirs.
      return (key == null || bytes != null ? once() : _retrying(once))
          .whenComplete(_inflight.clear);
    }
    final key = '$uri|$token';
    final running = _inflight[key];
    if (running != null) return running;
    late final Future<http.Response> read;
    read = _sendRead(uri, token).whenComplete(() {
      if (_inflight[key] == read) _inflight.remove(key);
    });
    return _inflight[key] = read;
  }

  /// A read, tried again when the connection drops (a pooled socket the
  /// network or the phone closed while idle, a server restarting behind the
  /// proxy) so a blip never reaches the screen as "connection lost". Reads
  /// are safe to repeat; writes are sent once.
  Future<http.Response> _sendRead(Uri uri, String? token) async {
    for (var attempt = 0;; attempt++) {
      final last = attempt >= _retryBackoff.length;
      try {
        final res = await _sendOnce('GET', uri, token, null,
            last || timeout < _readTimeout ? timeout : _readTimeout);
        if (!last && _retryable(res.statusCode)) {
          await Future<void>.delayed(_retryBackoff[attempt]);
          continue;
        }
        return res;
      } on ApiFailure {
        if (last) rethrow;
        await Future<void>.delayed(_retryBackoff[attempt]);
      }
    }
  }

  /// A keyed write, sent again with the same key when the connection drops
  /// or a proxy answers for a restarting server, so a blip on a like, a
  /// comment or a post never reaches the screen as "connection lost" and
  /// never lands twice.
  Future<http.Response> _retrying(Future<http.Response> Function() send) async {
    for (var attempt = 0;; attempt++) {
      final last = attempt >= _retryBackoff.length;
      try {
        final res = await send();
        if (!last && _retryable(res.statusCode)) {
          await Future<void>.delayed(_retryBackoff[attempt]);
          continue;
        }
        return res;
      } on ApiFailure {
        if (last) rethrow;
        await Future<void>.delayed(_retryBackoff[attempt]);
      }
    }
  }

  /// One read attempt may take this long before it is tried again; a
  /// healthy server answers in well under a second.
  static const _readTimeout = Duration(seconds: 12);

  /// A proxy in front of a restarting server answers these.
  static bool _retryable(int status) =>
      status == 502 || status == 503 || status == 504;

  Future<http.Response> _sendOnce(
      String method, Uri uri, String? token, Object? body, Duration limit,
      {List<int>? bytes, String? idempotencyKey}) async {
    final req = http.Request(method, uri);
    req.headers['Accept'] = 'application/json';
    if (idempotencyKey != null) req.headers['Idempotency-Key'] = idempotencyKey;
    if (token != null) req.headers['Authorization'] = 'Bearer $token';
    if (_deviceId != null) req.headers['X-Device-Id'] = _deviceId!;
    if (body != null) {
      req.headers['Content-Type'] = 'application/json';
      req.body = jsonEncode(body);
    }
    if (bytes != null) {
      req.headers['Content-Type'] = 'application/octet-stream';
      req.bodyBytes = bytes;
    }
    try {
      return await _http
          .send(req)
          .then(http.Response.fromStream)
          .timeout(limit);
    } catch (e) {
      throw ApiFailure(ApiCodes.network, '$e');
    }
  }

  /// [json] is the body already read, when it was ([_parseLarge]).
  static dynamic decode(http.Response res, {Object? json}) {
    Map<String, dynamic> env;
    try {
      env = (json ?? jsonDecode(utf8.decode(res.bodyBytes)))
          as Map<String, dynamic>;
    } catch (_) {
      // Not our envelope (a proxy's page, a cut-off body): a network failure.
      throw _failure(res, ApiCodes.network, 'HTTP ${res.statusCode}');
    }
    if (env['success'] == true) return env['data'];
    throw _failure(res, mapCode(env['code'] as String? ?? ''),
        env['msg'] as String? ?? '');
  }

  /// The last answer the server failed (5xx) with the id it logged it
  /// under, until sign-out. Refusals (4xx) are expected and leave it.
  static ({String requestId, int status})? get lastServerFault =>
      _lastServerFault;
  static ({String requestId, int status})? _lastServerFault;

  /// The failure [res] answers, carrying its `X-Request-Id`. A server fault
  /// is remembered and set on Crashlytics, so a crash that follows it names
  /// the server's log line.
  static ApiFailure _failure(http.Response res, String code, String details) {
    final id = res.headers['x-request-id'];
    if (id != null && res.statusCode >= 500) {
      _lastServerFault = (requestId: id, status: res.statusCode);
      FirebaseSetup.setKey('last_request_id', id);
    }
    return ApiFailure(code, details, id);
  }

  /// Drops [lastServerFault] (sign-out, tests).
  static void forgetServerFault() {
    if (_lastServerFault == null) return;
    _lastServerFault = null;
    FirebaseSetup.setKey('last_request_id', '');
  }

  /// Server codes are the app's [ApiCodes] where they exist.
  @visibleForTesting
  static String mapCode(String code) => switch (code) {
        'UNAUTHORIZED' ||
        'INVALID_TOKEN' ||
        'ACCOUNT_DELETED' =>
          ApiCodes.notSignedIn,
        'ACCOUNT_DISABLED' => ApiCodes.restricted,
        'VALIDATION_ERROR' || 'UNSUPPORTED_PROVIDER' => ApiCodes.invalidInput,
        'INTERNAL_ERROR' || '' => ApiCodes.network,
        _ => code,
      };

  Future<bool> _refreshTokens() async {
    final sent = _refresh;
    final res = await sendRaw('POST', '/auth/refresh',
        body: {'refresh_token': sent}, auth: false);
    // Signed out (or into another account) while the refresh was on its
    // way: its answer belongs to a session that is gone, so keep it from
    // signing the user back in or out.
    if (_refresh != sent) return false;
    if (res.statusCode == 401 || res.statusCode == 403) {
      // The refresh token is expired or the account is gone: sign out.
      final id = currentId;
      if (id != null && _codeOf(res) == 'ACCOUNT_DELETED') {
        await onAccountDeleted?.call(id);
      }
      await forget();
      return false;
    }
    if (res.statusCode != 200) {
      // The server is down or restarting (a proxy answers 502/503): keep the
      // saved session for the next try instead of signing the user out.
      throw _failure(res, ApiCodes.network, 'HTTP ${res.statusCode}');
    }
    takeTokens(ApiClient.decode(res) as Map<String, dynamic>);
    try {
      await saveTokens();
    } on PlatformException catch (e, s) {
      // The keystore is locked or full. The session goes on in memory, and
      // the server takes the token still on disk after a restart.
      FirebaseSetup.report(e, s, where: 'session.save', once: true);
    }
    return true;
  }

  /// Called with the account's id when the server says it was deleted
  /// (from another phone, or by the team), before it is signed out here.
  Future<void> Function(String id)? onAccountDeleted;

  /// The server's own code in a refusal, '' when it is not our envelope.
  static String _codeOf(http.Response res) {
    try {
      final json = jsonDecode(utf8.decode(res.bodyBytes));
      final code = json is Map ? json['code'] : null;
      return code is String ? code : '';
    } on FormatException {
      // A proxy's page: it says nothing about the account.
      return '';
    }
  }

  void takeTokens(Map<String, dynamic> data) {
    accessToken = data['access_token'] as String?;
    _refresh = data['refresh_token'] as String?;
  }

  Future<void> saveTokens() => session.saveTokens(accessToken, _refresh);

  /// A random id for this install, sent as `X-Device-Id` so the dashboard
  /// counts active devices, guests included. Not tied to the account.
  String? _deviceId;
  static const _deviceKey = 'yusal_api.device_id';

  Future<void> _loadDeviceId() async {
    if (_deviceId != null) return;
    final prefs = await SharedPreferences.getInstance();
    _deviceId = prefs.getString(_deviceKey);
    if (_deviceId == null) {
      _deviceId = const Uuid().v4();
      await prefs.setString(_deviceKey, _deviceId!);
    }
  }

  /// Run when the session ends, so repositories drop what they cached for
  /// the account.
  final onForget = <void Function()>[];

  Future<void> forget() async {
    _session++;
    for (final f in onForget) {
      f();
    }
    accessToken = null;
    _refresh = null;
    _me = null;
    forgetServerFault();
    await session.clear();
    notify();
  }

  /// Reads the saved session from disk only: the tokens and the account as
  /// the server last sent it. Signed in from here on, offline included, so
  /// the first frame already shows who is signed in. Cheap; call it before
  /// the first frame, then [syncSession] in the background.
  Future<void> loadSession() async {
    // Side by side: both are disk reads on the cold start's path.
    final (_, saved) = await (_loadDeviceId(), session.read()).wait;
    if (currentId != null) return;
    if (saved == null) return;
    _refresh = saved.refresh;
    accessToken = saved.access;
    if (saved.account case final account?) _me = accountFrom(account);
  }

  /// Brings the saved session up to date with the server: refreshes the
  /// tokens and the account. A revoked session signs the user out; while
  /// the server cannot be reached the saved session stays and this tries
  /// again a few times in the background ([retryDelays]).
  Future<void> syncSession() => _sync(0);

  /// [loadSession], then [syncSession].
  Future<void> restore() async {
    await loadSession();
    await syncSession();
  }

  /// Waits between background sync attempts while the server is down.
  List<Duration> retryDelays = const [
    Duration(seconds: 5),
    Duration(seconds: 15),
    Duration(seconds: 30),
    Duration(minutes: 1),
    Duration(minutes: 2),
  ];

  Future<void> _sync(int attempt) async {
    if (_refresh == null) return;
    try {
      if (!await _refreshShared()) return;
      setMe(await request('GET', '/client/auth/me') as Map<String, dynamic>);
      notify();
    } on ApiFailure catch (e) {
      if (e.code == ApiCodes.network && attempt < retryDelays.length) {
        Timer(retryDelays[attempt], () => _sync(attempt + 1));
      }
    }
  }

  /// The signed-in account as the server just sent it; saved for the next
  /// launch.
  Account setMe(Map<String, dynamic> u) {
    final a = _me = accountFrom(u);
    session.saveAccount(u);
    return a;
  }

  Future<List<Map<String, dynamic>>> getList(String path,
          {Map<String, String>? query}) async =>
      [
        for (final j in await request('GET', path, query: query) as List)
          j as Map<String, dynamic>
      ];

  /// A write: calls, then tells listening screens to reload.
  Future<dynamic> write(String method, String path, {Object? body}) async {
    final data = await request(method, path, body: body);
    notify();
    return data;
  }
}

import 'dart:async';
import 'support/test_scope.dart';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/push/push_setup.dart';

import 'http_backend_test.dart' show FakeApi;

class FakeMessaging implements PushMessaging {
  FakeMessaging({this.available = true, this.allowed = true});
  final bool available;
  final bool allowed;
  int asked = 0;
  final refreshes = StreamController<String>();
  final taps = StreamController<Map<String, dynamic>>();
  final arrivals = StreamController<PushNote>();
  Map<String, dynamic>? launch;

  /// Closes the fake streams; not awaited, since an unheard stream's close
  /// never completes.
  void close() {
    refreshes.close();
    taps.close();
    arrivals.close();
  }

  @override
  Future<bool> init() async => available;
  @override
  Future<bool> requestPermission() async {
    asked++;
    return allowed;
  }

  @override
  Future<String?> token() async => 'tok-1';
  @override
  Stream<String> get tokenRefreshes => refreshes.stream;
  @override
  Stream<Map<String, dynamic>> get opened => taps.stream;
  @override
  Future<Map<String, dynamic>?> launchedFrom() async => launch;
  @override
  Stream<PushNote> get received => arrivals.stream;
}

void main() {
  late FakeApi api;
  late TestHttp backend;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    appLang = AppLang.kk;
    api = FakeApi();
    backend = TestHttp('https://api.test', client: MockClient(api.handle));
  });

  Future<void> signIn() =>
      backend.auth.signInWithProvider('google', 'id-token');

  List<Map<String, dynamic>> registrations() => [
        for (final r in api.requests)
          if (r.method == 'POST' && r.url.path == '/client/devices')
            jsonDecode(r.body) as Map<String, dynamic>
      ];

  test('registers the token with platform and language, and on refresh',
      () async {
    await signIn();
    final m = FakeMessaging();
    addTearDown(m.close);
    await PushSetup(backend.api, GlobalKey<NavigatorState>(), messaging: m)
        .start();
    expect(registrations(), [
      {'token': 'tok-1', 'platform': PushSetup.platform, 'language': 'kk'}
    ]);
    m.refreshes.add('tok-2');
    await pumpEventQueue();
    expect(registrations().last['token'], 'tok-2');
  });

  test('changing the app language registers the device again in it',
      () async {
    await signIn();
    final m = FakeMessaging();
    addTearDown(m.close);
    final setup =
        PushSetup(backend.api, GlobalKey<NavigatorState>(), messaging: m);
    addTearDown(setup.dispose);
    await setup.start();
    appLang = AppLang.en;
    appLangChanges.value = AppLang.en;
    await pumpEventQueue();
    expect(registrations().last['language'], 'en');
    expect(registrations(), hasLength(2));
  });

  test('permission is asked after sign-in, not at first launch', () async {
    final m = FakeMessaging();
    addTearDown(m.close);
    PushSetup(backend.api, GlobalKey<NavigatorState>(), messaging: m).start();
    await pumpEventQueue();
    expect(m.asked, 0, reason: 'nobody is signed in yet');
    expect(registrations(), isEmpty);
    await signIn();
    await pumpEventQueue();
    expect(m.asked, 1);
    expect(registrations().single['token'], 'tok-1');
  });

  test('without Firebase config or permission nothing is registered', () async {
    await signIn();
    await PushSetup(backend.api, GlobalKey<NavigatorState>(),
            messaging: FakeMessaging(available: false))
        .start();
    await PushSetup(backend.api, GlobalKey<NavigatorState>(),
            messaging: FakeMessaging(allowed: false))
        .start();
    expect(registrations(), isEmpty);
  });

  testWidgets('tapping a push, or launching from one, opens it every time',
      (t) async {
    final nav = GlobalKey<NavigatorState>();
    await t.pumpWidget(ProviderScope(
        child: MaterialApp(
            navigatorKey: nav, home: const Scaffold(body: SizedBox()))));
    final opened = <Object?>[];
    var arrived = 0;
    // Routing works whether or not pushes are allowed; no token here keeps
    // the network out of the widget test (registration is tested above).
    final m = FakeMessaging(allowed: false)..launch = {'notice_id': 'n1'};
    addTearDown(m.close);
    final setup = PushSetup(backend.api, nav,
        messaging: m,
        opener: (_, data) async => opened.add(data['notice_id']),
        arrived: (_) => arrived++);
    await setup.start();
    await t.pump();
    expect(opened, ['n1']);
    m.taps.add({'notice_id': 'n2'});
    await t.pump();
    m.taps.add({'notice_id': 'n2'});
    await t.pump();
    expect(opened, ['n1', 'n2', 'n2']);
    m.arrivals.add((title: 'Yusal', body: 'hi', data: {'notice_id': 'n3'}));
    await t.pump();
    await t.pumpAndSettle();
    expect(arrived, 1);
    // Android shows nothing for a push while the app is open: the app does,
    // and its Open button opens it.
    expect(find.text('hi'), findsOneWidget);
    await t.tap(find.byKey(const Key('toast-action')));
    await t.pump();
    expect(opened.last, 'n3');
    setup.dispose();
  });

  test('signing out and in again as the same account registers again',
      () async {
    await signIn();
    final m = FakeMessaging();
    addTearDown(m.close);
    final setup =
        PushSetup(backend.api, GlobalKey<NavigatorState>(), messaging: m);
    addTearDown(setup.dispose);
    await setup.start();
    expect(registrations(), hasLength(1));
    await backend.auth.signOut();
    await pumpEventQueue();
    await signIn();
    await pumpEventQueue();
    expect(registrations(), hasLength(2),
        reason: 'signing out removed the device on the server');
  });

  testWidgets('the launching push handed over again as a tap opens once',
      (t) async {
    final nav = GlobalKey<NavigatorState>();
    await t.pumpWidget(ProviderScope(
        child: MaterialApp(navigatorKey: nav, home: const SizedBox())));
    final opened = <Object?>[];
    final push = {'notice_id': 'n1', 'kind': 'postLiked', 'ref_id': 'p'};
    final m = FakeMessaging(allowed: false)..launch = push;
    addTearDown(m.close);
    final setup = PushSetup(backend.api, nav,
        messaging: m, opener: (_, data) async => opened.add(data['notice_id']));
    await setup.start();
    await t.pump();
    m.taps.add(push);
    await t.pump();
    expect(opened, ['n1']);
    setup.dispose();
  });
}

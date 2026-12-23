import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/auth/page.dart';

import 'http_backend_test.dart' show FakeApi;
import 'support/test_scope.dart';

Future<void> pumpLogin(WidgetTester t) async {
  t.view.physicalSize = const Size(412, 915);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final http =
      TestHttp('https://api.test', client: MockClient(FakeApi().handle));
  await t.pumpWidget(TestScope(
      repos: http,
      child: MaterialApp(
          theme: buildTheme(Tokens.light), home: const LoginPage())));
  await t.pumpAndSettle();
}

void main() {
  testWidgets('on a phone the email form opens when asked, ready to type',
      (t) async {
    await pumpLogin(t);
    expect(find.byKey(const Key('email-address')), findsNothing);
    await t.tap(find.byKey(const Key('email-open')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('email-open')), findsNothing);
    final field = t.widget<TextField>(find.byKey(const Key('email-address')));
    expect(field.focusNode!.hasFocus, isTrue);
  });

  testWidgets(
      'where only email signs in, the form is open and nothing says '
      'to use the phone', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    try {
      await pumpLogin(t);
      expect(find.byKey(const Key('email-address')), findsOneWidget);
      expect(find.byKey(const Key('email-open')), findsNothing);
      expect(find.textContaining('请在手机'), findsNothing);
      expect(find.textContaining('mobile app'), findsNothing);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('a slip is said under its field and goes when it is retyped',
      (t) async {
    await pumpLogin(t);
    await t.tap(find.byKey(const Key('email-open')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('email-address')), 'ana@');
    await t.tap(find.byKey(const Key('email-submit')));
    await t.pumpAndSettle();
    InputDecoration of(String key) =>
        t.widget<TextField>(find.byKey(Key(key))).decoration!;
    expect(of('email-address').errorText, isNotNull);
    await t.enterText(
        find.byKey(const Key('email-address')), 'ana@example.com');
    await t.pump();
    expect(of('email-address').errorText, isNull);
    await t.tap(find.byKey(const Key('email-submit')));
    await t.pumpAndSettle();
    expect(of('email-password').errorText, isNotNull);
    await t.enterText(find.byKey(const Key('email-password')), 'x');
    await t.pump();
    expect(of('email-password').errorText, isNull);
  });
}

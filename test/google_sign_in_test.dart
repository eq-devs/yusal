import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in_platform_interface/google_sign_in_platform_interface.dart';
import 'package:yusal/features/auth/page.dart';

import 'login_page_test.dart' show pumpLogin;

/// Google's sheet on the phone, ending the way the test says.
class _Google extends GoogleSignInPlatform {
  _Google(this.end);
  final AuthenticationResults Function() end;

  @override
  Future<void> init(InitParameters params) async {}

  @override
  bool supportsAuthenticate() => true;

  @override
  Future<AuthenticationResults> authenticate(AuthenticateParameters params) =>
      Future.sync(end);

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  const failed = '登录失败，请重试';

  Future<void> tapGoogle(
      WidgetTester t, AuthenticationResults Function() end) async {
    final was = GoogleSignInPlatform.instance;
    GoogleSignInPlatform.instance = _Google(end);
    addTearDown(() => GoogleSignInPlatform.instance = was);
    await pumpLogin(t);
    await t.tap(find.text('通过 Google 登录'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
  }

  Never canceled(String? message) => throw GoogleSignInException(
      code: GoogleSignInExceptionCode.canceled, description: message);

  // Android answers "canceled" to these too.
  for (final message in [
    '[28444] Developer console is not set up correctly.',
    '[16] Account reauth failed.',
  ]) {
    testWidgets('a Google sign-in that failed says so: $message', (t) async {
      await tapGoogle(t, () => canceled(message));
      expect(find.text(failed), findsOneWidget);
      await t.pumpAndSettle(const Duration(seconds: 1));
    });
  }

  testWidgets('any other Google failure says so too, and blames no network',
      (t) async {
    await tapGoogle(
        t,
        () => throw const GoogleSignInException(
            code: GoogleSignInExceptionCode.unknownError));
    expect(find.text(failed), findsOneWidget);
    await t.pumpAndSettle(const Duration(seconds: 1));
  });

  testWidgets('a Google answer without a token says it failed', (t) async {
    await tapGoogle(
        t,
        () => const AuthenticationResults(
            user: GoogleSignInUserData(email: 'ana@example.com', id: '1'),
            authenticationTokens: AuthenticationTokenData(idToken: null)));
    expect(find.text(failed), findsOneWidget);
    await t.pumpAndSettle(const Duration(seconds: 1));
  });

  for (final message in [
    null,
    'activity is cancelled by the user.',
    '[16] Cancelled by user.',
  ]) {
    testWidgets('closing the Google sheet says nothing: $message', (t) async {
      await tapGoogle(t, () => canceled(message));
      expect(find.text(failed), findsNothing);
      expect(find.byType(LoginPage), findsOneWidget);
      await t.pumpAndSettle(const Duration(seconds: 1));
    });
  }
}

import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

/// Native Google / Apple sign-in. Each returns the provider's ID token for
/// the backend to verify, or null when the user cancelled.
///
/// The client IDs are the yusal-web Firebase project's; `--dart-define` can
/// override them:
///   GOOGLE_SERVER_CLIENT_ID  the Web client ID; the backend accepts tokens
///                            issued to it (Android needs it to get a token)
///   GOOGLE_IOS_CLIENT_ID     the iOS client ID (its reversed form is a URL
///                            scheme in Info.plist)
abstract final class SocialSignIn {
  static const _serverClientId = String.fromEnvironment(
      'GOOGLE_SERVER_CLIENT_ID',
      defaultValue:
          '814743623983-61a2issopmf50eilqmjc34qf9l8n4hbk.apps.googleusercontent.com');
  static const _iosClientId = String.fromEnvironment('GOOGLE_IOS_CLIENT_ID',
      defaultValue:
          '814743623983-plqg7f66ms92n2pcv1h9t3jju7r3e52u.apps.googleusercontent.com');

  static bool get googleAvailable =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  static bool get appleAvailable =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.macOS);

  static bool _googleReady = false;

  static Future<({String idToken, String? name})?> google() async {
    final g = GoogleSignIn.instance;
    if (!_googleReady) {
      await g.initialize(
          clientId: _iosClientId.isEmpty ? null : _iosClientId,
          serverClientId: _serverClientId.isEmpty ? null : _serverClientId);
      _googleReady = true;
    }
    try {
      final account = await g.authenticate();
      final token = account.authentication.idToken;
      if (token == null) {
        throw const GoogleSignInException(
            code: GoogleSignInExceptionCode.unknownError,
            description: 'Google answered without an ID token');
      }
      return (idToken: token, name: account.displayName);
    } on GoogleSignInException catch (e) {
      if (_closedByUser(e)) return null;
      rethrow;
    }
  }

  /// Android answers "canceled" to its own failures too, such as an app not
  /// registered with Google. Those start with a status in brackets
  /// ("[28444] Developer console is not set up correctly.") and do not
  /// speak of cancelling, as "[16] Cancelled by user." does.
  static bool _closedByUser(GoogleSignInException e) {
    if (e.code != GoogleSignInExceptionCode.canceled) return false;
    final said = e.description?.trim().toLowerCase() ?? '';
    return !said.startsWith(RegExp(r'\[\d+\]')) || said.contains('cancel');
  }

  static Future<({String idToken, String? name})?> apple() async {
    try {
      final c = await SignInWithApple.getAppleIDCredential(scopes: [
        AppleIDAuthorizationScopes.email,
        AppleIDAuthorizationScopes.fullName,
      ]);
      final token = c.identityToken;
      if (token == null) return null;
      final name = [c.givenName, c.familyName]
          .whereType<String>()
          .where((s) => s.trim().isNotEmpty)
          .join(' ');
      return (idToken: token, name: name.isEmpty ? null : name);
    } on SignInWithAppleAuthorizationException catch (e) {
      if (e.code == AuthorizationErrorCode.canceled) return null;
      rethrow;
    }
  }
}

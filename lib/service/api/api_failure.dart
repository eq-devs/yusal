/// How a backend call fails: a stable [code] from [ApiCodes] the screens
/// turn into words, and the server's details for the log.
class ApiFailure implements Exception {
  const ApiFailure(this.code, [this.details = '', this.requestId]);

  /// Stable code; see [ApiCodes].
  final String code;
  final String details;

  /// The id the server logged the request under (its `X-Request-Id`), so
  /// the team can find that log line; null when no answer came, or the
  /// server did not name one. Never shown to the user.
  final String? requestId;
  @override
  String toString() =>
      'ApiFailure($code${details.isEmpty ? '' : ': $details'})';
}

/// The codes the screens tell apart. All but [notSignedIn], [network] and
/// [signInFailed] are the server's own (yusal-api's `docs/api_codes.json`,
/// copied to this repo's `docs/`); [ApiClient] maps the rest of the server's
/// codes onto these. `test/platform/api_codes_test.dart` checks every server code
/// lands on one of them.
abstract final class ApiCodes {
  /// Client-side: no session, or the server refused the token.
  static const notSignedIn = 'NOT_SIGNED_IN';
  static const forbidden = 'FORBIDDEN';
  static const notFound = 'NOT_FOUND';
  static const invalidState = 'INVALID_STATE';
  static const invalidInput = 'INVALID_INPUT';
  static const blocked = 'BLOCKED';
  static const rateLimited = 'RATE_LIMITED';

  /// Client-side: no answer, an unreadable one, or a server fault.
  static const network = 'NETWORK';

  /// Client-side: Google or Apple did not sign the person in, and it was
  /// not the person who closed their sheet.
  static const signInFailed = 'SIGN_IN_FAILED';
  static const restricted = 'RESTRICTED';
  static const conflict = 'CONFLICT';
  static const emailTaken = 'EMAIL_TAKEN';
  static const badCredentials = 'INVALID_CREDENTIALS';

  /// The code from the email is wrong, used or too old.
  static const invalidCode = 'INVALID_CODE';
  static const providerTaken = 'PROVIDER_TAKEN';
  static const providerLinked = 'PROVIDER_LINKED';
  static const lastMethod = 'LAST_METHOD';
  static const noEmail = 'NO_EMAIL';
  static const notLinked = 'NOT_LINKED';
  static const voiceBusy = 'VOICE_BUSY';
  static const voiceUnavailable = 'VOICE_UNAVAILABLE';
  static const voiceUpstream = 'VOICE_UPSTREAM';
}

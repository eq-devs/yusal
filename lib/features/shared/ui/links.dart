import 'package:url_launcher/url_launcher.dart';
import 'package:yusal/features/shared/ui/routes.dart';

/// Public web addresses of things people share. The web build is hosted at
/// [webBase]; routes are resolved in `main.dart`.
const webBase = 'https://yusal-web.web.app';

/// Link to a published house; anyone can open it, signed in or not.
String houseLink(String postId) => '$webBase/#/h/$postId';

/// Parses a route name such as `/h/post_aigerim` into a house id.
String? houseIdFromRoute(String? route) => switch (linkDestination(route)) {
      ToPost(:final postId) => postId,
      _ => null,
    };

/// The app's own links, `yusal://app/<page>`:
///
/// * `yusal://app/h/<id>`: a published house (also `/h/<id>` on the web)
/// * `yusal://app/notices`: my notifications
/// * `yusal://app/vision`: the Vision page
/// * `yusal://app/appeals`: my appeals
///
/// The system hands the app either the whole link (Android, at launch) or
/// only its path (afterwards: the host is dropped), so both are read, and
/// `yusal://h/<id>` works too. Anything else opens the app as it is.
const appScheme = 'yusal';

Destination? linkDestination(String? route) {
  final uri = route == null ? null : Uri.tryParse(route);
  if (uri == null) return null;
  var parts = [
    if (uri.scheme == appScheme && uri.host.isNotEmpty) uri.host,
    ...uri.pathSegments.where((p) => p.isNotEmpty),
  ];
  if (parts.firstOrNull == 'app') parts = parts.skip(1).toList();
  final id = RegExp(r'^[A-Za-z0-9_\-]+$');
  final objectId = RegExp(r'^[0-9a-f]{24}$');
  return switch (parts) {
    ['h' || 'house', final p] when id.hasMatch(p) => ToPost(p),
    // yusal://h/<id> after the system dropped its host.
    [final p] when objectId.hasMatch(p) => ToPost(p),
    ['notices'] => const ToNotices(),
    ['vision'] => const ToVision(),
    ['appeals'] => const ToAppeals(),
    _ => null,
  };
}

/// The privacy policy and terms of use. App Review wants both reachable from
/// inside the app; the pages themselves live in `web/`.
const privacyPolicyUrl = '$webBase/privacy.html';
const termsUrl = '$webBase/terms.html';

/// Opens [url] in the browser; on the web, in a new tab.
Future<bool> openLink(String url) =>
    launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);

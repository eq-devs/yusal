import 'package:yusal/service/firebase_setup.dart';

/// The core funnel in Analytics, one method per event so a call site
/// cannot misspell a name. Each is logged once per user action, after it
/// succeeded. Only the values below are sent: no names, ids, text, prices
/// or design contents. The team's list is in docs/README.md.
abstract final class Funnel {
  static void designCreated(DesignSource source) =>
      _log('design_created', {'source': source.name});

  /// The first save of a design, not every save.
  static void designFirstSaved() => _log('design_first_saved');

  /// A switch into the 3D view (exterior or walk-through) from another page.
  static void view3dOpened() => _log('view_3d_opened');

  static void costOpened() => _log('cost_opened');

  static void postPublished() => _log('post_published');

  /// [register] only where the call site knows it (the email form).
  static void signIn(SignInVia method, {bool? register}) => _log('sign_in', {
        'method': method.name,
        if (register != null) 'register': register ? 1 : 0,
      });

  static void commentPosted({required bool reply}) =>
      _log('comment_posted', {'reply': reply ? 1 : 0});

  /// One spoken sentence whose outcome is known.
  static void voiceCommand({required bool ok}) =>
      _log('voice_command', {'result': ok ? 'ok' : 'failed'});

  static void _log(String name, [Map<String, Object> parameters = const {}]) =>
      FirebaseSetup.logEvent(name, parameters);
}

/// How a design came to be: the size form (blank), a sketched outline,
/// a template, the house wizard, the voice assistant, a .house file, a
/// community house copied ("start from this one"), a variant to compare,
/// or a copy restored from the account's backup.
enum DesignSource {
  blank,
  sketch,
  template,
  wizard,
  voice,
  import,
  reuse,
  variant,
  restore,
}

enum SignInVia { google, apple, email }

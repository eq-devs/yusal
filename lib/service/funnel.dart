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

  /// A new link of a house for builders, not the same one sent again.
  static void builderLinkCreated() => _log('builder_link_created');

  /// The drawings handed over: the whole set as a PDF, or one plan.
  static void drawingExported(DrawingFormat format) =>
      _log('drawing_exported', {'format': format.name});

  /// A builder's answer seen for the first time on this device.
  static void builderPriceReceived() => _log('builder_price_received');

  /// A builder's prices put into the estimate.
  static void builderPricesUsed() => _log('builder_prices_used');

  /// The first payment written down for a house, not every one.
  static void firstPaymentRecorded() => _log('first_payment_recorded');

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

  /// The first time each page of the intro is in view, from 1.
  static void introPage(int page) => _log('intro_page', {'page': page});

  /// Skip on page [page] of the intro, from 1.
  static void introSkipped(int page) => _log('intro_skip', {'page': page});

  /// One of the intro opening's three views tapped.
  static void introView(IntroView view) =>
      _log('intro_view', {'view': view.name});

  /// How the intro's opening ended: it played out, or a tap, a swipe or a
  /// tilt took over first.
  static void introOpening(IntroOpeningEnd by) =>
      _log('intro_opening', {'by': by.name});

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

enum DrawingFormat { pdf, png }

enum SignInVia { google, apple, email }

/// The intro opening's three views: the plan, the house in 3D, its cost.
enum IntroView { plan, house, cost }

/// How the intro opening ended.
enum IntroOpeningEnd { played, tap, swipe, tilt }

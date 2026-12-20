import 'package:taptic_dev/taptic_dev.dart';

/// The app's touch vocabulary: one name per meaning, so the same thing
/// always feels the same (Apple, Playing haptics: "Use haptics consistently
/// ... build a clear, causal relationship between each haptic and the
/// action that causes it").
///
/// * [tick]: a value changing under the finger (a tab, a filter, a star).
/// * [tap]: a main button pressed, a sheet opening, a like.
/// * [thud]: something lifts off the page or is taken away.
/// * [snap]: something locks into place (a wall end meeting another).
/// * [success] / [warn] / [error]: how a task ended.
///
/// Played by taptic_dev: Core Haptics on iOS and VibrationEffect on
/// Android, called directly once [warmUp] is done, so the phone answers
/// before the handler's own work starts. [enabled] is the app's switch;
/// the system's own haptics setting silences all of them too. Nothing
/// plays on the web or the desktop.
abstract final class Haptic {
  /// The switch on the settings page: on unless the user turns it off.
  static bool get enabled => Taptic.enabled;
  static set enabled(bool value) => Taptic.enabled = value;

  /// Starts the phone's haptic engine and builds every effect, so the
  /// first touch is as quick as the rest. Never throws.
  static Future<void> warmUp() => Taptic.warmUp();

  static void tick() => Taptic.selection();
  static void tap() => Taptic.light();
  static void thud() => Taptic.medium();
  static void snap() => Taptic.rigid();
  static void success() => Taptic.play(_success);
  static void warn() => Taptic.play(_warn);
  static void error() => Taptic.play(_error);

  /// One tick each time a dragged value (a slider) crosses a multiple of
  /// [step], spaced to what the phone's motor can play as separate ticks.
  /// Call [HapticTicker.update] with every new value.
  static HapticTicker ticker(double step) => HapticTicker(step: step);

  // The three endings follow the shape of the system's own: two rising
  // taps, two falling taps, and a quick run that ends hard.
  static final _success = HapticPattern(const [
    HapticEvent(intensity: 0.55),
    HapticEvent(at: Duration(milliseconds: 130), sharpness: 0.8),
  ]);
  static final _warn = HapticPattern(const [
    HapticEvent(intensity: 0.9, sharpness: 0.6),
    HapticEvent(
        at: Duration(milliseconds: 160), intensity: 0.55, sharpness: 0.4),
  ]);
  static final _error = HapticPattern(const [
    HapticEvent(intensity: 0.75, sharpness: 0.9),
    HapticEvent(
        at: Duration(milliseconds: 90), intensity: 0.75, sharpness: 0.9),
    HapticEvent(at: Duration(milliseconds: 180), sharpness: 1),
  ]);
}

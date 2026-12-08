import 'package:flutter/widgets.dart';
import 'package:yusal/constant/theme.dart';
import 'package:yusal/features/shared/brand/brand.dart';

/// The colours of the "Why Yusal" intro (Me, About): the app's own
/// tokens, so the intro is the same flat, hairline-carded surface as every
/// other page, by day and at night. The page sets them with [use] as it
/// builds.
abstract final class IntroPalette {
  static YTokens _t = YTokens.light;

  /// Takes the colours of the theme the page is built in.
  // A call, not a setter: it reads as an action at the top of a build.
  // ignore: use_setters_to_change_properties
  static void use(YTokens t) => _t = t;

  static Color get paper => _t.bg;
  static Color get ink => _t.ink;
  static Color get inkSoft => _t.muted;
  static Color get line => _t.line;
  static Color get surface => _t.surface;
  static Color get card => _t.card;

  /// The app's one accent: the main action, the roof, a sent message.
  static Color get orange => _t.accent;
  static Color get onOrange => _t.accentInk;
  static Color get accentSoft => _t.accentSoft;

  /// The accent as small text.
  static Color get orangeDeep => _t.accentText;

  /// The puzzle house's two walls; the same in both themes.
  static Color get sand => YusalBrand.sand;
  static Color get taupe => YusalBrand.taupe;

  /// Behind shadows, at low alpha.
  static Color get shadow => _t.ink;
  static Color get badge => _t.crit;
  static Color get onBadge => onFill(_t.crit);
  static List<BoxShadow> get rest => _t.restShadow;

  /// The other apps of chapter one, in the app's own muted signal colours.
  static Color get ok => _t.ok;
  static Color get info => _t.info;
  static Color get warn => _t.warn;

  /// An app icon's tile: white by day, the raised surface at night.
  static Color get tile => _t.elevated;

  /// The model's walls: the card by day; at night a step lighter than
  /// the card, so the house stands off the dark page.
  static Color get wall => _t.dark ? Color.lerp(_t.card, _t.ink, .2)! : _t.card;

  /// What a face of the model darkens toward as it turns from the light.
  static Color get shade => YusalBrand.ink;
  static bool get dark => _t.dark;
}

/// Every size of the intro, in one place.
abstract final class IntroDims {
  // Type.
  static const eyebrow = YFont.caption;
  static const headline = 28.0;
  static const support = YFont.body;
  static const pillLabel = YFont.small;
  static const pillFigure = YFont.heading;
  static const stageLabel = 11.0;
  static const button = YFont.button;
  static const chip = YFont.small;
  static const badgeFigure = 12.0;
  static const headlineTracking = -0.56;
  static const eyebrowTracking = 0.0;

  // Radii.
  static const rSheet = YRadius.sheet;
  static const rCard = YRadius.card;
  static const rPill = YRadius.pill;
  static const rChip = YRadius.bubble;
  static const rHint = YRadius.pill;
  static const rCapsule = 32.0;
  static const rButton = YRadius.pill;
  static const rLabel = YRadius.row;
  static const rBar = 3.0;

  // Sizes.
  static const topChrome = 52.0;
  static const bottomChrome = 96.0;
  static const capsule = 64.0;
  static const next = yButton;
  static const hit = yTouch;
  static const sideMargin = YSpace.gutter;
  static const stageMargin = YSpace.lg;
  static const typeFraction = 0.27;
  static const wallStroke = 5.0;
  static const micOrb = 64.0;
  static const seal = 44.0;
  static const chipHeight = 36.0;

  // Tilt.
  static const fullScaleDeg = 14.0;
  static const recenterSeconds = 3.0;
  static const deadZoneDegPerSec = 0.6;
  static const followStiffness = 170.0;
  static const followDamping = 26.0;
  static const gravityTau = 0.12;
  static const levelSnapDeg = 1.0;
  static const levelRearmDeg = 3.0;
  static const joltThreshold = 9.0;
  static const layerBackdrop = -22.0;
  static const layerGround = -8.0;
  static const layerPanes = 10.0;
  static const layerType = 5.0;
  static const layerNear = 15.0;
  static const verticalFactor = 0.75;

  // The house model: metres to stage fractions, and the camera.
  static const metre = 0.062;
  static const wallHeight = 2.8;
  static const cameraYaw = -35.0;
  static const cameraPitch = 28.0;
  static const orbitYaw = 18.0;
  static const orbitPitch = 8.0;
}

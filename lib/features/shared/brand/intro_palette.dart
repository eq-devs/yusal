import 'package:flutter/widgets.dart';

/// The colours of the "Why Yusal" intro (Me, About): a fixed light scene
/// on the brand's cream ground, whatever the app theme.
abstract final class IntroPalette {
  /// Brand cream, the ground.
  static const paper = Color(0xffF7F3EE);

  /// 15.4:1 on paper; the only text colour on glass.
  static const ink = Color(0xff1E1C19);

  /// 5.73:1 on paper; never on glass.
  static const inkSoft = Color(0xff6B5D54);

  /// Shapes only, never text (2.68:1 on paper).
  static const orange = Color(0xffF96A10);

  /// 4.79:1 on paper: the eyebrow and the roof's edges.
  static const orangeDeep = Color(0xffB8480A);
  static const sand = Color(0xffF2D2B2);
  static const taupe = Color(0xff958276);
  static const white = Color(0xffFFFFFF);

  /// Warm umber for every shadow, used at 8 to 20 %.
  static const shadow = Color(0xff3D2A1C);
  static const badge = Color(0xffFF3B30);

  /// A 3 pt bar on the leading edge of a "sent" chip; never behind text.
  static const sentBar = Color(0xff0A84FF);
}

/// Every size of the intro, in one place.
abstract final class IntroDims {
  // Type.
  static const eyebrow = 12.0;
  static const headline = 34.0;
  static const support = 16.0;
  static const pillLabel = 13.0;
  static const pillFigure = 17.0;
  static const stageLabel = 11.0;
  static const button = 17.0;
  static const chip = 13.0;
  static const badgeFigure = 12.0;
  static const headlineTracking = -0.8;
  static const eyebrowTracking = 1.2;

  // Radii.
  static const rSheet = 28.0;
  static const rCard = 22.0;
  static const rPill = 20.0;
  static const rChip = 18.0;
  static const rHint = 15.0;
  static const rCapsule = 32.0;
  static const rButton = 24.0;
  static const rLabel = 6.0;
  static const rBar = 3.0;

  // Sizes.
  static const topChrome = 52.0;
  static const bottomChrome = 96.0;
  static const capsule = 64.0;
  static const next = 48.0;
  static const hit = 44.0;
  static const sideMargin = 24.0;
  static const stageMargin = 16.0;
  static const typeFraction = 0.27;
  static const wallStroke = 5.0;
  static const micOrb = 64.0;
  static const seal = 44.0;
  static const chipHeight = 36.0;

  // Glass.
  static const blurSigma = 18.0;
  static const orbBlurSigma = 60.0;
  static const tintOpacity = 0.42;
  static const fauxTintOpacity = 0.62;
  static const sheenOpacity = 0.24;
  static const glareOpacity = 0.18;
  static const rimLight = 0.85;
  static const rimDark = 0.12;
  static const solidOpacity = 0.96;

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

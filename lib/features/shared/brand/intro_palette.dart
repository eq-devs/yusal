import 'package:flutter/widgets.dart';

/// The colours of the "everything in one place" intro (Me, About): a
/// fixed light scene that copies its reference, whatever the app theme.
abstract final class IntroPalette {
  static const paper = Color(0xffF7F6F4);
  static const ink = Color(0xff1C1C1E);
  static const eyebrow = Color(0xff9A9A9A);
  static const white = Color(0xffFFFFFF);

  /// The soft glow behind the headline.
  static const glowWarm = Color(0xffFBEFC4);
  static const glowCool = Color(0xffF3E3F0);
  static const glowWarmClear = Color(0x00FBEFC4);
  static const glowCoolClear = Color(0x00F3E3F0);

  /// Message bubbles, as Messages draws them.
  static const bubbleGray = Color(0xffE9E9EB);
  static const bubbleLight = Color(0xffF1F1F3);
  static const bubbleBlue = Color(0xff0A84FF);
  static const chipBlue = Color(0xffEAF2FF);
  static const muted = Color(0xff8E8E93);
  static const badge = Color(0xffFF3B30);

  /// The house photo placeholder: a white house with a green roof on warm
  /// orange.
  static const photoTop = Color(0xffF6A04D);
  static const photoBottom = Color(0xffE9772E);
  static const roof = Color(0xff2FA36B);
  static const door = Color(0xff8A5A3C);

  /// The sticker avatar and the emoji avatar.
  static const stickerPink = Color(0xffFF8FC7);
  static const stickerPurple = Color(0xffA77BFF);
  static const emojiYellow = Color(0xffFFD84D);

  static const shadow = Color(0x1F000000);
  static const shadowSoft = Color(0x12000000);
}

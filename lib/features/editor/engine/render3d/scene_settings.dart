/// What the 3D view shows and how it draws it: the settings the pages hand
/// to the painter and the view.
library;

import 'package:flutter/material.dart';
import 'package:yusal/features/editor/engine/core/analysis/sun_day.dart';

/// How the 3D view draws the model, as the visual styles of a CAD
/// viewport: the same geometry, shown for a different purpose.
enum SceneStyle {
  /// Colours, materials, light and shadow, with the form's edges drawn.
  shaded,

  /// The same without the edges: what is drawn while the view turns on a
  /// device that paints on the canvas.
  plain,

  /// Everything one white material, lit, with edges: the form alone, as
  /// a card model shows it.
  white,

  /// Edges on paper, nothing lit: a line drawing with hidden lines
  /// removed.
  lines;

  bool get edges => this != plain;
}

/// What the 3D page shows; kept by the editor so it survives page changes.
@immutable
class SceneSettings {
  const SceneSettings(
      {this.roof = true,
      this.style = SceneStyle.shaded,
      this.furniture = true,
      this.foundation = false,
      this.cut = false,
      this.cutHeight = 1.4,
      double? hour,
      this.day = SunDay.plain,
      this.maxFloor = 999,
      this.dark = false,
      this.site = true,
      this.hologram = false,
      this.backdrop})
      : _hour = hour;
  final bool roof;
  final SceneStyle style;
  final bool furniture;
  final bool foundation;
  final bool cut;
  final bool dark;

  /// Outbuildings, fence and garden from the plot.
  final bool site;

  /// The cost view's house taken apart: glowing see-through parts on a
  /// dark ground, with no ground, sun or shadows.
  final bool hologram;

  /// The page the house stands on, in place of sky and ground.
  final Color? backdrop;
  final double cutHeight;
  final double? _hour;

  /// When the sun is up, and how high it goes.
  final SunDay day;
  final int maxFloor;

  /// The time shown: the one chosen; before that a morning, or in a dark
  /// app the evening, with the windows lit.
  double get hour => _hour ?? (dark ? day.set + 1 : 11);
  SceneSettings copyWith(
          {bool? roof,
          SceneStyle? style,
          bool? furniture,
          bool? foundation,
          bool? cut,
          double? cutHeight,
          double? hour,
          SunDay? day,
          int? maxFloor,
          bool? dark,
          bool? site,
          bool? hologram,
          Color? backdrop}) =>
      SceneSettings(
          roof: roof ?? this.roof,
          style: style ?? this.style,
          furniture: furniture ?? this.furniture,
          foundation: foundation ?? this.foundation,
          cut: cut ?? this.cut,
          cutHeight: cutHeight ?? this.cutHeight,
          hour: hour ?? _hour,
          day: day ?? this.day,
          maxFloor: maxFloor ?? this.maxFloor,
          dark: dark ?? this.dark,
          site: site ?? this.site,
          hologram: hologram ?? this.hologram,
          backdrop: backdrop ?? this.backdrop);

  /// The clock decides, not the app's theme. A line drawing is paper: it
  /// has no time of day.
  bool get night => hologram || style != SceneStyle.lines && day.isNight(hour);

  @override
  bool operator ==(Object other) =>
      other is SceneSettings &&
      roof == other.roof &&
      style == other.style &&
      furniture == other.furniture &&
      foundation == other.foundation &&
      cut == other.cut &&
      dark == other.dark &&
      site == other.site &&
      hologram == other.hologram &&
      backdrop == other.backdrop &&
      cutHeight == other.cutHeight &&
      _hour == other._hour &&
      day == other.day &&
      maxFloor == other.maxFloor;

  @override
  int get hashCode => Object.hash(roof, style, furniture, foundation, cut, dark,
      site, cutHeight, _hour, day, maxFloor, hologram, backdrop);
}

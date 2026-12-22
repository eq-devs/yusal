// The sun of a real day, and the night the 3D view shows by it.
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/analysis/sun_day.dart';
import 'package:yusal/features/editor/engine/render3d/scene_view.dart';

void main() {
  SunDay almaty(int month, int day) => sunDay(DateTime(2026, month, day),
      lat: 43.24, lon: 76.92, offset: 5);

  test('sunrise and sunset are those of the place and the season', () {
    // Almaty's calendar: 21 June 04:14–19:36, 21 December 07:20–16:18.
    const minutes = 5 / 60;
    final june = almaty(6, 21);
    expect(june.rise, closeTo(4 + 14 / 60, minutes));
    expect(june.set, closeTo(19 + 36 / 60, minutes));
    expect(june.height, closeTo(70.2, 0.3));
    final december = almaty(12, 21);
    expect(december.set - december.rise, closeTo(8.97, 0.1));
    expect(december.height, closeTo(23.3, 0.3));
  });

  test('the time decides day and night, whatever the style of the app', () {
    const day = SunDay(rise: 7, set: 17, height: 23);
    for (final dark in [false, true]) {
      final s = SceneSettings(dark: dark, day: day);
      expect(s.copyWith(hour: 12).night, isFalse, reason: 'dark $dark');
      expect(s.copyWith(hour: 21).night, isTrue, reason: 'dark $dark');
      expect(s.copyWith(hour: 21, style: SceneStyle.white).night, isTrue);
    }
    // Until a time is chosen a dark app opens on a lit-up house.
    expect(const SceneSettings(dark: true).night, isTrue);
    expect(const SceneSettings().night, isFalse);
  });
}

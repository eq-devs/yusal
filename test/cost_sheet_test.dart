import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/widgets/cost_panel.dart';

void main() {
  const snaps = [126.0, 320.0, 600.0];

  test('a sheet let go slowly rests at the nearest height', () {
    expect(costSnap(snaps, 150, 0), 0);
    expect(costSnap(snaps, 250, 0), 1);
    expect(costSnap(snaps, 500, 40), 2);
  });

  test('a flick takes it to the next height that way', () {
    expect(costSnap(snaps, 140, -900), 1);
    expect(costSnap(snaps, 330, -900), 2);
    expect(costSnap(snaps, 590, 900), 1);
    expect(costSnap(snaps, 300, 900), 0);
  });

  test('a flick past the ends stays at the end', () {
    expect(costSnap(snaps, 600, -900), 2);
    expect(costSnap(snaps, 126, 900), 0);
  });
}

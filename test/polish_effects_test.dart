import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:yusal/constant/theme.dart';
import 'package:yusal/features/shared/motion/motion.dart';
import 'package:yusal/features/shared/ui/surfaces.dart';
import 'package:yusal/features/shell/command_palette.dart';

Widget _app(Widget child, {bool reduce = false}) => MaterialApp(
    theme: ThemeData(extensions: const [YTokens.light]),
    home: MediaQuery(
        data: MediaQueryData(disableAnimations: reduce),
        child: Scaffold(body: Center(child: child))));

void main() {
  test('palette match finds letters in order and ranks prefixes first', () {
    expect(paletteMatch('mh', 'My houses'), isNotNull);
    expect(paletteMatch('xz', 'My houses'), isNull);
    final prefix = paletteMatch('dar', 'Dark theme')!.score;
    final inner = paletteMatch('dar', 'Standard')!.score;
    expect(prefix, greaterThan(inner));
    expect(paletteMatch('', 'Anything')!.at, isEmpty);
  });

  testWidgets('typewriter writes the answer out and ends on the whole text',
      (tester) async {
    await tester.pumpWidget(_app(const Typewriter('Two rooms added')));
    // Laid out whole from the first frame, so the bubble never grows.
    final first = tester.getSize(find.byType(Typewriter));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.getSize(find.byType(Typewriter)), first);
    await tester.pumpAndSettle();
    expect(find.text('Two rooms added'), findsOneWidget);
  });

  testWidgets('typewriter shows everything at once under reduce motion',
      (tester) async {
    await tester.pumpWidget(_app(const Typewriter('Done'), reduce: true));
    expect(find.text('Done'), findsOneWidget);
  });

  testWidgets('count-up lands on the value and tells screen readers it',
      (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_app(CountUp(value: 120, format: (v) => '${v.round()} m²')));
    expect(find.bySemanticsLabel('120 m²'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('120 m²'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('hover reveal keeps the control visible without a mouse',
      (tester) async {
    await tester.pumpWidget(_app(HoverReveal(
        area: (context, revealed) => SizedBox(width: 200, height: 100, child: revealed),
        child: const Text('more'))));
    final opacity = tester.widget<AnimatedOpacity>(find.byType(AnimatedOpacity));
    expect(opacity.opacity, 1);
  });

  testWidgets('magnetic button leans toward a mouse and returns', (tester) async {
    await tester.pumpWidget(_app(Magnetic(
        child: SizedBox(
            width: 100,
            height: 40,
            child: ElevatedButton(onPressed: () {}, child: const Text('Go'))))));
    final centre = tester.getCenter(find.text('Go'));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(centre + const Offset(45, 0));
    await tester.pumpAndSettle();
    expect(tester.getCenter(find.text('Go')).dx, greaterThan(centre.dx));
    await mouse.moveTo(const Offset(1, 1));
    await tester.pumpAndSettle();
    expect(tester.getCenter(find.text('Go')).dx, closeTo(centre.dx, 0.5));
    await mouse.removePointer();
  });

  testWidgets('snap pulse plays once and leaves nothing behind', (tester) async {
    await tester.pumpWidget(_app(const SnapPulse(color: Colors.orange)));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle();
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('mesh backdrop settles and then stops animating', (tester) async {
    await tester.pumpWidget(_app(const MeshBackdrop(
        child: SizedBox(width: 300, height: 200, child: Text('Welcome')))));
    await tester.pumpAndSettle();
    expect(tester.hasRunningAnimations, isFalse);
    expect(find.text('Welcome'), findsOneWidget);
  });

  testWidgets('palette filters as you type and runs with Return', (tester) async {
    var ran = '';
    await tester.pumpWidget(_app(Builder(
        builder: (context) => TextButton(
            onPressed: () => showCommandPalette(context, [
                  PaletteCommand('Discover', Icons.home, () => ran = 'discover'),
                  PaletteCommand('Dark theme', Icons.dark_mode, () => ran = 'dark'),
                ]),
            child: const Text('open')))));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('palette-query')), 'dark');
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(ran, 'dark');
  });
}

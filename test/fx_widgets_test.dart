import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/constant/theme.dart';
import 'package:yusal/features/shared/motion/motion.dart';
import 'package:yusal/features/shared/ui/surfaces.dart';

Widget _app(Widget child, {bool reduced = false}) => MaterialApp(
    theme: buildPlatformTheme(YTokens.light),
    home: Builder(
        builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
            child: Scaffold(body: Center(child: child)))));

void main() {
  tearDown(() => Motion.ambient = false);
  glitchTests();

  testWidgets('TextReveal uncovers its text and then leaves it alone',
      (t) async {
    await t.pumpWidget(_app(const TextReveal(child: Text('Houses'))));
    expect(find.text('Houses'), findsOneWidget);
    expect(find.byType(ShaderMask), findsOneWidget);
    await t.pumpAndSettle();
    expect(find.byType(ShaderMask), findsNothing);
  });

  testWidgets('TextReveal under reduce motion is simply there', (t) async {
    await t.pumpWidget(
        _app(const TextReveal(child: Text('Houses')), reduced: true));
    expect(find.byType(ShaderMask), findsNothing);
  });

  testWidgets('Marquee: text that fits stays still', (t) async {
    Motion.ambient = true;
    await t.pumpWidget(
        _app(const SizedBox(width: 300, child: Marquee('Short'))));
    await t.pumpAndSettle();
    expect(find.text('Short'), findsOneWidget);
  });

  testWidgets('Marquee: long text moves, and not under reduce motion',
      (t) async {
    Motion.ambient = true;
    const long = 'A very long house name that cannot fit in eighty pixels';
    await t.pumpWidget(_app(const SizedBox(width: 80, child: Marquee(long))));
    final x0 = t.getTopLeft(find.text(long).first).dx;
    await t.pump(const Duration(milliseconds: 500));
    expect(t.getTopLeft(find.text(long).first).dx, lessThan(x0));
    expect(find.bySemanticsLabel(long), findsOneWidget);
    await t.pumpWidget(_app(const SizedBox(width: 80, child: Marquee(long)),
        reduced: true));
    await t.pumpAndSettle();
    expect(find.text(long), findsOneWidget);
  });

  testWidgets('ScrambleText settles on its text', (t) async {
    await t.pumpWidget(_app(const ScrambleText('24 500 000')));
    await t.pump(const Duration(milliseconds: 100));
    expect(find.bySemanticsLabel('24 500 000'), findsOneWidget);
    await t.pumpAndSettle();
    expect(find.text('24 500 000'), findsOneWidget);
  });

  testWidgets('AuroraBackdrop loops only when loops are allowed', (t) async {
    await t.pumpWidget(_app(const AuroraBackdrop(
        child: SizedBox(width: 200, height: 100))));
    await t.pumpAndSettle(); // still: nothing scheduled
    Motion.ambient = true;
    await t.pumpWidget(_app(
        const AuroraBackdrop(
            key: ValueKey('on'), child: SizedBox(width: 200, height: 100)),
        reduced: true));
    await t.pumpAndSettle(); // reduce motion: still as well
    await t.pumpWidget(_app(const AuroraBackdrop(
        key: ValueKey('loop'), child: SizedBox(width: 200, height: 100))));
    await t.pump(const Duration(seconds: 1));
    expect(t.binding.hasScheduledFrame, isTrue);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('touch and hold brings the loupe up above the finger',
      (t) async {
    await t.pumpWidget(_app(const HoverMagnifier(
        child: SizedBox(width: 300, height: 300, child: Text('plan')))));
    final before = find.text('plan').evaluate().length;
    final g = await t.startGesture(t.getCenter(find.byType(HoverMagnifier)));
    await t.pump(const Duration(milliseconds: 600));
    expect(find.text('plan').evaluate().length, before + 1);
    await g.up();
    await t.pump();
    expect(find.text('plan').evaluate().length, before);
  });
}

void glitchTests() {
  testWidgets('Glitch splits its child for a moment, then leaves it alone',
      (t) async {
    await t.pumpWidget(_app(const Glitch(child: Text('No network'))));
    await t.pump(const Duration(milliseconds: 60));
    expect(find.text('No network'), findsNWidgets(3));
    await t.pumpAndSettle();
    expect(find.text('No network'), findsOneWidget);
  });

  testWidgets('Glitch under reduce motion does nothing', (t) async {
    await t.pumpWidget(
        _app(const Glitch(child: Text('No network')), reduced: true));
    await t.pump(const Duration(milliseconds: 60));
    expect(find.text('No network'), findsOneWidget);
  });
}

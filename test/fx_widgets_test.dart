import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/constant/theme.dart';
import 'package:yusal/features/shared/motion/motion.dart';
import 'package:yusal/features/shared/ui/surfaces.dart';
import 'package:yusal/features/shared/ui/widgets.dart';

Widget _app(Widget child, {bool reduced = false}) => MaterialApp(
    theme: buildPlatformTheme(YTokens.light),
    home: Builder(
        builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
            child: Scaffold(body: Center(child: child)))));

void main() {
  tearDown(() => Motion.ambient = false);
  glitchTests();
  pageEffectTests();
  batchNineTests();
  editorEffectTests();
  batchElevenTests();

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

void pageEffectTests() {
  testWidgets('ScrollReveal: a block below the fold arrives when reached',
      (t) async {
    double opacity() => t
        .widgetList<Opacity>(find.ancestor(
            of: find.text('below'), matching: find.byType(Opacity)))
        .fold(1.0, (o, w) => o * w.opacity);
    await t.pumpWidget(const MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
                child: Column(children: [
      ScrollReveal(child: SizedBox(height: 200, child: Text('above'))),
      SizedBox(height: 900),
      ScrollReveal(child: SizedBox(height: 200, child: Text('below'))),
      SizedBox(height: 900),
    ])))));
    await t.pump();
    expect(find.ancestor(of: find.text('above'), matching: find.byType(Opacity)),
        findsNothing);
    expect(opacity(), 0);
    await t.drag(find.byType(SingleChildScrollView), const Offset(0, -700));
    await t.pump();
    await t.pump(const Duration(milliseconds: 80));
    expect(opacity(), greaterThan(0));
    await t.pumpAndSettle();
    expect(opacity(), 1);
  });

  testWidgets('LightboxRoute leaves the page behind in sight', (t) async {
    final nav = GlobalKey<NavigatorState>();
    await t.pumpWidget(MaterialApp(
        navigatorKey: nav, home: const Scaffold(body: Text('page'))));
    nav.currentState!.push(LightboxRoute<void>(
        builder: (_) => const Center(child: Text('picture'))));
    await t.pumpAndSettle();
    expect(find.text('picture'), findsOneWidget);
    expect(find.text('page'), findsOneWidget);
    nav.currentState!.pop();
    await t.pumpAndSettle();
    expect(find.text('picture'), findsNothing);
  });

  testWidgets('an empty state shows its picture on clay over dots', (t) async {
    await t.pumpWidget(_app(const EmptyState(
        icon: Icons.home_outlined, title: 'No houses yet')));
    await t.pumpAndSettle();
    expect(find.byType(ClayBadge), findsOneWidget);
    expect(find.byType(HalftoneDots), findsOneWidget);
    expect(find.text('No houses yet'), findsOneWidget);
  });
}

void batchNineTests() {
  testWidgets('SoftSwitch toggles, and says so to a screen reader', (t) async {
    final handle = t.ensureSemantics();
    var on = false;
    await t.pumpWidget(_app(StatefulBuilder(
        builder: (context, set) => SoftSwitch(
            value: on, onChanged: (v) => set(() => on = v)))));
    expect(t.getSize(find.byType(SoftSwitch)).height, greaterThanOrEqualTo(44));
    expect(t.getSemantics(find.byType(SoftSwitch)),
        matchesSemantics(hasToggledState: true, hasTapAction: true,
            hasEnabledState: true, isEnabled: true));
    await t.tap(find.byType(SoftSwitch));
    await t.pumpAndSettle();
    expect(on, isTrue);
    expect(t.getSemantics(find.byType(SoftSwitch)),
        matchesSemantics(hasToggledState: true, isToggled: true,
            hasTapAction: true, hasEnabledState: true, isEnabled: true));
    handle.dispose();
  });

  testWidgets('ThemeReveal runs the change and clears its picture',
      (t) async {
    var dark = false;
    late StateSetter set;
    await t.pumpWidget(StatefulBuilder(builder: (context, s) {
      set = s;
      return MaterialApp(
          theme: buildPlatformTheme(dark ? YTokens.night : YTokens.light),
          builder: (context, child) => ThemeReveal(child: child!),
          home: Scaffold(
              body: Builder(
                  builder: (context) => TextButton(
                      onPressed: () => ThemeReveal.run(
                          context, () => set(() => dark = true)),
                      child: const Text('Dark')))));
    }));
    await t.tap(find.text('Dark'));
    await t.pump();
    expect(dark, isTrue);
    expect(
        find.descendant(
            of: find.byType(ThemeReveal), matching: find.byType(IgnorePointer)),
        findsWidgets);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  });

  testWidgets('ThemeReveal under reduce motion only changes the theme',
      (t) async {
    var changed = false;
    await t.pumpWidget(MaterialApp(
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: ThemeReveal(child: child!)),
        home: Builder(
            builder: (context) => TextButton(
                onPressed: () =>
                    ThemeReveal.run(context, () => changed = true),
                child: const Text('Go')))));
    await t.tap(find.text('Go'));
    await t.pump();
    expect(changed, isTrue);
    expect(find.byType(CustomPaint, skipOffstage: false), findsWidgets);
  });

  testWidgets('BrutalTag and the duotone cover paint in both themes',
      (t) async {
    for (final tokens in [YTokens.light, YTokens.night]) {
      await t.pumpWidget(MaterialApp(
          theme: buildPlatformTheme(tokens),
          home: const Scaffold(
              body: Column(children: [
            BrutalTag('Two floors'),
            Cover(icon: Icons.home, seed: 'a'),
          ]))));
      expect(find.text('Two floors'), findsOneWidget);
      expect(find.byType(DuotoneField), findsOneWidget);
      expect(t.takeException(), isNull);
    }
  });
}

void editorEffectTests() {
  testWidgets('ImpactFrame strikes once and reports the end', (t) async {
    var done = 0;
    await t.pumpWidget(_app(SizedBox(
        width: 300,
        height: 300,
        child: ImpactFrame(
            origin: const Offset(150, 150),
            color: YTokens.light.ink,
            onDone: () => done++))));
    await t.pump(const Duration(milliseconds: 100));
    expect(done, 0);
    await t.pumpAndSettle();
    expect(done, 1);
  });

  testWidgets('ImpactFrame under reduce motion paints nothing', (t) async {
    await t.pumpWidget(_app(
        ImpactFrame(origin: Offset.zero, color: YTokens.light.ink),
        reduced: true));
    expect(
        find.descendant(
            of: find.byType(ImpactFrame), matching: find.byType(CustomPaint)),
        findsNothing);
  });

  testWidgets('InkTrail dries: it stops ticking once the pen is lifted',
      (t) async {
    Widget at(Offset? p) => _app(SizedBox(
        width: 300,
        height: 300,
        child: InkTrail(point: p, color: YTokens.light.accent)));
    await t.pumpWidget(at(null));
    await t.pumpWidget(at(const Offset(40, 40)));
    await t.pump(const Duration(milliseconds: 16));
    await t.pumpWidget(at(const Offset(90, 60)));
    await t.pump(const Duration(milliseconds: 16));
    expect(t.binding.hasScheduledFrame, isTrue);
    await t.pumpWidget(at(null));
    await t.pumpAndSettle();
    expect(t.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('FadeOnChange tips the view between plan and 3D only',
      (t) async {
    Widget view(String tab) => _app(FadeOnChange(
        value: tab,
        lift: const {'plan', 'ext'},
        child: SizedBox(width: 100, height: 100, child: Text(tab))));
    Finder tipped() => find.descendant(
        of: find.byType(FadeOnChange), matching: find.byType(Transform));
    await t.pumpWidget(view('plan'));
    expect(tipped(), findsNothing);
    await t.pumpWidget(view('ext'));
    await t.pump(const Duration(milliseconds: 60));
    expect(tipped(), findsOneWidget);
    await t.pumpAndSettle();
    expect(tipped(), findsNothing);
    await t.pumpWidget(view('cost'));
    await t.pump(const Duration(milliseconds: 30));
    expect(tipped(), findsNothing);
    await t.pumpAndSettle();
  });
}

void batchElevenTests() {
  testWidgets('KineticText lands its words, then is plain text', (t) async {
    final handle = t.ensureSemantics();
    await t.pumpWidget(_app(const KineticText('add a window here')));
    await t.pump(const Duration(milliseconds: 80));
    expect(find.bySemanticsLabel('add a window here'), findsOneWidget);
    expect(find.text('add a window here'), findsNothing);
    await t.pumpAndSettle();
    expect(find.text('add a window here'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('KineticText: Chinese lands by character; reduce motion not',
      (t) async {
    await t.pumpWidget(_app(const KineticText('加一扇窗')));
    await t.pump(const Duration(milliseconds: 40));
    expect(find.text('加'), findsOneWidget);
    await t.pumpAndSettle();
    await t.pumpWidget(_app(const KineticText('加一扇门'), reduced: true));
    expect(find.text('加一扇门'), findsOneWidget);
  });

  testWidgets('Flip: a row that changes place travels there', (t) async {
    Widget list(List<String> ids) => _app(FlipScope(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
      for (final id in ids)
        Flip(id: id, child: SizedBox(height: 60, child: Text(id)))
    ])));
    await t.pumpWidget(list(['a', 'b', 'c']));
    await t.pumpAndSettle();
    final home = t.getTopLeft(find.text('c')).dy;
    await t.pumpWidget(list(['c', 'a', 'b']));
    await t.pump();
    await t.pump(const Duration(milliseconds: 16));
    final y = t.getTopLeft(find.text('c')).dy;
    // Drawn near where it was, on its way to the top.
    expect(y, greaterThan(home - 120));
    expect(y, lessThanOrEqualTo(home));
    await t.pumpAndSettle();
    expect(t.getTopLeft(find.text('c')).dy, home - 120);
  });

  testWidgets('DriftRow stays a plain scrolling row where loops are off',
      (t) async {
    await t.pumpWidget(_app(SizedBox(
        width: 200,
        child: DriftRow(children: [
          for (var i = 0; i < 12; i++)
            SizedBox(width: 80, child: Text('tag $i'))
        ]))));
    await t.pumpAndSettle();
    await t.drag(find.byType(DriftRow), const Offset(-150, 0));
    await t.pumpAndSettle();
    expect(find.text('tag 3'), findsOneWidget);
  });

  testWidgets('DriftRow drifts when loops are allowed', (t) async {
    Motion.ambient = true;
    await t.pumpWidget(_app(SizedBox(
        width: 200,
        child: DriftRow(speed: 100, children: [
          for (var i = 0; i < 12; i++)
            SizedBox(width: 80, child: Text('tag $i'))
        ]))));
    await t.pump(const Duration(milliseconds: 16));
    final x0 = t.getTopLeft(find.text('tag 1')).dx;
    await t.pump(const Duration(milliseconds: 50));
    await t.pump(const Duration(milliseconds: 50));
    expect(t.getTopLeft(find.text('tag 1')).dx, lessThan(x0));
    await t.pumpWidget(const SizedBox());
  });
}

part of '../intro.dart';

// Chapter 1: the problem, then the answer, as a scene with real depth.
//
// The problem is six quiet things, a plan, a quote, a message, a missed
// call, a photo and one app with its red badge, floating loose at six
// depths. Nothing blinks and nothing counts: the phone itself shows the
// mess. Tilt it and the near things swing one way while the far ones go
// the other, each over its own soft shadow, and they slide a little
// downhill, like papers on a tray.
//
// The answer, by a tap or by itself after a few seconds: everything
// falls into the Yusal icon, and one card opens under it with the plan,
// the estimate and the builder. The card is layered too, but it holds
// still when the phone tips: order is what does not slide.

const _home = Offset(.5, .13);
const _homeSize = .17;
const _cardY = .58;

/// The depth the eye rests on: things nearer move with the tilt, things
/// farther move against it.
const _focus = .45;

/// How far thing [i] of [n] has fallen into Yusal, 0..1, at tidy time
/// [tau]. The nearest leave first.
double _fall(double tau, int i) =>
    IntroMotion.ease(tau - .06 - .05 * i, .42, IntroMotion.easeIn);

/// Places [child] centred at [c] (stage fractions) at [depth] (0 far,
/// 1 near). [loose] 0..1 is how freely it swings and slides.
Widget _float(_IntroPageState st, double s, double w, Offset c, double depth,
    Widget child,
    {double opacity = 1,
    double scale = 1,
    double rotate = 0,
    double loose = 0,
    Key? key}) {
  final p = st._page.value;
  var at = Offset(c.dx * s, c.dy * s);
  var r = rotate;
  final d = depth - _focus;
  if (!st._reduced) {
    final x = st._tilt.x;
    final y = st._tilt.y;
    at += Offset(x, IntroDims.verticalFactor * y) * (.17 * s) * d;
    r += x * 9 * d * loose;
    // Loose things slide toward the low side of the phone.
    final level = st._tilt.levelDeg;
    if (level != null && loose > 0) {
      at += Offset((level / 18).clamp(-1.0, 1.0) * .05 * s * depth * loose, 0);
    }
    if (st._loops && loose > 0) {
      final ph = depth * 9;
      at += Offset(math.sin(2 * math.pi * st._now / 7.5 + ph),
              math.sin(2 * math.pi * st._now / 6 + 1.3 * ph)) *
          (3 * depth * loose);
    }
  }
  at += Offset(-p * (.5 + 1.1 * depth) * w, 0);
  final op = opacity.clamp(0.0, 1.0) * (1 - span(p, .6, 1));
  if (op <= 0 || scale <= 0) return const SizedBox.shrink();
  return _at(
      at,
      Opacity(
          key: key,
          opacity: op,
          child: Transform.rotate(
              angle: r * _deg,
              child: Transform.scale(scale: scale, child: child))));
}

/// The soft shadow under a thing at [depth]: wider and farther off the
/// nearer it floats, and it slides away from the tilt, as if the light
/// stayed put above the phone.
List<BoxShadow> _ambient(_IntroPageState st, double depth) {
  final x = st._reduced ? 0.0 : st._tilt.x;
  final y = st._reduced ? 0.0 : st._tilt.y;
  return [
    BoxShadow(
        color: IntroPalette.shadow.withValues(alpha: .05),
        blurRadius: 2,
        offset: const Offset(0, 1)),
    BoxShadow(
        color: IntroPalette.shadow.withValues(alpha: .05 + .06 * depth),
        blurRadius: 8 + 26 * depth,
        offset: Offset(-x * 12 * depth, 3 + 12 * depth - y * 8 * depth)),
  ];
}

/// A floating card: the app's hairline card over [_ambient].
Widget _sheetOf(_IntroPageState st, double depth, Widget child,
        {double? radius, Color? color}) =>
    DecoratedBox(
      decoration: BoxDecoration(
        color: color ?? IntroPalette.card,
        borderRadius:
            BorderRadius.all(Radius.circular(radius ?? IntroDims.rCard)),
        border: Border.all(color: IntroPalette.line),
        boxShadow: _ambient(st, depth),
      ),
      child: child,
    );

List<Widget> _chapterOne(_IntroPageState st, double s, double w) {
  final t = st._since(0);
  final tau = st._tidy;
  final texts = introBanners();
  final ic = .16 * s;

  // Far to near: x, y, rotation, depth, and the thing itself.
  final things = <(double, double, double, double, Widget)>[
    (
      .30,
      .21,
      -8,
      .12,
      SizedBox(
        width: .44 * s,
        height: .31 * s,
        child: _sheetOf(
          st,
          .12,
          Padding(
            padding: EdgeInsets.all(.035 * s),
            child: CustomPaint(painter: _MiniPlanPainter()),
          ),
        ),
      ),
    ),
    (
      .17,
      .74,
      -10,
      .3,
      DecoratedBox(
        decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(ic * .225),
            boxShadow: _ambient(st, .3)),
        child: _AppTile(
            size: ic,
            fill: IntroPalette.sand,
            child: Icon(YIcons.image,
                size: ic * .46, color: onFill(IntroPalette.sand))),
      ),
    ),
    (
      .74,
      .17,
      7,
      .45,
      SizedBox(
        width: .30 * s,
        height: .21 * s,
        child: _sheetOf(
          st,
          .45,
          FittedBox(
            fit: BoxFit.scaleDown,
            child: SizedBox(
              width: 104,
              height: 72,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      // A drawing of a quote, so it keeps its size.
                      Text('? ₸',
                          textScaler: TextScaler.noScaling,
                          style: _ui(IntroDims.pillFigure,
                              weight: FontWeight.w700)),
                      for (final f in [1.0, .6])
                        FractionallySizedBox(
                          widthFactor: f,
                          child: Container(
                              height: 5,
                              decoration: BoxDecoration(
                                  color: IntroPalette.surface,
                                  borderRadius: const BorderRadius.all(
                                      Radius.circular(IntroDims.rBar)))),
                        ),
                    ]),
              ),
            ),
          ),
        ),
      ),
    ),
    (
      .60,
      .75,
      4,
      .62,
      SizedBox(
        height: IntroDims.chipHeight,
        child: _sheetOf(
          st,
          .62,
          radius: IntroDims.rPill,
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(YIcons.phone, size: 14, color: IntroPalette.badge),
              const SizedBox(width: 6),
              Text(texts[1].$2, maxLines: 1, style: _ui(IntroDims.chip)),
            ]),
          ),
        ),
      ),
    ),
    (
      .37,
      .50,
      -3,
      .8,
      SizedBox(
        height: IntroDims.chipHeight + 4,
        child: DecoratedBox(
          decoration: BoxDecoration(
              color: IntroPalette.surface,
              borderRadius:
                  const BorderRadius.all(Radius.circular(IntroDims.rChip)),
              boxShadow: _ambient(st, .8)),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Center(
              widthFactor: 1,
              child: Text(texts[0].$2, maxLines: 1, style: _ui(IntroDims.chip)),
            ),
          ),
        ),
      ),
    ),
    (
      .83,
      .47,
      6,
      1,
      Stack(clipBehavior: Clip.none, children: [
        DecoratedBox(
          decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(ic * 1.15 * .225),
              boxShadow: _ambient(st, 1)),
          child: _AppTile(
              size: ic * 1.15,
              fill: IntroPalette.ok,
              child: Icon(YIcons.chat,
                  size: ic * .55, color: onFill(IntroPalette.ok))),
        ),
        Positioned(
          right: -ic * .15,
          top: -ic * .15,
          child: Transform.scale(
            scale:
                st._reduced ? 1 : IntroMotion.lock.at(t - 1.1).clamp(0.0, 1.3),
            child: _Badge(
                key: const Key('intro-badge'), count: 12, size: ic * .42),
          ),
        ),
      ]),
    ),
  ];

  final loose = 1 - span(tau, 0, .3);
  final out = <Widget>[];
  final n = things.length;
  for (final (i, (x, y, rot, depth, child)) in things.indexed) {
    final appear = st._reduced ? 1.0 : IntroMotion.settle.at(t - .1 - .09 * i);
    final f = _fall(tau, n - 1 - i);
    final from = Offset(x, y);
    final side = x < .5 ? -1.0 : 1.0;
    final c = Offset.lerp(from, _home, f)! +
        Offset(side * .05 * math.sin(math.pi * f), .04 * (1 - appear));
    out.add(_float(
      st,
      s,
      w,
      c,
      depth,
      child,
      key: Key('intro-thing-$i'),
      // Distance reads from size and strength, never from blur.
      opacity:
          span(appear, 0, .4) * (.62 + .38 * depth) * (1 - span(f, .55, 1)),
      scale: (.9 + .1 * appear) * (.86 + .2 * depth) * (1 - .75 * f),
      rotate: rot * (1 - f),
      loose: loose,
    ));
  }
  return out
    ..add(_tidyCard(st, s, w, tau))
    ..add(_yusalIcon(st, s, w, tau));
}

/// The Yusal icon: rises as the first things reach it and takes them in
/// with a small kick.
Widget _yusalIcon(_IntroPageState st, double s, double w, double tau) {
  final appear =
      st._reduced ? (tau > 0 ? 1.0 : 0.0) : IntroMotion.settle.at(tau - .22);
  if (appear <= 0) return const SizedBox.shrink();
  final kick = st._reduced ? 0.0 : IntroMotion.bump(tau - .72, height: .09);
  final hs = _homeSize * s;
  final x = st._reduced ? 0.0 : st._tilt.x;
  final y = st._reduced ? 0.0 : st._tilt.y;
  return _float(
    st,
    s,
    w,
    _home,
    1,
    Transform(
      alignment: Alignment.center,
      transform: _tiltMatrix(x * 12, -y * 10, persp: .002),
      child: Container(
        key: const Key('intro-yusal'),
        width: hs,
        height: hs,
        decoration: BoxDecoration(
          color: IntroPalette.tile,
          borderRadius: BorderRadius.circular(hs * .225),
          border: Border.all(color: IntroPalette.line),
          boxShadow: _ambient(st, 1),
        ),
        alignment: Alignment.center,
        child: YusalMark(height: hs * .58),
      ),
    ),
    opacity: span(appear, 0, .3),
    scale: (.55 + .45 * appear) * (1 + kick),
  );
}

/// What was loose, in one card: the plan itself, and under it the
/// estimate and the builder. Its layers part a little with the tilt.
Widget _tidyCard(_IntroPageState st, double s, double w, double tau) {
  final rise =
      st._reduced ? (tau > 0 ? 1.0 : 0.0) : IntroMotion.settle.at(tau - .8);
  if (rise <= 0) return const SizedBox.shrink();
  double part(int r) => st._reduced
      ? 1.0
      : IntroMotion.settle.at(tau - 1.0 - .09 * r).clamp(0.0, 1.0);
  final cw = .88 * s;
  final ch = .62 * s;
  final planH = ch * .74;
  final k = st._reduced ? Offset.zero : Offset(st._tilt.x, .75 * st._tilt.y);
  final plan = HousePainter(HouseScene(
    side: cw,
    center: Offset(.5, planH / 2 / cw),
    scale: .98,
    drawn: List.filled(5, 1),
    fillWhole: 1,
    fillSplit: 1,
    labels: part(0),
  ));
  final rows = introTidyRows();
  return _float(
    st,
    s,
    w,
    Offset(.5, _cardY + .06 * (1 - rise)),
    .3,
    SizedBox(
      width: cw,
      height: ch,
      child: _sheetOf(
        st,
        .5,
        Column(children: [
          SizedBox(
            height: planH,
            child: Opacity(
              opacity: part(0),
              child: Transform.translate(
                offset: k * 7,
                child: Center(
                  child: SizedBox(
                    width: cw,
                    height: planH,
                    child: CustomPaint(painter: plan),
                  ),
                ),
              ),
            ),
          ),
          Container(height: 1, color: IntroPalette.line),
          Expanded(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: .045 * s),
              child: Opacity(
                opacity: part(1),
                child: Transform.translate(
                  offset: Offset(0, 8 * (1 - part(1))),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: SizedBox(
                      width: 290,
                      child: Row(children: [
                        Expanded(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(rows[1].$1,
                                      style: _ui(IntroDims.stageLabel,
                                          color: IntroPalette.inkSoft)),
                                  Text(_money(DemoHouse.price(5)),
                                      style: _ui(IntroDims.pillFigure,
                                          weight: FontWeight.w700,
                                          tabular: true)),
                                ]),
                          ),
                        ),
                        const SizedBox(width: 12),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 130),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(rows[2].$1,
                                      style: _ui(IntroDims.stageLabel,
                                          color: IntroPalette.inkSoft)),
                                  Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(YIcons.verified,
                                            size: 15,
                                            color: IntroPalette.orangeDeep),
                                        const SizedBox(width: 4),
                                        Text(rows[2].$2,
                                            style: _ui(IntroDims.pillLabel,
                                                weight: FontWeight.w600,
                                                color:
                                                    IntroPalette.orangeDeep)),
                                      ]),
                                ]),
                          ),
                        ),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ]),
      ),
    ),
    key: const Key('intro-tidy'),
    opacity: span(rise, 0, .35),
  );
}

/// An app icon's rounded square, in the proportions of the system's.
class _AppTile extends StatelessWidget {
  const _AppTile({required this.size, required this.fill, required this.child});
  final double size;
  final Color fill;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(size * .225),
        ),
        child: child,
      );
}

/// The red count on an app icon, ringed in the page colour so it reads
/// over any tile.
class _Badge extends StatelessWidget {
  const _Badge({super.key, required this.count, required this.size});
  final int count;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        height: size,
        constraints: BoxConstraints(minWidth: size),
        padding: EdgeInsets.symmetric(horizontal: size * .26),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: IntroPalette.badge,
          borderRadius: BorderRadius.circular(size / 2),
          border: Border.all(color: IntroPalette.paper, width: 2),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text('$count',
              style: _ui(size * .5,
                  weight: FontWeight.w700,
                  color: IntroPalette.onBadge,
                  height: 1,
                  tabular: true)),
        ),
      );
}

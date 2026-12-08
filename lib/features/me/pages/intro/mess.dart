part of '../intro.dart';

// Chapter 1: the problem, then the answer.
//
// The problem: a build lives in eight apps. They come up one by one, each
// red badge pops in, the tally counts the noise, and notifications pile
// up in a stack. The answer, by a tap or by itself after a few seconds:
// every app falls into the Yusal icon (accelerating, as if pulled), the
// sixty-two badges merge into one and count down to the three that need
// you, and the same things come back out as four calm rows. A tap again
// plays it backwards.

const _appCounts = [12, 3, 27, 5, 1, 8, 2, 4];
const _appGlyphs = [
  YIcons.chat,
  YIcons.phone,
  YIcons.image,
  YIcons.doc,
  YIcons.budget,
  YIcons.inbox,
  YIcons.calendar,
  YIcons.location,
];

/// Each app's tile and glyph: the app's muted signal colours, never the
/// accent, which is Yusal's.
(Color, Color) _appColors(int i) {
  final c = switch (i) {
    0 => IntroPalette.ok,
    1 => IntroPalette.info,
    2 => IntroPalette.warn,
    3 => IntroPalette.sand,
    4 => IntroPalette.taupe,
    5 => IntroPalette.inkSoft,
    6 => IntroPalette.tile,
    _ => Color.lerp(IntroPalette.ok, IntroPalette.info, .5)!,
  };
  return (c, i == 6 ? IntroPalette.badge : onFill(c));
}

/// Where app [i] sits, as fractions of the stage.
Offset _appAt(int i) =>
    Offset(const [.14, .38, .62, .86][i % 4], i < 4 ? .12 : .37);

const _appSize = .155;
const _home = Offset(.5, .19);
const _homeSize = .22;
const _stackY = .735;
const _cardY = .675;

/// The alerts the Yusal badge keeps: what needs you.
const _keep = 3;

/// How far app [i] has fallen into Yusal, 0..1, at tidy time [tau].
double _fall(double tau, int i) {
  // The far corners leave first, so the grid empties from the outside in.
  const order = [0, 4, 6, 2, 1, 5, 7, 3];
  return IntroMotion.ease(tau - .06 - .035 * order[i], .42, IntroMotion.easeIn);
}

/// Places [child] centred at [c] (stage fractions) at [depth] (0 far,
/// 1 near): tilt shifts near things more, and the page slides it away.
Widget _float(_IntroPageState st, double s, double w, Offset c, double depth,
    Widget child,
    {double opacity = 1, double scale = 1, double rotate = 0, Key? key}) {
  final p = st._page.value;
  var at = Offset(c.dx * s, c.dy * s);
  var r = rotate;
  if (!st._reduced) {
    final x = st._tilt.x;
    final y = st._tilt.y;
    at += Offset(x, IntroDims.verticalFactor * y) * 30 * depth;
    r += x * 3 * depth;
  }
  at += Offset(-p * (.6 + .9 * depth) * w, 0);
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

List<Widget> _chapterOne(_IntroPageState st, double s, double w) {
  final t = st._since(0);
  final tau = st._tidy;
  final names = introApps();
  final out = <Widget>[];
  final ic = _appSize * s;
  var shownApps = 0;
  var shownAlerts = 0;

  // The apps, each with its badge.
  for (var i = 0; i < 8; i++) {
    final appear = st._reduced ? 1.0 : IntroMotion.settle.at(t - .03 * i);
    final pop = st._reduced ? 1.0 : IntroMotion.lock.at(t - .45 - .07 * i);
    if (appear > .5) shownApps++;
    if (pop > .5) shownAlerts += _appCounts[i];
    final f = _fall(tau, i);
    final from = _appAt(i);
    // A slight arc on the way in, like something pulled, not slid.
    final side = from.dx < .5 ? -1.0 : 1.0;
    final c = Offset.lerp(from, _home, f)! +
        Offset(side * .05 * math.sin(math.pi * f), 0);
    final (fill, glyph) = _appColors(i);
    out.add(_float(
      st,
      s,
      w,
      c,
      i < 4 ? .55 : .7,
      SizedBox(
        width: ic * 1.6,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Stack(clipBehavior: Clip.none, children: [
            _AppTile(
                size: ic,
                fill: fill,
                hairline: i == 6,
                child: Icon(_appGlyphs[i], size: ic * .48, color: glyph)),
            if (pop > 0)
              Positioned(
                right: -ic * .14,
                top: -ic * .14,
                child: Transform.scale(
                    scale: pop.clamp(0.0, 1.3),
                    child: _Badge(count: _appCounts[i], size: ic * .4)),
              ),
          ]),
          SizedBox(height: ic * .1),
          Opacity(
            opacity: 1 - span(f, 0, .3),
            child: SizedBox(
              width: ic * 1.6,
              height: ic * .3,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(names[i],
                    maxLines: 1,
                    style:
                        _ui(IntroDims.stageLabel, color: IntroPalette.inkSoft)),
              ),
            ),
          ),
        ]),
      ),
      key: Key('intro-app-$i'),
      opacity: span(appear, 0, .4) * (1 - span(f, .55, 1)),
      scale: (.7 + .3 * appear) * (1 - .72 * f),
    ));
  }

  // The tally: how many apps, how many alerts.
  out.add(_float(
    st,
    s,
    w,
    const Offset(.5, .565),
    .5,
    Text(introTally(shownApps, shownAlerts),
        style: _ui(IntroDims.pillLabel,
            weight: FontWeight.w600,
            color: IntroPalette.inkSoft,
            tabular: true)),
    opacity: span(t, .3, .6) * (1 - span(tau, 0, .25)),
  ));

  return out
    ..addAll(_banners(st, s, w, t, tau))
    ..add(_tidyCard(st, s, w, tau))
    ..add(_yusalIcon(st, s, w, tau));
}

/// The notifications, stacked as the system stacks them: the newest in
/// front, older ones tucked behind, a little smaller, a little lower.
List<Widget> _banners(
    _IntroPageState st, double s, double w, double t, double tau) {
  final items = introBanners();
  final names = introApps();
  final n = items.length;
  double arrival(int j) => .95 + .6 * j;
  final arrived = [
    for (var j = 0; j < n; j++)
      st._reduced
          ? (t >= arrival(j) ? 1.0 : 0.0)
          : IntroMotion.snap.at(t - arrival(j))
  ];
  final out = <Widget>[];
  for (var j = 0; j < n; j++) {
    final a = arrived[j];
    if (a <= 0) continue;
    // How many newer ones are in front of this one.
    var k = 0.0;
    for (var m = j + 1; m < n; m++) {
      k += arrived[m].clamp(0.0, 1.0);
    }
    if (k >= 3) continue;
    final f = IntroMotion.ease(tau - .03 * (n - 1 - j), .4, IntroMotion.easeIn);
    final rest = Offset(.5, _stackY + .032 * k - .07 * (1 - a));
    final c = Offset.lerp(rest, _home, f)!;
    final (app, text) = items[j];
    final (fill, glyph) = _appColors(app);
    out.add(_float(
      st,
      s,
      w,
      c,
      .9 - .1 * k,
      SizedBox(
        width: .92 * s,
        height: .17 * s,
        child: IntroCard(
          radius: IntroDims.rCard,
          elevation: 1,
          // Behind the front one only the card's edge shows.
          child: Opacity(
            opacity: (1 - k).clamp(0.0, 1.0),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: SizedBox(
                width: 320,
                height: 58,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(children: [
                    _AppTile(
                        size: 32,
                        fill: fill,
                        hairline: app == 6,
                        child: Icon(_appGlyphs[app], size: 16, color: glyph)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(children: [
                              Expanded(
                                child: Text(names[app],
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: _ui(IntroDims.stageLabel,
                                        weight: FontWeight.w600)),
                              ),
                              const SizedBox(width: 8),
                              Text(introNow,
                                  style: _ui(IntroDims.stageLabel,
                                      color: IntroPalette.inkSoft)),
                            ]),
                            const SizedBox(height: 2),
                            Text(text,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: _ui(IntroDims.pillLabel)),
                          ]),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
      opacity: span(a, 0, .5) * (1 - .3 * k) * (1 - span(f, .5, 1)),
      scale: (1 - .05 * k) * (1 - .7 * f),
    ));
  }
  return out;
}

/// The Yusal icon: rises as the first apps reach it, swallows them with
/// a small kick, and keeps one badge that counts down to what needs you.
Widget _yusalIcon(_IntroPageState st, double s, double w, double tau) {
  final appear =
      st._reduced ? (tau > 0 ? 1.0 : 0.0) : IntroMotion.settle.at(tau - .22);
  if (appear <= 0) return const SizedBox.shrink();
  var swallowed = 0;
  for (var i = 0; i < 8; i++) {
    if (_fall(tau, i) >= 1) swallowed += _appCounts[i];
  }
  final down = IntroMotion.ease(tau - 1.05, .55, IntroMotion.easeInOut);
  final count = swallowed == 0
      ? 0
      : lerpD(swallowed.toDouble(), _keep.toDouble(), down).round();
  final kick = st._reduced ? 0.0 : IntroMotion.bump(tau - .72, height: .09);
  final badge = st._reduced ? 1.0 : IntroMotion.lock.at(tau - .5);
  final hs = _homeSize * s;
  final x = st._reduced ? 0.0 : st._tilt.x;
  final y = st._reduced ? 0.0 : st._tilt.y;
  return _float(
    st,
    s,
    w,
    _home,
    1,
    Column(mainAxisSize: MainAxisSize.min, children: [
      Transform(
        alignment: Alignment.center,
        transform: _tiltMatrix(x * 12, -y * 10, persp: .002),
        child: Stack(clipBehavior: Clip.none, children: [
          // An ambient shadow that slides away from the tilt, as if the
          // light were fixed above the phone.
          Container(
            key: const Key('intro-yusal'),
            width: hs,
            height: hs,
            decoration: BoxDecoration(
              color: IntroPalette.tile,
              borderRadius: BorderRadius.circular(hs * .225),
              border: Border.all(color: IntroPalette.line),
              boxShadow: [
                BoxShadow(
                    color: IntroPalette.shadow.withValues(alpha: .06),
                    blurRadius: 2,
                    offset: const Offset(0, 1)),
                BoxShadow(
                    color: IntroPalette.shadow.withValues(alpha: .10),
                    blurRadius: hs * .35,
                    offset: Offset(-x * 6, hs * .12 - y * 4)),
              ],
            ),
            alignment: Alignment.center,
            child: YusalMark(height: hs * .58),
          ),
          if (swallowed > 0)
            Positioned(
              right: -hs * .12,
              top: -hs * .12,
              child: Transform.scale(
                scale: badge.clamp(0.0, 1.3),
                child: Semantics(
                  label: '$count',
                  child: _Badge(
                      key: const Key('intro-badge'),
                      count: count,
                      size: hs * .32),
                ),
              ),
            ),
        ]),
      ),
      SizedBox(height: hs * .1),
      SizedBox(
        width: hs * 1.6,
        height: hs * .24,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text('Yusal',
              style: _ui(IntroDims.pillLabel, weight: FontWeight.w600)),
        ),
      ),
    ]),
    opacity: span(appear, 0, .3),
    scale: (.55 + .45 * appear) * (1 + kick),
  );
}

/// What was spread over eight apps, as four rows of one card: the same
/// grouped list as the app's settings.
Widget _tidyCard(_IntroPageState st, double s, double w, double tau) {
  final rise =
      st._reduced ? (tau > 0 ? 1.0 : 0.0) : IntroMotion.settle.at(tau - .85);
  if (rise <= 0) return const SizedBox.shrink();
  final rows = introTidyRows();
  // Each row comes from the app it replaces.
  const from = [5, 4, 1, 0];
  final glyphs = [YIcons.plan, YIcons.budget, YIcons.hire, YIcons.chat];
  Widget row(int r) {
    final k = st._reduced
        ? 1.0
        : IntroMotion.settle.at(tau - .95 - .07 * r).clamp(0.0, 1.0);
    final (label, value) = rows[r];
    final (fill, glyph) = _appColors(from[r]);
    final tint = r == 0 ? IntroPalette.orange : fill;
    final ink = r == 0 ? IntroPalette.onOrange : glyph;
    final Widget trailing = switch (r) {
      1 => Text(_money(DemoHouse.price(5)),
          style:
              _ui(IntroDims.pillLabel, weight: FontWeight.w700, tabular: true)),
      2 => Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(YIcons.verified, size: 14, color: IntroPalette.orangeDeep),
          const SizedBox(width: 4),
          Text(value,
              style: _ui(IntroDims.pillLabel,
                  weight: FontWeight.w600, color: IntroPalette.orangeDeep)),
        ]),
      3 => Row(mainAxisSize: MainAxisSize.min, children: [
          Text(value,
              style: _ui(IntroDims.pillLabel, color: IntroPalette.inkSoft)),
          const SizedBox(width: 6),
          const _Badge(count: _keep, size: 18),
        ]),
      _ => Text(value,
          style: _ui(IntroDims.pillLabel,
              color: IntroPalette.inkSoft, tabular: true)),
    };
    return Opacity(
      opacity: k,
      child: Transform.translate(
        offset: Offset(0, 10 * (1 - k)),
        child: SizedBox(
          height: 36,
          child: Row(children: [
            _AppTile(
                size: 26,
                fill: tint,
                child: Icon(glyphs[r], size: 14, color: ink)),
            const SizedBox(width: 10),
            Expanded(
                child: Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _ui(IntroDims.pillLabel, weight: FontWeight.w600))),
            const SizedBox(width: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 150),
              child: FittedBox(fit: BoxFit.scaleDown, child: trailing),
            ),
          ]),
        ),
      ),
    );
  }

  return _float(
    st,
    s,
    w,
    Offset(.5, _cardY + .06 * (1 - rise)),
    .7,
    SizedBox(
      width: .92 * s,
      height: .46 * s,
      child: IntroCard(
        radius: IntroDims.rCard,
        elevation: 1,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: SizedBox(
            width: 300,
            height: 156,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
              child: Column(children: [
                for (var r = 0; r < 4; r++) ...[
                  if (r > 0)
                    Padding(
                      padding: const EdgeInsets.only(left: 36),
                      child: Container(height: 1, color: IntroPalette.line),
                    ),
                  row(r),
                ],
              ]),
            ),
          ),
        ),
      ),
    ),
    key: const Key('intro-tidy'),
    opacity: span(rise, 0, .35),
  );
}

/// An app icon's rounded square, in the proportions of the system's.
class _AppTile extends StatelessWidget {
  const _AppTile(
      {required this.size,
      required this.fill,
      required this.child,
      this.hairline = false});
  final double size;
  final Color fill;
  final Widget child;
  final bool hairline;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(size * .225),
          border: hairline ? Border.all(color: IntroPalette.line) : null,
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

part of '../intro.dart';

const _deg = math.pi / 180;

/// Places [child] with its centre at [c].
Widget _at(Offset c, Widget child) => Positioned(
    left: c.dx,
    top: c.dy,
    child: FractionalTranslation(
        translation: const Offset(-.5, -.5), child: child));

TextStyle _ui(double size,
        {FontWeight weight = FontWeight.w500,
        Color? color,
        double height = 1.2,
        bool tabular = false}) =>
    TextStyle(
        fontFamily: fontBody,
        fontFamilyFallback: bodyFallback,
        fontSize: size,
        fontWeight: weight,
        color: color ?? IntroPalette.ink,
        height: height,
        decoration: TextDecoration.none,
        fontFeatures: tabular ? const [FontFeature.tabularFigures()] : null);

Matrix4 _tiltMatrix(double ry, double rx, {double persp = .0012}) =>
    Matrix4.identity()
      ..setEntry(3, 2, persp)
      ..rotateY(ry * _deg)
      ..rotateX(rx * _deg);

String _money(int v) => '${groupDigits(v)} ₸';

// ── The model at a page position ─────────────────────────────────────────

HouseScene _sceneOf(_IntroPageState st, double s) {
  final p = st._page.value;
  final now = st._now;
  final x = st._tilt.x;
  final y = st._tilt.y;
  final u = IntroMotion.easeInOut.transform(span(p, 1, 2));
  final scrubDraw = span(p, 1, 1.5);
  final drawn = [
    for (var i = 0; i < 5; i++) math.max(st._wallDrawn(i), scrubDraw)
  ];
  final heights = [
    for (var i = 0; i < 5; i++)
      IntroDims.wallHeight * span(u, .25 + .06 * i, .75 + .06 * i)
  ];
  double after(double t) =>
      st._reduced ? (now >= t ? 1 : 0) : IntroMotion.ease(now - t, .24);
  final fillWhole = st._wallsDone
      ? 1.0
      : math.max(
          after(st._wallStart(3) + _IntroPageState._stroke), span(p, 1.3, 1.6));
  final fillSplit = st._wallsDone
      ? 1.0
      : math.max(
          after(st._wallStart(4) + _IntroPageState._stroke), span(p, 1.4, 1.7));

  final t3 = st._since(2);
  final roof = (t3 < 0 ? 0.0 : span(t3 - .12, 0, .16)) * span(p, 1.6, 2);
  final drop =
      t3 < 0 ? 3.0 : 3.0 * (1 - IntroMotion.rise.at(t3 - .12)).clamp(-.2, 1.0);
  final lift = st._lift;
  final seat = t3 - .62;
  final squash =
      seat > 0 && seat < .25 ? 1 - .02 * math.sin(math.pi * seat / .25) : 1.0;

  final demo = st._demo;
  final ext = st._reduced
      ? span(demo - 1.6, 0, IntroMotion.fade)
      : IntroMotion.rise.at(demo - 1.6).clamp(0.0, 1.0) * (demo >= 1.6 ? 1 : 0);
  final extFloor = span(demo - 1.6, 0, .24);

  final e4 = IntroMotion.easeInOut.transform(span(p, 2, 3));
  final e5 = IntroMotion.easeInOut.transform(span(p, 3, 4));
  final look = Offset.lerp(const Offset(4, 3), const Offset(6, 3.6), e4)!;

  int? active;
  if (!st._wallsDone && (p - 1).abs() < .5) {
    for (var i = 0; i < 5; i++) {
      final t = now - st._wallStart(i);
      if (t >= 0 && t < _IntroPageState._stroke + .5) active = i;
    }
  }
  final orbit = st._reduced ? 0.0 : 1.0;
  return HouseScene(
    side: s,
    center: Offset(.5, lerpD(.46 + .10 * u - .06 * e4, .20, e5)),
    scale: lerpD(1 - .14 * u, .42, e5),
    opacity: span(p, .3, 1) * (1 - span(p, 5, 5.5)),
    yaw: lerpD(0, IntroDims.cameraYaw, u) +
        orbit * (5 * x * (1 - u) + IntroDims.orbitYaw * x * u),
    pitch: lerpD(90, IntroDims.cameraPitch, u) -
        orbit * (5 * y * (1 - u) + IntroDims.orbitPitch * y * u) +
        18 * (lift / 2.2) * u,
    look: look,
    drawn: drawn,
    heights: heights,
    activeWall: active,
    fillWhole: fillWhole,
    fillSplit: fillSplit,
    extension: ext,
    extensionFloor: extFloor,
    roof: roof,
    roofDrop: drop,
    roofLift: lift,
    squash: squash,
    ground: span(p, 1, 2) * (1 - span(p, 3, 3.6)),
    labels: math.max(1 - u, lift / 2.2) * (1 - e5),
    tiltX: x,
    tiltY: y,
  );
}

// ── The stage ───────────────────────────────────────────────────────────

class _Stage extends StatelessWidget {
  const _Stage({required this.state, required this.side, required this.width});
  final _IntroPageState state;
  final double side;
  final double width;

  @override
  Widget build(BuildContext context) {
    final st = state;
    final p = st._page.value;
    final s = side;
    final scene = _sceneOf(st, s);
    final painter = HousePainter(scene);
    return Stack(clipBehavior: Clip.none, children: [
      if (p < 1) ..._chapterOne(st, s, width),
      if (p > 0 && p < 1.6) _sheet(st, s, p),
      if (scene.opacity > 0)
        Positioned.fill(
            child: RepaintBoundary(child: CustomPaint(painter: painter))),
      if ((p - 1).abs() < .4) ..._pen(st, s, p, painter, scene),
      if ((p - 1).abs() < .3 && !st._reduced) _vial(st, s, p),
      if (p > .5 && p < 3.5) _pricePill(st, s, p),
      if (p > 2.4 && p < 3.6) ..._voice(st, s, p),
      if (p > 3.3 && p < 4.7) _cost(st, s, p),
      if (p > 4 && p < 5.6) ..._cards(st, s, p),
      if (p > 5.3) ..._logo(st, s, p),
      _hint(st, s, p),
    ]);
  }
}

// Chapter 1: the mess.

const _chipLayout = [
  // x, y, rotation, depth
  (.66, .10, -3.0, 1.0),
  (.24, .26, 6.0, .9),
  (.70, .36, 2.0, .4),
  (.14, .50, 0.0, .5),
  (.30, .60, 0.0, .3),
  (.74, .71, 0.0, .6),
  (.48, .82, 2.0, .8),
];
const _poolLayout = [
  (.50, .44),
  (.20, .74),
  (.82, .50),
  (.34, .12),
  (.60, .54),
  (.12, .34),
];

List<Widget> _chapterOne(_IntroPageState st, double s, double w) {
  final p = st._page.value;
  final now = st._now;
  final x = st._tilt.x;
  final y = st._tilt.y;
  final texts = chapterOneChips();
  final pool = chapterOnePool();
  final out = <Widget>[];
  Widget place(
      int i, double cx, double cy, double rot, double depth, Widget chip,
      {double appear = 1}) {
    var c = Offset(cx * s, cy * s);
    var r = rot;
    if (!st._reduced) {
      c += Offset(x, .75 * y) * 34 * depth;
      r += x * 4 * depth;
      if (st._loops) {
        c += Offset(math.sin(2 * math.pi * now / 7.5 + i),
                math.sin(2 * math.pi * now / 6 + 1.3 * i)) *
            3 *
            depth;
      }
    }
    c += Offset(-p * (.6 + .9 * depth) * w, 0);
    // Depth reads from size and strength, not from blur: far messages
    // are smaller and fainter.
    final fade =
        (1 - span(p, .6, 1)) * appear.clamp(0.0, 1.0) * (.35 + .65 * depth);
    return _at(
        c,
        Opacity(
            opacity: fade,
            child: Transform.rotate(
                angle: r * _deg,
                child: Transform.scale(
                    scale: (.6 + .4 * appear) * (.86 + .14 * depth),
                    child: chip))));
  }

  for (final (i, (cx, cy, rot, depth)) in _chipLayout.indexed) {
    out.add(place(
        i,
        cx,
        cy,
        rot,
        depth,
        _Chip(
          text: texts[i],
          icon: switch (i) {
            2 => YIcons.search,
            4 => YIcons.radioOff,
            5 => YIcons.link,
            _ => null
          },
          sent: i == 1,
        )));
  }
  for (final (k, at) in st._adds.indexed) {
    final (cx, cy) = _poolLayout[k];
    final appear = st._reduced
        ? span(now - at, 0, IntroMotion.fade)
        : IntroMotion.snap.at(now - at);
    out.add(place(10 + k, cx, cy, k.isEven ? -4 : 5, .9,
        _Chip(text: pool[k], sent: k.isOdd),
        appear: appear));
  }
  // One app, and its badge: every tap is one more unread.
  final count = 12 + st._adds.length;
  final bump = st._adds.isEmpty ? 0.0 : IntroMotion.bump(now - st._adds.last);
  const icon = 48.0;
  out.add(place(
    99,
    .86,
    .25,
    5,
    1,
    Stack(clipBehavior: Clip.none, children: [
      Container(
        key: const Key('intro-app'),
        width: icon,
        height: icon,
        alignment: Alignment.center,
        decoration: BoxDecoration(
            color: IntroPalette.ok,
            borderRadius: BorderRadius.circular(icon * .225)),
        child: Icon(YIcons.chat, size: 26, color: onFill(IntroPalette.ok)),
      ),
      Positioned(
        right: -9,
        top: -9,
        child: Transform.scale(
          scale: 1 + bump,
          child: Container(
            key: const Key('intro-badge'),
            height: 24,
            constraints: const BoxConstraints(minWidth: 24),
            padding: const EdgeInsets.symmetric(horizontal: 6),
            alignment: Alignment.center,
            decoration: BoxDecoration(
                color: IntroPalette.badge,
                border: Border.all(color: IntroPalette.paper, width: 2),
                borderRadius:
                    const BorderRadius.all(Radius.circular(IntroDims.rHint))),
            child: Text('$count',
                textScaler: TextScaler.noScaling,
                style: _ui(IntroDims.badgeFigure,
                    weight: FontWeight.w700, color: IntroPalette.onBadge)),
          ),
        ),
      ),
    ]),
  ));
  return out;
}

/// A message as the app's chat draws one: someone else's on the soft
/// surface, yours in the accent; a search, a to-do or a link is a small
/// hairline card.
class _Chip extends StatelessWidget {
  const _Chip({required this.text, this.icon, this.sent = false});
  final String text;
  final IconData? icon;
  final bool sent;

  @override
  Widget build(BuildContext context) {
    final card = icon != null;
    final fg = sent ? IntroPalette.onOrange : IntroPalette.ink;
    return SizedBox(
      height: IntroDims.chipHeight,
      child: IntroCard(
        radius: card ? IntroDims.rLabel : IntroDims.rChip,
        color: sent
            ? IntroPalette.orange
            : (card ? IntroPalette.card : IntroPalette.surface),
        hairline: card,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (icon != null) ...[
              Icon(icon, size: 14, color: IntroPalette.inkSoft),
              const SizedBox(width: 6),
            ],
            Text(text, maxLines: 1, style: _ui(IntroDims.chip, color: fg)),
          ]),
        ),
      ),
    );
  }
}

// Chapter 2: draw.

Widget _sheet(_IntroPageState st, double s, double p) {
  final op = span(p, .2, 1) * (1 - span(p, 1, 1.6));
  if (op <= 0) return const SizedBox.shrink();
  final enter = 1 - span(p, 0, 1);
  final k = st._reduced ? 0.0 : 1.0;
  final m = _tiltMatrix(st._tilt.x * 5 * k, -st._tilt.y * 5 * k)
    ..translateByDouble(0, enter * .25 * s, 0, 1)
    ..scaleByDouble(.92 + .08 * (1 - enter), .92 + .08 * (1 - enter), 1, 1);
  return _at(
    Offset(.5 * s, .46 * s),
    Opacity(
      opacity: op,
      child: Transform(
        alignment: Alignment.center,
        transform: m,
        child: SizedBox(
          width: .92 * s,
          height: .80 * s,
          child: IntroCard(
            radius: IntroDims.rSheet,
            elevation: 1,
            child: CustomPaint(
                size: Size(.92 * s, .80 * s), painter: _GridPainter(s)),
          ),
        ),
      ),
    ),
  );
}

class _GridPainter extends CustomPainter {
  _GridPainter(this.s);
  final double s;

  @override
  void paint(Canvas canvas, Size size) {
    final step = IntroDims.metre * s;
    var n = 0;
    for (var x = size.width / 2 % step; x < size.width; x += step, n++) {
      canvas.drawLine(
          Offset(x, 0),
          Offset(x, size.height),
          Paint()
            ..strokeWidth = 1
            ..color = n % 5 == 0
                ? IntroPalette.line
                : IntroPalette.line.withValues(alpha: .55));
    }
    n = 0;
    for (var y = size.height / 2 % step; y < size.height; y += step, n++) {
      canvas.drawLine(
          Offset(0, y),
          Offset(size.width, y),
          Paint()
            ..strokeWidth = 1
            ..color = n % 5 == 0
                ? IntroPalette.line
                : IntroPalette.line.withValues(alpha: .55));
    }
  }

  @override
  bool shouldRepaint(_GridPainter old) => old.s != s;
}

/// The finger drawing: a ring around the pen's dot.
List<Widget> _pen(_IntroPageState st, double s, double p, HousePainter painter,
    HouseScene scene) {
  final i = scene.activeWall;
  if (i == null || st._reduced) return const [];
  final d = scene.drawn[i];
  if (d <= 0 || d >= 1) return const [];
  final (a, b) = DemoHouse.walls[i];
  final head = painter.planPoint(Offset.lerp(a, b, d)!);
  final op = 1 - span((p - 1).abs(), 0, .3);
  return [
    _at(
      head + st._tilt.layer(IntroDims.layerNear),
      Opacity(
        opacity: op,
        child: SizedBox.square(
          dimension: 28,
          child: IntroCard(
            radius: 14,
            shape: BoxShape.circle,
            elevation: .6,
            child: Center(
              child: Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                      color: IntroPalette.orange, shape: BoxShape.circle)),
            ),
          ),
        ),
      ),
    ),
  ];
}

/// A spirit level: the bubble rises to the high side; hold the phone level
/// and it lights up.
Widget _vial(_IntroPageState st, double s, double p) {
  final level = st._tilt.levelDeg;
  final op = 1 - span((p - 1).abs(), 0, .3);
  final off = level == null ? 0.0 : (-level / 20).clamp(-1.0, 1.0) * .10 * s;
  final lit = 1 - span(st._now - st._levelLit, 1.0, 1.2);
  final bubble = Color.lerp(
      IntroPalette.inkSoft, IntroPalette.orange, lit.clamp(0.0, 1.0))!;
  return _at(
    Offset(.5 * s, .11 * s) + st._tilt.layer(IntroDims.layerPanes),
    Opacity(
      opacity: op * (level == null ? .5 : 1),
      child: SizedBox(
        width: .26 * s,
        height: 20,
        child: IntroCard(
          radius: 10,
          elevation: .4,
          child: Stack(alignment: Alignment.center, children: [
            for (final dx in [-9.0, 9.0])
              Transform.translate(
                  offset: Offset(dx, 0),
                  child: Container(
                      width: 1, height: 12, color: IntroPalette.line)),
            Transform.translate(
              offset: Offset(off, 0),
              child: Container(
                key: const Key('intro-level'),
                width: 14,
                height: 14,
                decoration:
                    BoxDecoration(color: bubble, shape: BoxShape.circle),
              ),
            ),
          ]),
        ),
      ),
    ),
  );
}

Widget _pricePill(_IntroPageState st, double s, double p) {
  final op = span(p, .5, 1) * (1 - span(p, 3, 3.5));
  final y = lerpD(.84, .08, IntroMotion.easeInOut.transform(span(p, 2, 3)));
  final bump = IntroMotion.bump(st._now - st._figureAt - .1, height: .045);
  return _at(
    Offset(.5 * s, y * s) + st._tilt.layer(IntroDims.layerPanes),
    Opacity(
      opacity: op,
      child: Transform.scale(
        scale: 1 + (st._reduced ? 0 : bump),
        child: SizedBox(
          height: 40,
          child: IntroCard(
            radius: IntroDims.rPill,
            elevation: .6,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text(introEstimate, style: _ui(IntroDims.pillLabel)),
                const SizedBox(width: 10),
                _RollingFigure(
                  key: const Key('intro-price'),
                  from: _money(st._figureFrom),
                  to: _money(st._figure),
                  t: st._reduced ? 10 : st._now - st._figureAt,
                ),
              ]),
            ),
          ),
        ),
      ),
    ),
  );
}

/// A figure whose changed digits roll in one column at a time, from the
/// right: the old digit leaves upward as the new one comes up from below.
class _RollingFigure extends StatelessWidget {
  const _RollingFigure(
      {super.key,
      required this.from,
      required this.to,
      required this.t,
      this.size = IntroDims.pillFigure});
  final String from;
  final String to;
  final double t;
  final double size;

  @override
  Widget build(BuildContext context) {
    final style = _ui(size, weight: FontWeight.w700, tabular: true);
    final n = math.max(from.length, to.length);
    final a = from.padLeft(n);
    final b = to.padLeft(n);
    final scaler = MediaQuery.textScalerOf(context);
    double widthOf(String c) => (TextPainter(
            text: TextSpan(text: c, style: style),
            textDirection: TextDirection.ltr,
            textScaler: scaler)
          ..layout())
        .width;
    final line = scaler.scale(size) * 1.2;
    return Semantics(
      label: to,
      child: ExcludeSemantics(
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (var j = 0; j < n; j++)
            () {
              final k = n - 1 - j;
              final pr = IntroMotion.ease(t - .028 * k, .52);
              final same = a[j] == b[j] || pr >= 1;
              final w = same
                  ? widthOf(b[j])
                  : lerpD(widthOf(a[j]), widthOf(b[j]), pr);
              if (same) {
                return SizedBox(width: w, child: Text(b[j], style: style));
              }
              return ClipRect(
                child: SizedBox(
                  width: w,
                  height: line,
                  child: Stack(clipBehavior: Clip.none, children: [
                    Transform.translate(
                        offset: Offset(0, -pr * line),
                        child: Opacity(
                            opacity: 1 - pr, child: Text(a[j], style: style))),
                    Transform.translate(
                        offset: Offset(0, (1 - pr) * line),
                        child: Opacity(
                            opacity: pr, child: Text(b[j], style: style))),
                  ]),
                ),
              );
            }(),
        ]),
      ),
    );
  }
}

// Chapter 4: say it.

List<Widget> _voice(_IntroPageState st, double s, double p) {
  final op = span(p, 2.5, 3) * (1 - span(p, 3, 3.5));
  final demo = st._demo;
  final level = st._reduced ? 0.0 : st._voice(demo);
  final breath = st._loops ? .04 * math.sin(2 * math.pi * st._now / 2.4) : 0.0;
  final press = st._reduced ? 0.0 : -IntroMotion.bump(demo, height: .06);
  const shape = [.6, .9, 1.0, .8, .5];
  return [
    _at(
      Offset(.5 * s, .77 * s) + st._tilt.layer(IntroDims.layerPanes),
      Opacity(
        opacity: op,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (final (i, k) in shape.indexed) ...[
            if (i > 0) const SizedBox(width: 6),
            Container(
              width: 4,
              height: st._reduced ? 12 : 6 + 24 * level * k,
              decoration: BoxDecoration(
                  color: IntroPalette.orange,
                  borderRadius:
                      const BorderRadius.all(Radius.circular(IntroDims.rBar))),
            ),
          ],
        ]),
      ),
    ),
    _at(
      Offset(.5 * s, .89 * s),
      Opacity(
        opacity: op,
        child: Transform.scale(
          scale: 1 + breath + press,
          child: SizedBox.square(
            dimension: IntroDims.micOrb,
            child: IntroCard(
              radius: IntroDims.micOrb / 2,
              shape: BoxShape.circle,
              color: IntroPalette.orange,
              hairline: false,
              elevation: 1,
              child: Center(
                  child:
                      Icon(YIcons.mic, size: 26, color: IntroPalette.onOrange)),
            ),
          ),
        ),
      ),
    ),
  ];
}

// Chapter 5: what it costs.

/// The bill of the house on the stage: quantities read off the drawing,
/// times a price each. A tap changes what the walls are made of, and
/// every figure that depends on it rolls to its new value.
Widget _cost(_IntroPageState st, double s, double p) {
  final op = span(p, 3.4, 4) * (1 - span(p, 4, 4.5));
  if (op <= 0) return const SizedBox.shrink();
  final t = st._since(4);
  final now = st._now;
  final taps = st._costTaps.length;
  final block = taps.isOdd;
  final since = taps == 0 || st._reduced ? 10.0 : now - st._costTaps.last;
  const metres = 45;
  const area = 60;
  int walls(bool b) => metres * (b ? 38000 : DemoHouse.wallPrice);
  const floors = area * DemoHouse.areaPrice;
  int total(bool b) => walls(b) + floors;
  final was = taps == 0 ? block : !block;
  double rise(int r) => t < 0
      ? 0.0
      : (st._reduced ? 1.0 : IntroMotion.settle.at(t - .15 - .1 * r))
          .clamp(0.0, 1.0);
  final share = lerpD(walls(was) / total(was), walls(block) / total(block),
      IntroMotion.ease(since - .1, .5, IntroMotion.easeInOut));
  Widget figure(int from, int to, {Key? key, bool big = false}) =>
      _RollingFigure(
          key: key,
          from: _money(from),
          to: _money(to),
          t: since,
          size: big ? IntroDims.pillFigure : IntroDims.pillLabel);
  Widget line(int r, String name, String detail, Widget amount, double part,
          Color color) =>
      Opacity(
        opacity: rise(r),
        child: Transform.translate(
          offset: Offset(0, 10 * (1 - rise(r))),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              Expanded(
                child: Text.rich(
                    TextSpan(children: [
                      TextSpan(
                          text: name,
                          style: _ui(IntroDims.pillLabel,
                              weight: FontWeight.w600)),
                      TextSpan(
                          text: '  $detail',
                          style: _ui(IntroDims.stageLabel,
                              color: IntroPalette.inkSoft)),
                    ]),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
              ),
              const SizedBox(width: 8),
              amount,
            ]),
            const SizedBox(height: 6),
            Container(
              height: 6,
              decoration: BoxDecoration(
                  color: IntroPalette.surface,
                  borderRadius:
                      const BorderRadius.all(Radius.circular(IntroDims.rBar))),
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: (part * rise(r)).clamp(0.0, 1.0),
                child: Container(
                    decoration: BoxDecoration(
                        color: color,
                        borderRadius: const BorderRadius.all(
                            Radius.circular(IntroDims.rBar)))),
              ),
            ),
          ]),
        ),
      );
  final enter = t < 0 ? 0.0 : (st._reduced ? 1.0 : IntroMotion.settle.at(t));
  final k = st._reduced ? 0.0 : 1.0;
  return _at(
    Offset(.5 * s, (.66 + .08 * (1 - enter)) * s) +
        st._tilt.layer(IntroDims.layerPanes),
    Opacity(
      opacity: op * span(enter, 0, .3),
      child: Transform(
        alignment: Alignment.center,
        transform: _tiltMatrix(st._tilt.x * 5 * k, -st._tilt.y * 4 * k),
        child: SizedBox(
          key: const Key('intro-cost'),
          width: .9 * s,
          height: .52 * s,
          child: IntroCard(
            radius: IntroDims.rCard,
            elevation: 1,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: SizedBox(
                width: 300,
                height: 172,
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  child: MediaQuery.withNoTextScaling(
                    child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          line(
                              0,
                              introStages()[1],
                              '$metres m · ${block ? introBlock : introBrick}',
                              figure(walls(was), walls(block)),
                              share,
                              IntroPalette.taupe),
                          line(
                              1,
                              introFloors,
                              '$area m²',
                              Text(_money(floors),
                                  style: _ui(IntroDims.pillLabel,
                                      weight: FontWeight.w700, tabular: true)),
                              1 - share,
                              IntroPalette.sand),
                          Opacity(
                            opacity: rise(2),
                            child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                      height: 1, color: IntroPalette.line),
                                  const SizedBox(height: 10),
                                  Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.end,
                                      children: [
                                        Expanded(
                                          child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Text(introEstimate,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: _ui(
                                                        IntroDims.stageLabel,
                                                        color: IntroPalette
                                                            .inkSoft)),
                                                Text(
                                                    '${_money(total(block) ~/ area)} / m²',
                                                    maxLines: 1,
                                                    style: _ui(
                                                        IntroDims.stageLabel,
                                                        color: IntroPalette
                                                            .inkSoft,
                                                        tabular: true)),
                                              ]),
                                        ),
                                        figure(total(was), total(block),
                                            key: const Key('intro-total'),
                                            big: true),
                                      ]),
                                ]),
                          ),
                        ]),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

// Chapter 6: people.

const _slots = [
  // x, y, rotation, elevation
  (.30, .66, -8.0, .8),
  (.50, .62, 0.0, 1.3),
  (.70, .66, 7.0, .8),
];

List<Widget> _cards(_IntroPageState st, double s, double p) {
  final op = span(p, 4.3, 5) * (1 - span(p, 5, 5.5));
  if (op <= 0) return const [];
  final t = st._since(5);
  final now = st._now;
  final x = st._tilt.x;
  final y = st._tilt.y;
  final taps = st._cardTaps.length;
  final last = taps == 0 ? -1e9 : st._cardTaps.last;
  final move = st._reduced
      ? (now - last >= 0 ? 1.0 : 0.0)
      : IntroMotion.snap.at(now - last);
  final entries = <(double, Widget)>[];
  const order = [0.0, .12, .06]; // A, B, C rise in the order A, C, B.
  for (var card = 0; card < 3; card++) {
    final slot = (card - taps) % 3;
    final prev = (card - taps + 1) % 3;
    final a = _slots[prev];
    final b = _slots[slot];
    final k = taps == 0 ? 1.0 : move;
    var cx = lerpD(a.$1, b.$1, k);
    var cy = lerpD(a.$2, b.$2, k);
    var rot = lerpD(a.$3, b.$3, k);
    final elev = lerpD(a.$4, b.$4, k);
    final front = elev > 1.05;
    final rise = t < 0
        ? 0.0
        : (st._reduced ? 1.0 : IntroMotion.settle.at(t - order[card]));
    cy += .20 * (1 - rise);
    if (!st._reduced) {
      rot += slot == 0 ? -4 * x : (slot == 2 ? 4 * x : 0);
      final shift = Offset(x, .75 * y) * (front ? 12 : 6);
      cx += shift.dx / s;
      cy += shift.dy / s;
    }
    final m = Matrix4.identity()
      ..setEntry(3, 2, .0012)
      ..rotateZ(rot * _deg);
    if (front && !st._reduced) {
      m
        ..rotateY(x * 6 * _deg)
        ..rotateX(-y * 4 * _deg);
    }
    entries.add((
      elev,
      _at(
        Offset(cx * s, cy * s),
        Opacity(
          opacity: op * (t < 0 ? 0 : span(rise, 0, .3)),
          child: Transform(
            alignment: Alignment.center,
            transform: m,
            child: SizedBox(
              width: .56 * s,
              height: .40 * s,
              child: IntroCard(
                radius: IntroDims.rCard,
                elevation: elev,
                child: FittedBox(
                  child: SizedBox(
                    width: 200,
                    height: 143,
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: switch (card) {
                        0 => const _CommunityCard(),
                        1 => _BuilderCard(state: st),
                        _ => _ContractCard(state: st),
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ));
  }
  entries.sort((a, b) => a.$1.compareTo(b.$1));
  return [for (final e in entries) e.$2];
}

class _CommunityCard extends StatelessWidget {
  const _CommunityCard();

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
              width: 48,
              height: 36,
              child: CustomPaint(painter: _MiniPlanPainter())),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            decoration: BoxDecoration(
                color: IntroPalette.surface,
                borderRadius:
                    const BorderRadius.all(Radius.circular(IntroDims.rChip))),
            child:
                Text(introMove, maxLines: 1, style: _ui(IntroDims.stageLabel)),
          ),
          const Spacer(),
          Row(children: [
            Icon(YIcons.heartFill, size: 14, color: IntroPalette.badge),
            const SizedBox(width: 4),
            Text('128',
                style: _ui(IntroDims.stageLabel, weight: FontWeight.w600)),
          ]),
        ],
      );
}

class _MiniPlanPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    final ink = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = IntroPalette.ink;
    canvas
      ..drawRect(r.deflate(1),
          Paint()..color = IntroPalette.sand.withValues(alpha: .6))
      ..drawRect(r.deflate(1), ink)
      ..drawLine(Offset(size.width * .6, 1),
          Offset(size.width * .6, size.height - 1), ink);
  }

  @override
  bool shouldRepaint(_MiniPlanPainter old) => false;
}

class _BuilderCard extends StatelessWidget {
  const _BuilderCard({required this.state});
  final _IntroPageState state;

  @override
  Widget build(BuildContext context) {
    final st = state;
    return Stack(clipBehavior: Clip.none, children: [
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
                color: IntroPalette.taupe, shape: BoxShape.circle),
            child:
                Icon(YIcons.hire, size: 20, color: onFill(IntroPalette.taupe)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(introBricklayer,
                  maxLines: 1,
                  style: _ui(IntroDims.pillLabel, weight: FontWeight.w700)),
              Text(introYears, style: _ui(IntroDims.stageLabel)),
            ]),
          ),
        ]),
        const Spacer(),
        Row(children: [
          for (var i = 0; i < 5; i++)
            Icon(YIcons.starFill, size: 12, color: IntroPalette.orange),
          const SizedBox(width: 6),
          Text(dec('4.9'),
              style: _ui(IntroDims.pillLabel, weight: FontWeight.w700)),
        ]),
      ]),
    ]);
  }
}

class _ContractCard extends StatelessWidget {
  const _ContractCard({required this.state});
  final _IntroPageState state;

  @override
  Widget build(BuildContext context) {
    final st = state;
    final fill = st._reduced
        ? .6
        : .6 * IntroMotion.ease(st._since(5) - .6, .6, IntroMotion.easeInOut);
    final names = introStages();
    Widget bar(double v) => Container(
          height: 6,
          decoration: BoxDecoration(
              color: IntroPalette.surface,
              borderRadius:
                  const BorderRadius.all(Radius.circular(IntroDims.rBar))),
          alignment: Alignment.centerLeft,
          child: FractionallySizedBox(
            widthFactor: v.clamp(0.0, 1.0),
            child: Container(
                decoration: BoxDecoration(
                    color: IntroPalette.orange,
                    borderRadius: const BorderRadius.all(
                        Radius.circular(IntroDims.rBar)))),
          ),
        );
    Widget row(String name, Widget trailing) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(children: [
            SizedBox(
                width: 80,
                child:
                    Text(name, maxLines: 1, style: _ui(IntroDims.stageLabel))),
            Expanded(child: trailing),
          ]),
        );
    return Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      row(
          names[0],
          Align(
              alignment: Alignment.centerRight,
              child: Icon(YIcons.checkCircle,
                  size: 16, color: IntroPalette.orangeDeep))),
      row(names[1], bar(fill)),
      row(names[2], bar(0)),
    ]);
  }
}

// Chapter 7: together.

/// How far home logo piece [j] is (0 apart, 1 locked): left 0, roof 1,
/// right 2, at 0, 260 and 110 ms.
double _lockOf(_IntroPageState st, int j) {
  const at = [0.0, .26, .11];
  final a = st._assemble;
  final t = st._reduced ? 1e6 : st._now - a;
  if (t < 0) {
    if (st._assembleTap == null) return 0;
    return 1 - IntroMotion.ease(st._now - (a - .3), .25);
  }
  return IntroMotion.lock.at(t - at[j]);
}

List<Widget> _logo(_IntroPageState st, double s, double p) {
  final op = span(p, 5.4, 6);
  final t = st._reduced ? 1e6 : st._now - st._assemble;
  final h = .46 * s;
  final x = st._reduced ? 0.0 : st._tilt.x;
  final y = st._tilt.y;
  final left = 1.6 * (1 - _lockOf(st, 0));
  final roof = 1.6 * (1 - _lockOf(st, 1));
  final right = 1.6 * (1 - _lockOf(st, 2));
  final seat = t - .55;
  final squash =
      seat > 0 && seat < .25 ? 1 - .03 * math.sin(math.pi * seat / .25) : 1.0;
  final labels = 1 - span(t, .52, .76);
  final names = introPieces();
  final float = st._loops ? 3 * math.sin(2 * math.pi * st._now / 6) : 0.0;
  return [
    _at(
      Offset(.5 * s, .44 * s + float),
      Opacity(
        opacity: op,
        child: Transform(
          alignment: Alignment.center,
          transform: _tiltMatrix(x * 10, -y * 8, persp: .0015)
            ..scaleByDouble(1, squash, 1, 1),
          child: YusalMark(
              key: const Key('intro-logo'),
              height: h,
              spreads: (roof, left, right)),
        ),
      ),
    ),
    if (labels > 0 && s >= 240)
      for (final (i, (lx, ly))
          in const [(.50, .08), (.16, .80), (.84, .80)].indexed)
        _at(
          Offset(lx * s, ly * s) + st._tilt.layer(IntroDims.layerPanes),
          Opacity(
            opacity: op * labels,
            child: Text(names[i],
                style: _ui(IntroDims.pillLabel,
                    weight: FontWeight.w600, color: IntroPalette.inkSoft)),
          ),
        ),
  ];
}

// The tap hint.

Widget _hint(_IntroPageState st, double s, double p) {
  final j = p.round();
  if ((p - j).abs() > .05 || j >= chapterCount - 1 || j == 3) {
    return const SizedBox.shrink();
  }
  final t = st._real(j);
  final tiltHint = j == 0 && st._tilt.live && !st._tiltedOnce && t > 1.5;
  if (!tiltHint && (t < 2.5 || st._tapped.contains(j))) {
    return const SizedBox.shrink();
  }
  final label = tiltHint ? introTilt : introCopy(j).hint;
  final breath =
      st._loops ? .02 + .02 * math.sin(2 * math.pi * st._now / 2.4) : 0.0;
  return _at(
    Offset(.5 * s, .96 * s),
    Opacity(
      opacity: IntroMotion.ease(t - (tiltHint ? 1.5 : 2.5), .2),
      child: Transform.scale(
        scale: 1 + breath,
        child: SizedBox(
          key: const Key('intro-hint'),
          height: 30,
          child: IntroCard(
            radius: IntroDims.rHint,
            color: IntroPalette.surface,
            hairline: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Center(
                  widthFactor: 1,
                  child: Text(label, style: _ui(IntroDims.pillLabel))),
            ),
          ),
        ),
      ),
    ),
  );
}

// ── Type ────────────────────────────────────────────────────────────────

class _TypeBlock extends StatelessWidget {
  const _TypeBlock(
      {required this.state, required this.index, required this.width});
  final _IntroPageState state;
  final int index;
  final double width;

  GlyphPose _pose(int i, int n) {
    final st = state;
    final t = st._since(index);
    final now = st._now;
    final x = st._reduced ? 0.0 : st._tilt.x;
    final y = st._reduced ? 0.0 : st._tilt.y;
    switch (index) {
      case 0:
        const rot = [-6.0, 4.0, -3.0, 7.0, -5.0];
        const dy = [2.0, -4.0, 3.0, -2.0, 5.0];
        final k = IntroMotion.snap.at(t - .035 * i);
        var extra = 0.0;
        for (final a in st._adds) {
          extra += 2 * (st._reduced ? 1 : IntroMotion.snap.at(now - a));
        }
        final sign = i.isEven ? 1 : -1;
        return GlyphPose(
          rotate: rot[i % 5] + x * 5 * sign + extra * sign,
          dy: dy[i % 5] + y * 4 - 28 * (1 - k),
          opacity: st._reduced ? 1 : span(t - .035 * i, 0, .12),
        );
      case 1:
        var w = 200.0;
        for (var k = 0; k < 5; k++) {
          w += 120 * math.max(st._wallDrawn(k), span(st._page.value, 1, 1.5));
        }
        if (st._wallsDone) {
          w = 700;
        } else {
          final end = st._wallStart(4) + _IntroPageState._stroke + .6;
          w -= 100 * IntroMotion.ease(now - end, .3, IntroMotion.easeInOut);
        }
        return GlyphPose(weight: w);
      case 2:
        final k = t < 0 ? 0.0 : IntroMotion.rise.at(t - .035 * i);
        final word = introCopy(2).word;
        final lastSpace = word.lastIndexOf(' ');
        final inLast = lastSpace >= 0 &&
            i > KineticHeadline.glyphs(word.substring(0, lastSpace)).length;
        return GlyphPose(
          rotateX: 84 * (1 - k),
          weight: 300 + 400 * k.clamp(0.0, 1.0),
          opacity: .5 + .5 * k.clamp(0.0, 1.0),
          dy: inLast
              ? -6 * k * (1 - IntroMotion.snap.at(t - .035 * i - .92))
              : 0,
        );
      case 3:
        final demo = st._demo;
        final a = demo >= 0 && demo <= 1.64
            ? st._voice(demo)
            : (t < 0 ? 1.0 : 1 - IntroMotion.ease(t, 1.8));
        final wave = 550 + 250 * math.sin(2 * math.pi * (now / .9 - i / 6));
        return GlyphPose(weight: lerpD(700, wave, st._reduced ? 0 : a));
      case 4:
        // The word gains weight as the bill adds up, and takes a knock
        // each time the total changes.
        final k = t < 0 ? 0.0 : IntroMotion.settle.at(t - .3 - .04 * i);
        final hit = st._costTaps.isEmpty || st._reduced
            ? 0.0
            : IntroMotion.bump(now - st._costTaps.last - .3 - .03 * i,
                height: 5);
        return GlyphPose(
          weight: 300 + 500 * k.clamp(0.0, 1.0),
          opacity: .55 + .45 * k.clamp(0.0, 1.0),
          dy: -hit,
        );
      case 5:
        final ts = t - .42;
        final k =
            t < 0 ? 0.0 : IntroMotion.ease(ts, .42, IntroMotion.easeInOut);
        return GlyphPose(
          weight: 300 +
              500 * k -
              100 * IntroMotion.ease(ts - .42, .3, IntroMotion.easeInOut),
          spacing: 6 * (1 - k),
          opacity: .6 + .4 * k,
        );
      default:
        final third = n ~/ 3;
        final run = i < third ? 0 : (i >= n - third ? 2 : 1);
        final k = _lockOf(st, run);
        const dx = [-14.0, 0.0, 14.0];
        const rot = [-6.0, 4.0, -3.0];
        const dy = [5.0, -6.0, 4.0];
        final bars = [
          IntroPalette.sand,
          IntroPalette.orange,
          IntroPalette.taupe
        ];
        final tt = st._reduced ? 1e6 : now - st._assemble;
        return GlyphPose(
          dx: dx[run] * (1 - k),
          dy: dy[run] * (1 - k),
          rotate: rot[run] * (1 - k),
          bar: (bars[run], 1 - span(tt, .52, .82)),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = state;
    final d = st._page.value - index;
    if (d.abs() >= 1) return const SizedBox.shrink();
    final copy = introCopy(index);
    final cjk = appLang == AppLang.zh;
    Widget support = index == 3
        ? _transcript(copy.support, cjk)
        : Text(copy.support,
            textAlign: TextAlign.center,
            style: _ui(IntroDims.support,
                weight: FontWeight.w400,
                color: IntroPalette.inkSoft,
                height: 1.35));
    Widget block = Padding(
      padding: const EdgeInsets.symmetric(horizontal: IntroDims.sideMargin),
      child: LayoutBuilder(
        builder: (context, box) => FittedBox(
          fit: BoxFit.scaleDown,
          child: SizedBox(
            width: box.maxWidth,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(copy.eyebrow,
                  textAlign: TextAlign.center,
                  style: _ui(IntroDims.eyebrow,
                          weight: FontWeight.w600,
                          color: IntroPalette.orangeDeep,
                          height: 1.3)
                      .copyWith(letterSpacing: IntroDims.eyebrowTracking)),
              const SizedBox(height: 8),
              KineticHeadline(
                before: copy.before,
                word: copy.word,
                after: copy.after,
                cjk: cjk,
                pose: _pose,
              ),
              const SizedBox(height: 8),
              support,
            ]),
          ),
        ),
      ),
    );
    final ad = d.abs();
    return Transform.translate(
      offset: Offset(d * .65 * width, 0) +
          (st._reduced ? Offset.zero : st._tilt.layer(IntroDims.layerType)),
      child: Opacity(opacity: (1 - 1.6 * ad).clamp(0.0, 1.0), child: block),
    );
  }

  /// Chapter 4's line: the spoken example, word by word as it is heard.
  Widget _transcript(String text, bool cjk) {
    final st = state;
    final words = cjk ? KineticHeadline.glyphs(text) : text.split(' ');
    final n = words.length;
    final demo = st._demo;
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: cjk ? 0 : 4,
      children: [
        Container(
          margin: const EdgeInsets.only(right: 6),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
              color: IntroPalette.surface,
              borderRadius:
                  const BorderRadius.all(Radius.circular(IntroDims.rLabel))),
          child: Text(introExample, style: _ui(IntroDims.stageLabel)),
        ),
        for (var k = 0; k < n; k++)
          () {
            final peak = ((k * _IntroPageState._peaks.length) ~/ n)
                .clamp(0, _IntroPageState._peaks.length - 1);
            final e = demo - _IntroPageState._peakAt[peak];
            final shown = st._reduced
                ? span(demo, 0, IntroMotion.fade)
                : IntroMotion.ease(e, .22);
            final w = 400 +
                400 *
                    _IntroPageState._peaks[peak] *
                    (1 - IntroMotion.ease(e - .22, .4, IntroMotion.easeInOut));
            final word =
                '${k == 0 ? '“' : ''}${words[k]}${k == n - 1 ? '”' : ''}';
            return Opacity(
              opacity: shown,
              child: Transform.translate(
                offset: Offset(0, 8 * (1 - shown)),
                child: Text(word,
                    style: displayVariable(
                            size: IntroDims.support,
                            weight: st._reduced ? 400 : w,
                            color: IntroPalette.inkSoft,
                            height: 1.35)
                        .copyWith(letterSpacing: 0)),
              ),
            );
          }(),
      ],
    );
  }
}

// ── Chrome ──────────────────────────────────────────────────────────────

class _Skip extends StatelessWidget {
  const _Skip({required this.page});
  final double page;

  @override
  Widget build(BuildContext context) {
    final op = 1 - span(page, 5, 6);
    return IgnorePointer(
      ignoring: op < .1,
      child: Opacity(
        opacity: op,
        child: GestureDetector(
          key: const Key('intro-skip'),
          behavior: HitTestBehavior.opaque,
          onTap: () => Navigator.of(context).maybePop(),
          child: ConstrainedBox(
            constraints: const BoxConstraints(
                minWidth: IntroDims.hit, minHeight: IntroDims.hit),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Center(
                widthFactor: 1,
                child: Semantics(
                  button: true,
                  child: Text(introSkip,
                      style: _ui(YFont.label, weight: FontWeight.w600)),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The bottom of the page, flat like the app's own: the page dots, and
/// the one main action in the accent, a round Next that grows into the
/// "Start designing" pill on the last chapter.
class _Capsule extends StatelessWidget {
  const _Capsule({required this.state});
  final _IntroPageState state;

  @override
  Widget build(BuildContext context) {
    final st = state;
    final p = st._page.value;
    final t5 = st._since(6);
    final grow = (t5 < 0
            ? 0.0
            : st._reduced
                ? 1.0
                : IntroMotion.settle.at(t5 - .52).clamp(0.0, 1.0)) *
        span(p, 5.6, 6);
    return LayoutBuilder(builder: (context, box) {
      final bw = lerpD(IntroDims.next, box.maxWidth, grow);
      return Stack(children: [
        Positioned(
          left: 4,
          top: 0,
          bottom: 0,
          child: Opacity(
            opacity: 1 - grow,
            child: Semantics(
              label: introPageOf(st._current + 1),
              child: ExcludeSemantics(
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  for (var k = 0; k < chapterCount; k++) ...[
                    if (k > 0) const SizedBox(width: 6),
                    () {
                      final on = 1 - span((p - k).abs(), 0, 1);
                      return Container(
                        width: 6 + 16 * on,
                        height: 6,
                        decoration: BoxDecoration(
                          color: Color.lerp(
                              IntroPalette.line, IntroPalette.ink, on),
                          borderRadius: const BorderRadius.all(
                              Radius.circular(IntroDims.rBar)),
                        ),
                      );
                    }(),
                  ],
                ]),
              ),
            ),
          ),
        ),
        Positioned(
          right: 0,
          top: (box.maxHeight - IntroDims.next) / 2,
          width: bw,
          height: IntroDims.next,
          child: Semantics(
            button: true,
            label: grow > .5 ? introStart : introNext,
            child: GestureDetector(
              key: const Key('intro-next'),
              onTap: st._next,
              child: DecoratedBox(
                decoration: BoxDecoration(
                    color: IntroPalette.orange,
                    borderRadius: const BorderRadius.all(
                        Radius.circular(IntroDims.rButton))),
                child: ExcludeSemantics(
                  child: Stack(alignment: Alignment.center, children: [
                    Opacity(
                        opacity: 1 - grow,
                        child: Icon(YIcons.arrowRight,
                            size: 20, color: IntroPalette.onOrange)),
                    Opacity(
                      opacity: grow,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Text(introStart,
                              maxLines: 1,
                              style: _ui(IntroDims.button,
                                  weight: FontWeight.w700,
                                  color: IntroPalette.onOrange)),
                        ),
                      ),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ]);
    });
  }
}

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:yusal/features/shared/brand/brand.dart';
import 'package:yusal/features/shared/brand/intro_palette.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/shared/motion/motion.dart';
import 'package:yusal/service/settings/settings.dart';

/// A two-step intro, opened from Me, About: "This can get messy" over a
/// cloud of floating message fragments from the many apps a house build
/// runs through, then "everything you need in one app".
///
/// A tap anywhere scatters the fragments off screen and the red badge
/// lands on the one small card left in the middle, which stands for
/// Yusal; another tap brings them back. The arrow goes to the second step,
/// and from there closes. Under reduce motion everything fades in place.
class IntroPage extends StatefulWidget {
  const IntroPage({super.key});

  @override
  State<IntroPage> createState() => _IntroPageState();
}

// ── Layout (every number of the scene in one place) ─────────────────────

const double _headlineSize = 32;
const double _eyebrowSize = 11;
const double _bubbleText = 13;
const double _smallText = 12;
const double _badgeText = 10;
const double _bubbleRadius = 18;
const double _photoRadius = 10;
const double _cardRadius = 10;
const double _buttonRadius = 12;
const double _chipRadius = 8;
const _buttonSize = 44.0;
const _cardSize = Size(56, 36);

/// Where the arrow button sits, as a fraction of screen height.
const _buttonY = 0.86;

/// The small card that stands for the app, centre as fractions of screen.
const _cardAt = Offset(0.5, 0.55);

/// The headline block: top and height as fractions of screen height.
const _headlineTop = 0.26;
const _headlineHeight = 0.24;

/// Spring for the scatter: SwiftUI's response 0.45 s, damping 0.75.
final _spring = SpringDescription.withDampingRatio(
    mass: 1, stiffness: math.pow(2 * math.pi / 0.45, 2).toDouble(), ratio: .75);

/// What a fragment shows.
enum FragmentKind {
  grayBubble,
  photo,
  sticker,
  blueBubble,
  search,
  typing,
  checkbox,
  link,
  avatarRow,
  badge,
}

/// One floating piece of the cloud. Positions are fractions of the screen
/// (x is the piece's centre); an exploded position outside 0 to 1 is off
/// screen. A null [exploded] docks the piece on the card's top-left
/// corner instead of sending it away.
@immutable
class Fragment {
  const Fragment({
    required this.kind,
    required this.home,
    required this.exploded,
    this.text,
    this.rotation = 0,
    this.blur = 0,
    this.opacity = 1,
    this.depth = 1,
  });

  final FragmentKind kind;
  final String Function()? text;
  final Offset home;
  final Offset? exploded;

  /// Degrees, clockwise.
  final double rotation;

  /// Gaussian blur, in points: the fake depth of field.
  final double blur;
  final double opacity;

  /// 1 in front (crisp, moves most) to 0 far back (blurred, moves least).
  final double depth;
}

/// The cloud. Tweak positions here.
final fragments = <Fragment>[
  Fragment(
      kind: FragmentKind.grayBubble,
      text: () => tr3('你好，屋顶多少钱？', 'Сәлем, шатыр қанша тұрады?',
          'Привет, сколько стоит крыша?', 'Hi, how much for the roof?',
          ky: 'Салам, чатыр канча турат?', uz: 'Salom, tom qancha turadi?'),
      home: const Offset(.72, .11),
      exploded: const Offset(1.05, -.25),
      rotation: -3),
  const Fragment(
      kind: FragmentKind.photo,
      home: Offset(.70, .18),
      exploded: Offset(1.2, -.12),
      rotation: -6),
  const Fragment(
      kind: FragmentKind.sticker,
      home: Offset(.44, .17),
      // Peeks in at the right edge.
      exploded: Offset(.995, .25),
      blur: 1,
      depth: .5),
  Fragment(
      kind: FragmentKind.blueBubble,
      text: () => tr3('图纸晚点发！', 'Сызбаны кейін жіберем!',
          'Чертёж пришлю позже!', 'send the plan later!',
          ky: 'Чиймени кийин жиберем!', uz: 'Chizmani keyin yuboraman!'),
      home: const Offset(.18, .22),
      // Peeks in from the left edge.
      exploded: const Offset(-.11, .30),
      rotation: 6),
  Fragment(
      kind: FragmentKind.search,
      text: () => tr3('砖每平米价格', 'Кірпіш бағасы м²', 'цена кирпича за м²',
          'brick price per m²',
          ky: 'Кирпич баасы м²', uz: 'gʻisht narxi m²'),
      home: const Offset(.68, .31),
      exploded: const Offset(1.4, .05),
      blur: 1.5,
      opacity: .35,
      depth: .2),
  const Fragment(
      kind: FragmentKind.typing,
      home: Offset(.14, .35),
      exploded: Offset(-.35, .25),
      blur: .8,
      opacity: .6,
      depth: .4),
  Fragment(
      kind: FragmentKind.checkbox,
      text: () => tr3('给电工打电话', 'Электрикке қоңырау шалу',
          'Позвонить электрику', 'Call the electrician',
          ky: 'Электрикке чалуу', uz: 'Elektrikka qoʻngʻiroq qilish'),
      home: const Offset(.35, .54),
      exploded: const Offset(-.45, .62),
      blur: 2,
      opacity: .3,
      depth: .1),
  Fragment(
      kind: FragmentKind.link,
      text: () => 'plans/house-v3.pdf',
      home: const Offset(.72, .59),
      exploded: const Offset(1.5, .72),
      blur: .8,
      opacity: .8,
      depth: .5),
  Fragment(
      kind: FragmentKind.avatarRow,
      text: () => tr3(
          '看房能改到周六吗？',
          'Нысанды сенбіге ауыстырсақ бола ма?',
          'Перенесём осмотр на субботу?',
          'Can we push the site visit to Saturday?',
          ky: 'Объектини ишембиге жылдырсак болобу?',
          uz: 'Obyektni shanbaga koʻchirsak boʻladimi?'),
      home: const Offset(.50, .65),
      exploded: const Offset(.5, 1.3),
      rotation: 3),
  const Fragment(
      kind: FragmentKind.badge,
      home: Offset(.12, .71),
      // Lands on the card.
      exploded: null),
  Fragment(
      kind: FragmentKind.blueBubble,
      text: () => tr3(
          '报价做好了**', 'Смета дайын**', 'смета готова**', 'quote is done**',
          ky: 'Смета даяр**', uz: 'smeta tayyor**'),
      home: const Offset(.80, .77),
      exploded: const Offset(1.4, 1.15),
      rotation: -5),
];

/// Holds a spring still for [delay] seconds: the stagger between pieces.
class _Delayed extends Simulation {
  _Delayed(this.inner, this.delay);
  final Simulation inner;
  final double delay;

  @override
  double x(double time) => inner.x(math.max(0, time - delay));
  @override
  double dx(double time) => time < delay ? 0 : inner.dx(time - delay);
  @override
  bool isDone(double time) => time >= delay && inner.isDone(time - delay);
}

class _IntroPageState extends State<IntroPage> with TickerProviderStateMixin {
  int _step = 0;
  bool _exploded = false;

  /// 0 at home, 1 scattered; a spring may overshoot either end.
  late final _fly = [
    for (final _ in fragments) AnimationController.unbounded(vsync: this)
  ];
  late final _card = AnimationController.unbounded(vsync: this);

  /// Seconds since the page opened, for the idle float.
  final _clock = ValueNotifier<double>(0);
  late final Ticker _ticker;

  /// Per piece: x and y amplitude, period and phase of the float.
  late final List<List<double>> _float = [
    for (final (i, f) in fragments.indexed)
      () {
        final r = math.Random(i * 7 + 3);
        final weight = .5 + .5 * f.depth;
        return [
          (3 + 3 * r.nextDouble()) * weight,
          (3 + 3 * r.nextDouble()) * weight,
          3 + 2 * r.nextDouble(),
          3 + 2 * r.nextDouble(),
          r.nextDouble() * 2 * math.pi,
          r.nextDouble() * 2 * math.pi,
        ];
      }()
  ];

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((e) =>
        _clock.value = e.inMicroseconds / Duration.microsecondsPerSecond);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = !Motion.loops(context);
    if (still && _ticker.isActive) _ticker.stop();
    if (!still && !_ticker.isActive) _ticker.start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _clock.dispose();
    for (final c in _fly) {
      c.dispose();
    }
    _card.dispose();
    super.dispose();
  }

  void _go(AnimationController c, double to, double delay) {
    if (Motion.reduced(context)) {
      c.animateTo(to, duration: const Duration(milliseconds: 300));
      return;
    }
    final v = c.velocity;
    final sim = SpringSimulation(_spring, c.value, to, v);
    // A piece caught in flight turns at once; one at rest waits its turn.
    c.animateWith(v.abs() < .01 ? _Delayed(sim, delay) : sim);
  }

  void _setExploded(bool exploded) {
    _exploded = exploded;
    final to = exploded ? 1.0 : 0.0;
    for (final (i, c) in _fly.indexed) {
      // 0 to 60 ms, in a scattered order.
      _go(c, to, ((i * 37) % 61) / 1000);
    }
    _card.stop();
    _go(_card, to, 0);
  }

  void _toggle() {
    if (_step != 0) return;
    HapticFeedback.lightImpact();
    setState(() => _setExploded(!_exploded));
  }

  void _next() {
    HapticFeedback.lightImpact();
    if (_step == 1) {
      Navigator.of(context).maybePop();
      return;
    }
    setState(() {
      _step = 1;
      if (!_exploded) _setExploded(true);
    });
  }

  @override
  Widget build(BuildContext context) {
    watchLang(context);
    final reduced = Motion.reduced(context);
    final (eyebrow, headline) = _step == 0
        ? (
            tr3('事情太多了', 'Шаруа көп', 'Столько всего', 'So much going on',
                ky: 'Иш көп', uz: 'Ishlar koʻp'),
            tr3('这会变得\n很乱', 'Бәрі\nшатасуы мүмкін', 'Всё легко\nзапутать',
                'This can\nget messy',
                ky: 'Баары\nчаташып кетет', uz: 'Hammasi\nchalkashadi'),
          )
        : (
            tr3('答案就在眼前', 'Жауабы алдыңызда', 'Ответ перед вами',
                'The answer is in front of you',
                ky: 'Жообу алдыңызда', uz: 'Javob koʻz oldingizda'),
            tr3(
                '如果你需要的\n一切\n都在一个应用里',
                'Керектің бәрі\nбір қолданбада\nболса ше',
                'А если всё\nнужное будет\nв одном приложении',
                'What if you had\neverything you need\nin one app',
                ky: 'Керектин баары\nбир колдонмодо\nболсочу',
                uz: 'Agar kerakli\nhamma narsa\nbitta ilovada boʻlsa'),
          );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: IntroPalette.paper,
        body: LayoutBuilder(builder: (context, box) {
          final size = box.biggest;
          final cardCenter =
              Offset(_cardAt.dx * size.width, _cardAt.dy * size.height);
          final cardCorner =
              cardCenter - Offset(_cardSize.width / 2, _cardSize.height / 2);
          return GestureDetector(
            key: const Key('intro-stage'),
            behavior: HitTestBehavior.opaque,
            onTap: _toggle,
            child: Stack(children: [
              Positioned.fill(child: GlowBackground(size: size)),
              Positioned(
                left: 24,
                right: 24,
                top: size.height * _headlineTop,
                height: size.height * _headlineHeight,
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 350),
                  switchInCurve: Curves.easeOut,
                  switchOutCurve: Curves.easeIn,
                  layoutBuilder: (current, previous) => Stack(
                      alignment: Alignment.center,
                      children: [...previous, if (current != null) current]),
                  transitionBuilder: (child, a) =>
                      _rise(child, a, child.key == ValueKey(_step), reduced),
                  child: _Headline(
                      key: ValueKey(_step),
                      eyebrow: eyebrow,
                      headline: headline),
                ),
              ),
              // The card that stands for the app.
              AnimatedBuilder(
                animation: _card,
                builder: (_, child) {
                  final p = _card.value;
                  final shown = reduced ? p.clamp(0.0, 1.0) : p;
                  return Positioned(
                    left: cardCorner.dx,
                    top: cardCorner.dy,
                    width: _cardSize.width,
                    height: _cardSize.height,
                    child: IgnorePointer(
                      child: Opacity(
                        opacity: shown.clamp(0.0, 1.0),
                        child: Transform.scale(
                            scale: reduced ? 1 : .8 + .2 * p, child: child),
                      ),
                    ),
                  );
                },
                child: const _AppCard(),
              ),
              for (final (i, f) in fragments.indexed)
                _FragmentLayer(
                  key: ValueKey('intro-fragment-$i'),
                  fragment: f,
                  fly: _fly[i],
                  clock: _clock,
                  float: _float[i],
                  size: size,
                  dock: cardCorner,
                  reduced: reduced,
                ),
              Positioned(
                left: (size.width - _buttonSize) / 2,
                top: size.height * _buttonY - _buttonSize / 2,
                child: _ArrowButton(last: _step == 1, onTap: _next),
              ),
            ]),
          );
        }),
      ),
    );
  }
}

/// Places one fragment for the current scatter and float.
class _FragmentLayer extends StatelessWidget {
  const _FragmentLayer({
    super.key,
    required this.fragment,
    required this.fly,
    required this.clock,
    required this.float,
    required this.size,
    required this.dock,
    required this.reduced,
  });

  final Fragment fragment;
  final AnimationController fly;
  final ValueNotifier<double> clock;
  final List<double> float;
  final Size size;

  /// Where a docking piece's centre lands.
  final Offset dock;
  final bool reduced;

  @override
  Widget build(BuildContext context) {
    final f = fragment;
    final home = Offset(f.home.dx * size.width, f.home.dy * size.height);
    final away = f.exploded == null
        ? dock
        : Offset(f.exploded!.dx * size.width, f.exploded!.dy * size.height);
    final child = FragmentView(fragment: f);
    return AnimatedBuilder(
      animation: Listenable.merge([fly, clock]),
      child: child,
      builder: (_, child) {
        final p = fly.value;
        Offset at;
        var opacity = f.opacity;
        var scale = 1.0;
        if (reduced) {
          // Fade out where it is, fade in where it goes.
          at = p >= .5 ? away : home;
          opacity *= (2 * p - 1).abs().clamp(0.0, 1.0);
        } else {
          at = Offset.lerp(home, away, p)!;
          if (f.exploded != null) scale = 1 - .1 * p.clamp(0.0, 1.0);
          // The badge stays still on the card; everything else drifts.
          final drift = f.exploded == null ? 1 - p.clamp(0.0, 1.0) : 1.0;
          final t = clock.value;
          at += Offset(
                  float[0] * math.sin(2 * math.pi * t / float[2] + float[4]),
                  float[1] * math.sin(2 * math.pi * t / float[3] + float[5])) *
              drift;
        }
        return Positioned(
          left: at.dx,
          top: at.dy,
          child: IgnorePointer(
            child: FractionalTranslation(
              translation: const Offset(-.5, -.5),
              child: Opacity(
                opacity: opacity.clamp(0.0, 1.0),
                child: Transform.rotate(
                  angle: f.rotation * math.pi / 180,
                  child: Transform.scale(scale: scale, child: child),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Draws one fragment, with its blur.
class FragmentView extends StatelessWidget {
  const FragmentView({super.key, required this.fragment});
  final Fragment fragment;

  @override
  Widget build(BuildContext context) {
    final f = fragment;
    final text = f.text?.call() ?? '';
    Widget body = switch (f.kind) {
      FragmentKind.grayBubble => _Bubble(
          text: text, color: IntroPalette.bubbleGray, ink: IntroPalette.ink),
      FragmentKind.blueBubble => _Bubble(
          text: text, color: IntroPalette.bubbleBlue, ink: IntroPalette.white),
      FragmentKind.photo => const _HousePhoto(),
      FragmentKind.sticker => const _Sticker(),
      FragmentKind.search => _IconRow(icon: YIcons.search, text: text),
      FragmentKind.typing => const _Bubble(
          text: '•  •  •',
          color: IntroPalette.bubbleGray,
          ink: IntroPalette.muted),
      FragmentKind.checkbox => _IconRow(icon: YIcons.radioOff, text: text),
      FragmentKind.link => _LinkChip(text: text),
      FragmentKind.avatarRow => _AvatarRow(text: text),
      FragmentKind.badge => const _Badge(),
    };
    if (f.blur > 0) {
      body = ImageFiltered(
          imageFilter: ui.ImageFilter.blur(sigmaX: f.blur, sigmaY: f.blur),
          child: body);
    }
    return RepaintBoundary(child: body);
  }
}

TextStyle _body(Color color, {double size = _bubbleText}) => TextStyle(
    fontFamily: 'Inter',
    fontSize: size,
    height: 1.25,
    color: color,
    fontWeight: FontWeight.w500,
    decoration: TextDecoration.none);

class _Bubble extends StatelessWidget {
  const _Bubble({required this.text, required this.color, required this.ink});
  final String text;
  final Color color;
  final Color ink;

  @override
  Widget build(BuildContext context) => Container(
        constraints: const BoxConstraints(maxWidth: 220),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
            color: color, borderRadius: BorderRadius.circular(_bubbleRadius)),
        child: Text(text, style: _body(ink)),
      );
}

class _IconRow extends StatelessWidget {
  const _IconRow({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) =>
      Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 15, color: IntroPalette.muted),
        const SizedBox(width: 6),
        Text(text, style: _body(IntroPalette.muted)),
      ]);
}

class _LinkChip extends StatelessWidget {
  const _LinkChip({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
            color: IntroPalette.chipBlue,
            borderRadius: BorderRadius.circular(_chipRadius)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(YIcons.link, size: 14, color: IntroPalette.bubbleBlue),
          const SizedBox(width: 5),
          Text(text, style: _body(IntroPalette.bubbleBlue, size: _smallText)),
        ]),
      );
}

class _AvatarRow extends StatelessWidget {
  const _AvatarRow({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) =>
      Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 20,
          height: 20,
          alignment: Alignment.center,
          decoration: const BoxDecoration(
              color: IntroPalette.emojiYellow, shape: BoxShape.circle),
          child: const Text('🐶',
              style: TextStyle(fontSize: _badgeText, height: 1)),
        ),
        const SizedBox(width: 6),
        Container(
          constraints: const BoxConstraints(maxWidth: 260),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
              color: IntroPalette.bubbleLight,
              borderRadius: BorderRadius.circular(_bubbleRadius)),
          child: Text(text, style: _body(IntroPalette.ink, size: _smallText)),
        ),
      ]);
}

class _Badge extends StatelessWidget {
  const _Badge();

  @override
  Widget build(BuildContext context) => Container(
        key: const Key('intro-badge'),
        width: 16,
        height: 16,
        alignment: Alignment.center,
        decoration: const BoxDecoration(
            color: IntroPalette.badge, shape: BoxShape.circle),
        child: Text('0',
            style: _body(IntroPalette.white, size: _badgeText)
                .copyWith(fontWeight: FontWeight.w700, height: 1)),
      );
}

/// A pink and purple blob with two eyes.
class _Sticker extends StatelessWidget {
  const _Sticker();

  @override
  Widget build(BuildContext context) => Container(
        width: 24,
        height: 24,
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [IntroPalette.stickerPink, IntroPalette.stickerPurple]),
        ),
        child: const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [_Eye(), SizedBox(width: 4), _Eye()]),
      );
}

class _Eye extends StatelessWidget {
  const _Eye();
  @override
  Widget build(BuildContext context) => Container(
      width: 4,
      height: 5,
      decoration: const BoxDecoration(
          color: IntroPalette.white, shape: BoxShape.circle));
}

/// A placeholder photo: a white house with a green roof on warm orange.
class _HousePhoto extends StatelessWidget {
  const _HousePhoto();

  @override
  Widget build(BuildContext context) => Container(
        width: 150,
        height: 95,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(_photoRadius),
          gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [IntroPalette.photoTop, IntroPalette.photoBottom]),
          boxShadow: const [
            BoxShadow(
                color: IntroPalette.shadow,
                blurRadius: 14,
                offset: Offset(0, 6))
          ],
        ),
        child: const CustomPaint(painter: _HousePainter()),
      );
}

class _HousePainter extends CustomPainter {
  const _HousePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final base = h * .82;
    canvas
      ..drawOval(
          Rect.fromCenter(
              center: Offset(w * .5, base), width: w * .55, height: h * .08),
          Paint()..color = IntroPalette.shadow)
      ..drawRect(Rect.fromLTRB(w * .32, h * .45, w * .68, base),
          Paint()..color = IntroPalette.white)
      ..drawPath(
          Path()
            ..moveTo(w * .27, h * .47)
            ..lineTo(w * .5, h * .18)
            ..lineTo(w * .73, h * .47)
            ..close(),
          Paint()..color = IntroPalette.roof)
      ..drawRect(Rect.fromLTRB(w * .46, h * .6, w * .54, base),
          Paint()..color = IntroPalette.door);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// The small white card left in the middle: the app.
class _AppCard extends StatelessWidget {
  const _AppCard();

  @override
  Widget build(BuildContext context) => Container(
        key: const Key('intro-card'),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: IntroPalette.white,
          borderRadius: BorderRadius.circular(_cardRadius),
          boxShadow: const [
            BoxShadow(
                color: IntroPalette.shadowSoft,
                blurRadius: 16,
                offset: Offset(0, 6))
          ],
        ),
        child: const YusalMark(height: 18),
      );
}

/// The headline swap: the new text comes up from 8 pt below, sharpening,
/// while the old one rises 8 pt and blurs away. Under reduce motion it
/// only fades.
Widget _rise(Widget child, Animation<double> a, bool incoming, bool reduced) {
  if (reduced) return FadeTransition(opacity: a, child: child);
  return AnimatedBuilder(
    animation: a,
    child: child,
    builder: (_, child) {
      // a runs 0 to 1 for the new text and 1 to 0 for the old one.
      final gone = 1 - a.value;
      final dy = (incoming ? 8 : -8) * gone;
      final blur = 6 * gone;
      return Opacity(
        opacity: a.value.clamp(0.0, 1.0),
        child: Transform.translate(
          offset: Offset(0, dy),
          child: blur < .05
              ? child
              : ImageFiltered(
                  imageFilter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
                  child: child),
        ),
      );
    },
  );
}

/// Eyebrow and headline; a new one rises in, sharpening, as the old one
/// rises out and blurs.
class _Headline extends StatelessWidget {
  const _Headline({
    super.key,
    required this.eyebrow,
    required this.headline,
  });

  final String eyebrow;
  final String headline;

  @override
  Widget build(BuildContext context) {
    final text = FittedBox(
      fit: BoxFit.scaleDown,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(eyebrow,
            textAlign: TextAlign.center,
            style: const TextStyle(
                fontFamily: 'Georgia',
                fontFamilyFallback: ['New York', 'Times New Roman', 'serif'],
                fontStyle: FontStyle.italic,
                fontSize: _eyebrowSize,
                color: IntroPalette.eyebrow,
                decoration: TextDecoration.none)),
        const SizedBox(height: 10),
        Text(headline,
            key: const Key('intro-headline'),
            textAlign: TextAlign.center,
            style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: _headlineSize,
                fontWeight: FontWeight.w700,
                height: 1.1,
                letterSpacing: -.6,
                color: IntroPalette.ink,
                decoration: TextDecoration.none)),
      ]),
    );
    return text;
  }
}

class _ArrowButton extends StatelessWidget {
  const _ArrowButton({required this.last, required this.onTap});
  final bool last;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: last
            ? tr3('完成', 'Дайын', 'Готово', 'Done', ky: 'Даяр', uz: 'Tayyor')
            : tr3('下一步', 'Келесі', 'Далее', 'Next',
                ky: 'Кийинки', uz: 'Keyingi'),
        child: GestureDetector(
          key: const Key('intro-next'),
          onTap: onTap,
          child: Container(
            width: _buttonSize,
            height: _buttonSize,
            decoration: BoxDecoration(
                color: IntroPalette.ink,
                borderRadius: BorderRadius.circular(_buttonRadius)),
            child: const Icon(YIcons.arrowRight,
                size: 18, color: IntroPalette.white),
          ),
        ),
      );
}

/// The soft warm glow behind the headline: pale yellow fading to a faint
/// pink toward the bottom left, heavily blurred.
class GlowBackground extends StatelessWidget {
  const GlowBackground({super.key, required this.size});
  final Size size;

  @override
  Widget build(BuildContext context) {
    final d = size.width * 1.1;
    return IgnorePointer(
      child: Opacity(
        opacity: .6,
        child: ImageFiltered(
          imageFilter: ui.ImageFilter.blur(
              sigmaX: 40, sigmaY: 40, tileMode: TileMode.decal),
          child: Stack(children: [
            Positioned(
              left: size.width * .5 - d * .62,
              top: size.height * .40 - d * .2,
              width: d * .8,
              height: d * .8,
              child: const DecoratedBox(
                  decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(colors: [
                        IntroPalette.glowCool,
                        IntroPalette.glowCoolClear,
                      ]))),
            ),
            Positioned(
              left: size.width * .5 - d / 2,
              top: size.height * .38 - d / 2,
              width: d,
              height: d,
              child: const DecoratedBox(
                  decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(colors: [
                        IntroPalette.glowWarm,
                        IntroPalette.glowWarmClear,
                      ]))),
            ),
          ]),
        ),
      ),
    );
  }
}

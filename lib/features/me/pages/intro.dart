import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:yusal/constant/theme.dart';
import 'package:yusal/features/me/pages/intro/copy.dart';
import 'package:yusal/features/me/pages/intro/card.dart';
import 'package:yusal/features/me/pages/intro/house.dart';
import 'package:yusal/features/me/pages/intro/kinetic.dart';
import 'package:yusal/features/me/pages/intro/motion.dart';
import 'package:yusal/features/me/pages/intro/people.dart';
import 'package:yusal/features/me/pages/intro/pieces.dart';
import 'package:yusal/features/me/pages/intro/prices.dart';
import 'package:yusal/features/me/pages/intro/tilt.dart';
import 'package:yusal/features/shared/brand/brand.dart';
import 'package:yusal/features/shared/brand/intro_palette.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/shared/motion/motion.dart';
import 'package:yusal/service/funnel.dart';
import 'package:yusal/service/settings/settings.dart';

export 'package:yusal/features/me/pages/intro/tilt.dart'
    show FakeTiltSource, IntroTilt, TiltSource;

part 'intro/scenes.dart';

/// "Why Üisal" (Me, About): a house you can hold.
///
/// Seven chapters over one demo house that lives on the stage the whole
/// way: a three-second opening that plays the whole product (the plan
/// drawn, the house standing up, its price), then drawing the walls, the
/// house standing up in 3D, growing by voice, what it costs, the people
/// who build it, and the three logo pieces locking together. Swipe or
/// Next changes chapter, a tap does the chapter's one action (each also
/// plays by itself once; chapter 1's three words are its buttons), and
/// tilting the phone only looks around: parallax, light on the glass,
/// shadows and an orbit of the model. Skippable from the first frame. Under reduce
/// motion the sensors stay off and everything fades.
class IntroPage extends StatefulWidget {
  const IntroPage({super.key, this.tilt});

  /// Where tilt comes from; null: [source].
  final TiltSource? tilt;

  /// The default source: the phone's sensors. Tests swap it.
  static TiltSource Function() source = SensorsTiltSource.new;

  @override
  State<IntroPage> createState() => _IntroPageState();
}

class _IntroPageState extends State<IntroPage>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final _pages = PageController();
  final _page = ValueNotifier<double>(0);
  final _clock = ValueNotifier<double>(0);
  final _tilt = IntroTilt();
  late final _frame = Listenable.merge([_clock, _page]);
  late final Ticker _ticker;
  StreamSubscription<TiltSample>? _sensors;
  TiltSource? _source;

  /// Seconds of page time; stands still while nothing moves.
  double _now = 0;
  double _base = 0;
  double _last = 0;
  double _busyUntil = 0;
  bool _reduced = false;
  bool _loops = false;
  bool _started = false;
  int _current = 0;

  /// When each chapter came to rest the first time.
  final _settled = List<double?>.filled(chapterCount, null);
  final _tapped = <int>{};

  // Chapter 1: the opening. One value walks the house through its three
  // views, the same states chapters 2, 3 and 5 reach: 0 a blank sheet,
  // 1 the plan drawn, 2 the house in 3D, 3 the house opened up with its
  // prices. It plays by itself once; a tap, a swipe or a tilt takes over.
  bool _openAuto = true;
  double _openFrom = 2;
  double _openTo = 2;
  double _openSince = -1e9;
  double _openLast = 0;

  /// When the opening came to rest: it played out or was taken over.
  double? _openRest;
  final _seen = <int>{};
  bool _tiltedOnce = false;

  // Chapter 2: taps that started a wall, and whether all are drawn.
  final _wallTaps = List<double?>.filled(5, null);
  bool _wallsDone = false;
  double? _levelSince;
  bool _levelArmed = true;
  double _levelLit = -1;

  // Chapter 3: roof lifted (true) or seated, from a time.
  final _roof = <(double, bool)>[];

  // Chapter 4: when the voice example started.
  double? _demoTap;

  // Chapter 5: taps that changed the wall material, brick and back.
  final _costTaps = <double>[];
  int _costPart = -1;

  /// The part of the house the tilt has picked, -1 for none: a tick as
  /// the eye moves from one part to the next.
  void _costFocus(int part) {
    if (part == _costPart) return;
    _costPart = part;
    if (part >= 0 && _current == 4) Haptic.tick();
  }

  // Chapter 6: taps that brought the next card to the front.
  final _cardTaps = <double>[];

  // Chapter 7: when the pieces last came together.
  double? _assembleTap;

  // The rolling price.
  int _figure = 0;
  int _figureFrom = 0;
  double _figureAt = -10;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ticker = createTicker(_tick);
    _pages.addListener(_onPage);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = Motion.reduced(context);
    _loops = Motion.loops(context);
    if (!_started) {
      _started = true;
      _settled[0] = 0;
      _busyUntil = 8;
      _seen.add(0);
      Funnel.introPage(1);
      // Under reduce motion or a screen reader the house is simply there.
      if (_reduced || MediaQuery.accessibleNavigationOf(context)) {
        _openAuto = false;
        _openRest = 0;
      }
    }
    if (_reduced) {
      _stopSensors();
    } else {
      _startSensors();
    }
    _wake();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _tilt.recenter();
      if (!_reduced) _startSensors();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      _stopSensors();
    }
  }

  void _startSensors() {
    if (_sensors != null) return;
    _source ??= widget.tilt ?? IntroPage.source();
    _sensors = _source!.samples.listen((s) {
      _tilt.add(s);
      _wake(.6);
    }, onError: (Object _) {
      _tilt.live = false;
      _stopSensors();
    }, cancelOnError: true);
  }

  void _stopSensors() {
    _sensors?.cancel();
    _sensors = null;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stopSensors();
    _ticker.dispose();
    _pages.dispose();
    _page.dispose();
    _clock.dispose();
    _tilt.dispose();
    super.dispose();
  }

  // ── Time ───────────────────────────────────────────────────────────────

  /// Keeps frames coming for [seconds] more.
  void _wake([double seconds = 0]) {
    _busyUntil = math.max(_busyUntil, _now + seconds);
    if (!_ticker.isActive && mounted) {
      _base = _now;
      _ticker.start();
    }
  }

  void _tick(Duration elapsed) {
    final dt = math.max(0.0, _base + elapsed.inMicroseconds / 1e6 - _now);
    _last = _now;
    _now += dt;
    final goal = _reduced ? Offset.zero : _tilt.target(_now, sway: _loops);
    final moving = _tilt.step(dt, goal);
    if (_tilt.x.abs() > .25 || _tilt.y.abs() > .25) {
      _tiltedOnce = true;
      if (_tilt.live && _openAuto && _current == 0) {
        _openGo(_open < 2.5 ? 2 : 3, by: IntroOpeningEnd.tilt);
      }
    }
    _openBeats();
    _level();
    _sync();
    for (final (at, cue) in _cues()) {
      if (at > _last && at <= _now) cue();
    }
    _clock.value = _now;
    if (!_loops && !moving && _now > _busyUntil) {
      _ticker.stop();
    }
  }

  double _since(int i) {
    final s = _settled[i];
    if (s == null) return -1;
    return _reduced ? 1e6 : _now - s;
  }

  /// Time since the chapter settled in real time, even under reduce
  /// motion: for things that appear rather than move.
  double _real(int i) {
    final s = _settled[i];
    return s == null ? -1 : _now - s;
  }

  void _onPage() {
    final p = _pages.page ?? 0;
    _page.value = p;
    _wake(.1);
    if (_openAuto && p > .001 && p < 1) {
      final q = _open;
      _openGo(q < 1 ? 1 : q.roundToDouble(), by: IntroOpeningEnd.swipe);
    }
    final i = p.round();
    if ((p - i).abs() > .001) return;
    if (i != _current) {
      _current = i;
      Haptic.tick();
      if (_seen.add(i)) Funnel.introPage(i + 1);
    }
    // The opening plays once: past it, the house waits built.
    if (i >= 1 && (_openAuto || _openTo != 2)) {
      if (_openAuto) _openEnd(IntroOpeningEnd.swipe);
      _openFrom = _openTo = 2;
      _openSince = -1e9;
    }
    for (var k = 0; k < i; k++) {
      _settled[k] ??= -1e6;
    }
    if (i >= 2) _wallsDone = true;
    if (_settled[i] == null) {
      _settled[i] = _now;
      _busyUntil = math.max(_busyUntil, _now + 8);
    }
  }

  // ── Chapter state ──────────────────────────────────────────────────────

  /// The opening by itself, [t] seconds in: the walls drawn, the house
  /// standing up, opened up with its prices, closed again.
  static double _autoOpen(double t) {
    if (t < .3) return 0;
    if (t < 1.2) return span(t, .3, 1.2);
    if (t < 2.2) return 1 + IntroMotion.easeInOut.transform(span(t, 1.2, 2.2));
    if (t < 3.2) return 2 + IntroMotion.easeInOut.transform(span(t, 2.2, 3.2));
    return 3 - IntroMotion.easeInOut.transform(span(t, 3.6, 4.4));
  }

  static const _autoEnd = 4.4;

  /// Where the opening stands now, 0..3.
  double get _open {
    if (_openAuto) return _autoOpen(_now - (_settled[0] ?? 0));
    final t = _now - _openSince;
    // Reduce motion: the house fades out and back in as the other view.
    if (_reduced) return t < IntroMotion.fade / 2 ? _openFrom : _openTo;
    // Chapter 2's settle, slower the further it goes: from a blank sheet
    // to the opened house is a second, one view to the next half that.
    final d = (_openTo - _openFrom).abs();
    return lerpD(
        _openFrom, _openTo, IntroSpring(.3 + .25 * d, 0).at(t).clamp(0, 1));
  }

  /// The opening as the stage shows it: pulling the page toward chapter 2
  /// takes the house back apart, one to one with the finger, to the blank
  /// sheet chapter 2 starts from.
  double get _openShown => _open * (1 - _page.value.clamp(0.0, 1.0));

  /// Under reduce motion, the dip of a change of view: 1 at rest.
  double get _openFade {
    if (!_reduced) return 1;
    final t = _now - _openSince;
    const f = IntroMotion.fade;
    return t >= f ? 1 : (t < f / 2 ? 1 - t / (f / 2) : (t - f / 2) / (f / 2));
  }

  /// How far wall [i] is drawn when the opening stands at [q]: one after
  /// the other over the first part of the plan, as chapter 2 draws them.
  static double openDrawn(double q, int i) => IntroMotion.easeInOut
      .transform(span(span(q, 0, 1), .17 * i, .17 * (i + 1)));

  /// Takes the opening to [to] (1, 2 or 3) from wherever it is.
  void _openGo(double to, {required IntroOpeningEnd by}) {
    final q = _open;
    if (_openAuto) _openEnd(by);
    _openFrom = q;
    _openTo = to;
    _openSince = _now;
    _wake(2);
  }

  void _openEnd(IntroOpeningEnd by) {
    _openAuto = false;
    _openRest ??= _now;
    Funnel.introOpening(by);
  }

  /// A view's word was tapped.
  void _openView(int k) {
    _tapped.add(0);
    Haptic.tick();
    _openGo(k + 1.0, by: IntroOpeningEnd.tap);
    Funnel.introView(IntroView.values[k]);
    setState(() {});
  }

  /// The opening's haptic beats as it passes them going forward: a light
  /// one as each wall is drawn, a heavy one as the roof lands, and a
  /// light one as the prices open out.
  void _openBeats() {
    if (_openAuto && _now - (_settled[0] ?? 0) >= _autoEnd) {
      _openEnd(IntroOpeningEnd.played);
      _openFrom = _openTo = 2;
    }
    final q = _open;
    final last = _openLast;
    _openLast = q;
    if (_reduced || _page.value > .01 || q <= last) return;
    for (var i = 0; i < 5; i++) {
      final at = .17 * (i + 1);
      if (last < at && q >= at) Haptic.tick();
    }
    if (last < 1.9 && q >= 1.9) Haptic.thud();
    if (last < 2.5 && q >= 2.5) Haptic.tick();
  }

  static const _stroke = .38;

  /// When wall [i] starts drawing.
  double _wallStart(int i) {
    if (_wallsDone) return -1e6;
    final s = _settled[1];
    if (s == null) return 1e9;
    if (i == 0) return s + (_reduced ? 0 : .3);
    if (i == 1) return _wallStart(0) + (_reduced ? 1.6 : _stroke);
    final auto = _wallStart(i - 1) + _stroke + 1.6;
    return math.min(_wallTaps[i] ?? 1e9, auto);
  }

  double _wallDrawn(int i) {
    final t = _now - _wallStart(i);
    if (_reduced) return t >= 0 ? 1 : 0;
    return IntroMotion.ease(t, _stroke, IntroMotion.easeInOut);
  }

  int get _wallsUp {
    var n = 0;
    for (var i = 0; i < 5; i++) {
      if (_now >= _wallStart(i) + _stroke) n++;
    }
    return n;
  }

  double get _demoStart {
    if (_demoTap case final t?) return t;
    final s = _settled[3];
    if (s == null) return 1e9;
    return s < -1e5 ? -1e6 : s + 2.2;
  }

  double get _demo => _now - _demoStart;
  bool get _extended => _demo >= 1.6;

  /// The voice level of the example: one bump per word.
  static const _peaks = [.7, .4, .9, .6, .5, .8];
  static const _peakAt = [.12, .33, .56, .82, 1.01, 1.22];
  double _voice(double t) {
    if (t < 0 || t > 1.64) return 0;
    var l = 0.0;
    for (var k = 0; k < _peaks.length; k++) {
      final d = (t - _peakAt[k]).abs();
      if (d < .09) {
        l = math.max(l, _peaks[k] * (.5 + .5 * math.cos(d / .09 * math.pi)));
      }
    }
    if (t > 1.4) l *= 1 - span(t, 1.4, 1.64);
    return l;
  }

  List<(double, bool)> get _roofEvents {
    final s = _settled[2];
    if (s == null) return const [];
    return <(double, bool)>[
      if (s > -1e5 && (_roof.isEmpty || _roof.first.$1 > s + 2.5)) ...[
        (s + 2.5, true),
        (s + 3.9, false),
      ],
      ..._roof,
    ]..sort((a, b) => a.$1.compareTo(b.$1));
  }

  /// Roof lift in metres: auto once, then toggled by taps.
  double get _lift {
    var from = 0.0;
    var target = 0.0;
    var at = -1e9;
    for (final (t, up) in _roofEvents) {
      if (t > _now) break;
      from = from + (target - from) * IntroMotion.settle.at(t - at);
      at = t;
      target = up ? 2.2 : 0;
    }
    if (_reduced) return target;
    return from + (target - from) * IntroMotion.settle.at(_now - at);
  }

  bool get _roofUp {
    var up = false;
    for (final (t, u) in _roofEvents) {
      if (t <= _now) up = u;
    }
    return up;
  }

  double get _assemble =>
      _assembleTap ?? (_settled[6] == null ? 1e9 : _settled[6]!);

  int get _priceNow {
    var n = _wallsDone ? 5 : _wallsUp;
    if (_page.value < 1) {
      final q = _openShown;
      var m = 0;
      for (var i = 0; i < 5; i++) {
        if (openDrawn(q, i) >= 1) m++;
      }
      n = math.max(n, m);
    }
    return DemoHouse.price(n, extended: _extended);
  }

  void _sync() {
    final v = _priceNow;
    if (v != _figure) {
      // Pulled toward chapter 2, the figure follows the finger as the
      // house comes apart, and is 0 when chapter 2 starts.
      final p = _page.value;
      _figureFrom = p > 0 && p < 1 ? v : _figure;
      _figure = v;
      _figureAt = _now;
    }
  }

  void _level() {
    final l = _tilt.levelDeg;
    if (_current != 1 || l == null) {
      _levelSince = null;
      return;
    }
    if (l.abs() < IntroDims.levelSnapDeg) {
      _levelSince ??= _now;
      if (_levelArmed && _now - _levelSince! > .4) {
        _levelArmed = false;
        _levelLit = _now;
        Haptic.tick();
      }
    } else {
      _levelSince = null;
      if (l.abs() > IntroDims.levelRearmDeg) _levelArmed = true;
    }
  }

  /// The haptic beats of the chapter in view.
  List<(double, VoidCallback)> _cues() {
    switch (_current) {
      case 1:
        return [
          for (var i = 0; i < 5; i++)
            (_wallStart(i) + _stroke, i == 3 ? Haptic.tap : Haptic.tick),
        ];
      case 2:
        final s = _settled[2];
        if (s == null || s < -1e5) return const [];
        return [
          (s + .62, Haptic.thud),
          for (final (t, up) in _roofEvents)
            (up ? t : t + .4, up ? Haptic.tap : Haptic.thud),
        ];
      case 3:
        final d = _demoStart;
        return [
          (d, Haptic.tap),
          (d + 1.6, Haptic.thud),
          (d + 1.9, Haptic.tick)
        ];
      case 4:
        return [for (final c in _costTaps) (c + .3, Haptic.thud)];
      case 5:
        final s = _settled[5];
        if (s == null || s < -1e5) return const [];
        return [(s + .42, Haptic.thud)];
      case 6:
        final a = _assemble;
        return [(a, Haptic.tap), (a + .11, Haptic.tap), (a + .26, Haptic.thud)];
    }
    return const [];
  }

  // ── Input ──────────────────────────────────────────────────────────────

  void _act() {
    final i = _current;
    _tapped.add(i);
    _wake(3);
    switch (i) {
      case 0:
        // The next view: the plan, the house, its cost, round again.
        final n = _open.round().clamp(1, 3);
        _openGo(n % 3 + 1.0, by: IntroOpeningEnd.tap);
        Haptic.tick();
      case 1:
        for (var k = 2; k < 5; k++) {
          if (_wallStart(k) > _now) {
            final prev = _wallStart(k - 1);
            if (prev <= _now) {
              _wallTaps[k] = math.max(_now, prev + _stroke);
              _busyUntil = math.max(_busyUntil, _wallTaps[k]! + 3);
            }
            break;
          }
        }
      case 2:
        _roof.add((_now, !_roofUp));
      case 3:
        if (_demo < 0 || _demo > 2.6) _demoTap = _now;
        _wake(4);
      case 4:
        _costTaps.add(_now);
        Haptic.tap();
      case 5:
        _cardTaps.add(_now);
        Haptic.tick();
      case 6:
        _assembleTap = _now;
        _wake(2);
    }
    setState(() {});
  }

  void _next() {
    if (_current >= chapterCount - 1) {
      Haptic.success();
      // "Start designing" starts one: the page that opened this is told.
      Navigator.of(context).maybePop(true);
      return;
    }
    final to = _current + 1;
    if (_reduced) {
      _pages.jumpToPage(to);
    } else {
      _pages.animateToPage(to,
          duration: const Duration(milliseconds: 550),
          curve: IntroMotion.easeInOut);
    }
  }

  // ── Build ──────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    watchLang(context);
    IntroPalette.use(YTokens.of(context));
    final pad = MediaQuery.paddingOf(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: IntroPalette.dark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: IntroPalette.paper,
        body: LayoutBuilder(builder: (context, box) {
          final w = box.maxWidth;
          final h = box.maxHeight;
          final typeTop = pad.top + IntroDims.topChrome;
          final typeH = (h - pad.vertical) * IntroDims.typeFraction;
          final stageTop = typeTop + typeH;
          final stageH = h - pad.bottom - IntroDims.bottomChrome - stageTop;
          final side =
              math.max(120.0, math.min(w - 2 * IntroDims.stageMargin, stageH));
          final stage = Rect.fromLTWH(
              (w - side) / 2, stageTop + (stageH - side) / 2, side, side);
          return MouseRegion(
            onHover: (e) {
              if (_tilt.live) return;
              _tilt.pointer = Offset(
                  ((e.localPosition.dx - w / 2) / (w / 2)).clamp(-1, 1),
                  ((e.localPosition.dy - h / 2) / (h / 2)).clamp(-1, 1));
              _wake(.6);
            },
            onExit: (_) => _tilt.pointer = null,
            child: Stack(children: [
              Positioned.fromRect(
                rect: stage,
                child: ExcludeSemantics(
                  child: ListenableBuilder(
                      listenable: _frame,
                      builder: (context, _) =>
                          _Stage(state: this, side: side, width: w)),
                ),
              ),
              Positioned.fill(
                child: Semantics(
                  button: true,
                  label: introCopy(_current).action,
                  onTap: _act,
                  child: GestureDetector(
                    key: const Key('intro-stage'),
                    behavior: HitTestBehavior.translucent,
                    onTap: _act,
                    child: PageView.builder(
                      key: const Key('intro-chapters'),
                      controller: _pages,
                      itemCount: chapterCount,
                      itemBuilder: (context, i) => Stack(children: [
                        Positioned(
                          left: 0,
                          right: 0,
                          top: typeTop,
                          height: typeH,
                          child: ListenableBuilder(
                            listenable: _frame,
                            builder: (context, _) =>
                                _TypeBlock(state: this, index: i, width: w),
                          ),
                        ),
                      ]),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: pad.top,
                right: 8,
                height: IntroDims.topChrome,
                child: ListenableBuilder(
                    listenable: _page,
                    builder: (context, _) => _Skip(page: _page.value)),
              ),
              Positioned(
                left: IntroDims.stageMargin,
                right: IntroDims.stageMargin,
                bottom: pad.bottom + 16,
                height: IntroDims.capsule,
                child: ListenableBuilder(
                    listenable: _frame,
                    builder: (context, _) => _Capsule(state: this)),
              ),
            ]),
          );
        }),
      ),
    );
  }
}

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/constant/theme.dart';
import 'package:yusal/features/shared/brand/brand.dart';
import 'package:yusal/features/shared/motion/motion.dart';
import 'package:yusal/service/settings/settings.dart';

/// The first-run story: three short chapters over one drawing that the
/// reader's own scrolling plays. Walls are drawn, rooms fill and are
/// measured, and the plan stands up into a house. It is skippable from
/// the first frame, shown once, and can be opened again from Me (Apple,
/// Onboarding, Best practices: "fast, fun, and optional"; "make sure it's
/// easy for people to find if they want to view it later").
class OnboardingPage extends StatefulWidget {
  const OnboardingPage({super.key});

  /// Off in tests, which start from empty preferences every time.
  static bool enabled = true;
  static const _seen = 'onboarding-seen';

  /// Shows the story over [context]'s page the first time the app runs on
  /// this device: nothing has been kept in preferences yet.
  static Future<void> showOnFirstRun(BuildContext context) async {
    if (!enabled) return;
    final prefs = await SharedPreferences.getInstance();
    final fresh = prefs.getKeys().every((k) => k == _seen);
    if (prefs.getBool(_seen) == true || !fresh) {
      // Someone who already uses the app is not taken back to the start.
      if (!fresh) await prefs.setBool(_seen, true);
      return;
    }
    await prefs.setBool(_seen, true);
    if (context.mounted) await show(context);
  }

  static Future<void> show(BuildContext context) =>
      Navigator.of(context, rootNavigator: true).push(PageRouteBuilder<void>(
          fullscreenDialog: true,
          transitionDuration: Motion.base,
          pageBuilder: (_, __, ___) => const OnboardingPage(),
          transitionsBuilder: (_, a, __, child) =>
              FadeTransition(opacity: a, child: child)));

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage>
    with SingleTickerProviderStateMixin {
  final _pages = PageController();

  /// The walls draw themselves once as the page opens; everything after
  /// that is played by scrolling.
  late final _pen = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1600));
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (Motion.reduced(context)) {
      _pen.value = 1;
    } else {
      _pen.forward();
    }
  }

  double get _at => _pages.hasClients && _pages.position.hasContentDimensions
      ? (_pages.page ?? 0)
      : 0;

  @override
  void dispose() {
    _pen.dispose();
    _pages.dispose();
    super.dispose();
  }

  void _next() {
    if (_at >= 1.5) {
      Navigator.of(context).pop();
      return;
    }
    Haptic.tick();
    final to = _at.round() + 1;
    if (Motion.reduced(context)) {
      _pages.jumpToPage(to);
    } else {
      // Slow enough to watch the drawing play.
      _pages.animateToPage(to,
          duration: const Duration(milliseconds: 900),
          curve: Curves.easeInOutCubic);
    }
  }

  @override
  Widget build(BuildContext context) {
    watchLang(context);
    final t = YTokens.of(context);
    final chapters = [
      (
        tr3('画出你的家', 'Үйіңізді сызыңыз', 'Нарисуйте свой дом',
            'Draw your home',
            ky: 'Үйүңүздү чийиңиз', uz: 'Uyingizni chizing'),
        tr3(
            '用手指画墙，房间自己成形。',
            'Қабырғаны саусақпен сызыңыз, бөлмелер өзі пайда болады.',
            'Проводите стены пальцем, и комнаты складываются сами.',
            'Draw walls with a finger and the rooms take shape.',
            ky: 'Дубалдарды манжаңыз менен чийиңиз, бөлмөлөр өзү пайда болот.',
            uz: 'Devorlarni barmoq bilan chizing, xonalar oʻzi paydo boʻladi.')
      ),
      (
        tr3('看清面积和造价', 'Аудан мен құнын көріңіз', 'Площадь и смета сразу',
            'See the size and the cost',
            ky: 'Аянтын жана баасын көрүңүз', uz: 'Maydon va narxni koʻring'),
        tr3(
            '每个房间多大、整栋要花多少，随画随算。',
            'Әр бөлменің ауданы мен үйдің құны сызған сайын есептеледі.',
            'Площадь каждой комнаты и стоимость дома считаются, пока вы рисуете.',
            "Every room's area and the cost of the house are worked out as you draw.",
            ky: 'Ар бир бөлмөнүн аянты жана үйдүн баасы чийген сайын эсептелет.',
            uz: 'Har bir xona maydoni va uy narxi chizganingiz sayin hisoblanadi.')
      ),
      (
        tr3('立起来，给大家看', 'Көтеріп, жұртқа көрсетіңіз',
            'Поднимите в 3D и покажите', 'Stand it up and share it',
            ky: '3D кылып, элге көрсөтүңүз', uz: '3D qilib, hammaga koʻrsating'),
        tr3(
            '看 3D，发到社区听听意见，再找师傅来建。',
            '3D-де қараңыз, пікір сұраңыз, шебер табыңыз.',
            'Посмотрите в 3D, спросите мнение сообщества и найдите строителей.',
            'Walk it in 3D, ask the community what they think, and find builders.',
            ky: '3D көрүңүз, пикир сураңыз жана куруучуларды табыңыз.',
            uz: '3D da koʻring, fikr soʻrang va quruvchilarni toping.')
      ),
    ];
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.8);
    return Scaffold(
        backgroundColor: t.bg,
        body: SafeArea(
            child: Center(
                child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                        child: Column(children: [
                          Row(children: [
                            const YusalLogo(height: 24),
                            const SizedBox(width: 12),
                            Expanded(
                                child: Align(
                                    alignment: AlignmentDirectional.centerEnd,
                                    child: TextButton(
                                        key: const Key('onboarding-skip'),
                                        onPressed: () =>
                                            Navigator.of(context).pop(),
                                        child: FittedBox(
                                            fit: BoxFit.scaleDown,
                                            child: Text(tr3('跳过', 'Өткізу',
                                                'Пропустить', 'Skip',
                                                ky: 'Өткөрүү',
                                                uz: 'Oʻtkazib yuborish')))))),
                          ]),
                          // The drawing: played by where the chapters
                          // below have been scrolled to.
                          Expanded(
                              child: ExcludeSemantics(
                                  child: RepaintBoundary(
                                      child: CustomPaint(
                                          painter: _StoryPainter(
                                              _pages, _pen, () => _at, t),
                                          child: const SizedBox.expand())))),
                          SizedBox(
                              // Taller for larger text, but the drawing
                              // keeps at least a third of the screen.
                              height: math.min(160 * scale,
                                  MediaQuery.sizeOf(context).height * 0.4),
                              child: PageView.builder(
                                  key: const Key('onboarding-chapters'),
                                  controller: _pages,
                                  scrollDirection: Axis.vertical,
                                  itemCount: chapters.length,
                                  itemBuilder: (context, i) => AnimatedBuilder(
                                      animation: _pages,
                                      builder: (context, _) {
                                        // The headline gains weight as its
                                        // chapter comes to rest.
                                        final near = (1 - (_at - i).abs())
                                            .clamp(0.0, 1.0);
                                        // Shrinks as a whole in the rare
                                        // case it cannot fit (a small
                                        // phone at the largest text).
                                        return LayoutBuilder(
                                            builder: (context, c) => FittedBox(
                                            fit: BoxFit.scaleDown,
                                            alignment:
                                                AlignmentDirectional.centerStart,
                                            child: SizedBox(
                                            width: c.maxWidth,
                                            child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(chapters[i].$1,
                                                  style: displayVariable(
                                                      size: 28,
                                                      weight: 300 + 400 * near,
                                                      color: t.ink)),
                                              const SizedBox(height: 8),
                                              Text(chapters[i].$2,
                                                  style: TextStyle(
                                                      color: t.muted,
                                                      fontSize: YFont.body,
                                                      height: 1.4)),
                                            ]))));
                                      }))),
                          const SizedBox(height: 12),
                          AnimatedBuilder(
                              animation: _pages,
                              builder: (context, _) => Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Row(children: [
                                          for (var i = 0;
                                              i < chapters.length;
                                              i++)
                                            Container(
                                                width: 6 +
                                                    14 *
                                                        (1 - (_at - i).abs())
                                                            .clamp(0.0, 1.0),
                                                height: 6,
                                                margin:
                                                    const EdgeInsetsDirectional
                                                        .only(end: 6),
                                                decoration: BoxDecoration(
                                                    color: Color.lerp(
                                                        t.faint,
                                                        t.accent,
                                                        (1 - (_at - i).abs())
                                                            .clamp(0.0, 1.0)),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            YRadius.pill))),
                                        ]),
                                        const SizedBox(height: 14),
                                        // The one main action, full width
                                        // and low, under the thumb.
                                        FilledButton(
                                            key: const Key('onboarding-next'),
                                            onPressed: _next,
                                            child: FittedBox(
                                                fit: BoxFit.scaleDown,
                                                child: Text(_at >= 1.5
                                                ? tr3(
                                                    '开始设计',
                                                    'Жобалауды бастау',
                                                    'Начать проект',
                                                    'Start designing',
                                                    ky: 'Долбоорду баштоо',
                                                    uz: 'Loyihalashni boshlash')
                                                : tr3('继续', 'Жалғастыру',
                                                    'Далее', 'Next',
                                                    ky: 'Улантуу',
                                                    uz: 'Davom etish')))),
                                      ])),
                        ]))))));
  }
}

/// One small house, told in three movements: its walls are drawn by
/// [pen] as the page opens, then [at] (0 to 2, the chapter scrolled to)
/// fills and measures its rooms and stands it up.
class _StoryPainter extends CustomPainter {
  _StoryPainter(Listenable scroll, this.pen, this.at, this.t)
      : super(repaint: Listenable.merge([scroll, pen]));
  final Animation<double> pen;
  final double Function() at;
  final YTokens t;

  // The plan, in metres: outer walls, then the two inside.
  static const _walls = [
    (Offset.zero, Offset(10, 0)),
    (Offset(10, 0), Offset(10, 8)),
    (Offset(10, 8), Offset(0, 8)),
    (Offset(0, 8), Offset.zero),
    (Offset(6, 0), Offset(6, 8)),
    (Offset(0, 4.6), Offset(6, 4.6)),
  ];
  static const _rooms = [
    Rect.fromLTRB(0, 0, 6, 4.6),
    Rect.fromLTRB(0, 4.6, 6, 8),
    Rect.fromLTRB(6, 0, 10, 8),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final v = at();
    final drawn = Curves.easeInOut.transform(pen.value);
    final filled = v.clamp(0.0, 1.0);
    final risen = Curves.easeInOut.transform((v - 1).clamp(0.0, 1.0));
    final unit = math.min(size.width / 13, size.height / 11);
    // Standing up: the plan is seen from in front and above, a little
    // from one side, and the walls gain height.
    final squash = 1 - 0.45 * risen;
    final lean = 0.22 * risen;
    final lift = 1.5 * unit * risen;
    final origin = Offset((size.width - (10 + 8 * lean) * unit) / 2,
        (size.height - 8 * unit * squash) / 2 + lift * 0.5);
    Offset at2(Offset m, [double up = 0]) =>
        origin +
        Offset((m.dx + (8 - m.dy) * lean) * unit, m.dy * unit * squash - up);

    // Rooms: a tint each, arriving one after another, with their size.
    final tints = [
      t.accentSoft,
      YTokens.sand.withValues(alpha: 0.55),
      t.surface
    ];
    for (final (i, room) in _rooms.indexed) {
      final shown = ((filled * 3 - i * 0.7) / 1.2).clamp(0.0, 1.0);
      if (shown <= 0) continue;
      canvas.drawPath(
          Path()
            ..addPolygon([
              at2(room.topLeft),
              at2(room.topRight),
              at2(room.bottomRight),
              at2(room.bottomLeft)
            ], true),
          Paint()..color = tints[i].withValues(alpha: tints[i].a * shown));
      final area = (room.width * room.height * shown).round();
      final label = TextPainter(
          text: TextSpan(
              text: '$area m²',
              style: TextStyle(
                  color: t.muted.withValues(alpha: shown * (1 - risen)),
                  fontSize: YFont.caption,
                  fontFeatures: YText.tabular)),
          textDirection: TextDirection.ltr)
        ..layout();
      label.paint(canvas,
          at2(room.center) - Offset(label.width / 2, label.height / 2));
      label.dispose();
    }

    final ink = Paint()
      ..color = t.ink
      ..strokeWidth = math.max(2.5, unit * 0.2)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    if (lift > 0.5) {
      // Walls with height, the far ones first so the near ones cover them.
      final order = [..._walls]..sort((a, b) =>
          math.max(a.$1.dy, a.$2.dy).compareTo(math.max(b.$1.dy, b.$2.dy)));
      for (final (a, b) in order) {
        final face = Path()
          ..addPolygon([at2(a), at2(b), at2(b, lift), at2(a, lift)], true);
        canvas
          ..drawPath(
              face,
              Paint()
                ..color = (a.dx == b.dx ? t.surface : t.card)
                    .withValues(alpha: 0.9))
          ..drawPath(face, ink);
      }
      return;
    }
    // Flat: one pen stroke along all of the walls.
    final total = _walls.fold<double>(0, (s, w) => s + (w.$2 - w.$1).distance);
    var left = total * drawn;
    Offset? tip;
    for (final (a, b) in _walls) {
      final length = (b - a).distance;
      if (left <= 0) break;
      final end = Offset.lerp(a, b, (left / length).clamp(0.0, 1.0))!;
      canvas.drawLine(at2(a), at2(end), ink);
      if (left < length) tip = at2(end);
      left -= length;
    }
    // The pen, while it is still drawing.
    if (tip != null) {
      canvas
        ..drawCircle(
            tip, unit * 0.5, Paint()..color = t.accent.withValues(alpha: 0.2))
        ..drawCircle(tip, unit * 0.2, Paint()..color = t.accent);
    }
  }

  @override
  bool shouldRepaint(_StoryPainter old) => old.t != t;
}

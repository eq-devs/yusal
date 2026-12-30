import 'package:yusal/features/editor/engine/core/number_input.dart';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:yusal/service/settings/settings.dart';

typedef FootprintDimensions = ({int width, int depth});

/// A pre-project sketch: cancelled drawings never enter project storage.
class FootprintSketch extends StatefulWidget {
  const FootprintSketch({super.key});
  @override
  State<FootprintSketch> createState() => _FootprintSketchState();
}

class _FootprintSketchState extends State<FootprintSketch> {
  Offset? start;
  Offset? end;
  final pointers = <int>{};
  bool cancelled = false;
  bool numericPreview = false;
  final width = TextEditingController();
  final depth = TextEditingController();
  FootprintDimensions? dimensions;
  double factor(Size size) => math.max(
      0.001,
      math.min(size.width - 48, size.height - 48) /
          (numericPreview && dimensions != null
              ? math.max(20000, math.max(dimensions!.width, dimensions!.depth))
              : 20000));
  void update(Offset point, Size size) {
    final clamped = Offset(point.dx.clamp(24, math.max(24, size.width - 24)),
        point.dy.clamp(24, math.max(24, size.height - 24)));
    start ??= clamped;
    end = clamped;
    final scale = factor(size);
    final w = ((start!.dx - end!.dx).abs() / scale / 100).round() * 100;
    final d = ((start!.dy - end!.dy).abs() / scale / 100).round() * 100;
    dimensions = w >= 3000 && d >= 3000 && w <= 100000 && d <= 100000
        ? (width: w, depth: d)
        : null;
    width.text = (w / 1000).toStringAsFixed(2);
    depth.text = (d / 1000).toStringAsFixed(2);
  }

  void editDimensions() {
    numericPreview = true;
    final w = parseNumber(width.text);
    final d = parseNumber(depth.text);
    setState(() => dimensions = w != null &&
            d != null &&
            w.isFinite &&
            d.isFinite &&
            w >= 3 &&
            d >= 3 &&
            w <= 100 &&
            d <= 100
        ? (width: (w * 1000).round(), depth: (d * 1000).round())
        : null);
  }

  @override
  void dispose() {
    width.dispose();
    depth.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(
          title: Text(tr3('拖出房屋外形', 'Үй пішінін сызу', 'Нарисовать контур дома',
              'Draw the house outline',
              ky: 'Үйдүн контурун чийүү', uz: 'Uy konturini chizish'))),
      body: SafeArea(
          child: LayoutBuilder(
              builder: (context, viewport) => SingleChildScrollView(
                  child: SizedBox(
                      height: math.max(460, viewport.maxHeight),
                      child: Column(children: [
                        Padding(
                            padding: const EdgeInsets.all(16),
                            child: Text(tr3(
                                '从一个角拖到另一个角。1 格为 1 米。',
                                'Бір бұрыштан екіншісіне тартыңыз. 1 тор — 1 м.',
                                'Протяните от одного угла к другому. 1 клетка — 1 м.',
                                'Drag from one corner to the other. 1 cell = 1 m.',
                                ky: 'Бир бурчтан экинчисине чейин сүйрөңүз. 1 уяча = 1 м.',
                                uz: 'Bir burchakdan ikkinchisigacha suring. 1 katak = 1 m.'))),
                        Expanded(child:
                            LayoutBuilder(builder: (context, constraints) {
                          final size =
                              Size(constraints.maxWidth, constraints.maxHeight);
                          return Listener(
                              onPointerDown: (event) {
                                pointers.add(event.pointer);
                                if (pointers.length == 1) {
                                  setState(() {
                                    cancelled = false;
                                    numericPreview = false;
                                    start = null;
                                    update(event.localPosition, size);
                                  });
                                }
                                if (pointers.length > 1) {
                                  setState(() {
                                    cancelled = true;
                                    start = null;
                                    end = null;
                                    dimensions = null;
                                  });
                                }
                              },
                              onPointerUp: (event) =>
                                  pointers.remove(event.pointer),
                              onPointerCancel: (event) {
                                pointers.remove(event.pointer);
                                setState(() {
                                  cancelled = true;
                                  start = null;
                                  end = null;
                                  dimensions = null;
                                });
                              },
                              child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onPanStart: (details) {
                                    if (pointers.length > 1) return;
                                    if (start == null && !cancelled) {
                                      setState(() =>
                                          update(details.localPosition, size));
                                    }
                                  },
                                  onPanUpdate: (details) {
                                    if (!cancelled && pointers.length <= 1) {
                                      setState(() =>
                                          update(details.localPosition, size));
                                    }
                                  },
                                  child: CustomPaint(
                                      key: const ValueKey(
                                          'footprint-sketch-canvas'),
                                      size: size,
                                      painter: _SketchPainter(
                                          numericPreview && dimensions != null
                                              ? const Offset(24, 24)
                                              : start,
                                          numericPreview && dimensions != null
                                              ? Offset(
                                                  24 +
                                                      dimensions!.width *
                                                          factor(size),
                                                  24 +
                                                      dimensions!.depth *
                                                          factor(size))
                                              : end,
                                          factor(size),
                                          dimensions != null))));
                        })),
                        Padding(
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                            child: Column(children: [
                              Row(children: [
                                Expanded(
                                    child: TextField(
                                        textInputAction: TextInputAction.next,
                                        controller: width,
                                        onChanged: (_) => editDimensions(),
                                        keyboardType: const TextInputType
                                            .numberWithOptions(decimal: true),
                                        decoration: InputDecoration(
                                            labelText: tr3('宽（米）', 'Ені (м)',
                                                'Ширина (м)', 'Width (m)',
                                                ky: 'Туурасы (м)',
                                                uz: 'Eni (m)')))),
                                const SizedBox(width: 16),
                                Expanded(
                                    child: TextField(
                                        controller: depth,
                                        onChanged: (_) => editDimensions(),
                                        keyboardType: const TextInputType
                                            .numberWithOptions(decimal: true),
                                        decoration: InputDecoration(
                                            labelText: tr3(
                                                '长（米）',
                                                'Ұзындығы (м)',
                                                'Длина (м)',
                                                'Length (m)',
                                                ky: 'Узундугу (м)',
                                                uz: 'Uzunligi (m)'))))
                              ]),
                              const SizedBox(height: 12),
                              Text(dimensions == null
                                  ? tr3(
                                      '长宽至少 3 米，可重新拖动或输入尺寸',
                                      'Өлшем кемінде 3 м: қайта тартыңыз не енгізіңіз',
                                      'Длина и ширина — не менее 3 м: протяните заново или введите размеры',
                                      'Length and width must be at least 3 m: drag again or enter the dimensions',
                                      ky:
                                          'Узундугу жана туурасы кеминде 3 м болушу керек: кайра сүйрөңүз же өлчөмдөрдү киргизиңиз',
                                      uz:
                                          'Uzunlik va eni kamida 3 m boʻlishi kerak: qayta suring yoki oʻlchamlarni kiriting')
                                  : tr3('外形已确定', 'Пішін дайын', 'Контур готов',
                                      'Outline ready',
                                      ky: 'Контур даяр', uz: 'Kontur tayyor')),
                              const SizedBox(height: 12),
                              SizedBox(
                                  width: double.infinity,
                                  child: FilledButton(
                                      onPressed: dimensions == null
                                          ? null
                                          : () => Navigator.pop(
                                              context, dimensions),
                                      child: Text(tr3(
                                          '使用这个外形',
                                          'Осы пішінді қолдану',
                                          'Использовать этот контур',
                                          'Use this outline',
                                          ky: 'Бул контурду колдонуу',
                                          uz: 'Bu konturdan foydalanish')))),
                            ])),
                      ]))))));
}

class _SketchPainter extends CustomPainter {
  _SketchPainter(this.start, this.end, this.scale, this.valid);
  final Offset? start;
  final Offset? end;
  final double scale;
  final bool valid;
  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()
      ..color = const Color(0xffdce2dd)
      ..strokeWidth = 0.6;
    final gap = math.max(1.0, 1000 * scale);
    for (double x = 24; x < size.width - 24; x += gap) {
      canvas.drawLine(Offset(x, 24), Offset(x, size.height - 24), grid);
    }
    for (double y = 24; y < size.height - 24; y += gap) {
      canvas.drawLine(Offset(24, y), Offset(size.width - 24, y), grid);
    }
    if (start == null || end == null) return;
    final rect = Rect.fromPoints(start!, end!);
    final color = valid ? const Color(0xff356a55) : const Color(0xffa14539);
    canvas
      ..drawRect(rect, Paint()..color = color.withValues(alpha: 0.12))
      ..drawRect(
          rect,
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3);
    for (final point in [
      rect.topLeft,
      rect.topRight,
      rect.bottomLeft,
      rect.bottomRight
    ]) {
      canvas.drawCircle(point, 5, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(covariant _SketchPainter old) =>
      old.start != start ||
      old.end != end ||
      old.scale != scale ||
      old.valid != valid;
}

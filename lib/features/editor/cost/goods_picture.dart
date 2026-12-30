import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/cost/stage_kit.dart';
import 'package:yusal/features/editor/engine/core/analysis/market_list.dart';
import 'package:yusal/features/editor/widgets/editor_kit.dart';

/// What a product looks like in the yard, drawn small beside its name for
/// whoever knows the thing better than the word. Says nothing the name
/// does not, so a screen reader passes over it.
class GoodsPicture extends StatelessWidget {
  const GoodsPicture(this.product,
      {super.key, this.detail = '', this.size = 40});
  final String product;
  final String detail;
  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
      child: SizedBox.square(
          dimension: size,
          child: switch (goodsPhoto(product, detail)) {
            final photo? => Image.asset('assets/goods/$photo.webp'),
            _ => Padding(
                padding: EdgeInsets.all(size * 0.1),
                child: DecoratedBox(
                    decoration: BoxDecoration(
                        color: softFill(Tokens.of(context)),
                        borderRadius: BorderRadius.circular(size / 5)),
                    child: CustomPaint(painter: _Goods(lookOf(product))))),
          }));
}

class _Goods extends CustomPainter {
  const _Goods(this.look);
  final GoodsLook look;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 40);
    void fill(int color, Path p) =>
        canvas.drawPath(p, Paint()..color = Color(color));
    void shape(int color, List<double> xy) => fill(
        color,
        Path()
          ..addPolygon(
              [for (var i = 0; i < xy.length; i += 2) Offset(xy[i], xy[i + 1])],
              true));
    void box(int color, double x, double y, double w, double h,
            [double r = 1]) =>
        canvas.drawRRect(
            RRect.fromRectAndRadius(
                Rect.fromLTWH(x, y, w, h), Radius.circular(r)),
            Paint()..color = Color(color));
    void disc(int color, double x, double y, double r) =>
        canvas.drawCircle(Offset(x, y), r, Paint()..color = Color(color));
    void line(int color, double w, List<double> xy) => canvas.drawPath(
        Path()
          ..addPolygon(
              [for (var i = 0; i < xy.length; i += 2) Offset(xy[i], xy[i + 1])],
              false),
        Paint()
          ..color = Color(color)
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = w);
    void ring(int color, double x, double y, double r, double w) =>
        canvas.drawCircle(
            Offset(x, y),
            r,
            Paint()
              ..color = Color(color)
              ..style = PaintingStyle.stroke
              ..strokeWidth = w);
    switch (look) {
      case GoodsLook.bar:
        line(0xffA0694A, 3, [6, 30, 30, 6]);
        line(0xffA0694A, 3, [10, 34, 34, 10]);
        for (final (x, y) in const [(12.0, 24.0), (18.0, 18.0), (24.0, 12.0)]) {
          line(0xff7A513A, 1.5, [x, y, x + 4, y + 4]);
        }
      case GoodsLook.concrete:
        shape(0xffA9AEAC, [5, 27, 35, 27, 33, 31, 7, 31]);
        disc(0xff5E6568, 12, 32, 3);
        disc(0xff5E6568, 28, 32, 3);
        shape(0xff8E9596, [6, 21, 12, 11, 24, 11, 26, 25, 9, 26]);
        line(0xffF2F2F0, 2, [13, 12, 17, 25]);
        line(0xffF2F2F0, 2, [19, 12, 23, 25]);
        box(0xffC9793A, 28, 17, 7, 10, 1.5);
      case GoodsLook.heap:
        shape(0xffB5AA9F, [4, 32, 14, 17, 20, 11, 27, 18, 36, 32]);
        disc(0xff978B7E, 14, 26, 2.5);
        disc(0xffD3C9BE, 21, 20, 2.5);
        disc(0xff978B7E, 26, 28, 2.5);
        disc(0xffD3C9BE, 18, 29, 2);
      case GoodsLook.board:
        box(0xffD9B98C, 6, 9, 28, 6);
        box(0xffC29C68, 6, 17, 28, 6);
        box(0xffD9B98C, 6, 25, 28, 6);
      case GoodsLook.sheet:
        shape(0xffF2B79A, [8, 14, 20, 8, 32, 14, 20, 20]);
        shape(0xffE59C7A, [8, 14, 8, 24, 20, 30, 20, 20]);
        shape(0xffD18561, [32, 14, 32, 24, 20, 30, 20, 20]);
      case GoodsLook.roll:
        box(0xff6D7579, 15, 11, 18, 18, 2);
        disc(0xff565D60, 15, 20, 9);
        disc(0xffA6ACAA, 15, 20, 3.5);
      case GoodsLook.wire:
        ring(0xff858C8F, 20, 20, 11, 3);
        ring(0xffA3A9A9, 20, 20, 6.5, 2);
      case GoodsLook.block:
        shape(0xffF1EEE8, [6, 16, 20, 10, 34, 16, 20, 22]);
        shape(0xffD3CCC1, [6, 16, 6, 25, 20, 31, 20, 22]);
        shape(0xffB8B0A4, [34, 16, 34, 25, 20, 31, 20, 22]);
      case GoodsLook.bag:
        shape(0xffCDBFA8, [11, 9, 29, 9, 32, 32, 8, 32]);
        shape(0xffB3A48B, [11, 9, 29, 9, 28, 13, 12, 13]);
        box(0xff7F8B91, 14, 18, 12, 7);
      case GoodsLook.can:
        box(0xffDDE1E1, 10, 12, 20, 21, 2);
        box(0xffB4BABA, 9, 10, 22, 4, 1.5);
        box(0xff5B8FA8, 10, 19, 20, 8, 0);
      case GoodsLook.frame:
        box(0xffC29C68, 9, 6, 22, 28, 1.5);
        box(0xffB9DCEB, 12, 9, 7, 22, 0.5);
        box(0xffB9DCEB, 21, 9, 7, 22, 0.5);
      case GoodsLook.pipe:
        line(0xff8E9596, 7, [8, 28, 28, 12]);
        disc(0xff565D60, 29, 11, 4.5);
        disc(0xffA6ACAA, 29, 11, 2.5);
      case GoodsLook.tile:
        for (var i = 0; i < 4; i++) {
          box(i == 0 || i == 3 ? 0xffC98B6B : 0xffDDB49C, 7.0 + (i % 2) * 14,
              7.0 + (i ~/ 2) * 14, 12, 12);
        }
      case GoodsLook.piece:
        final hex = [
          for (var i = 0; i < 6; i++) ...[
            20 + 11 * math.cos(i * math.pi / 3),
            20 + 11 * math.sin(i * math.pi / 3)
          ]
        ];
        shape(0xff929A9C, hex);
        disc(0xffDDE1E1, 20, 20, 5);
    }
  }

  @override
  bool shouldRepaint(_Goods old) => old.look != look;
}

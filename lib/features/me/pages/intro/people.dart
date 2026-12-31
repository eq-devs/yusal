/// The three cards of chapter 6: the community, the link a builder is sent
/// and the prices that come back.
library;

import 'package:flutter/material.dart';
import 'package:yusal/constant/theme.dart';
import 'package:yusal/features/me/pages/intro/copy.dart';
import 'package:yusal/features/me/pages/intro/pieces.dart';
import 'package:yusal/features/me/pages/intro/prices.dart';
import 'package:yusal/features/shared/brand/intro_palette.dart';
import 'package:yusal/features/shared/brand/yicon.dart';

/// A house shared with others: its plan, a wish and its likes.
class CommunityCard extends StatelessWidget {
  const CommunityCard({super.key});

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
            child: Text(introMove,
                maxLines: 1, style: introText(IntroDims.stageLabel)),
          ),
          const Spacer(),
          Row(children: [
            Icon(YIcons.heartFill, size: 14, color: IntroPalette.badge),
            const SizedBox(width: 4),
            Text('128',
                style:
                    introText(IntroDims.stageLabel, weight: FontWeight.w600)),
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

/// What a builder is sent: the house behind a link, opened without the
/// app. Not a const widget: it takes its colours and language anew on every
/// frame.
Widget linkCard() =>
    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Container(
        width: 40,
        height: 40,
        alignment: Alignment.center,
        decoration:
            BoxDecoration(color: IntroPalette.taupe, shape: BoxShape.circle),
        child: Icon(YIcons.link, size: 20, color: onFill(IntroPalette.taupe)),
      ),
      const Spacer(),
      Text(introLink,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: introText(IntroDims.pillLabel, weight: FontWeight.w700)),
    ]);

/// What comes back: the builder's price of each stage, the sums of the
/// house of the other chapters.
Widget quoteCard() {
  final names = introStages();
  final parts = housePrices(false, 0);
  return Column(mainAxisAlignment: MainAxisAlignment.center, children: [
    for (final name in names)
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(children: [
          Expanded(
              flex: 2,
              child: Text(name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: introText(IntroDims.stageLabel))),
          // Large text makes the sum smaller, never cut.
          Expanded(
              flex: 3,
              child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerEnd,
                  child: Text(
                      introMoney(parts.firstWhere((p) => p.$1 == name).$5),
                      style: introText(IntroDims.stageLabel,
                          weight: FontWeight.w700, tabular: true)))),
        ]),
      ),
  ]);
}

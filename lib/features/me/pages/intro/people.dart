/// The three cards of chapter 6: the community, a builder, a contract.
library;

import 'package:flutter/material.dart';
import 'package:yusal/constant/theme.dart';
import 'package:yusal/features/me/pages/intro/copy.dart';
import 'package:yusal/features/me/pages/intro/pieces.dart';
import 'package:yusal/features/shared/brand/intro_palette.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/service/settings/settings.dart';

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

/// A builder with their years and rating. Not a const widget: it takes its
/// colours and language anew on every frame.
Widget builderCard() => Stack(clipBehavior: Clip.none, children: [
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
                  style:
                      introText(IntroDims.pillLabel, weight: FontWeight.w700)),
              Text(introYears, style: introText(IntroDims.stageLabel)),
            ]),
          ),
        ]),
        const Spacer(),
        Row(children: [
          for (var i = 0; i < 5; i++)
            Icon(YIcons.starFill, size: 12, color: IntroPalette.orange),
          const SizedBox(width: 6),
          Text(dec('4.9'),
              style: introText(IntroDims.pillLabel, weight: FontWeight.w700)),
        ]),
      ]),
    ]);

/// A contract, stage by stage: one done, one under way, one to come.
class ContractCard extends StatelessWidget {
  const ContractCard({super.key, required this.fill});

  /// How far the second stage has got, 0 to 1.
  final double fill;

  @override
  Widget build(BuildContext context) {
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
                child: Text(name,
                    maxLines: 1, style: introText(IntroDims.stageLabel))),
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

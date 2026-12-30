import 'package:flutter/material.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/cost/quote_parts.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';
import 'package:yusal/features/shared/motion/motion.dart';
import 'package:yusal/service/settings/settings.dart';

/// Asks what walls are laid from, brick apart from block, and in which of
/// its sizes. [now] is what they are laid from and [size] its size; [priced]
/// says which have a price. Null when it was put away.
Future<({MasonryUnit unit, BlockSpec size})?> pickMasonry(BuildContext context,
        {required String title,
        required MasonryUnit now,
        required BlockSpec size,
        required bool Function(MasonryUnit u) priced}) =>
    showMotionSheet(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (context) => _MasonryPicker(title, now, size, priced));

String masonryGroupName(MasonryGroup g) => switch (g) {
      MasonryGroup.brick =>
        tr3('砖', 'Кірпіш', 'Кирпич', 'Brick', ky: 'Кирпич', uz: 'Gʻisht'),
      MasonryGroup.block =>
        tr3('砌块', 'Блок', 'Блоки', 'Block', ky: 'Блок', uz: 'Blok'),
      MasonryGroup.special =>
        tr3('其他', 'Басқа', 'Другое', 'Other', ky: 'Башка', uz: 'Boshqa'),
    };

/// A size as a seller writes it; a block as wide as the wall has no width.
String sizeText(BlockSpec b) =>
    [b.length, if (b.width > 0) b.width, b.height].join('×');

bool _same(BlockSpec a, BlockSpec b) =>
    a.length == b.length && a.height == b.height && a.width == b.width;

class _MasonryPicker extends StatefulWidget {
  const _MasonryPicker(this.title, this.now, this.size, this.priced);
  final String title;
  final MasonryUnit now;
  final BlockSpec size;
  final bool Function(MasonryUnit u) priced;
  @override
  State<_MasonryPicker> createState() => _MasonryPickerState();
}

class _MasonryPickerState extends State<_MasonryPicker> {
  late MasonryUnit open = widget.now;

  List<BlockSpec> sizes(MasonryUnit u) => [
        ...u.kind.sizes,
        if (u == widget.now && !u.kind.sizes.any((s) => _same(s, widget.size)))
          widget.size,
      ];

  void take(MasonryUnit u, BlockSpec s) =>
      Navigator.pop(context, (unit: u, size: s));

  void tap(MasonryUnit u) {
    final all = sizes(u);
    if (all.length == 1) return take(u, all.single);
    setState(() => open = u);
  }

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return SafeArea(
        child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Semantics(
                      header: true,
                      child: Text(widget.title,
                          style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                              color: t.ink))),
                  for (final g in MasonryGroup.values) ...[
                    Padding(
                        padding: const EdgeInsets.only(top: 18, bottom: 2),
                        child: Text(masonryGroupName(g),
                            style: TextStyle(fontSize: 14, color: t.muted))),
                    for (final u in MasonryUnit.values)
                      if (u.kind.group == g) ...[
                        QuoteRow(
                            key: ValueKey('masonry-${u.name}'),
                            name: masonryUnitName(u),
                            note: sizes(u).length == 1
                                ? sizeText(sizes(u).single)
                                : '',
                            value: widget.priced(u)
                                ? ''
                                : tr3('没有价格', 'баға қажет', 'нет цены',
                                    'no price',
                                    ky: 'баасы керек', uz: 'narxi kerak'),

                            warn: !widget.priced(u),
                            on: u == widget.now,
                            onTap: () => tap(u)),
                        AnimatedSize(
                            duration: Motion.reduced(context)
                                ? Duration.zero
                                : Durations.short4,
                            alignment: Alignment.topCenter,
                            curve: Curves.easeOutCubic,
                            child: u != open || sizes(u).length == 1
                                ? const SizedBox(width: double.infinity)
                                : Padding(
                                    padding: const EdgeInsets.symmetric(
                                        vertical: 8),
                                    child: Wrap(
                                        spacing: 8,
                                        runSpacing: 8,
                                        children: [
                                          for (final s in sizes(u))
                                            ChoiceChip(
                                                key: ValueKey(
                                                    'size-${sizeText(s)}'),
                                                label: Text(sizeText(s)),
                                                selected: u == widget.now &&
                                                    _same(s, widget.size),
                                                onSelected: (_) => take(u, s)),
                                        ]))),
                      ],
                  ],
                ])));
  }
}

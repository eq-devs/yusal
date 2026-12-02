import 'package:flutter/material.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/features/shared/ui/scope.dart';
import 'package:yusal/features/shared/ui/shell_nav.dart';
import 'package:yusal/constant/theme.dart';
import 'package:yusal/features/home/page.dart';
import 'package:yusal/features/home/util/reuse.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/shared/model/models.dart';
import 'package:yusal/features/shared/motion/motion.dart';

/// "＋": the two ways in. Start from someone's plan or draw from scratch.
Future<void> showCreateSheet(BuildContext context) async {
  final choice = await showMotionSheet<int>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => const _CreateSheet());
  if (choice == null || !context.mounted) return;
  final nav = ShellNav.maybeOf(context);
  switch (choice) {
    case 0:
      nav?.newDesign();
    case 1:
      // The library opens on its own page: picking a house there copies
      // it into My houses and opens it in the design tool.
      final post = await pushPage<HousePost>(
          context, (_) => const PlanLibraryPage());
      if (post != null && context.mounted) await startFromPost(context, post);
  }
}

class _CreateSheet extends StatelessWidget {
  const _CreateSheet();
  @override
  Widget build(BuildContext context) {
    // The easiest first: most people start from a house someone already
    // drew.
    final options = [
      (
        1,
        YIcon.plan,
        tr3('从图纸库挑一套', 'Кітапханадан таңдау', 'Из библиотеки', 'From the plan library', ky: 'Пландар китепканасынан', uz: 'Rejalar kutubxonasidan'),
        tr3('用别人的房子改', 'Біреудің үйін өзгерту', 'Взять чужой дом за основу', "Start from someone else's house", ky: 'Башка бирөөнүн үйүнөн баштоо', uz: 'Boshqa birovning uyidan boshlash'),
      ),
      (
        0,
        YIcon.design,
        tr3('从零画', 'Нөлден сызу', 'С нуля', 'From scratch', ky: 'Нөлдөн', uz: 'Noldan'),
        tr3('输长宽、选屋顶就能开始', 'Өлшем мен шатырды таңдаңыз', 'Размеры и крыша', 'Size and roof', ky: 'Өлчөм жана чатыр', uz: 'Oʻlcham va tom'),
      ),
    ];
    return SafeArea(
        child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                      tr3('你想做什么？', 'Не істегіңіз келеді?',
                          'Что вы хотите сделать?',
                          'What do you want to do?', ky: 'Эмне кылгыңыз келет?', uz: 'Nima qilmoqchisiz?'),
                      style: display(size: 22)),
                  const SizedBox(height: 14),
                  LayoutBuilder(builder: (context, c) {
                    final cols = c.maxWidth >= 560 ? 2 : 1;
                    final w = (c.maxWidth - 12 * (cols - 1)) / cols;
                    final stagger = StaggerScope.of(context);
                    Widget row(int i, Widget c) =>
                        stagger ? Stagger(index: i + 1, child: c) : c;
                    return Wrap(spacing: 12, runSpacing: 10, children: [
                      for (final (i, o) in options.indexed)
                        row(
                            i,
                            SizedBox(
                                width: w,
                                child: _OptionCard(
                                    key: Key('create-option-${o.$1}'),
                                    icon: o.$2,
                                    title: o.$3,
                                    body: o.$4,
                                    recommended: i == 0,
                                    row: cols == 1,
                                    onTap: () =>
                                        Navigator.of(context).pop(o.$1)))),
                    ]);
                  }),
                ])));
  }
}

class _OptionCard extends StatelessWidget {
  const _OptionCard(
      {super.key,
      required this.icon,
      required this.title,
      required this.body,
      required this.onTap,
      this.recommended = false,
      this.row = false});
  final YIcon icon;
  final String title;
  final String body;
  final VoidCallback onTap;
  final bool recommended;

  /// Icon beside the text (narrow screens, one card per line) instead of
  /// above it.
  final bool row;
  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    final text =
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(
          spacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(title,
                style: const TextStyle(
                    fontWeight: FontWeight.w700, fontSize: YFont.body)),
            if (recommended)
              Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                      color: t.accent,
                      borderRadius: BorderRadius.circular(YRadius.pill)),
                  child: Text(tr3('推荐', 'Ұсынамыз', 'Совет', 'Tip', ky: 'Кеңеш', uz: 'Maslahat'),
                      style: TextStyle(
                          color: t.accentInk,
                          fontSize: YFont.caption,
                          fontWeight: FontWeight.w700))),
          ]),
      const SizedBox(height: 2),
      Text(body, style: TextStyle(color: t.muted, fontSize: YFont.small)),
    ]);
    final icon = YusalIcon(this.icon, color: t.ink, size: 28);
    return Pressable(
        child: Material(
            color: recommended ? t.accentSoft : t.surface,
            borderRadius: BorderRadius.circular(yRadius),
            child: InkWell(
                borderRadius: BorderRadius.circular(yRadius),
                splashFactory: NoSplash.splashFactory,
                onTap: onTap,
                child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: row
                        ? Row(children: [
                            icon,
                            const SizedBox(width: 14),
                            Expanded(child: text),
                            Icon(YIcons.chevronRight, color: t.faint),
                          ])
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                                icon,
                                const SizedBox(height: 10),
                                text
                              ])))));
  }
}

/// "Pick from the plan library": the published houses, each with "start
/// from this one". The picked house is handed back to the caller.
class PlanLibraryPage extends StatelessWidget {
  const PlanLibraryPage({super.key});
  @override
  Widget build(BuildContext context) {
    watchLang(context);
    return Scaffold(
        appBar: AppBar(
            title: Text(tr3('图纸库', 'Жобалар кітапханасы', 'Библиотека проектов',
                'Plan library', ky: 'Пландар китепканасы', uz: 'Rejalar kutubxonasi'))),
        body: HomePage(
            embedded: true,
            onPick: (post) => Navigator.of(context).pop(post)));
  }
}

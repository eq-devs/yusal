import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:yusal/constant/theme.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/shared/ui/components.dart';
import 'package:yusal/features/shared/ui/scope.dart';
import 'package:yusal/features/shared/ui/widgets.dart';
import 'package:yusal/features/vision/model/vision.dart';
import 'package:yusal/features/vision/pages/preview.dart';
import 'package:yusal/features/vision/repository/vision_repository.dart';
import 'package:yusal/features/vision/state/vision.dart';
import 'package:yusal/service/settings/settings.dart';

/// 我的 → 愿景: what Yusal will add next. Each feature is a concept card,
/// marked "coming soon", with a picture of the idea and one line; the only
/// thing to do is answer "I need this" or "I don't need this" (tap the
/// chosen answer again to take it back), which counts a vote.
class VisionPage extends StatefulWidget {
  const VisionPage({super.key});
  @override
  State<VisionPage> createState() => _VisionPageState();
}

class _VisionPageState extends State<VisionPage> {
  /// Taps not yet reflected by a reload, so the button answers at once.
  final _pending = <String, VisionChoice?>{};

  Future<void> _choose(String id, VisionChoice? choice) async {
    HapticFeedback.selectionClick();
    setState(() => _pending[id] = choice);
    await context.read(visionRepositoryProvider).setChoice(id, choice);
  }

  @override
  Widget build(BuildContext context) {
    watchLang(context);
    final t = YTokens.of(context);
    return PageScaffold(
        title: tr3('愿景', 'Болашақ', 'Планы', 'Vision',
            ky: 'Келечек', uz: 'Kelajak'),
        body: Live<VisionVotes>(
            provider: visionVotesProvider,
            loading: const SkeletonList(),
            builder: (context, votes) => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                          tr3(
                              '这些功能我们正在设计，还不能使用。每一项点“我需要”或“不需要”，我们会先做最多人需要的。再点一次可以撤回。',
                              'Бұл мүмкіндіктерді әлі жобалап жатырмыз, олар әзірге жұмыс істемейді. Әрқайсысына «Маған керек» не «Керек емес» деп жауап беріңіз: көп адамға керегін бірінші жасаймыз. Қайта бассаңыз, жауап алынып тасталады.',
                              'Эти функции мы ещё проектируем, пока ими нельзя пользоваться. Отметьте у каждой «Мне нужно» или «Не нужно»: первыми сделаем то, что нужно большинству. Повторное нажатие отменяет ответ.',
                              "We're still designing these and they don't work yet. Mark each one “I need this” or “Not for me”; we'll build what most people need first. Tap again to take your answer back.",
                              ky: 'Бул мүмкүнчүлүктөрдү азыр долбоорлоп жатабыз, алар азырынча иштебейт. Ар бирине «Мага керек» же «Керек эмес» деп белгилеңиз: көпчүлүккө керегин биринчи жасайбыз. Кайра бассаңыз, жооп жокко чыгат.',
                              uz: 'Bu imkoniyatlarni hali loyihalayapmiz, ular hozircha ishlamaydi. Har biriga «Menga kerak» yoki «Kerak emas» deb belgilang: koʻpchilikka keraklisini birinchi qilamiz. Qayta bossangiz, javob bekor boʻladi.'),
                          style: YText.label.copyWith(color: t.muted)),
                      const SizedBox(height: YSpace.lg),
                      for (final item in visionItems)
                        Padding(
                            padding: const EdgeInsets.only(bottom: YSpace.lg),
                            child: _VisionCard(
                                item: item,
                                need: votes.need[item.id],
                                no: votes.no[item.id],
                                choice: _pending.containsKey(item.id)
                                    ? _pending[item.id]
                                    : votes.mine[item.id],
                                onChanged: (v) => _choose(item.id, v))),
                    ])));
  }
}

class _VisionCard extends StatelessWidget {
  const _VisionCard(
      {required this.item,
      required this.need,
      required this.no,
      required this.choice,
      required this.onChanged});
  final VisionItem item;

  /// People who need it / don't, from the server; null when it could not
  /// be asked.
  final int? need;
  final int? no;
  final VisionChoice? choice;
  final ValueChanged<VisionChoice?> onChanged;

  /// Below this a count says more about how new the page is than about the
  /// feature, so it is left out.
  static const _shownFrom = 5;

  Widget _answer(VisionChoice value, IconData icon, String label) {
    final selected = choice == value;
    final key = Key('vision-${value.name}-${item.id}');
    // Tapping the chosen answer again takes it back.
    void tap() => onChanged(selected ? null : value);
    final text =
        FittedBox(fit: BoxFit.scaleDown, child: Text(label, maxLines: 1));
    return Semantics(
        selected: selected,
        child: selected
            ? FilledButton.icon(
                key: key,
                style:
                    FilledButton.styleFrom(minimumSize: const Size(0, yTouch)),
                onPressed: tap,
                icon: const Icon(YIcons.check, size: 18),
                label: text)
            : OutlinedButton.icon(
                key: key,
                style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, yTouch)),
                onPressed: tap,
                icon: Icon(icon, size: 18),
                label: text));
  }

  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    final n = need ?? 0;
    final m = no ?? 0;
    return YCard(
        key: Key('vision-${item.id}'),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          // The idea as a screen to try: the picture opens it, and so
          // does the line under it, for those who do not guess.
          InkWell(
              key: Key('vision-preview-${item.id}'),
              borderRadius: BorderRadius.circular(YRadius.control),
              onTap: () => pushPage<void>(
                  context,
                  (_) => VisionPreviewPage(
                      item: item, choice: choice, onChanged: onChanged)),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _ConceptPicture(item: item),
                    Padding(
                        padding: const EdgeInsets.only(top: YSpace.sm),
                        child: Row(children: [
                          Flexible(
                              child: Text(
                                  tr3('点开试试', 'Ашып көру',
                                      'Открыть и попробовать', 'Open and try it',
                                      ky: 'Ачып көрүү', uz: 'Ochib koʻrish'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: YText.labelStrong
                                      .copyWith(color: t.accent))),
                          Icon(YIcons.chevronRight,
                              size: 18, color: t.accent),
                        ])),
                  ])),
          const SizedBox(height: YSpace.md),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: Text(item.title(), style: YText.bodyStrong)),
            const SizedBox(width: YSpace.sm),
            StatusPill(
                tr3('即将推出', 'Жақында', 'Скоро', 'Coming soon',
                    ky: 'Жакында', uz: 'Tez orada'),
                color: t.muted),
          ]),
          const SizedBox(height: YSpace.xs),
          Text(item.line(), style: YText.label.copyWith(color: t.muted)),
          const SizedBox(height: YSpace.md),
          Row(children: [
            Expanded(
                child: _answer(
                    VisionChoice.need,
                    YIcons.heart,
                    tr3('我需要', 'Маған керек', 'Мне нужно', 'I need this',
                        ky: 'Мага керек', uz: 'Menga kerak'))),
            const SizedBox(width: YSpace.sm),
            Expanded(
                child: _answer(
                    VisionChoice.no,
                    YIcons.close,
                    tr3('不需要', 'Керек емес', 'Не нужно', 'Not for me',
                        ky: 'Керек эмес', uz: 'Kerak emas'))),
          ]),
          if (need != null && n + m >= _shownFrom) ...[
            const SizedBox(height: YSpace.sm),
            Text(
                key: Key('vision-count-${item.id}'),
                tr3(
                    '$n 人需要 · $m 人不需要',
                    '$n адамға керек · $m адамға керек емес',
                    'Нужно: $n · не нужно: $m',
                    '$n need it · $m not for them',
                    ky: '$n адамга керек · $m адамга керек эмес',
                    uz: '$n kishiga kerak · $m kishiga kerak emas'),
                style: YText.caption
                    .copyWith(color: t.muted, fontFeatures: YText.tabular)),
          ],
        ]));
  }
}

/// A sketch of the idea, drawn rather than shipped as a picture: a frame
/// with a couple of rows of what the feature would show, washed out and
/// labelled as a concept so nobody takes it for a working screen.
class _ConceptPicture extends StatelessWidget {
  const _ConceptPicture({required this.item});
  final VisionItem item;
  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    return ExcludeSemantics(
        child: Container(
            padding: const EdgeInsets.all(YSpace.md),
            decoration: BoxDecoration(
                color: t.accentSoft,
                borderRadius: BorderRadius.circular(YRadius.control)),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(children: [
                    YusalIcon(item.icon, size: 28),
                    const Spacer(),
                    Text(
                        tr3('概念图', 'Тұжырым', 'Концепт', 'Concept',
                            ky: 'Концепт', uz: 'Konsept'),
                        style: YText.caption.copyWith(color: t.muted)),
                  ]),
                  const SizedBox(height: YSpace.sm),
                  for (final (icon, label) in item.mock)
                    Container(
                        margin: const EdgeInsets.only(top: YSpace.xs),
                        padding: const EdgeInsets.symmetric(
                            horizontal: YSpace.md, vertical: YSpace.sm),
                        decoration: BoxDecoration(
                            color: t.card.withValues(alpha: 0.7),
                            border: Border.all(color: t.line),
                            borderRadius: BorderRadius.circular(YRadius.row)),
                        child: Row(children: [
                          YusalIcon(icon, size: 18, color: t.muted, mono: true),
                          const SizedBox(width: YSpace.sm),
                          Expanded(
                              child: Text(label(),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style:
                                      YText.caption.copyWith(color: t.muted))),
                        ])),
                ])));
  }
}

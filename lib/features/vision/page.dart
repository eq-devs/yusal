import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:yusal/constant/theme.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/shared/ui/components.dart';
import 'package:yusal/features/shared/ui/scope.dart';
import 'package:yusal/features/shared/ui/widgets.dart';
import 'package:yusal/features/vision/model/vision.dart';
import 'package:yusal/features/vision/repository/vision_repository.dart';
import 'package:yusal/features/vision/state/vision.dart';
import 'package:yusal/service/settings/settings.dart';

/// 我的 → 愿景: what Yusal will add next. Each feature is a concept card,
/// marked "coming soon", with a picture of the idea and one line; the only
/// thing to do is say "I want this", which counts a vote.
class VisionPage extends StatefulWidget {
  const VisionPage({super.key});
  @override
  State<VisionPage> createState() => _VisionPageState();
}

class _VisionPageState extends State<VisionPage> {
  /// Taps not yet reflected by a reload, so the button answers at once.
  final _pending = <String, bool>{};

  Future<void> _toggle(String id, bool want) async {
    HapticFeedback.selectionClick();
    setState(() => _pending[id] = want);
    await context.read(visionRepositoryProvider).setWant(id, want);
  }

  @override
  Widget build(BuildContext context) {
    watchLang(context);
    final t = YTokens.of(context);
    return PageScaffold(
        title: tr3('愿景', 'Болашақ', 'Планы', 'Vision', ky: 'Келечек', uz: 'Kelajak'),
        body: Live<VisionVotes>(
            provider: visionVotesProvider,
            loading: const SkeletonList(),
            builder: (context, votes) => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                          tr3(
                              '这些功能我们正在设计，还不能使用。点“我想要”告诉我们你最需要哪个，我们会先做票多的。',
                              'Бұл мүмкіндіктерді әлі жобалап жатырмыз, олар әзірге жұмыс істемейді. «Маған керек» батырмасын басыңыз: көп дауыс алғанын бірінші жасаймыз.',
                              'Эти функции мы ещё проектируем, пока ими нельзя пользоваться. Нажмите «Хочу это»: первыми сделаем те, за которые больше голосов.',
                              "We're still designing these and they don't work yet. Tap “I want this” for the ones you need; we'll build the most wanted first.",
                              ky: 'Бул мүмкүнчүлүктөрдү азыр долбоорлоп жатабыз, алар азырынча иштебейт. «Мага керек» баскычын басыңыз: көп добуш алганын биринчи жасайбыз.',
                              uz: 'Bu imkoniyatlarni hali loyihalayapmiz, ular hozircha ishlamaydi. «Menga kerak» tugmasini bosing: eng koʻp ovoz olganini birinchi qilamiz.'),
                          style: YText.label.copyWith(color: t.muted)),
                      const SizedBox(height: YSpace.lg),
                      for (final item in visionItems)
                        Padding(
                            padding: const EdgeInsets.only(bottom: YSpace.lg),
                            child: _VisionCard(
                                item: item,
                                count: votes.counts[item.id],
                                wanted: _pending[item.id] ??
                                    votes.mine.contains(item.id),
                                onChanged: (v) => _toggle(item.id, v))),
                    ])));
  }
}

class _VisionCard extends StatelessWidget {
  const _VisionCard(
      {required this.item,
      required this.count,
      required this.wanted,
      required this.onChanged});
  final VisionItem item;

  /// People who want it, from the server; null when it could not be asked.
  final int? count;
  final bool wanted;
  final ValueChanged<bool> onChanged;

  /// Below this a count says more about how new the page is than about the
  /// feature, so it is left out.
  static const _shownFrom = 5;

  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    final shown = count;
    return YCard(
        key: Key('vision-${item.id}'),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _ConceptPicture(item: item),
          const SizedBox(height: YSpace.md),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
                child: Text(item.title(), style: YText.bodyStrong)),
            const SizedBox(width: YSpace.sm),
            StatusPill(
                tr3('即将推出', 'Жақында', 'Скоро', 'Coming soon', ky: 'Жакында', uz: 'Tez orada'),
                color: t.muted),
          ]),
          const SizedBox(height: YSpace.xs),
          Text(item.line(), style: YText.label.copyWith(color: t.muted)),
          const SizedBox(height: YSpace.md),
          Row(children: [
            Semantics(
                toggled: wanted,
                child: wanted
                    ? FilledButton.icon(
                        key: Key('vision-want-${item.id}'),
                        style: FilledButton.styleFrom(
                            minimumSize: const Size(0, yTouch)),
                        onPressed: () => onChanged(false),
                        icon: const Icon(YIcons.check, size: 18),
                        label: Text(tr3('我想要 · 已投票', 'Маған керек · дауыс берілді', 'Хочу это · голос учтён', 'I want this · voted', ky: 'Мага керек · добуш берилди', uz: 'Menga kerak · ovoz berildi')))
                    : OutlinedButton.icon(
                        key: Key('vision-want-${item.id}'),
                        style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, yTouch)),
                        onPressed: () => onChanged(true),
                        icon: const Icon(YIcons.heart, size: 18),
                        label: Text(tr3('我想要', 'Маған керек', 'Хочу это', 'I want this', ky: 'Мага керек', uz: 'Menga kerak')))),
            const SizedBox(width: YSpace.md),
            if (shown != null && shown >= _shownFrom)
              Expanded(
                  child: Text(
                      tr3('$shown 人想要', '$shown адамға керек', 'Хотят: $shown', '$shown want it', ky: '$shown адамга керек', uz: '$shown kishiga kerak'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: YText.caption.copyWith(
                          color: t.muted, fontFeatures: YText.tabular))),
          ]),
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
                    Text(tr3('概念图', 'Тұжырым', 'Концепт', 'Concept', ky: 'Концепт', uz: 'Konsept'),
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
                                  style: YText.caption.copyWith(color: t.muted))),
                        ])),
                ])));
  }
}

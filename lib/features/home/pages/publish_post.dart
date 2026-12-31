import 'package:flutter/material.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart' show Currency;
import 'package:yusal/features/editor/repository/price_repository.dart';
import 'package:yusal/features/home/repository/post_repository.dart';
import 'package:yusal/features/backup/repository/backup_repository.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/storage/project_store.dart';
import 'package:yusal/features/shared/model/models.dart';
import 'package:yusal/features/shared/model/design_snapshot.dart';
import 'package:yusal/features/editor/engine/render3d/house_still.dart';
import 'package:yusal/features/editor/engine/render3d/scene_view.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart'
    show costLineName;
import 'package:yusal/localization/l10n.dart';
import 'package:yusal/features/shared/ui/scope.dart';
import 'package:yusal/constant/theme.dart';
import 'package:yusal/features/shared/ui/components.dart';
import 'package:yusal/features/shared/ui/widgets.dart';
import 'package:yusal/features/shared/motion/motion.dart';
import 'package:yusal/features/shared/ui/unsaved_changes_guard.dart';
import 'package:yusal/features/home/pages/post.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/service/firebase_setup.dart';
import 'package:yusal/service/funnel.dart';

/// Shares a local design to the feed: a title, a few words, the region,
/// whether builders are welcome. Area, floors, rooms and the cost estimate
/// come from the design itself.
class PublishPostPage extends StatefulWidget {
  const PublishPostPage({super.key, required this.entry});
  final ProjectEntry entry;
  @override
  State<PublishPostPage> createState() => _PublishPostPageState();
}

class _PublishPostPageState extends State<PublishPostPage> {
  late final title =
      TextEditingController(text: widget.entry.document.meta.name);
  final story = TextEditingController();

  /// Where the house is, when it says so and the feed has such a place;
  /// null leaves it out.
  late String? region =
      regionCodes.contains(widget.entry.document.extras.cost.region)
          ? widget.entry.document.extras.cost.region
          : null;

  /// Default: share to hear opinions; building is one tap away later.
  bool openForBuilders = false;

  /// Whether everyone sees what the house costs: only when the owner says.
  bool showCost = false;
  final focus = <String>[];
  final tags = <String>{};
  DesignExtract? extract;
  late String _initialDraft;
  bool _busy = false;
  String get _draft => [
        title.text,
        story.text,
        region,
        openForBuilders,
        showCost,
        focus.join(','),
        (tags.toList()..sort()).join(',')
      ].join('\u0000');

  @override
  void initState() {
    super.initState();
    try {
      extract =
          extractDesign(widget.entry.document, const [], nameOf: costLineName);
      if (extract!.floors >= 2) tags.add('two_floors');
      if (extract!.floors == 1) tags.add('one_floor');
    } catch (e, s) {
      FirebaseSetup.report(e, s, where: 'publish_post.extract');
      extract = null;
    }
    _initialDraft = _draft;
  }

  @override
  void dispose() {
    title.dispose();
    story.dispose();
    super.dispose();
  }

  Future<void> publish() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await _publish();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _publish() async {
    if (title.text.trim().isEmpty) {
      toast(context, tr3('请填标题', 'Атауын жазыңыз', 'Введите название', 'Enter a title', ky: 'Аталышын киргизиңиз', uz: 'Sarlavha kiriting'));
      return;
    }
    if (!await requireLogin(context) || !mounted) return;
    final doc = widget.entry.document;
    var e = extract;
    final spec = doc.extras.cost;
    final location = spec.region;
    if (location != null && spec.marketSnapshot == null &&
        (spec.currency ?? Currency.kzt) == Currency.kzt) {
      try {
        final book = await context.read(priceRepositoryProvider)
            .book(location, Currency.kzt).timeout(const Duration(seconds: 5));
        if (book != null) {
          e = extractDesign(doc, const [], nameOf: costLineName, book: book);
        }
      } catch (error, stack) {
        FirebaseSetup.report(error, stack, where: 'publish_post.prices');
      }
      if (!mounted) return;
    }
    final snapshot = buildSnapshot(
        projectId: widget.entry.id,
        doc: doc,
        stages: snapshotStages,
        lines: e?.lines ?? const [],
        summary: e == null
            ? doc.meta.name
            : '${(e.width / 1000).toStringAsFixed(1)} × ${(e.depth / 1000).toStringAsFixed(1)} $unitM · ${e.floors} ${tr3('层', 'қабат', 'эт.', 'fl.', ky: 'каб.', uz: 'qav.')} · ${e.buildingArea.toStringAsFixed(0)} $unitM2',
        preview: widget.entry.preview);
    final snapshots = context.read(snapshotRepositoryProvider);
    final posts = context.read(postRepositoryProvider);
    final now = context.now;
    final post = await attempt(context, () async {
      final saved = await snapshots.saveSnapshot(snapshot);
      return posts.publishPost(HousePost(
          id: '',
          ownerId: '',
          projectId: widget.entry.id,
          snapshotId: saved.id,
          title: title.text,
          story: story.text,
          region: region ?? '',
          createdAt: now,
          updatedAt: now,
          area: e?.buildingArea ?? 0,
          floors: e?.floors ?? doc.floors.length,
          rooms: e?.rooms ?? 0,
          estimatedCost: showCost ? e?.estimatedCost : null,
          tags: tags.toList(),
          openForBuilders: openForBuilders,
          focus: openForBuilders ? const [] : List.of(focus),
          preview: widget.entry.preview));
    });
    if (post != null) Funnel.postPublished();
    if (!mounted) return;
    if (post != null) {
      toast(context, tr3('已发布', 'Жарияланды', 'Опубликовано', 'Published', ky: 'Жарыяланды', uz: 'Eʼlon qilindi'));
      Navigator.of(context)
          .pushReplacement(platformRoute((_) => PostPage(postId: post.id)));
    }
  }

  @override
  Widget build(BuildContext context) {
    watchLang(context);
    final t = YTokens.of(context);
    final e = extract;
    final preview = widget.entry.preview;
    return UnsavedChangesGuard(
        hasChanges: () => _draft != _initialDraft,
        isBusy: () => _busy,
        changes: Listenable.merge([title, story]),
        child: PageScaffold(
            title: tr3('听听大家的意见', 'Пікір сұрау', 'Спросить мнение', 'Ask for opinions', ky: 'Пикир суроо', uz: 'Fikr soʻrash'),
            bottom: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                      tr3('所有人都能看到', 'Мұны бәрі көреді', 'Это увидят все',
                          'Everyone can see this',
                          ky: 'Муну баары көрөт', uz: 'Buni hamma koʻradi'),
                      key: const Key('publish-public'),
                      textAlign: TextAlign.center,
                      style: TextStyle(color: t.muted, fontSize: YFont.small)),
                  const SizedBox(height: 8),
                  BusyButton(
                      onPressed: publish,
                      label: tr3('发布', 'Жариялау', 'Опубликовать', 'Publish',
                          ky: 'Жарыялоо', uz: 'Eʼlon qilish')),
                ]),
            body: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Cover(
                      icon: YIcons.home,
                      seed: widget.entry.id,
                      height: 200,
                      image: preview == null
                          ? null
                          : MemoryImage(imageBytes(preview)),
                      // No picture kept of it: the house as it stands.
                      child: preview == null
                          ? HouseStill(
                              doc: widget.entry.document,
                              settings: SceneSettings(dark: t.dark))
                          : null),
                  if (e == null)
                    Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Hint(
                            tr3('算不出面积和造价。', 'Есептеу мүмкін емес.', 'Не удалось посчитать площадь и стоимость.', "Couldn't calculate the area and cost.", ky: 'Аянтты жана баасын эсептөө мүмкүн болбоду.', uz: 'Maydon va narxni hisoblab boʻlmadi.'),
                            warn: true)),
                  const SizedBox(height: 18),
                  TextField(
                      textInputAction: TextInputAction.next,
                      controller: title,
                      maxLength: 40,
                      buildCounter: countNearLimit,
                      decoration: InputDecoration(
                          labelText: tr3('标题', 'Атауы', 'Название', 'Title', ky: 'Аталышы', uz: 'Sarlavha'),
                          hintText: tr3('比如：给父母盖的一层砖房', 'Мысалы: ата-анама үй',
                              'Например: дом для родителей',
                              'E.g. a house for my parents', ky: 'Мисалы, ата-энем үчүн үй', uz: 'Masalan, ota-onam uchun uy'))),
                  const SizedBox(height: 12),
                  TextField(
                      controller: story,
                      minLines: 3,
                      maxLines: 8,
                      maxLength: 600,
                      buildCounter: countNearLimit,
                      decoration: InputDecoration(
                          labelText: tr3('说明（可选）', 'Сипаттама', 'Описание', 'Description', ky: 'Сүрөттөмө', uz: 'Tavsif'),
                          hintText: tr3(
                              '给谁住、为什么这么设计、想听大家什么意见…',
                              'Кім тұрады, неге осылай…',
                              'Для кого, почему так, что хотите услышать…',
                              "Who it's for, why it's like this, what you'd like to hear…", ky: 'Ким үчүн, эмне үчүн ушундай, эмнени уккуңуз келет…', uz: 'Kim uchun, nega shunday, nimani eshitmoqchisiz…'),
                          alignLabelWithHint: true)),
                  const SizedBox(height: 8),
                  Text(
                      tr3('最想听哪方面，最多 3 个', 'Нені көрсін? (3-ке дейін)', 'На что обратить внимание? (до 3)', 'What should people look at? (up to 3)', ky: 'Адамдар эмнеге көңүл бурсун? (3кө чейин)', uz: 'Odamlar nimaga eʼtibor bersin? (3 tagacha)'),
                      style: TextStyle(color: t.muted, fontSize: YFont.small)),
                  const SizedBox(height: 6),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      for (final k in feedbackTopics)
                        FilterPill(
                            key: Key('focus-$k'),
                            label: feedbackTopicName(k),
                            selected: focus.contains(k),
                            onTap: () => setState(() {
                                  if (focus.contains(k)) {
                                    focus.remove(k);
                                  } else if (focus.length < 3) {
                                    focus.add(k);
                                  } else {
                                    toast(
                                        context,
                                        tr3('最多选 3 个', 'Ең көбі 3',
                                            'Не больше 3',
                                            'No more than 3', ky: '3төн ашпашы керек', uz: '3 tadan oshmasin'));
                                  }
                                })),
                    ]),
                  const SizedBox(height: 10),
                  _Choice(
                      key: const Key('publish-region'),
                      label: tr3('地区', 'Аймақ', 'Район', 'District', ky: 'Район', uz: 'Tuman'),
                      value: regionName(region ?? ''),
                      onTap: () async {
                        final picked = await pickFilter<String>(
                            context,
                            tr3('地区', 'Аймақ', 'Район', 'District', ky: 'Район', uz: 'Tuman'),
                            tr3('不写地区', 'Көрсетпеу', 'Не указывать',
                                "Don't show",
                                ky: 'Көрсөтпөө', uz: 'Koʻrsatmaslik'),
                            [for (final c in regionCodes) (c, regionName(c))],
                            selected: region);
                        if (picked != null && mounted) {
                          setState(() => region = picked.$1);
                        }
                      }),
                  const Divider(),
                  _Choice(
                      key: const Key('publish-tags'),
                      label: tr3('标签', 'Тегтер', 'Теги', 'Tags', ky: 'Тэгдер', uz: 'Teglar'),
                      value: [for (final c in postTags) if (tags.contains(c)) postTagName(c)].join(' · '),
                      onTap: _pickTags),
                  if (e?.estimatedCost != null) ...[
                    const Divider(),
                    SwitchListTile.adaptive(
                        key: const Key('publish-cost'),
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                            tr3('公开造价', 'Бағасын көрсету',
                                'Показать стоимость', 'Show the cost',
                                ky: 'Баасын көрсөтүү',
                                uz: 'Narxini koʻrsatish'),
                            style: const TextStyle(fontSize: YFont.body)),
                        value: showCost,
                        onChanged: (v) => setState(() => showCost = v)),
                  ],
                  const SizedBox(height: 40),
                ])));
  }

  /// The tags as pills on a sheet; each tap shows at once, here and there.
  Future<void> _pickTags() => showMotionSheet<void>(
      context: context,
      builder: (context) => PlatformTheme(
          child: SafeArea(
              child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                  child: StatefulBuilder(
                      builder: (context, redraw) =>
                          Wrap(spacing: 8, runSpacing: 8, children: [
                            for (final c in postTags)
                              FilterPill(
                                  key: Key('tag-$c'),
                                  label: postTagName(c),
                                  selected: tags.contains(c),
                                  onTap: () {
                                    setState(() => tags.contains(c)
                                        ? tags.remove(c)
                                        : tags.add(c));
                                    redraw(() {});
                                  }),
                          ]))))));
}

/// A row that names a choice and what is chosen, and opens the choices.
class _Choice extends StatelessWidget {
  const _Choice(
      {super.key,
      required this.label,
      required this.value,
      required this.onTap});
  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    return InkWell(
        onTap: onTap,
        child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 52),
            child: Row(children: [
              Text(label, style: const TextStyle(fontSize: YFont.body)),
              const SizedBox(width: 16),
              Expanded(
                  child: Text(value,
                      textAlign: TextAlign.end,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: t.muted))),
              Icon(YIcons.chevronRight, size: 20, color: t.muted),
            ])));
  }
}

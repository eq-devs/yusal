import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/service/storage/project_store.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/localization/l10n.dart';
import 'package:yusal/features/shared/ui/scope.dart';
import 'package:yusal/constant/theme.dart';
import 'package:yusal/features/shared/ui/components.dart';
import 'package:yusal/features/shared/ui/routes.dart';
import 'package:yusal/features/shared/ui/widgets.dart';
import 'package:yusal/features/shared/ui/surfaces.dart';
import 'package:yusal/features/shared/motion/motion.dart';
import 'package:yusal/features/shared/brand/yicon.dart';

/// Second tab, "我的房子": my designs with their two main actions in view.
class ProjectsPage extends StatelessWidget {
  const ProjectsPage(
      {super.key,
      required this.drafting,
      required this.reload,
      this.createRequest});

  /// The design tool keeps its own drafting look.
  final ThemeData drafting;
  final Listenable reload;

  /// "＋ → draw from scratch" opens the template picker.
  final Listenable? createRequest;

  @override
  Widget build(BuildContext context) {
    watchLang(context);
    final title = Text(tr3('我的房子', 'Үйлерім', 'Мои дома', 'My houses', ky: 'Үйлөрүм', uz: 'Uylarim'), style: display());
    // The design list owns storage, import, templates and export; this
    // page only draws it.
    return HouseHome(
        store: context.projectStore,
        reload: reload,
        createRequest: createRequest,
        builder: (context, list) {
          final houses = _HousesView(list: list, reload: reload);
          final actions = [
            IconButton(
                key: const Key('designs-import'),
                tooltip: tr3(
                    '导入 .house 文件', '.house файлын ашу', 'Открыть файл .house', 'Open a .house file', ky: '.house файлын ачуу', uz: '.house faylini ochish'),
                icon: const Icon(YIcons.doc),
                onPressed: list.import),
            const SizedBox(width: YSpace.xs),
          ];
          return Scaffold(
              appBar: AppBar(
                  titleSpacing: YSpace.gutter, title: title, actions: actions),
              body: houses);
        });
  }
}

/// My designs in the platform look: new design first, then every design
/// as a card.
class _HousesView extends StatelessWidget {
  const _HousesView({required this.list, required this.reload});
  final DesignList list;
  final Listenable reload;

  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    final projects = list.projects;
    return Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1100),
            child: ListView(
                // A list given its own padding no longer clears the
                // floating tab bar by itself: add the bar's height, or the
                // last row sits under the bar and the page cannot scroll
                // to it.
                padding: EdgeInsets.fromLTRB(
                    YSpace.gutter,
                    YSpace.sm,
                    YSpace.gutter,
                    YSpace.huge + MediaQuery.paddingOf(context).bottom),
                children: [
                  // The two ways to start, always in reach.
                  Wrap(spacing: YSpace.md, runSpacing: YSpace.sm, children: [
                    FilledButton.icon(
                        key: const Key('designs-new'),
                        onPressed: list.createFromTemplate,
                        icon: const Icon(YIcons.add, size: 20),
                        label: Text(tr3('新建设计', 'Жаңа жоба', 'Новый проект', 'New design', ky: 'Жаңы долбоор', uz: 'Yangi loyiha'))),
                    OutlinedButton.icon(
                        key: const Key('designs-template'),
                        style: OutlinedButton.styleFrom(
                            minimumSize: const Size(48, 48)),
                        onPressed: list.createFromTemplate,
                        icon: const Icon(YIcons.grid,
                            size: 18),
                        label: Text(tr3(
                            '也可以从示例开始', 'Үлгіден бастау', 'Начать с примера', 'Start from an example', ky: 'Мисалдан баштоо', uz: 'Namunadan boshlash'))),
                  ]),
                  if (list.error != null) ...[
                    const SizedBox(height: YSpace.md),
                    Hint(list.error!, warn: true),
                  ],
                  SectionTitle(tr3('我的设计', 'Жобаларым', 'Мои проекты', 'My designs', ky: 'Менин долбоорлорум', uz: 'Mening loyihalarim'),
                      trailing: projects.isEmpty
                          ? null
                          : Text('${projects.length}',
                              style: YText.label.copyWith(color: t.muted))),
                  for (final entry in list.corruptProjects.entries)
                    Padding(
                        padding: const EdgeInsets.only(bottom: YSpace.md),
                        child: YCard(
                            padding: const EdgeInsets.fromLTRB(
                                YSpace.lg, YSpace.sm, YSpace.xs, YSpace.sm),
                            child: Row(children: [
                              Icon(YIcons.alert, color: t.crit),
                              const SizedBox(width: YSpace.md),
                              Expanded(
                                  child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                    Text(entry.key,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: YText.labelStrong),
                                    Text(entry.value,
                                        style: YText.caption
                                            .copyWith(color: t.muted)),
                                  ])),
                              IconButton(
                                  tooltip: tr3('删除损坏的设计', 'Бүлінген жобаны жою',
                                      'Удалить повреждённый проект',
                                      'Delete the damaged design', ky: 'Бузулган долбоорду өчүрүү', uz: 'Buzilgan loyihani oʻchirish'),
                                  icon: const Icon(YIcons.delete),
                                  onPressed: () =>
                                      list.deleteCorrupt(entry.key)),
                            ]))),
                  if (!list.loaded)
                    const SkeletonList(count: 2, avatar: true)
                  else if (projects.isEmpty)
                    _FirstDesign(list: list)
                  else ...[
                    LayoutBuilder(builder: (context, c) {
                      final columns = c.maxWidth >= 720 ? 2 : 1;
                      final w =
                          (c.maxWidth - YSpace.md * (columns - 1)) / columns;
                      // One column: each card has a grip to drag it to
                      // another place; the order is kept.
                      if (columns == 1 && projects.length > 1) {
                        return ReorderableListView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            buildDefaultDragHandles: false,
                            itemCount: projects.length,
                            proxyDecorator: (child, _, lift) => ScaleTransition(
                                scale: Tween(begin: 1.0, end: 1.03).animate(
                                    CurvedAnimation(
                                        parent: lift, curve: Motion.settle)),
                                child: Material(
                                    type: MaterialType.transparency,
                                    child: child)),
                            onReorderStart: (_) => Haptic.tap(),
                            onReorderItem: (from, to) {
                              final ids = [for (final e in projects) e.id];
                              ids.insert(to, ids.removeAt(from));
                              Haptic.tick();
                              list.reorder(ids);
                            },
                            itemBuilder: (context, i) => Padding(
                                key: ValueKey(projects[i].id),
                                padding:
                                    const EdgeInsets.only(bottom: YSpace.md),
                                child: _DesignCard(
                                    entry: projects[i],
                                    list: list,
                                    grip: ReorderableDragStartListener(
                                        index: i,
                                        child: Tooltip(
                                            message: tr3('拖动排序', 'Сүйреп реттеу',
                                                'Перетащите, чтобы переставить',
                                                'Drag to reorder',
                                                ky: 'Иреттөө үчүн сүйрөңүз',
                                                uz: 'Tartiblash uchun torting'),
                                            child: SizedBox.square(
                                                key: Key(
                                                    'design-grip-${projects[i].id}'),
                                                dimension: 44,
                                                child: Icon(YIcons.move,
                                                    size: 20,
                                                    color: t.faint)))))));
                      }
                      return FlipScope(child: Wrap(
                          spacing: YSpace.md,
                          runSpacing: YSpace.md,
                          children: [
                            for (final entry in projects)
                              SizedBox(
                                  width: w,
                                  child: Flip(
                                      id: entry.id,
                                      child: _DesignCard(
                                          entry: entry, list: list))),
                          ]));
                    }),
                    const SizedBox(height: YSpace.lg),
                    _ExampleRow(list: list),
                  ],
                ])));
  }
}

/// The design whose name is being typed over in its card, if any.
final _renaming = ValueNotifier<String?>(null);

/// A design's name as a field, in the place of the name: Return or a tap
/// elsewhere keeps what was typed, Escape leaves the old name.
class _NameField extends StatefulWidget {
  const _NameField({required this.name, required this.onDone});
  final String name;

  /// The new name, or null to leave it as it was.
  final ValueChanged<String?> onDone;
  @override
  State<_NameField> createState() => _NameFieldState();
}

class _NameFieldState extends State<_NameField> {
  late final _text = TextEditingController(text: widget.name)
    ..selection =
        TextSelection(baseOffset: 0, extentOffset: widget.name.length);
  bool _done = false;

  void _finish(String? name) {
    if (_done) return;
    _done = true;
    widget.onDone(name);
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () => _finish(null)
      },
      child: TextField(
          key: const Key('design-name-field'),
          controller: _text,
          autofocus: true,
          maxLength: 60,
          style: YText.bodyStrong,
          textInputAction: TextInputAction.done,
          decoration: InputDecoration(
              isDense: true,
              counterText: '',
              contentPadding: const EdgeInsets.symmetric(vertical: 6),
              hintText: tr3('设计名称', 'Жоба атауы', 'Название проекта',
                  'Design name',
                  ky: 'Долбоордун аталышы', uz: 'Loyiha nomi')),
          onSubmitted: _finish,
          onTapOutside: (_) => _finish(_text.text)));
}

/// One of my designs: its drawing, name and size, the two things people
/// do most (continue, share) and a menu for the rest.
class _DesignCard extends StatelessWidget {
  const _DesignCard({required this.entry, required this.list, this.grip});
  final ProjectEntry entry;
  final DesignList list;

  /// What the card is dragged by to another place in the list.
  final Widget? grip;

  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    final doc = entry.document;
    // 10 × 13 м, 10,5 × 13 м: no ".0" on whole metres.
    String m(int mm) => dec((mm / 1000)
        .toStringAsFixed(mm % 1000 == 0 ? 0 : (mm % 100 == 0 ? 1 : 2)));
    final floors = doc.floors.length;
    Future<void> run(String action, BuildContext anchor) async {
      switch (action) {
        case 'post':
          await pushPage<void>(context, (_) => pageFor(ToPublishPost(entry)));
        case 'backup':
          await pushPage<void>(
              context, (_) => pageFor(ToBackup(highlight: entry.id)));
        case 'export':
          await list.export(entry, anchor);
        case 'rename':
          _renaming.value = entry.id;
        case 'delete':
          await list.delete(entry);
      }
    }

    // Touch and hold lifts the card and offers what the "more" button
    // does, where the thumb already is.
    // Opening a design: the editor grows out of this card.
    // With a mouse, the "more" button shows when the card is pointed at,
    // so a grid of cards is not a column of dots; on touch it is always
    // there.
    return HoverReveal(
        child: Builder(
                builder: (anchor) => PopupMenuButton<String>(
                    tooltip:
                        tr3('项目操作', 'Жоба әрекеттері', 'Действия с проектом', 'Design actions', ky: 'Долбоор боюнча аракеттер', uz: 'Loyiha amallari'),
                    icon: Icon(YIcons.more, color: t.muted),
                    onSelected: (action) => run(action, anchor),
                    itemBuilder: (_) => [
                          _item('rename', YIcons.edit,
                              tr3('重命名', 'Атауын өзгерту', 'Переименовать', 'Rename', ky: 'Атын өзгөртүү', uz: 'Nomini oʻzgartirish')),
                          _item('post', YIcons.share,
                              tr3('发布作品', 'Жобаны жариялау', 'Опубликовать', 'Publish', ky: 'Жарыялоо', uz: 'Eʼlon qilish')),
                          _item(
                              'export',
                              YIcons.download,
                              tr3('导出设计文件', 'Жоба файлын экспорттау',
                                  'Экспорт файла',
                                  'Export file', ky: 'Файлды экспорттоо', uz: 'Faylni eksport qilish')),
                          _item('backup', YIcons.cloud,
                              tr3('备份', 'Сақтық көшірме', 'Резервная копия', 'Backup', ky: 'Резервдик көчүрмө', uz: 'Zaxira nusxa')),
                          const PopupMenuDivider(),
                          _item('delete', YIcons.delete,
                              tr3('删除设计', 'Жобаны жою', 'Удалить проект', 'Delete the design', ky: 'Долбоорду өчүрүү', uz: 'Loyihani oʻchirish'),
                              color: t.crit),
                        ])),
        area: (context, moreMenu) => Peekable(
        actions: () => [
              PeekAction(
                  label: tr3('打开', 'Ашу', 'Открыть', 'Open',
                      ky: 'Ачуу', uz: 'Ochish'),
                  icon: YIcons.home,
                  onTap: () => list.open(entry)),
              PeekAction(
                  label: tr3('重命名', 'Атауын өзгерту', 'Переименовать',
                      'Rename',
                      ky: 'Атын өзгөртүү', uz: 'Nomini oʻzgartirish'),
                  icon: YIcons.edit,
                  onTap: () => run('rename', context)),
              PeekAction(
                  label: tr3('发布作品', 'Жобаны жариялау', 'Опубликовать',
                      'Publish',
                      ky: 'Жарыялоо', uz: 'Eʼlon qilish'),
                  icon: YIcons.share,
                  onTap: () => run('post', context)),
              PeekAction(
                  label: tr3('导出设计文件', 'Жоба файлын экспорттау',
                      'Экспорт файла', 'Export file',
                      ky: 'Файлды экспорттоо', uz: 'Faylni eksport qilish'),
                  icon: YIcons.download,
                  onTap: () => run('export', context)),
              PeekAction(
                  label: tr3('备份', 'Сақтық көшірме', 'Резервная копия',
                      'Backup',
                      ky: 'Резервдик көчүрмө', uz: 'Zaxira nusxa'),
                  icon: YIcons.cloud,
                  onTap: () => run('backup', context)),
              PeekAction(
                  label: tr3('删除设计', 'Жобаны жою', 'Удалить проект',
                      'Delete the design',
                      ky: 'Долбоорду өчүрүү', uz: 'Loyihani oʻchirish'),
                  icon: YIcons.delete,
                  danger: true,
                  onTap: () => run('delete', context)),
            ],
        child: SwipeActions(
        // Swiped aside, the card shows the two things done most often
        // after a design is drawn; the full pull deletes nothing: it
        // publishes.
        actions: () => [
              PeekAction(
                  label: tr3('发布作品', 'Жобаны жариялау', 'Опубликовать',
                      'Publish',
                      ky: 'Жарыялоо', uz: 'Eʼlon qilish'),
                  icon: YIcons.share,
                  onTap: () => run('post', context)),
              PeekAction(
                  label: tr3('删除设计', 'Жобаны жою', 'Удалить проект',
                      'Delete the design',
                      ky: 'Долбоорду өчүрүү', uz: 'Loyihani oʻchirish'),
                  icon: YIcons.delete,
                  danger: true,
                  onTap: () => run('delete', context)),
            ],
        child: ZoomSource(
        child: YCard(
        key: Key('design-card-${entry.id}'),
        padding: const EdgeInsets.all(YSpace.md),
        onTap: () => list.open(entry),
        child: Column(children: [
          Row(children: [
            _PlanThumb(preview: entry.preview, size: 72),
            const SizedBox(width: YSpace.md),
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  // A name too long for the card slides past. Renaming
                  // happens right here, where the name is.
                  ValueListenableBuilder<String?>(
                      valueListenable: _renaming,
                      builder: (context, id, _) => id != entry.id
                          ? Marquee(doc.meta.name, style: YText.bodyStrong)
                          : _NameField(
                              name: doc.meta.name,
                              onDone: (name) async {
                                _renaming.value = null;
                                if (name != null) {
                                  await list.rename(entry, name);
                                }
                              })),
                  const SizedBox(height: 2),
                  Text(
                      '${m(doc.footprint.width)} × ${m(doc.footprint.depth)} $unitM · ${switch (floors) {
                        1 => tr3('一层', 'бір қабат', '1 этаж', '1 floor', ky: '1 кабат', uz: '1 qavat'),
                        2 => tr3('两层', 'екі қабат', '2 этажа', '2 floors', ky: '2 кабат', uz: '2 qavat'),
                        final n => tr3('$n 层', '$n қабат', 'этажей: $n', 'floors: $n', ky: 'кабаттар: $n', uz: 'qavatlar: $n'),
                      }}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: YText.label.copyWith(
                          color: t.muted, fontFeatures: YText.tabular)),
                  Text(
                      '${tr3('更新于', 'Жаңартылды', 'Обновлён', 'Updated', ky: 'Жаңыланды', uz: 'Yangilandi')} ${fmtDay(DateTime.tryParse(doc.meta.updatedAt))}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: YText.caption.copyWith(
                          color: t.muted, fontFeatures: YText.tabular)),
                ])),
            if (grip != null) grip!,
            moreMenu,
          ]),
          const SizedBox(height: YSpace.md),
          Row(children: [
            Expanded(
                child: FilledButton(
                    key: Key('design-continue-${entry.id}'),
                    style: FilledButton.styleFrom(
                        backgroundColor: t.surface,
                        foregroundColor: t.ink,
                        minimumSize: const Size(0, yTouch),
                        padding:
                            const EdgeInsets.symmetric(horizontal: YSpace.sm)),
                    onPressed: () => list.open(entry),
                    child: Text(tr3('继续设计', 'Жалғастыру', 'Продолжить', 'Continue', ky: 'Улантуу', uz: 'Davom etish'),
                        maxLines: 1, overflow: TextOverflow.ellipsis))),
            const SizedBox(width: YSpace.sm),
            Expanded(
                child: OutlinedButton(
                    key: Key('design-share-${entry.id}'),
                    style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, yTouch),
                        padding:
                            const EdgeInsets.symmetric(horizontal: YSpace.sm)),
                    onPressed: () => pushPage<void>(
                        context, (_) => pageFor(ToPublishPost(entry))),
                    child: Text(tr3('分享作品', 'Жобамен бөлісу', 'Поделиться', 'Share', ky: 'Бөлүшүү', uz: 'Ulashish'),
                        maxLines: 1, overflow: TextOverflow.ellipsis))),
          ]),
        ]))))));
  }

  static PopupMenuItem<String> _item(String value, IconData icon, String text,
          {Color? color}) =>
      PopupMenuItem(
          value: value,
          child: Row(children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(width: YSpace.md),
            Flexible(
                child: Text(text,
                    style: color == null ? null : TextStyle(color: color))),
          ]));
}

/// A design's drawing on its sheet of paper, or a house icon without one.
class _PlanThumb extends StatelessWidget {
  const _PlanThumb({required this.preview, required this.size});
  final List<int>? preview;
  final double size;
  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    return Container(
        width: size,
        height: size,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
            color: preview == null ? t.surface : Tokens.light.room,
            borderRadius: BorderRadius.circular(YRadius.control),
            border: Border.all(color: t.line)),
        child: preview == null
            ? Icon(YIcons.home, color: t.muted)
            // Decoded at the tile's size, not the 512 px preview's.
            : Image.memory(imageBytes(preview!),
                cacheWidth:
                    (size * MediaQuery.devicePixelRatioOf(context)).round(),
                fit: BoxFit.contain,
                excludeFromSemantics: true));
  }
}

/// Nothing drawn yet: the example house, ready to open and change.
class _FirstDesign extends StatelessWidget {
  const _FirstDesign({required this.list});
  final DesignList list;
  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    // The first thing a new designer sees: the card is lit by warm pools
    // of colour on paper grain instead of a flat white.
    return MeshBackdrop(
        child: YCard(
        key: const Key('designs-empty'),
        color: Colors.transparent,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
              height: 180,
              width: double.infinity,
              decoration: BoxDecoration(
                  color: Tokens.light.room,
                  borderRadius: BorderRadius.circular(YRadius.control)),
              // A drawing is a sheet of paper: light in both themes.
              child: Theme(
                  data: Theme.of(context).copyWith(
                      extensions: [YTokens.of(context), Tokens.light]),
                  child: Builder(builder: list.examplePreview))),
          const SizedBox(height: YSpace.lg),
          GradientText(tr3('还没有设计', 'Әзірге жоба жоқ', 'Проектов пока нет', 'No designs yet', ky: 'Азырынча долбоор жок', uz: 'Hozircha loyiha yoʻq'),
              style: YText.heading),
          const SizedBox(height: YSpace.xs),
          Text(
              tr3(
                  '输入长宽就能开始；或者打开这栋哈萨克乡村住宅 10 × 13 米，每一处都可以改。',
                  'Ені мен ұзындығын енгізіп бастаңыз немесе 10 × 13 м қазақ ауыл үйінің үлгісін ашып, кез келген жерін өзгертіңіз.',
                  'Начните с ширины и длины — или откройте пример сельского дома 10 × 13 м и меняйте в нём что угодно.',
                  'Start with width and length, or open the 10 × 13 m village house example and change anything in it.', ky: 'Туурасы менен узундугунан баштаңыз же 10 × 13 м айыл үйүнүн мисалын ачып, каалаганыңызды өзгөртүңүз.', uz: 'Eni va uzunligidan boshlang yoki 10 × 13 m qishloq uyi namunasini ochib, xohlaganingizni oʻzgartiring.'),
              style: YText.label.copyWith(color: t.muted)),
          const SizedBox(height: YSpace.lg),
          OutlinedButton.icon(
              key: const Key('designs-open-example'),
              onPressed: () => list.createFromTemplate('kz'),
              icon: const Icon(YIcons.openExternal, size: 18),
              label: Text(tr3('打开这个示例', 'Үлгіні ашу', 'Открыть пример', 'Open the example', ky: 'Мисалды ачуу', uz: 'Namunani ochish'))),
        ])));
  }
}

/// A quiet way back to the example once there are designs.
class _ExampleRow extends StatelessWidget {
  const _ExampleRow({required this.list});
  final DesignList list;
  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    return YCard(
        color: t.surface,
        padding: const EdgeInsets.symmetric(
            horizontal: YSpace.lg, vertical: YSpace.md),
        onTap: () => list.createFromTemplate('kz'),
        child: Row(children: [
          Icon(YIcons.grid, color: t.ink),
          const SizedBox(width: YSpace.md),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text(
                    tr3(
                        '示例：哈萨克乡村住宅 10 × 13 米',
                        'Үлгі: қазақ ауыл үйі 10 × 13 м',
                        'Пример: сельский дом 10 × 13 м',
                        'Example: 10 × 13 m village house', ky: 'Мисал: 10 × 13 м айыл үйү', uz: 'Namuna: 10 × 13 m qishloq uyi'),
                    style: YText.labelStrong),
                Text(
                    tr3(
                        '8 个房间，带家具和构造，打开后随便改',
                        '8 бөлме, жиһазы мен құрылымы бар',
                        '8 комнат, с мебелью и конструкциями',
                        '8 rooms, with furniture and structure', ky: '8 бөлмө, эмерек жана конструкциясы менен', uz: '8 xona, mebel va konstruksiyasi bilan'),
                    style: YText.caption.copyWith(color: t.muted)),
              ])),
          Icon(YIcons.chevronRight, color: t.faint),
        ]));
  }
}

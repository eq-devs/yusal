import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:yusal/constant/theme.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/render2d/furniture_names.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';
import 'package:yusal/features/editor/engine/render3d/scene_view.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/editor/widgets/plan_fan.dart';
import 'package:yusal/features/me/state/me.dart';
import 'package:yusal/features/notices/page.dart';
import 'package:yusal/features/shared/model/models.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/shared/ui/routes.dart';
import 'package:yusal/features/shared/ui/scope.dart';
import 'package:yusal/features/shared/ui/shell_nav.dart';
import 'package:yusal/features/shared/ui/widgets.dart';
import 'package:yusal/features/shell/widgets/my_house.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/storage/project_store.dart';

/// The first tab: my house, large, and the three things people open it
/// for (what it costs, what is wrong with it, what others said). Its name
/// at the top leads to every design; the other designs sit below, a tap
/// away from taking its place. With no house yet, the way to start one.
class MyHome extends ConsumerStatefulWidget {
  const MyHome({super.key, required this.list, required this.onAllHouses});
  final DesignList list;

  /// Opens My houses, where every design is managed.
  final VoidCallback onAllHouses;

  @override
  ConsumerState<MyHome> createState() => _MyHomeState();
}

class _MyHomeState extends ConsumerState<MyHome> {
  /// The design shown, when it is not the first.
  String? _shownId;

  /// The house worked out once per design, for the scene and the figures.
  HouseDocument? _of;
  DerivedHouse? _derived;
  HouseFigures? _figures;

  void _read(HouseDocument doc) {
    if (identical(doc, _of)) return;
    _of = doc;
    _figures = HouseFigures.of(doc);
    try {
      _derived = deriveHouse(doc);
    } on Object catch (e) {
      // The house still opens from its name; only its picture is missing.
      debugPrint('my home: no scene for ${doc.meta.name}: $e');
      _derived = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    watchLang(context);
    final list = widget.list;
    final pad = MediaQuery.paddingOf(context);
    final projects = list.projects;
    final entry = projects.where((p) => p.id == _shownId).firstOrNull ??
        projects.firstOrNull;
    final List<Widget> body;
    if (!list.loaded) {
      body = const [];
    } else if (entry == null) {
      body = [_Start(list: list, onMore: widget.onAllHouses)];
    } else {
      _read(entry.document);
      body = _house(context, entry);
    }
    return Scaffold(
        body: MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.6,
            child: ListView(
                primary: true,
                padding: EdgeInsets.only(top: pad.top, bottom: pad.bottom + 24),
                children: [
                  Center(
                      child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 560),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _Header(
                                    entry: list.loaded ? entry : null,
                                    count: projects.length,
                                    onAllHouses: widget.onAllHouses),
                                ...body,
                              ]))),
                ])));
  }

  List<Widget> _house(BuildContext context, ProjectEntry entry) {
    final t = YTokens.of(context);
    final list = widget.list;
    final f = _figures;
    final e = f?.estimate;
    final total = e == null || e.total <= 0 ? null : e.total;
    final issues = f == null ? null : f.crit + f.warn;
    // Signed out, or offline: no reviews to count, the way to ask stays.
    final posts = switch (ref.watch(myPostsProvider)) {
      AsyncData(:final value) => value,
      _ => const <HousePost>[],
    };
    final post = posts.where((p) => p.projectId == entry.id).firstOrNull;
    final derived = _derived;
    final others = [
      for (final p in list.projects)
        if (p.id != entry.id) p
    ];
    return [
      // The house itself, as it will stand; a tap opens it in 3D.
      Padding(
          padding: const EdgeInsets.fromLTRB(
              YSpace.gutter, YSpace.sm, YSpace.gutter, 0),
          child: Semantics(
              button: true,
              label: tr3('看 3D', '3D көру', 'Смотреть в 3D', 'See it in 3D',
                  ky: '3D көрүү', uz: '3D koʻrish'),
              excludeSemantics: true,
              child: Material(
                  key: Key('home-house-${entry.id}'),
                  color: t.surface,
                  borderRadius: BorderRadius.circular(YRadius.card),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                      onTap: () => list.open(entry, tab: 'ext'),
                      child: AspectRatio(
                          aspectRatio: 4 / 3,
                          child: derived == null
                              ? const SizedBox.expand()
                              : IgnorePointer(
                                  child: RepaintBoundary(
                                      child: SceneView(
                                          doc: entry.document,
                                          derived: derived,
                                          roomName: roomLabel,
                                          settings:
                                              SceneSettings(dark: t.dark),
                                          walk: false)))))))),
      Padding(
          padding: const EdgeInsets.fromLTRB(
              YSpace.gutter, YSpace.lg, YSpace.gutter, YSpace.sm),
          child: Row(children: [
            Expanded(
                child: FilledButton(
                    key: const Key('home-edit'),
                    style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 52)),
                    onPressed: () => list.open(entry),
                    child: Text(tr3('继续设计', 'Жобалауды жалғастыру',
                        'Продолжить', 'Keep designing',
                        ky: 'Улантуу', uz: 'Davom etish')))),
            const SizedBox(width: YSpace.sm),
            IconButton.outlined(
                key: const Key('home-share'),
                tooltip: tr3('发出去', 'Жариялау', 'Опубликовать', 'Share',
                    ky: 'Жарыялоо', uz: 'Ulashish'),
                style: IconButton.styleFrom(
                    minimumSize: const Size(52, 52),
                    side: BorderSide(color: t.line)),
                onPressed: () => pushPage<void>(
                    context, (_) => pageFor(ToPublishPost(entry))),
                icon: const Icon(YIcons.share)),
          ])),
      _Fact(
          key: const Key('home-price'),
          title: tr3('造价', 'Құны', 'Стоимость', 'Cost',
              ky: 'Наркы', uz: 'Narxi'),
          value: total == null
              ? '—'
              : '${shortAmount(total)} ${currencySymbol(e!.currency)}',
          onTap: () => list.open(entry, tab: 'cost')),
      Divider(height: 1, indent: YSpace.gutter, color: t.line),
      _Fact(
          key: const Key('home-issues'),
          title: tr3('要看的问题', 'Қарау керек', 'Стоит проверить',
              'To look at',
              ky: 'Кароо керек', uz: 'Koʻrib chiqish kerak'),
          value: issues == null ? '—' : '$issues',
          hot: f != null && f.crit > 0,
          onTap: () => list.open(entry, tab: 'iss')),
      Divider(height: 1, indent: YSpace.gutter, color: t.line),
      // What others said, once it is out; before that, the way to ask.
      if (post != null)
        _Fact(
            key: const Key('home-reviews'),
            title: tr3('点评', 'Пікірлер', 'Отзывы', 'Reviews',
                ky: 'Пикирлер', uz: 'Fikrlar'),
            value: '${post.commentCount}',
            onTap: () => pushPage<void>(context,
                (_) => pageFor(ToPost(post.id, preview: post, comments: true))))
      else
        _Fact(
            key: const Key('home-ask'),
            title: tr3('问问大家', 'Басқалардан сұрау', 'Спросить других',
                'Ask others',
                ky: 'Башкалардан суроо', uz: 'Boshqalardan soʻrash'),
            value: '',
            onTap: () => pushPage<void>(
                context, (_) => pageFor(ToPublishPost(entry)))),
      if (others.isNotEmpty) ...[
        Divider(height: 1, color: t.line),
        const SizedBox(height: YSpace.md),
        for (final o in others.take(3))
          _Other(
              key: Key('home-other-${o.id}'),
              entry: o,
              onTap: () => setState(() => _shownId = o.id)),
      ],
    ];
  }
}

/// The house's name and size, which lead to every design, and the two
/// buttons every page keeps at its top.
class _Header extends StatelessWidget {
  const _Header(
      {required this.entry, required this.count, required this.onAllHouses});
  final ProjectEntry? entry;
  final int count;
  final VoidCallback onAllHouses;

  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    final e = entry;
    final title = e == null
        ? tr3('我的家', 'Үйім', 'Мой дом', 'My home', ky: 'Үйүм', uz: 'Uyim')
        : e.document.meta.name;
    return Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(
            YSpace.gutter - 8, YSpace.sm, YSpace.sm, 0),
        child: Row(children: [
          Expanded(
              child: InkWell(
                  key: const Key('home-houses'),
                  borderRadius: BorderRadius.circular(YRadius.control),
                  onTap: e == null ? null : onAllHouses,
                  child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(children: [
                              Flexible(
                                  child: Text(title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: display(size: 26, color: t.ink))),
                              if (e != null)
                                Icon(YIcons.chevronDown,
                                    size: 22, color: t.muted),
                            ]),
                            if (e != null)
                              Text(
                                  count > 1
                                      ? '${sizeLine(e.document)} · ${tr3('共 $count 套', 'Барлығы: $count', 'Всего: $count', '$count in all', ky: 'Баары: $count', uz: 'Jami: $count')}'
                                      : sizeLine(e.document),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: YText.label.copyWith(
                                      color: t.muted,
                                      fontFeatures: YText.tabular)),
                          ])))),
          const NoticesButton(),
          const MeButton(),
        ]));
  }
}

/// Width, depth and floors: "10 × 13 м · 2 floors".
String sizeLine(HouseDocument doc) {
  String m(int mm) => dec((mm / 1000)
      .toStringAsFixed(mm % 1000 == 0 ? 0 : (mm % 100 == 0 ? 1 : 2)));
  final floors = doc.floors.length;
  return '${m(doc.footprint.width)} × ${m(doc.footprint.depth)} $unitM · ${switch (floors) {
    1 => tr3('一层', 'бір қабат', '1 этаж', '1 floor',
        ky: '1 кабат', uz: '1 qavat'),
    2 => tr3('两层', 'екі қабат', '2 этажа', '2 floors',
        ky: '2 кабат', uz: '2 qavat'),
    final n => tr3('$n 层', '$n қабат', 'этажей: $n', 'floors: $n',
        ky: 'кабаттар: $n', uz: 'qavatlar: $n'),
  }}';
}

/// One line under the house: what it is, the figure, and that it opens.
class _Fact extends StatelessWidget {
  const _Fact(
      {super.key,
      required this.title,
      required this.value,
      required this.onTap,
      this.hot = false});
  final String title;
  final String value;
  final bool hot;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    return Semantics(
        button: true,
        label: value.isEmpty ? title : '$title: $value',
        excludeSemantics: true,
        child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 56),
                child: Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(
                        YSpace.gutter, 8, 12, 8),
                    child: Row(children: [
                      Expanded(
                          child: Text(title,
                              style: YText.body.copyWith(color: t.ink))),
                      const SizedBox(width: 8),
                      // A long amount shrinks to fit rather than push the
                      // line apart.
                      ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 160),
                          child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(value,
                                  maxLines: 1,
                                  style: YText.heading.copyWith(
                                      color: hot ? t.crit : t.ink,
                                      fontFeatures: YText.tabular)))),
                      Icon(YIcons.chevronRight, size: 20, color: t.muted),
                    ])))));
  }
}

/// Another of my designs: its drawing, name and size; a tap shows it
/// above in place of the one there.
class _Other extends StatelessWidget {
  const _Other({super.key, required this.entry, required this.onTap});
  final ProjectEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    final preview = entry.preview;
    return InkWell(
        onTap: onTap,
        child: Padding(
            padding: const EdgeInsets.symmetric(
                horizontal: YSpace.gutter, vertical: 8),
            child: Row(children: [
              ClipRRect(
                  borderRadius: BorderRadius.circular(YRadius.control),
                  child: ColoredBox(
                      color: t.surface,
                      child: SizedBox(
                          width: 56,
                          height: 56,
                          child: preview == null
                              ? null
                              : Padding(
                                  padding: const EdgeInsets.all(4),
                                  child: Image.memory(imageBytes(preview),
                                      fit: BoxFit.contain,
                                      gaplessPlayback: true,
                                      excludeFromSemantics: true))))),
              const SizedBox(width: 12),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text(entry.document.meta.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: YText.bodyStrong.copyWith(color: t.ink)),
                    Text(sizeLine(entry.document),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: YText.caption.copyWith(
                            color: t.muted, fontFeatures: YText.tabular)),
                  ])),
            ])));
  }
}

/// No house yet: plans where the house will stand, and the ways to begin.
class _Start extends StatelessWidget {
  const _Start({required this.list, required this.onMore});
  final DesignList list;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    return Padding(
        key: const Key('home-start'),
        padding: const EdgeInsets.fromLTRB(
            YSpace.gutter, YSpace.sm, YSpace.gutter, 0),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          // Where the house will stand: a few plans, as on My houses.
          ClipRRect(
              borderRadius: BorderRadius.circular(YRadius.card),
              child: ColoredBox(
                  color: t.surface,
                  child: const AspectRatio(
                      aspectRatio: 4 / 3,
                      child: Center(child: PlanFan(scale: 1.4))))),
          const SizedBox(height: YSpace.lg),
          FilledButton(
              key: const Key('home-new'),
              style: FilledButton.styleFrom(minimumSize: const Size(0, 52)),
              onPressed: list.createFromTemplate,
              child: Text(tr3('开始设计', 'Жобалауды бастау',
                  'Начать проект', 'Start designing',
                  ky: 'Долбоорду баштоо', uz: 'Loyihani boshlash'))),
          const SizedBox(height: YSpace.sm),
          OutlinedButton(
              key: const Key('home-example'),
              style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 52),
                  side: BorderSide(color: t.line)),
              onPressed: () => list.createFromTemplate('kz'),
              child: Text(tr3('打开一个示例', 'Үлгіні ашу', 'Открыть пример',
                  'Open an example',
                  ky: 'Мисалды ачуу', uz: 'Namunani ochish'))),
          Align(
              child: TextButton(
                  key: const Key('home-more'),
                  onPressed: onMore,
                  child: Text(tr3('其它方式', 'Басқа жолдар', 'Другие способы',
                      'Other ways',
                      ky: 'Башка жолдор', uz: 'Boshqa yoʻllar')))),
        ]));
  }
}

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
import 'package:yusal/features/shared/state/session.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/shared/motion/motion.dart';
import 'package:yusal/features/shared/ui/routes.dart';
import 'package:yusal/features/shared/ui/scope.dart';
import 'package:yusal/features/shared/ui/shell_nav.dart';
import 'package:yusal/features/shared/ui/widgets.dart';
import 'package:yusal/features/shell/widgets/compare.dart';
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

  Session? _session;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final session = ref.read(sessionProvider);
    if (identical(session, _session)) return;
    _session?.changes.removeListener(_changed);
    _session = session..changes.addListener(_changed);
  }

  @override
  void dispose() {
    _session?.changes.removeListener(_changed);
    super.dispose();
  }

  /// Something was published, commented or taken down: count again.
  void _changed() {
    if (mounted) ref.invalidate(myPostsProvider);
  }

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
      body = [_Start(list: list)];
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
                                    onAllHouses: () => _houses(entry)),
                                ...body,
                              ]))),
                ])));
  }

  /// My houses, on a sheet: each design (a tap shows it here), comparing
  /// two side by side, a new house, and the page that arranges them all.
  Future<void> _houses(ProjectEntry? shown) async {
    final list = widget.list;
    final t = YTokens.of(context);
    final choice = await showMotionSheet<String>(
        context: context,
        builder: (context) {
          Widget row(String key, IconData icon, String text) => ListTile(
              key: Key('houses-$key'),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: YSpace.gutter),
              leading: Icon(icon, size: 22),
              title: Text(text),
              trailing: Icon(YIcons.chevronRight, size: 18, color: t.muted),
              onTap: () => Navigator.pop(context, key));
          return SafeArea(
              child: SingleChildScrollView(
                  child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                Padding(
                    padding: const EdgeInsets.fromLTRB(
                        YSpace.gutter, 0, YSpace.gutter, YSpace.sm),
                    child: Text(
                        tr3('我的房子', 'Үйлерім', 'Мои дома', 'My houses',
                            ky: 'Үйлөрүм', uz: 'Uylarim'),
                        style: YText.heading.copyWith(color: t.ink))),
                for (final p in list.projects)
                  _Other(
                      key: Key('houses-${p.id}'),
                      entry: p,
                      on: p.id == shown?.id,
                      onTap: () => Navigator.pop(context, 'show:${p.id}')),
                Divider(
                    height: 9,
                    indent: YSpace.gutter,
                    endIndent: YSpace.gutter,
                    color: t.line),
                if (list.projects.length > 1)
                  row(
                      'compare',
                      YIcons.swap,
                      tr3('并排比一比', 'Қатар салыстыру', 'Сравнить рядом',
                          'Compare side by side',
                          ky: 'Катар салыштыруу', uz: 'Yonma-yon solishtirish')),
                row(
                    'new',
                    YIcons.houseAdd,
                    tr3('新的房子', 'Жаңа үй', 'Новый дом', 'A new house',
                        ky: 'Жаңы үй', uz: 'Yangi uy')),
                row(
                    'manage',
                    YIcons.edit,
                    tr3('改名、排序、删除', 'Атау, реттеу, жою',
                        'Имя, порядок, удаление', 'Rename, arrange, delete',
                        ky: 'Аты, тартиби, өчүрүү',
                        uz: 'Nom, tartib, oʻchirish')),
              ])));
        });
    if (choice == null || !mounted) return;
    if (choice.startsWith('show:')) {
      return setState(() => _shownId = choice.substring(5));
    }
    if (choice == 'compare' && shown != null) {
      await pushPage<void>(
          context, (_) => ComparePage(list: list, first: shown));
      return;
    }
    if (choice == 'new') return list.createFromTemplate();
    if (choice == 'manage') widget.onAllHouses();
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
                tooltip: tr3('发出去', 'Жіберу', 'Отправить', 'Send out',
                    ky: 'Жөнөтүү', uz: 'Yuborish'),
                style: IconButton.styleFrom(
                    minimumSize: const Size(52, 52),
                    side: BorderSide(color: t.line)),
                onPressed: () => list.open(entry, tab: 'send'),
                icon: const Icon(YIcons.share)),
          ])),
      // What the house costs, what to look at, what others said: three
      // figures side by side, each opening its page.
      Padding(
          padding: const EdgeInsets.fromLTRB(
              YSpace.gutter - 8, YSpace.sm, YSpace.gutter - 8, YSpace.md),
          child: IntrinsicHeight(
              child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                Expanded(
                    flex: 4,
                    child: _Figure(
                        key: const Key('home-price'),
                        value: total == null
                            ? '—'
                            : '≈ ${shortAmount(total)} ${currencySymbol(e!.currency)}',
                        label: tr3('造价', 'Құны', 'Стоимость', 'Cost',
                            ky: 'Наркы', uz: 'Narxi'),
                        onTap: () => list.open(entry, tab: 'cost'))),
                VerticalDivider(width: 1, color: t.line, indent: 8, endIndent: 8),
                Expanded(
                    flex: 3,
                    child: _Figure(
                        key: const Key('home-issues'),
                        value: issues == null ? '—' : '$issues',
                        label: tr3('处要看', 'қарау керек', 'проверить',
                            'to look at',
                            ky: 'кароо керек', uz: 'koʻrish kerak'),
                        hot: f != null && f.crit > 0,
                        onTap: () => list.open(entry, tab: 'iss'))),
                VerticalDivider(width: 1, color: t.line, indent: 8, endIndent: 8),
                // What others said, once it is out; before that, the way
                // to ask.
                Expanded(
                    flex: 3,
                    child: post != null
                        ? _Figure(
                            key: const Key('home-reviews'),
                            value: '${post.commentCount}',
                            label: tr3('条点评', 'пікір', 'отзывы', 'reviews',
                                ky: 'пикир', uz: 'fikr'),
                            onTap: () => pushPage<void>(
                                context,
                                (_) => pageFor(ToCritiques(post,
                                    onEdit: () => list.open(entry)))))
                        : _Figure(
                            key: const Key('home-ask'),
                            value: '+',
                            label: tr3('问问大家', 'Сұрау', 'Спросить',
                                'Ask others',
                                ky: 'Суроо', uz: 'Soʻrash'),
                            onTap: () => pushPage<void>(context,
                                (_) => pageFor(ToPublishPost(entry))))),
              ]))),
      if (others.isNotEmpty) ...[
        Divider(
            height: 1,
            indent: YSpace.gutter,
            endIndent: YSpace.gutter,
            color: t.line),
        const SizedBox(height: YSpace.sm),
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

/// One figure under the house, with what it counts; a tap opens it.
class _Figure extends StatelessWidget {
  const _Figure(
      {super.key,
      required this.value,
      required this.label,
      required this.onTap,
      this.hot = false});
  final String value;
  final String label;
  final bool hot;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    return Semantics(
        button: true,
        label: '$value $label',
        excludeSemantics: true,
        child: InkWell(
            borderRadius: BorderRadius.circular(YRadius.control),
            onTap: onTap,
            child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      // A long amount shrinks to fit its column.
                      FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.centerStart,
                          child: Text(value,
                              maxLines: 1,
                              style: YText.title.copyWith(
                                  color: hot ? t.crit : t.ink,
                                  fontFeatures: YText.tabular))),
                      Text(label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: YText.caption.copyWith(color: t.muted)),
                    ]))));
  }
}

/// Another of my designs: its drawing, name and size; a tap shows it
/// above in place of the one there.
class _Other extends StatelessWidget {
  const _Other(
      {super.key, required this.entry, required this.onTap, this.on = false});
  final ProjectEntry entry;
  final VoidCallback onTap;

  /// The one shown now, checked in the list of them all.
  final bool on;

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
              if (on) Icon(YIcons.check, size: 22, color: t.accent),
            ])));
  }
}

/// No house yet: plans where the house will stand, and the ways to begin.
class _Start extends StatelessWidget {
  const _Start({required this.list});
  final DesignList list;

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
              // The questions first: how big, how many floors and rooms.
              onPressed: () => list.createFromTemplate('wizard'),
              child: Text(tr3('开始设计', 'Жобалауды бастау',
                  'Начать проект', 'Start designing',
                  ky: 'Долбоорду баштоо', uz: 'Loyihani boshlash'))),
          Align(
              child: TextButton(
                  key: const Key('home-more'),
                  onPressed: list.createFromTemplate,
                  child: Text(tr3('其它方式', 'Басқа жолдар', 'Другие способы',
                      'Other ways',
                      ky: 'Башка жолдор', uz: 'Boshqa yoʻllar')))),
        ]));
  }
}

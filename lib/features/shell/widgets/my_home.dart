import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:yusal/constant/theme.dart';
import 'package:yusal/features/backup/page.dart' show PlatformReload;
import 'package:yusal/features/backup/repository/backup_repository.dart';
import 'package:yusal/features/backup/state/account_houses.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/repository/price_repository.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';
import 'package:yusal/features/editor/engine/render3d/house_still.dart';
import 'package:yusal/features/editor/engine/render3d/scene_view.dart';
import 'package:yusal/features/projects/pages/house_home.dart';
import 'package:yusal/features/editor/util/next_step.dart';
import 'package:yusal/features/editor/widgets/plan_fan.dart';
import 'package:yusal/features/me/state/me.dart';
import 'package:yusal/features/notices/page.dart';
import 'package:yusal/features/projects/page.dart' show SignInForHouses;
import 'package:yusal/features/shared/model/models.dart';
import 'package:yusal/features/shared/state/session.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/shared/motion/motion.dart';
import 'package:yusal/features/shared/ui/fit_middle.dart';
import 'package:yusal/features/shared/ui/routes.dart';
import 'package:yusal/features/shared/ui/scope.dart';
import 'package:yusal/features/shared/ui/shell_nav.dart';
import 'package:yusal/features/shared/ui/components.dart';
import 'package:yusal/features/shared/ui/widgets.dart';
import 'package:yusal/features/shell/widgets/compare.dart';
import 'package:yusal/features/shell/widgets/my_house.dart';
import 'package:yusal/localization/l10n.dart';
import 'package:yusal/service/firebase_setup.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/storage/next_step_later.dart';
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

  /// The houses side by side; a little of the next shows at the edge.
  /// Between two cards, and how far one keeps from its page's sides.
  static const _gap = 4.0;
  static const _maxWidth = 560.0;

  /// The house is still a picture at this height; on a phone too small for
  /// it the page scrolls.
  static const _leastPicture = 120.0;

  /// The card in the middle stands on the page's own margins, whatever the
  /// width; the next one shows beside it.
  late PageController _pages;
  double? _share;

  /// Past the last house, on the card that starts another.
  bool _onNew = false;

  /// The house worked out once per design, for the figures.
  HouseDocument? _of;
  PriceBook? _book;
  HouseFigures? _figures;

  /// The steps left for later, once read; no step shows before that.
  Map<String, ({String step, DateTime until})>? _later;

  Session? _session;

  @override
  void initState() {
    super.initState();
    NextStepLater.read().then((later) {
      if (mounted) setState(() => _later = later);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final width = math.min(MediaQuery.sizeOf(context).width, _maxWidth);
    final share = 1 - 2 * (YSpace.gutter - _gap) / width;
    if (share != _share) {
      final old = _share == null ? null : _pages;
      _pages = PageController(
          viewportFraction: share,
          initialPage:
              old != null && old.hasClients ? old.page?.round() ?? 0 : 0);
      _share = share;
      if (old != null) {
        // Still held by the view until it has taken the new one.
        WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
      }
    }
    final session = ref.read(sessionProvider);
    if (identical(session, _session)) return;
    _session?.changes.removeListener(_changed);
    _session = session..changes.addListener(_changed);
  }

  @override
  void dispose() {
    _session?.changes.removeListener(_changed);
    _pages.dispose();
    super.dispose();
  }

  /// Something was published, commented or taken down: count again.
  void _changed() {
    if (mounted) ref.invalidate(myPostsProvider);
  }

  void _read(HouseDocument doc) {
    final book = priceBookOf(ref, doc.extras.cost, languageCurrency);
    if (identical(doc, _of) && identical(book, _book)) return;
    _of = doc;
    _book = book;
    _figures = HouseFigures.of(doc, book: book);
  }

  /// What to do next in [entry]'s design, unless it was left for later.
  NextStep? _next(ProjectEntry entry) {
    final later = _later;
    final next = _figures?.next;
    if (later == null || next == null) return null;
    final left = later[entry.id];
    return left != null &&
            left.step == next.id &&
            left.until.isAfter(DateTime.now())
        ? null
        : next;
  }

  void _leave(ProjectEntry entry, NextStep next) {
    Haptic.tap();
    final later = {
      ...?_later,
      entry.id: (step: next.id, until: DateTime.now().add(NextStepLater.rest)),
    };
    setState(() => _later = later);
    NextStepLater.write(later);
  }

  @override
  Widget build(BuildContext context) {
    watchLang(context);
    final list = widget.list;
    final pad = MediaQuery.paddingOf(context);
    final projects = list.projects;
    final entry = projects.where((p) => p.id == _shownId).firstOrNull ??
        projects.firstOrNull;
    final shown = entry == null ? 0 : projects.indexOf(entry);
    // After a delete, or a choice made elsewhere, the pages follow.
    if (!_onNew && _pages.hasClients && (_pages.page?.round() ?? 0) != shown) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _pages.hasClients && !_onNew) _pages.jumpToPage(shown);
      });
    }
    // The page stays where it is: the houses pass sideways, and what is
    // under them is about the one in the middle.
    return Scaffold(
        body: MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.3,
            child: Padding(
                padding: EdgeInsets.only(top: pad.top, bottom: pad.bottom + 8),
                child: Center(
                    child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: _maxWidth),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const _Header(),
                              if (list.loaded && entry != null)
                                Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: YSpace.gutter),
                                    child: _AccountHouses(list: list)),
                              if (!list.loaded)
                                const Spacer()
                              else if (entry == null)
                                Expanded(
                                    child: SingleChildScrollView(
                                        child: _Start(list: list)))
                              else ...[
                                Expanded(
                                    child: LayoutBuilder(
                                        builder:
                                            (context, room) =>
                                                SingleChildScrollView(
                                                    primary: false,
                                                    child: FitMiddle(
                                                        high: room.maxHeight,
                                                        least: _leastPicture,
                                                        children: [
                                                          const SizedBox
                                                              .shrink(),
                                                          PageView.builder(
                                                              key: const Key(
                                                                  'home-pages'),
                                                              controller:
                                                                  _pages,
                                                              physics:
                                                                  const AccordionPagePhysics(),
                                                              // The next house is drawn before it
                                                              // is reached.
                                                              allowImplicitScrolling:
                                                                  true,
                                                              itemCount: projects.length +
                                                                  1,
                                                              onPageChanged:
                                                                  (i) {
                                                                Haptic.tick();
                                                                setState(() {
                                                                  _onNew = i >=
                                                                      projects
                                                                          .length;
                                                                  if (!_onNew) {
                                                                    _shownId =
                                                                        projects[i]
                                                                            .id;
                                                                  }
                                                                });
                                                              },
                                                              itemBuilder: (context, i) => AccordionPage(
                                                                  controller:
                                                                      _pages,
                                                                  index: i,
                                                                  child: Padding(
                                                                      padding: const EdgeInsets
                                                                          .fromLTRB(
                                                                          _gap,
                                                                          YSpace
                                                                              .sm,
                                                                          _gap,
                                                                          0),
                                                                      child: i >= projects.length
                                                                          ? _newCard(
                                                                              context)
                                                                          : _card(
                                                                              context,
                                                                              projects[i],
                                                                              !_onNew && projects[i].id == entry.id)))),
                                                          Column(
                                                              crossAxisAlignment:
                                                                  CrossAxisAlignment
                                                                      .stretch,
                                                              children: [
                                                                _Dots(
                                                                    count: projects
                                                                            .length +
                                                                        1,
                                                                    at: _onNew
                                                                        ? projects
                                                                            .length
                                                                        : shown),
                                                                // What is said of one house goes before
                                                                // what is said of the next comes.
                                                                AnimatedBuilder(
                                                                    animation:
                                                                        _pages,
                                                                    builder:
                                                                        (context,
                                                                            child) {
                                                                      final at =
                                                                          _pages
                                                                              .pageOr(0);
                                                                      return Opacity(
                                                                          opacity: Motion.reduced(context)
                                                                              ? 1
                                                                              : 1 - 2 * (at - at.roundToDouble()).abs(),
                                                                          child: child);
                                                                    },
                                                                    // Both are laid out, the one not
                                                                    // shown kept invisible: what is under
                                                                    // the cards is as tall for a house as
                                                                    // for a new one, so the cards keep
                                                                    // their height through the swipe.
                                                                    child: Stack(
                                                                        children: [
                                                                          _shownIf(
                                                                              !_onNew,
                                                                              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                                                                                _read0(entry),
                                                                                ..._house(context, entry),
                                                                              ])),
                                                                          _shownIf(
                                                                              _onNew,
                                                                              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _newHouse(context))),
                                                                        ])),
                                                              ]),
                                                        ])))),
                              ],
                            ]))))));
  }

  /// [child] where [shown], else only the room it takes.
  static Widget _shownIf(bool shown, Widget child) => Visibility(
      visible: shown,
      maintainState: true,
      maintainAnimation: true,
      maintainSize: true,
      child: child);

  /// Works the shown house out before its figures are read.
  Widget _read0(ProjectEntry entry) {
    _read(entry.document);
    return const SizedBox.shrink();
  }

  /// One house on its card, as it will stand: the same picture in the
  /// middle and at the side, so nothing changes as they pass.
  Widget _card(BuildContext context, ProjectEntry entry, bool current) {
    final t = YTokens.of(context);
    final preview = entry.preview;
    return Semantics(
        button: true,
        label: entry.document.meta.name,
        child: Material(
            key: Key('home-house-${entry.id}'),
            color: t.surface,
            borderRadius: BorderRadius.circular(YRadius.sheet),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
                onTap: current
                    ? () => widget.list.open(entry, tab: 'ext')
                    : () => _pages.animateToPage(
                        widget.list.projects.indexOf(entry),
                        duration: Motion.enter,
                        curve: Curves.easeOutCubic),
                onLongPress: () {
                  Haptic.thud();
                  _menu(entry);
                },
                child: Stack(fit: StackFit.expand, children: [
                  HouseStill(
                      doc: entry.document,
                      settings: SceneSettings(dark: t.dark),
                      empty: preview == null
                          ? const SizedBox.shrink()
                          : Padding(
                              padding: const EdgeInsets.all(28),
                              child: Image.memory(imageBytes(preview),
                                  fit: BoxFit.contain,
                                  excludeFromSemantics: true))),
                  PositionedDirectional(
                      top: 6,
                      end: 6,
                      child: IconButton(
                          key: Key('home-more-${entry.id}'),
                          tooltip: tr3('更多', 'Тағы', 'Ещё', 'More',
                              ky: 'Дагы', uz: 'Yana'),
                          onPressed: () => _menu(entry),
                          icon: const Icon(YIcons.more))),
                ]))));
  }

  /// After the last house: the next one.
  Widget _newCard(BuildContext context) {
    final t = YTokens.of(context);
    return Material(
        key: const Key('home-new-card'),
        color: t.surface,
        borderRadius: BorderRadius.circular(YRadius.sheet),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
            onTap: () => widget.list.createFromTemplate('wizard'),
            child: const Center(child: PlanFan(scale: 1.2))));
  }

  List<Widget> _newHouse(BuildContext context) {
    final t = YTokens.of(context);
    final list = widget.list;
    return [
      Padding(
          padding: const EdgeInsets.fromLTRB(
              YSpace.gutter, YSpace.md, YSpace.gutter, 0),
          child: Text(
              tr3('新的房子', 'Жаңа үй', 'Новый дом', 'A new house',
                  ky: 'Жаңы үй', uz: 'Yangi uy'),
              style: YText.heading.copyWith(color: t.ink))),
      Padding(
          padding: const EdgeInsets.fromLTRB(
              YSpace.gutter, YSpace.lg, YSpace.gutter, 0),
          child: FilledButton(
              key: const Key('home-new'),
              style: FilledButton.styleFrom(minimumSize: const Size(0, 52)),
              onPressed: () => list.createFromTemplate('wizard'),
              child: Text(tr3('开始设计', 'Жобалауды бастау', 'Начать проект',
                  'Start designing',
                  ky: 'Долбоорду баштоо', uz: 'Loyihani boshlash')))),
      Align(
          child: TextButton(
              key: const Key('home-more'),
              onPressed: list.createFromTemplate,
              child: Text(tr3(
                  '其它方式', 'Басқа жолдар', 'Другие способы', 'Other ways',
                  ky: 'Башка жолдор', uz: 'Boshqa yoʻllar')))),
    ];
  }

  /// What can be done with one house, on a menu under it: a long press,
  /// or its ⋯.
  Future<void> _menu(ProjectEntry entry) async {
    final list = widget.list;
    final several = list.projects.length > 1;
    final preview = entry.preview;
    final choice = await showGeneralDialog<String>(
        context: context,
        barrierDismissible: true,
        barrierLabel:
            MaterialLocalizations.of(context).modalBarrierDismissLabel,
        barrierColor: YTokens.of(context).scrim,
        transitionDuration:
            Motion.reduced(context) ? Duration.zero : Motion.enter,
        transitionBuilder: (context, a, _, child) => FadeTransition(
            opacity: a,
            child: ScaleTransition(
                scale: CurvedAnimation(parent: a, curve: Curves.easeOutBack)
                    .drive(Tween(begin: 0.94, end: 1.0)),
                child: child)),
        pageBuilder: (context, a1, a2) {
          final t = YTokens.of(context);
          Widget row(String key, IconData icon, String text,
                  {bool danger = false, bool last = false}) =>
              InkWell(
                  key: Key('house-$key'),
                  onTap: () => Navigator.pop(context, key),
                  child: Container(
                      constraints: const BoxConstraints(minHeight: 50),
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      decoration: BoxDecoration(
                          border: last
                              ? null
                              : Border(bottom: BorderSide(color: t.line))),
                      child: Row(children: [
                        Expanded(
                            child: Text(text,
                                style: YText.bodyStrong
                                    .copyWith(color: danger ? t.crit : t.ink))),
                        Icon(icon, size: 20, color: danger ? t.crit : t.ink),
                      ])));
          return SafeArea(
              child: Center(
                  child: SingleChildScrollView(
                      padding: const EdgeInsets.all(YSpace.gutter),
                      child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 320),
                          child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Material(
                                    color: t.surface,
                                    elevation: 12,
                                    shadowColor: t.shadow,
                                    borderRadius:
                                        BorderRadius.circular(YRadius.sheet),
                                    clipBehavior: Clip.antiAlias,
                                    child: AspectRatio(
                                        aspectRatio: 1.05,
                                        child: Stack(children: [
                                          if (preview != null)
                                            Positioned.fill(
                                                child: Padding(
                                                    padding:
                                                        const EdgeInsets.all(
                                                            28),
                                                    child: Image.memory(
                                                        imageBytes(preview),
                                                        fit: BoxFit.contain,
                                                        excludeFromSemantics:
                                                            true))),
                                          PositionedDirectional(
                                              start: 16,
                                              end: 16,
                                              bottom: 12,
                                              child: Text(
                                                  entry.document.meta.name,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: YText.bodyStrong
                                                      .copyWith(color: t.ink))),
                                        ]))),
                                const SizedBox(height: 12),
                                SizedBox(
                                    width: 250,
                                    child: Material(
                                        color: t.card,
                                        elevation: 8,
                                        shadowColor: t.shadow,
                                        borderRadius: BorderRadius.circular(
                                            YRadius.bubble),
                                        clipBehavior: Clip.antiAlias,
                                        child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              row(
                                                  'rename',
                                                  YIcons.edit,
                                                  tr3('改名', 'Атауын өзгерту',
                                                      'Переименовать', 'Rename',
                                                      ky: 'Атын өзгөртүү',
                                                      uz: 'Nomini oʻzgartirish')),
                                              row(
                                                  'copy',
                                                  YIcons.copy,
                                                  tr3(
                                                      '复制一份',
                                                      'Көшірме жасау',
                                                      'Сделать копию',
                                                      'Make a copy',
                                                      ky: 'Көчүрмө жасоо',
                                                      uz: 'Nusxa olish')),
                                              if (several)
                                                row(
                                                    'compare',
                                                    YIcons.swap,
                                                    tr3(
                                                        '和另一套并排比',
                                                        'Қатар салыстыру',
                                                        'Сравнить рядом',
                                                        'Compare side by side',
                                                        ky: 'Катар салыштыруу',
                                                        uz: 'Yonma-yon solishtirish')),
                                              if (several)
                                                row(
                                                    'all',
                                                    YIcons.grid,
                                                    tr3(
                                                        '排顺序',
                                                        'Ретін өзгерту',
                                                        'Изменить порядок',
                                                        'Arrange',
                                                        ky: 'Тартибин өзгөртүү',
                                                        uz: 'Tartiblash')),
                                              row('delete', YIcons.delete,
                                                  deleteText,
                                                  danger: true, last: true),
                                            ]))),
                              ])))));
        });
    if (choice == null || !mounted) return;
    switch (choice) {
      case 'rename':
        final name = await askText(
            context,
            tr3('改名', 'Атауын өзгерту', 'Переименовать', 'Rename',
                ky: 'Атын өзгөртүү', uz: 'Nomini oʻzgartirish'),
            initial: entry.document.meta.name,
            lines: 1,
            maxLength: maxHouseName);
        if (name != null) await list.rename(entry, name);
      case 'copy':
        await list.duplicate(entry);
      case 'compare':
        await pushPage<void>(
            context, (_) => ComparePage(list: list, first: entry));
      case 'all':
        widget.onAllHouses();
      case 'delete':
        await list.delete(entry, undo: true);
    }
  }

  List<Widget> _house(BuildContext context, ProjectEntry entry) {
    final t = YTokens.of(context);
    final list = widget.list;
    final f = _figures;
    final e = f?.estimate;
    final total = e == null || e.total <= 0 ? null : e.total;
    final issues = f == null ? null : f.crit + f.warn;
    final next = _next(entry);
    // Signed out, or offline: no reviews to count, the way to ask stays.
    final posts = switch (ref.watch(myPostsProvider)) {
      AsyncData(:final value) => value,
      _ => const <HousePost>[],
    };
    final post = posts.where((p) => p.projectId == entry.id).firstOrNull;
    return [
      // Which house this is; the page's title says only whose they are.
      Padding(
          padding: const EdgeInsets.fromLTRB(
              YSpace.gutter, YSpace.md, YSpace.gutter, 0),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(entry.document.meta.name,
                key: const Key('home-name'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: YText.heading.copyWith(color: t.ink)),
            Text(sizeLine(entry.document),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: YText.label
                    .copyWith(color: t.muted, fontFeatures: YText.tabular)),
          ])),
      // What the house costs, what to look at, what others said: three
      // figures side by side, each opening its page.
      Padding(
          padding: const EdgeInsets.fromLTRB(
              YSpace.gutter - 8, YSpace.sm, YSpace.gutter - 8, 0),
          child: FigureRow(flex: const [
            4,
            3,
            3
          ], children: [
            Figure(
                key: const Key('home-price'),
                value: total == null
                    ? '—'
                    : '≈\u00a0${e!.examplesInTotal ? roughFigures(total) : shortAmount(total)}\u00a0${currencySymbol(e.currency)}',
                label: tr3('造价', 'Құны', 'Стоимость', 'Cost',
                    ky: 'Наркы', uz: 'Narxi'),
                onTap: () => list.open(entry, tab: 'cost')),
            Figure(
                key: const Key('home-issues'),
                value: issues == null ? '—' : '$issues',
                label: tr3('个问题', 'мәселе', 'замечаний', 'issues',
                    ky: 'маселе', uz: 'muammo'),
                hot: f != null && f.crit > 0,
                onTap: () => list.open(entry, tab: 'iss')),
            // What others said, once it is out; before that, the way to
            // ask.
            post != null
                ? Figure(
                    key: const Key('home-reviews'),
                    value: '${post.commentCount}',
                    label: tr3('条点评', 'пікір', 'отзывы', 'reviews',
                        ky: 'пикир', uz: 'fikr'),
                    onTap: () => pushPage<void>(
                        context,
                        (_) => pageFor(
                            ToCritiques(post, onEdit: () => list.open(entry)))))
                : Figure(
                    key: const Key('home-ask'),
                    icon: YIcons.chat,
                    value: '',
                    label: tr3('问问大家', 'Сұрау', 'Спросить', 'Ask others',
                        ky: 'Суроо', uz: 'Soʻrash'),
                    onTap: () => pushPage<void>(
                        context, (_) => pageFor(ToPublishPost(entry)))),
          ])),
      // Coming and going it makes its room, and the house gives way.
      AnimatedSize(
          duration: Motion.reduced(context) ? Duration.zero : Motion.base,
          curve: Motion.settle,
          alignment: Alignment.topCenter,
          child: next == null
              ? const SizedBox(width: double.infinity)
              : _NextStepCard(
                  next: next,
                  onLater: () => _leave(entry, next),
                  onStart: () => list.open(entry, tab: 'next'))),
      Padding(
          padding: const EdgeInsets.fromLTRB(
              YSpace.gutter, YSpace.md, YSpace.gutter, YSpace.sm),
          child: Row(children: [
            Expanded(
                child: FilledButton(
                    key: const Key('home-edit'),
                    style:
                        FilledButton.styleFrom(minimumSize: const Size(0, 52)),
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
    ];
  }
}

/// The one thing to do next in a design, and why.
class _NextStepCard extends StatelessWidget {
  const _NextStepCard(
      {required this.next, required this.onLater, required this.onStart});
  final NextStep next;
  final VoidCallback onLater;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    return Padding(
        padding: const EdgeInsets.fromLTRB(
            YSpace.gutter, YSpace.sm, YSpace.gutter, 0),
        child: Material(
            key: const Key('home-next'),
            color: t.surface,
            borderRadius: BorderRadius.circular(YRadius.bubble),
            child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 12, 8),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                          tr3(
                              '下一步：${next.title}',
                              'Келесі қадам: ${next.title}',
                              'Дальше: ${next.title}',
                              'Next: ${next.title}',
                              ky: 'Кийинки кадам: ${next.title}',
                              uz: 'Keyingi qadam: ${next.title}'),
                          key: const Key('home-next-title'),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: YText.bodyStrong.copyWith(color: t.ink)),
                      if (next.reason.isNotEmpty)
                        Text(next.reason,
                            key: const Key('home-next-reason'),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: YText.label.copyWith(color: t.muted)),
                      // Words too long for one line go one above the other.
                      Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: OverflowBar(
                              spacing: YSpace.xs,
                              overflowAlignment: OverflowBarAlignment.end,
                              children: [
                                TextButton(
                                    key: const Key('home-next-later'),
                                    style: TextButton.styleFrom(
                                        foregroundColor: t.muted),
                                    onPressed: onLater,
                                    child: Text(tr3(
                                        '稍后', 'Кейін', 'Позже', 'Later',
                                        ky: 'Кийин', uz: 'Keyinroq'))),
                                // The page's one orange button stays the
                                // design's own.
                                OutlinedButton(
                                    key: const Key('home-next-start'),
                                    style: OutlinedButton.styleFrom(
                                        backgroundColor: t.card),
                                    onPressed: onStart,
                                    child: Text(tr3(
                                        '开始', 'Бастау', 'Начать', 'Start',
                                        ky: 'Баштоо', uz: 'Boshlash'))),
                              ])),
                    ]))));
  }
}

/// The same on both tabs: where one is, and who, with what is new.
class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    return Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(
            YSpace.gutter, YSpace.sm, YSpace.md, 0),
        child: Row(children: [
          Expanded(
              child: Text(
                  tr3('我的房子', 'Үйлерім', 'Мои дома', 'My houses',
                      ky: 'Үйлөрүм', uz: 'Uylarim'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: display(size: 26, color: t.ink))),
          const MeButton(mark: UnreadBadge.new),
        ]));
  }
}

/// Which of the houses is in the middle.
class _Dots extends StatelessWidget {
  const _Dots({required this.count, required this.at});
  final int count;
  final int at;

  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    return ExcludeSemantics(
        child: Padding(
            padding: const EdgeInsets.only(top: YSpace.sm),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (var i = 0; i < count; i++)
                AnimatedContainer(
                    duration: Motion.fast,
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: i == at ? 18 : 6,
                    height: 6,
                    decoration: BoxDecoration(
                        color: i == at ? t.ink : t.line,
                        borderRadius: BorderRadius.circular(YRadius.pill))),
            ])));
  }
}

/// Width, depth and floors: "10 × 13 м · 2 floors".
String sizeLine(HouseDocument doc) {
  String m(int mm) => dec((mm / 1000)
      .toStringAsFixed(mm % 1000 == 0 ? 0 : (mm % 100 == 0 ? 1 : 2)));
  final floors = doc.floors.length;
  return '${m(doc.footprint.width)} × ${m(doc.footprint.depth)} $unitM · ${switch (floors) {
    1 =>
      tr3('一层', 'бір қабат', '1 этаж', '1 floor', ky: '1 кабат', uz: '1 qavat'),
    2 => tr3('两层', 'екі қабат', '2 этажа', '2 floors',
        ky: '2 кабат', uz: '2 qavat'),
    final n => tr3('$n 层', '$n қабат', 'этажей: $n', 'floors: $n',
        ky: 'кабаттар: $n', uz: 'qavatlar: $n'),
  }}';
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
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (list.hiddenForAccount > 0 &&
              context.session.currentAccount == null) ...[
            SignInForHouses(count: list.hiddenForAccount),
            const SizedBox(height: YSpace.md),
          ],
          _AccountHouses(list: list),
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
              child: Text(tr3('开始设计', 'Жобалауды бастау', 'Начать проект',
                  'Start designing',
                  ky: 'Долбоорду баштоо', uz: 'Loyihani boshlash'))),
          Align(
              child: TextButton(
                  key: const Key('home-more'),
                  onPressed: list.createFromTemplate,
                  child: Text(tr3(
                      '其它方式', 'Басқа жолдар', 'Другие способы', 'Other ways',
                      ky: 'Башка жолдор', uz: 'Boshqa yoʻllar')))),
        ]));
  }
}

/// Houses kept in the account that are not on this phone yet: how many, and
/// one tap to have them here. Takes no room when there are none.
class _AccountHouses extends ConsumerStatefulWidget {
  const _AccountHouses({required this.list});
  final DesignList list;

  @override
  ConsumerState<_AccountHouses> createState() => _AccountHousesState();
}

class _AccountHousesState extends ConsumerState<_AccountHouses> {
  Session? _session;
  late final AppLifecycleListener _back;

  @override
  void initState() {
    super.initState();
    // Asked without a network, it is asked again on the way back.
    _back = AppLifecycleListener(onResume: () {
      final me = _session?.currentAccount?.id;
      if (me != null && ref.read(accountHousesProvider(me)).hasError) _again();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final session = ref.read(sessionProvider);
    if (identical(session, _session)) return;
    _session?.changes.removeListener(_again);
    _session = session..changes.addListener(_again);
  }

  @override
  void dispose() {
    _back.dispose();
    _session?.changes.removeListener(_again);
    super.dispose();
  }

  /// Signed in or out, or something was written: what is there is read anew.
  void _again() {
    if (!mounted) return;
    ref.invalidate(accountHousesProvider);
    setState(() {});
  }

  Future<void> _bring(String me, List<BackupRecord> houses) async {
    final reload = PlatformReload.of(context);
    final backups = ref.read(backupRepositoryProvider);
    final store = context.projectStore;
    String? problem;
    await attempt(context, () async {
      try {
        problem = await bringHouses(backups, store, houses, account: me);
      } on StorageFailure catch (e, s) {
        FirebaseSetup.report(e, s, where: 'home.bring_houses');
        if (!mounted) return;
        toast(
            context,
            tr3('没能保存，请检查存储空间', 'Сақталмады, жадты тексеріңіз',
                'Не удалось сохранить. Проверьте место',
                "Couldn't save. Check storage space",
                ky: 'Сакталган жок. Эстутумду текшериңиз',
                uz: 'Saqlanmadi. Xotirani tekshiring'));
      }
    });
    reload?.bump();
    if (!mounted) return;
    if (problem case final code?) toast(context, corruptReason(code));
    ref.invalidate(accountHousesProvider);
  }

  @override
  Widget build(BuildContext context) {
    final me = _session?.currentAccount?.id;
    if (me == null) return const SizedBox.shrink();
    final list = widget.list;
    final here = {
      for (final p in list.projects) p.id,
      for (final p in list.trash) p.id,
      ...list.corruptProjects.keys,
    };
    // Not read yet, or no network: nothing is said of what is not known.
    final houses = [
      for (final b in ref.watch(accountHousesProvider(me)).valueOrNull ??
          const <BackupRecord>[])
        if (!here.contains(b.projectId)) b
    ];
    if (houses.isEmpty) return const SizedBox.shrink();
    final t = YTokens.of(context);
    final n = houses.length;
    return Padding(
        key: const Key('account-houses'),
        padding: const EdgeInsets.only(top: YSpace.sm, bottom: YSpace.md),
        child: YCard(
            color: t.surface,
            padding: const EdgeInsets.fromLTRB(
                YSpace.lg, YSpace.sm, YSpace.sm, YSpace.sm),
            child: Row(children: [
              Expanded(
                  child: Text(
                      list.projects.isEmpty
                          ? tr3(
                              '账号里有 $n 栋房子',
                              'Аккаунтта $n үй бар',
                              'Домов в аккаунте: $n',
                              '$n ${n == 1 ? 'house' : 'houses'} in your account',
                              ky: 'Аккаунтта $n үй бар',
                              uz: 'Akkauntda $n ta uy bor')
                          : tr3(
                              '账号里还有 $n 栋房子',
                              'Аккаунтта тағы $n үй бар',
                              'В аккаунте ещё домов: $n',
                              '$n more ${n == 1 ? 'house' : 'houses'} in your account',
                              ky: 'Аккаунтта дагы $n үй бар',
                              uz: 'Akkauntda yana $n ta uy bor'),
                      style: YText.label)),
              const SizedBox(width: YSpace.sm),
              BusyButton(
                  key: const Key('account-houses-bring'),
                  expand: false,
                  outlined: true,
                  onPressed: () => _bring(me, houses),
                  label: tr3('取回', 'Жүктеу', 'Загрузить', 'Download',
                      ky: 'Жүктөө', uz: 'Yuklash')),
            ])));
  }
}

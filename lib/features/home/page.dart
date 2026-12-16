import 'dart:async';
import 'package:yusal/features/home/state/feed.dart';
import 'package:yusal/features/home/repository/post_repository.dart';
import 'package:flutter/material.dart';
import 'package:yusal/features/editor/widgets/plan_fan.dart';
import 'package:yusal/features/shared/ui/shell_nav.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/features/shared/model/models.dart';
import 'package:yusal/features/notices/page.dart';
import 'package:yusal/localization/l10n.dart';
import 'package:yusal/features/shared/ui/scope.dart';
import 'package:yusal/constant/theme.dart';
import 'package:yusal/features/shared/ui/components.dart';
import 'package:yusal/features/shared/ui/widgets.dart';
import 'package:yusal/features/shared/motion/motion.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import 'package:yusal/features/home/widgets/house_card.dart';
import 'package:yusal/features/home/widgets/discover.dart';
import 'package:yusal/features/home/widgets/critiques.dart';
import 'package:yusal/features/home/pages/post.dart';
import 'package:yusal/features/home/util/reuse.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/shared/brand/brand.dart';
import 'package:yusal/service/storage/ui_prefs.dart';

/// First tab: houses people designed, newest first. Look, like, rate,
/// comment, or start your own from one.
class HomePage extends StatefulWidget {
  const HomePage({super.key, this.onDesign, this.lead});

  /// What stands above the feed and scrolls away with it: on a phone, my
  /// own house. With it the page is the app's home, so the feed's bar
  /// names the section instead of showing the logo, and notices live in
  /// the shell's floating corner.
  final Widget? lead;

  /// Jumps to the design tab (the "design your own" call to action).
  final VoidCallback? onDesign;

  /// Phones choose between one large picture per row and two staggered
  /// columns; the choice outlives a switch of tab.
  static bool grid = false;

  /// Where the choice is kept on this phone.
  static const gridKey = 'feed_grid';
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  FeedFilter filter = const FeedFilter();

  /// Houses of the pages after the first, for the first page they follow
  /// ([_first], by identity: a reload or another filter starts over).
  List<HousePost>? _first;
  final _later = <HousePost>[];
  final _laterLiked = <String>{};
  int _pages = 1;
  bool _more = false;
  bool _loadingMore = false;

  FeedQuery get _query => (
        filter.region,
        filter.sort,
        filter.query,
        filter.openForBuilders,
        filter.askingFeedback,
        _retry,
        filter.tag
      );

  /// Fetches the next page when the list is within a screen of its end.
  Future<void> _loadMore() async {
    if (!_more || _loadingMore || _first == null) return;
    final first = _first;
    setState(() => _loadingMore = true);
    try {
      final (posts, liked, full) =
          await context.read(feedPageProvider((_query, _pages + 1)).future);
      if (!mounted || !identical(first, _first)) return;
      final seen = {for (final p in first!) p.id, for (final p in _later) p.id};
      setState(() {
        _pages++;
        _later.addAll([for (final p in posts) if (seen.add(p.id)) p]);
        _laterLiked.addAll(liked);
        _more = full;
      });
    } catch (_) {
      // The end of the list offers to try again; nothing is lost.
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }
  final search = TextEditingController();
  Timer? _searchTimer;

  /// The search field shows only when asked for: the region and sort
  /// pills already narrow a feed this size, and the field took the room
  /// of the first house.
  bool _searching = false;

  void _toggleSearch() {
    if (_searching && search.text.isNotEmpty) {
      // What was looked for is offered again next time.
      SearchSuggestions.remember(search.text);
      search.clear();
      searchChanged('');
    }
    setState(() => _searching = !_searching);
  }
  int _retry = 0;
  final _refresh = LiveRefresh();

  @override
  void initState() {
    super.initState();
    // The list or the grid, as this phone left it.
    UiPrefs.read(HomePage.gridKey).then((saved) {
      if (saved is bool && saved != HomePage.grid && mounted) {
        setState(() => HomePage.grid = saved);
      }
    });
  }

  final _pull = GlobalKey<BrandRefreshState>();
  final _scroll = ScrollController();

  bool _onScroll(ScrollUpdateNotification n) {
    if (n.metrics.axis != Axis.vertical || n.metrics.outOfRange) return false;
    if (n.metrics.extentAfter < 700) _loadMore();
    return false;
  }

  /// The logo is the way back to the newest houses: one crisp tap under
  /// the finger, the feed returns to its top and reloads under the same
  /// mark a pull shows.
  void _logoTapped() {
    Haptic.tap();
    if (_scroll.hasClients && _scroll.offset > 0) {
      if (Motion.reduced(context)) {
        _scroll.jumpTo(0);
      } else {
        unawaited(_scroll.animateTo(0,
            duration: Motion.base, curve: Motion.settle));
      }
    }
    unawaited(_pull.currentState?.refresh());
  }

  void searchChanged(String value) {
    _searchTimer?.cancel();
    _searchTimer = Timer(const Duration(milliseconds: 300), () {
      if (!mounted) return;
      setState(() => filter = FeedFilter(
          region: filter.region,
          sort: filter.sort,
          openForBuilders: filter.openForBuilders,
          askingFeedback: filter.askingFeedback,
          tag: filter.tag,
          query: value.trim()));
    });
  }

  @override
  void dispose() {
    _searchTimer?.cancel();
    _scroll.dispose();
    search.dispose();
    super.dispose();
  }

  void set(FeedFilter f) {
    _searchTimer?.cancel();
    setState(() => filter = FeedFilter(
        region: f.region,
        sort: f.sort,
        openForBuilders: f.openForBuilders,
        askingFeedback: f.askingFeedback,
        tag: f.tag,
        query: search.text.trim()));
  }

  @override
  Widget build(BuildContext context) {
    watchLang(context);
    final barExtent =
        44 * MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.6) + 12;
    return Scaffold(
        body: SafeArea(
            // As the app's home the page runs to the bottom edge, under
            // the shell's floating controls; its last sliver keeps their
            // room.
            bottom: widget.lead == null,
            child: Center(
                child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1100),
                    child: BrandRefresh(
                        key: _pull,
                        onRefresh: _refresh.call,
                        edgeOffset: ExploreInset.of(context) + barExtent,
                        semanticsLabel: tr3(
                            '正在刷新', 'Жаңартылуда', 'Обновление', 'Refreshing',
                            ky: 'Жаңыланууда', uz: 'Yangilanmoqda'),
                        child: NotificationListener<ScrollUpdateNotification>(
                            onNotification: _onScroll,
                            child: FlipScope(child: CustomScrollView(
                            controller: _scroll,
                            physics: const AlwaysScrollableScrollPhysics(),
                            slivers: [
                              // Room for Discover's floating header.
                              SliverToBoxAdapter(
                                  child: SizedBox(
                                      height: ExploreInset.of(context))),
                              // A search is over the feed, so its results
                              // come to the top.
                              if (widget.lead != null && !_searching)
                                SliverToBoxAdapter(child: widget.lead),
                              // The logo and the page's three actions stay
                              // at the top while the feed scrolls.
                              SliverPersistentHeader(
                                  // Under my house it is a heading and
                                  // scrolls away: the top corners belong
                                  // to the floating profile and notices.
                                  pinned: widget.lead == null,
                                  delegate: _PinnedBar(
                                      extent: barExtent,
                                      child:
                                              Row(children: [
                                                Flexible(
                                                    fit: widget.lead == null
                                                        ? FlexFit.tight
                                                        : FlexFit.loose,
                                                    child: Align(
                                                        widthFactor:
                                                            widget.lead == null
                                                                ? null
                                                                : 1,
                                                        alignment: Alignment
                                                            .centerLeft,
                                                        child: Semantics(
                                                            button: true,
                                                            label: tr3('刷新', 'Жаңарту', 'Обновить', 'Refresh', ky: 'Жаңылоо', uz: 'Yangilash'),
                                                            child: Pressable(
                                                                tilt: false,
                                                                light: false,
                                                                child: GestureDetector(
                                                                key: const Key('explore-logo'),
                                                                behavior: HitTestBehavior.opaque,
                                                                onTap: _logoTapped,
                                                                child: Padding(
                                                                    padding: const EdgeInsets.symmetric(vertical: 9),
                                                                    child: widget.lead == null
                                                                        ? const YusalLogo(height: 26)
                                                                        // A long word at a large text size
                                                                        // shrinks to fit rather than lose
                                                                        // its end.
                                                                        : FittedBox(
                                                                            fit: BoxFit.scaleDown,
                                                                            child: Text(
                                                                                tr3('发现', 'Шолу', 'Обзор', 'Discover', ky: 'Ачылыштар', uz: 'Kashf qilish'),
                                                                                maxLines: 1,
                                                                                style: YText.title)))))))),
                                                // As the app's home the bar is only the
                                                // section's name: search and "+" are
                                                // the feed tab's own, on wide screens.
                                                if (widget.lead == null) ...[
                                                IconButton(
                                                    key: const Key(
                                                        'explore-search'),
                                                    tooltip: _searching
                                                        ? tr3('关闭搜索', 'Іздеуді жабу', 'Закрыть поиск', 'Close search', ky: 'Издөөнү жабуу', uz: 'Qidiruvni yopish')
                                                        : tr3('搜索', 'Іздеу', 'Поиск', 'Search', ky: 'Издөө', uz: 'Qidirish'),
                                                    icon: _searching
                                                        ? const Icon(
                                                            YIcons.close)
                                                        : const YusalIcon(
                                                            YIcon.search,
                                                            size: 24),
                                                    onPressed: _toggleSearch),
                                                IconButton(
                                                    key: const Key(
                                                        'explore-create'),
                                                    tooltip: tr3(
                                                        '新建设计',
                                                        'Жаңа жоба',
                                                        'Новый проект',
                                                        'New design',
                                                        ky: 'Жаңы долбоор',
                                                        uz: 'Yangi loyiha'),
                                                    icon: const YusalIcon(
                                                        YIcon.add,
                                                        size: 26),
                                                    // Starting from someone's
                                                    // house is "use this one"
                                                    // on its card, right here.
                                                    onPressed: widget.onDesign ??
                                                        () => ShellNav.maybeOf(
                                                                context)
                                                            ?.newDesign()),
                                                  const NoticesButton(),
                                                ],
                                              ]))),
                              SliverToBoxAdapter(
                                  child: Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                          20, 0, 20, 0),
                                      child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            if (_searching) ...[
                                              const SizedBox(height: 12),
                                              SearchField(
                                                controller: search,
                                                onChanged: searchChanged,
                                                autofocus: true,
                                                hint: tr3(
                                                    '搜索房子、地区',
                                                    'Үй не аймақ іздеу',
                                                    'Дом или район',
                                                    'House or district',
                                                    ky: 'Үй же район',
                                                    uz: 'Uy yoki tuman')),
                                              SearchSuggestions(
                                                  controller: search,
                                                  onPick: (title) {
                                                    search.value =
                                                        TextEditingValue(
                                                            text: title,
                                                            selection: TextSelection
                                                                .collapsed(
                                                                    offset: title
                                                                        .length));
                                                    SearchSuggestions.remember(
                                                        title);
                                                    set(filter);
                                                  }),
                                            ],
                                            const SizedBox(height: 4),
                                          ]))),
                              SliverPersistentHeader(
                                  pinned: true,
                                  delegate: _PinnedFilters(
                                      scale: MediaQuery.textScalerOf(context).scale(1),
                                      // The layout switch stays at the edge;
                                      // the pills scroll beside it.
                                      child: Row(children: [
                                        Expanded(child: SingleChildScrollView(
                                                scrollDirection:
                                                    Axis.horizontal,
                                                child: Row(children: [
                                                  Padding(
                                                      padding:
                                                          const EdgeInsets.only(
                                                              right: 8),
                                                      child: FilterPill(
                                                          key: const Key(
                                                              'feed-sort'),
                                                          icon: YIcons.sort,
                                                          label: feedSortName(
                                                              filter.sort),
                                                          selected: false,
                                                          menu: true,
                                                          onTap: () async {
                                                            final sort = await pickOne<
                                                                    FeedSort>(
                                                                context,
                                                                tr3(
                                                                    '排序',
                                                                    'Сұрыптау',
                                                                    'Сортировка',
                                                                    'Sort',
                                                                    ky:
                                                                        'Иреттөө',
                                                                    uz:
                                                                        'Saralash'),
                                                                [
                                                                  for (final s
                                                                      in FeedSort
                                                                          .values)
                                                                    (
                                                                      s,
                                                                      feedSortName(
                                                                          s)
                                                                    )
                                                                ],
                                                                selected: filter
                                                                    .sort);
                                                            if (sort != null &&
                                                                context
                                                                    .mounted) {
                                                              set(FeedFilter(
                                                                  region: filter
                                                                      .region,
                                                                  sort: sort,
                                                                  tag: filter.tag,
                                                                  openForBuilders:
                                                                      filter
                                                                          .openForBuilders,
                                                                  askingFeedback:
                                                                      filter
                                                                          .askingFeedback));
                                                            }
                                                          })),
                                                  FilterPill(
                                                      label: filter.region ==
                                                              null
                                                          ? tr3(
                                                              '地区',
                                                              'Аймақ',
                                                              'Район',
                                                              'District',
                                                              ky: 'Район',
                                                              uz: 'Tuman')
                                                          : regionName(
                                                              filter.region!),
                                                      selected:
                                                          filter.region != null,
                                                      icon: YIcons.location,
                                                      yicon: YIcon.location,
                                                      menu: true,
                                                      onTap: () async {
                                                        final r = await pickFilter<
                                                                String>(
                                                            context,
                                                            tr3(
                                                                '地区',
                                                                'Аймақ',
                                                                'Район',
                                                                'District',
                                                                ky: 'Район',
                                                                uz: 'Tuman'),
                                                            tr3('全部', 'Барлығы',
                                                                'Все', 'All',
                                                                ky: 'Баары',
                                                                uz: 'Hammasi'),
                                                            [
                                                              for (final c
                                                                  in regionCodes)
                                                                (
                                                                  c,
                                                                  regionName(c)
                                                                ),
                                                            ],
                                                            selected:
                                                                filter.region);
                                                        if (r != null &&
                                                            context.mounted) {
                                                          set(FeedFilter(
                                                              region: r.$1,
                                                              sort: filter.sort,
                                                              tag: filter.tag,
                                                              query:
                                                                  filter.query,
                                                              openForBuilders:
                                                                  filter
                                                                      .openForBuilders,
                                                              askingFeedback: filter
                                                                  .askingFeedback));
                                                        }
                                                      }),
                                                ]))),
                                                  if (MediaQuery.sizeOf(context)
                                                          .width <
                                                      700)
                                                    IconButton(
                                                        key: const Key(
                                                            'feed-layout'),
                                                        tooltip: HomePage.grid
                                                            ? tr3('大图列表', 'Тізім', 'Списком', 'Show as list', ky: 'Тизме', uz: 'Roʻyxat')
                                                            : tr3('两列瀑布流', 'Тор', 'Сеткой', 'Show as grid', ky: 'Тор', uz: 'Katak'),
                                                        icon: Icon(HomePage.grid
                                                            ? YIcons.list
                                                            : YIcons.grid),
                                                        onPressed: () {
                                                          setState(() =>
                                                              HomePage.grid =
                                                                  !HomePage.grid);
                                                          unawaited(UiPrefs.write(
                                                              HomePage.gridKey,
                                                              HomePage.grid));
                                                        }),
                                      ]))),
                              Live<FeedPage>(
                                  refresh: _refresh,
                                  provider: feedProvider((
                                    filter.region,
                                    filter.sort,
                                    filter.query,
                                    filter.openForBuilders,
                                    filter.askingFeedback,
                                    _retry,
                                    filter.tag
                                  )),
                                  error: (context, error) => SliverToBoxAdapter(
                                      child: Padding(
                                          padding: const EdgeInsets.all(20),
                                          child: EmptyState(
                                              icon: YIcons.offline,
                                              title: tr3(
                                                  '暂时无法加载房子',
                                                  'Үйлерді жүктеу мүмкін болмады',
                                                  'Не удалось загрузить дома',
                                                  "Couldn't load houses",
                                                  ky:
                                                      'Үйлөрдү жүктөө мүмкүн болбоду',
                                                  uz:
                                                      'Uylarni yuklab boʻlmadi'),
                                              action: OutlinedButton(
                                                  onPressed: () =>
                                                      setState(() => _retry++),
                                                  child: Text(tr3(
                                                      '重试', 'Қайталау', 'Повторить', 'Retry',
                                                      ky: 'Кайталоо',
                                                      uz: 'Qayta urinish')))))),
                                  loading: const SliverToBoxAdapter(
                                      child: SkeletonList(cover: 230, padding: EdgeInsets.fromLTRB(20, 16, 20, 0))),
                                  refreshError: (context, data, error, retry) => SliverMainAxisGroup(slivers: [
                                        SliverToBoxAdapter(
                                            child: Padding(
                                                padding:
                                                    const EdgeInsets.all(20),
                                                child: Wrap(
                                                    spacing: 12,
                                                    crossAxisAlignment:
                                                        WrapCrossAlignment
                                                            .center,
                                                    children: [
                                                      Text(tr3(
                                                          '刷新失败，正在显示上次结果',
                                                          'Жаңарту сәтсіз, алдыңғы нәтиже көрсетілді',
                                                          'Не удалось обновить. Показаны прошлые результаты.',
                                                          "Couldn't refresh. Showing the previous results.",
                                                          ky: 'Жаңылоо мүмкүн болбоду. Мурунку жыйынтыктар көрсөтүлүүдө.',
                                                          uz: 'Yangilab boʻlmadi. Oldingi natijalar koʻrsatilmoqda.')),
                                                      OutlinedButton(
                                                          onPressed: retry,
                                                          child: Text(tr3(
                                                              '重试',
                                                              'Қайталау',
                                                              'Повторить',
                                                              'Retry',
                                                              ky: 'Кайталоо',
                                                              uz: 'Qayta urinish')))
                                                    ]))),
                                        feed(context, data),
                                      ]),
                                  builder: feed),
                              if (widget.lead != null)
                                SliverToBoxAdapter(
                                    child: SizedBox(
                                        height: MediaQuery.paddingOf(context)
                                            .bottom)),
                            ]))))))));
  }

  Widget feed(BuildContext context, FeedPage data) {
    final wide = MediaQuery.sizeOf(context).width >= 700;

    if (!identical(_first, data.$1)) {
      // A new first page: the later ones belonged to the old one.
      _first = data.$1;
      _later.clear();
      _laterLiked.clear();
      _pages = 1;
      _more = data.$3;
    }
    final posts = [...data.$1, ..._later];
    final liked = {...data.$2, ..._laterLiked};
    if (posts.isEmpty) {
      return SliverToBoxAdapter(
          child: EmptyState(
              icon: YIcons.home,
              art: const PlanFan(),
              title: tr3('还没有符合条件的房子', 'Үй табылмады', 'Домов не найдено',
                  'No houses found',
                  ky: 'Үйлөр табылган жок', uz: 'Uylar topilmadi'),
              body: tr3(
                  '换个筛选，或者发布你自己的设计。',
                  'Сүзгіні өзгертіңіз.',
                  'Измените фильтр или опубликуйте свой проект.',
                  'Change the filter or publish your own design.',
                  ky: 'Чыпканы өзгөртүңүз же өз долбооруңузду жарыялаңыз.',
                  uz: 'Filtrni oʻzgartiring yoki oʻz loyihangizni eʼlon qiling.')));
    }
    void open(HousePost p) =>
        pushPage<void>(context, (_) => PostPage(postId: p.id, preview: p));
    final columns = wide
        ? (MediaQuery.sizeOf(context).width.clamp(0, 1100) /
                (340 * MediaQuery.textScalerOf(context).scale(1)))
            .ceil()
            .clamp(2, 4)
        : (HomePage.grid ? 2 : 1);
    // Staggered columns: every card as tall as its own picture and words,
    // the pictures in three heights so the rows never line up.
    double coverFor(HousePost p) =>
        (wide ? const [170.0, 230.0, 200.0] : const [120.0, 168.0, 144.0])[
            p.id.hashCode.abs() % 3];
    Widget card(HousePost p) => Flip(
        id: p.id,
        child: HouseCard(
        post: p,
        onComments: () => openCritiqueSheet(context, p),
        compact: columns > 1 && !wide,
        coverHeight: columns > 1 ? coverFor(p) : null,
        liked: liked.contains(p.id),
        onLike: (on) => attempt(context,
            () => context.read(postRepositoryProvider).setLike(p.id, on)),
        onReuse: () => startFromPost(context, p),
        onTap: () => open(p)));
    final padding = EdgeInsets.fromLTRB(
        20, 16, 20, 20 + MediaQuery.paddingOf(context).bottom);
    final picks = filter.query.isEmpty
        ? [for (final p in posts) if (p.featured) p]
        : const <HousePost>[];
    return SliverMainAxisGroup(slivers: [
      if (picks.isNotEmpty)
        SliverToBoxAdapter(child: FeaturedRail(posts: picks, onOpen: open)),
      if (columns > 1)
        SliverPadding(
            padding: padding,
            sliver: SliverMasonryGrid.count(
                crossAxisCount: columns,
                mainAxisSpacing: 24,
                crossAxisSpacing: wide ? 20 : 14,
                childCount: posts.length,
                itemBuilder: (context, i) => card(posts[i])))
      else
        SliverPadding(
            padding: padding,
            sliver: SliverList.separated(
                itemCount: posts.length,
                separatorBuilder: (_, __) => const SizedBox(height: 28),
                itemBuilder: (context, i) => card(posts[i]))),
      // More to come: the next page arrives as the list nears its end;
      // the button is for when that fetch failed.
      if (_more)
        SliverToBoxAdapter(
            child: Padding(
                key: const Key('feed-more'),
                padding: EdgeInsets.fromLTRB(
                    20, 0, 20, 24 + MediaQuery.paddingOf(context).bottom),
                child: _loadingMore
                    ? const SkeletonList(count: 1, cover: 120)
                    : Center(
                        child: TextButton(
                            onPressed: _loadMore,
                            child: Text(tr3('加载更多', 'Тағы жүктеу',
                                'Показать ещё', 'Load more',
                                ky: 'Дагы жүктөө', uz: 'Yana yuklash')))))),
    ]);
  }
}

/// The sort and district pills, kept under the status bar while the feed
/// scrolls beneath them on frosted glass.
class _PinnedFilters extends SliverPersistentHeaderDelegate {
  const _PinnedFilters({required this.child, required this.scale});
  final Widget child;
  final double scale;

  @override
  double get minExtent => 44 * scale.clamp(1.0, 1.6) + 20;
  @override
  double get maxExtent => minExtent;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool under) {
    final t = YTokens.of(context);
    // Pinned once any of it has scrolled under the top edge; the
    // framework's own flag only reports slivers pinned above this one.
    final overlaps = shrinkOffset > 0 || under;
    final bar = Container(
        alignment: AlignmentDirectional.centerStart,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        decoration: BoxDecoration(
            color: overlaps
                ? t.bg.withValues(alpha: glassAlpha(context, 0.72))
                : t.bg.withValues(alpha: 0),
            border: Border(
                bottom: BorderSide(
                    color: overlaps ? t.line : t.line.withValues(alpha: 0)))),
        child: child);
    // The same widgets whether pinned or not: swapping the wrappers when
    // the pills reach the top rebuilt the whole row from scratch, and its
    // own scroll and pills flashed back to their start. Its own layer, so
    // the feed's scrolling only moves it.
    return RepaintBoundary(
        child: ClipRect(child: Frost(sigma: 18, child: bar)));
  }

  @override
  bool shouldRebuild(_PinnedFilters old) => true;
}

/// The logo with search, new design and notices: always at the top, on the
/// page's own flat colour.
class _PinnedBar extends SliverPersistentHeaderDelegate {
  const _PinnedBar({required this.child, required this.extent});
  final Widget child;
  final double extent;

  @override
  double get minExtent => extent;
  @override
  double get maxExtent => extent;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool _) =>
      // Its own layer: the feed scrolling under it does not paint it again.
      RepaintBoundary(
          child: Container(
              color: YTokens.of(context).bg,
              alignment: Alignment.center,
              padding: const EdgeInsets.fromLTRB(20, 8, 12, 4),
              child: child));

  @override
  bool shouldRebuild(_PinnedBar old) => true;
}

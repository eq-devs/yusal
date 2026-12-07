import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/features/home/repository/post_repository.dart';
import 'package:yusal/features/shared/state/session.dart';
import 'package:yusal/constant/theme.dart';
import 'package:yusal/features/home/widgets/house_card.dart';
import 'package:yusal/features/editor/widgets/plan_viewer.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/shared/model/models.dart';
import 'package:yusal/features/shared/motion/motion.dart';
import 'package:yusal/features/shared/ui/surfaces.dart';
import 'package:yusal/features/shared/ui/widgets.dart';
import 'package:yusal/service/settings/settings.dart';

/// The editors' picks, one large picture at a time. A swipe settles on a
/// house, never between two; the picture inside each card trails the card
/// a little, and the dots under the row stretch toward the one in view.
class FeaturedRail extends StatefulWidget {
  const FeaturedRail({super.key, required this.posts, required this.onOpen});
  final List<HousePost> posts;
  final void Function(HousePost post) onOpen;

  /// More than this and the dots stop being readable at a glance.
  static const limit = 8;

  @override
  State<FeaturedRail> createState() => _FeaturedRailState();
}

class _FeaturedRailState extends State<FeaturedRail> {
  final _pages = PageController(viewportFraction: 0.86);

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  double get _page => _pages.hasClients && _pages.position.hasContentDimensions
      ? (_pages.page ?? 0)
      : 0;

  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    final posts = widget.posts.take(FeaturedRail.limit).toList();
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.6);
    final still = Motion.reduced(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
          child: Text(
              tr3('编辑精选', 'Редактор таңдауы', 'Выбор редакции',
                  "Editors' picks",
                  ky: 'Редактордун тандоосу', uz: 'Muharrir tanlovi'),
              style: display(size: YFont.heading, color: t.ink))),
      SizedBox(
          height: 176 + 58 * scale,
          child: PageView.builder(
              key: const Key('featured-rail'),
              controller: _pages,
              itemCount: posts.length,
              itemBuilder: (context, i) => AnimatedBuilder(
                  animation: _pages,
                  builder: (context, _) {
                    final delta = still ? 0.0 : (_page - i).clamp(-1.0, 1.0);
                    return Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: Transform.scale(
                            scale: 1 - delta.abs() * 0.05,
                            child: _FeaturedCard(
                                post: posts[i],
                                shift: delta * 28,
                                onTap: () => widget.onOpen(posts[i]))));
                  }))),
      if (posts.length > 1)
        Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Center(
                child: AnimatedBuilder(
                    animation: _pages,
                    builder: (context, _) => Semantics(
                        label: tr3(
                            '第 ${_page.round() + 1} 个，共 ${posts.length} 个',
                            '${posts.length} ішінен ${_page.round() + 1}',
                            '${_page.round() + 1} из ${posts.length}',
                            '${_page.round() + 1} of ${posts.length}',
                            ky: '${posts.length} ичинен ${_page.round() + 1}',
                            uz: '${posts.length} dan ${_page.round() + 1}'),
                        child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (var i = 0; i < posts.length; i++)
                                _dot(t, (1 - (_page - i).abs()).clamp(0.0, 1.0))
                            ]))))),
    ]);
  }

  /// A dot that grows into a short bar as its house comes into view.
  Widget _dot(YTokens t, double on) => Container(
      width: 6 + 14 * on,
      height: 6,
      margin: const EdgeInsets.symmetric(horizontal: 3),
      decoration: BoxDecoration(
          color: Color.lerp(t.faint, t.accent, on),
          borderRadius: BorderRadius.circular(YRadius.pill)));
}

class _FeaturedCard extends StatelessWidget {
  const _FeaturedCard(
      {required this.post, required this.shift, required this.onTap});
  final HousePost post;
  final double shift;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    final p = post;
    final radius = BorderRadius.circular(yRadius);
    return Semantics(
        button: true,
        label: p.title,
        child: Pressable(
            borderRadius: radius,
            child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onTap,
                child: GradientBorder(
                    borderRadius: radius,
                    child: ClipRRect(
                        borderRadius: radius,
                        child: ColoredBox(
                            color: t.card,
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Expanded(
                                      child: ClipRect(
                                          child: OverflowBox(
                                              maxWidth: double.infinity,
                                              child: Transform.translate(
                                                  offset: Offset(shift, 0),
                                                  child: LayoutBuilder(
                                                      builder: (context, c) =>
                                                          _picture(p)))))),
                                  Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                          14, 10, 14, 12),
                                      child: ExcludeSemantics(
                                          child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                            Text(p.title,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: display(
                                                    size: YFont.body,
                                                    color: t.ink)),
                                            Text(houseFacts(p),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                    color: t.muted,
                                                    fontSize: YFont.small)),
                                          ]))),
                                ])))))));
  }

  // Wider than its window by the parallax travel on both sides.
  Widget _picture(HousePost p) => Builder(
      builder: (context) => SizedBox(
          width: MediaQuery.sizeOf(context).width.clamp(280.0, 520.0),
          child: PostPicture(
              post: p,
              builder: (context, image, loading) => Cover(
                  icon: YIcons.home,
                  seed: p.id,
                  height: 240,
                  image: image,
                  child: image == null && !loading && p.snapshotId.isNotEmpty
                      ? PlanCover(snapshotId: p.snapshotId, postId: p.id)
                      : null))));
}

/// Three ways into Discover, laid out as a bento box: one large tile to
/// start a house, two small ones that narrow the feed.
class BentoEntries extends StatelessWidget {
  const BentoEntries(
      {super.key,
      required this.onDesign,
      required this.feedback,
      required this.builders,
      required this.onFeedback,
      required this.onBuilders});
  final VoidCallback? onDesign;
  final bool feedback;
  final bool builders;
  final VoidCallback onFeedback;
  final VoidCallback onBuilders;

  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    return IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(
          flex: 5,
          child: _Tile(
              key: const Key('bento-design'),
              onTap: onDesign,
              backdrop: true,
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const YusalIcon(YIcon.design, size: 30),
                    const SizedBox(height: 26),
                    Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                              tr3('从模板开始', 'Үлгіден бастау',
                                  'Начать с шаблона', 'Start from a template',
                                  ky: 'Үлгүдөн баштоо',
                                  uz: 'Andozadan boshlash'),
                              style:
                                  display(size: YFont.heading, color: t.ink)),
                          const SizedBox(height: 2),
                          Text(
                              tr3(
                                  '几分钟画出自己的家',
                                  'Үйіңізді бірнеше минутта сызыңыз',
                                  'Нарисуйте свой дом за несколько минут',
                                  'Draw your home in minutes',
                                  ky: 'Үйүңүздү бир нече мүнөттө чийиңиз',
                                  uz: 'Uyingizni bir necha daqiqada chizing'),
                              style: TextStyle(
                                  color: t.muted, fontSize: YFont.small)),
                        ]),
                  ]))),
      const SizedBox(width: 10),
      Expanded(
          flex: 4,
          child: Column(children: [
            Expanded(
                child: _Tile(
                    key: const Key('bento-feedback'),
                    onTap: onFeedback,
                    selected: feedback,
                    child: _small(
                        t,
                        YIcons.chat,
                        tr3('求点评的房子', 'Пікір сұрайтындар', 'Ждут отзывов',
                            'Asking for feedback',
                            ky: 'Пикир күткөндөр',
                            uz: 'Fikr kutayotganlar'),
                        feedback))),
            const SizedBox(height: 10),
            Expanded(
                child: _Tile(
                    key: const Key('bento-builders'),
                    onTap: onBuilders,
                    selected: builders,
                    child: _small(
                        t,
                        YIcons.tools,
                        tr3('在找施工队', 'Құрылысшы іздейді', 'Ищут строителей',
                            'Looking for builders',
                            ky: 'Куруучу издегендер',
                            uz: 'Quruvchi izlayotganlar'),
                        builders))),
          ])),
    ]));
  }

  Widget _small(YTokens t, IconData icon, String label, bool on) =>
      Row(children: [
        Icon(on ? YIcons.checkCircle : icon,
            size: 20, color: on ? t.accent : t.ink),
        const SizedBox(width: 10),
        Expanded(
            child: Text(label,
                style: TextStyle(
                    color: t.ink,
                    fontSize: YFont.label,
                    height: 1.25,
                    fontWeight: FontWeight.w600))),
      ]);
}

class _Tile extends StatelessWidget {
  const _Tile(
      {super.key,
      required this.child,
      required this.onTap,
      this.selected,
      this.backdrop = false});
  final Widget child;
  final VoidCallback? onTap;

  /// Null for a tile that goes somewhere; a filter tile says on or off.
  final bool? selected;
  final bool backdrop;

  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    final radius = BorderRadius.circular(yRadius);
    final body = Padding(padding: const EdgeInsets.all(16), child: child);
    return Semantics(
        button: true,
        selected: selected,
        child: Pressable(
            borderRadius: radius,
            child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onTap,
                child: AnimatedContainer(
                    duration: Motion.base,
                    constraints: const BoxConstraints(minHeight: 60),
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                        color: t.card,
                        borderRadius: radius,
                        border: Border.all(
                            color: selected == true ? t.accent : t.line,
                            width: selected == true ? 1.5 : 1)),
                    child: backdrop
                        ? AuroraBackdrop(
                            borderRadius: BorderRadius.zero,
                            strength: 0.7,
                            child: body)
                        : Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: body)))));
  }
}

/// What the search field offers under itself while it is being typed in:
/// with nothing typed, the last few searches; from two letters on, titles
/// of houses that contain them. A tap fills the field and searches.
class SearchSuggestions extends StatefulWidget {
  const SearchSuggestions(
      {super.key, required this.controller, required this.onPick});
  final TextEditingController controller;
  final ValueChanged<String> onPick;

  static const _key = 'recent-searches';

  /// Keeps [query] as the most recent search; the five latest are kept.
  static Future<void> remember(String query) async {
    final q = query.trim();
    if (q.runes.length < 2) return;
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(_key) ?? const [];
    await prefs.setStringList(
        _key, [q, ...list.where((s) => s != q)].take(5).toList());
  }

  @override
  State<SearchSuggestions> createState() => _SearchSuggestionsState();
}

class _SearchSuggestionsState extends State<SearchSuggestions> {
  List<String> _recent = const [];
  List<String> _titles = const [];
  String _asked = '';
  Timer? _wait;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_typed);
    SharedPreferences.getInstance().then((prefs) {
      if (!mounted) return;
      setState(() => _recent =
          prefs.getStringList(SearchSuggestions._key) ?? const []);
    });
  }

  void _typed() {
    final q = widget.controller.text.trim();
    if (q == _asked) return;
    _asked = q;
    _wait?.cancel();
    if (q.runes.length < 2) {
      setState(() => _titles = const []);
      return;
    }
    _wait = Timer(const Duration(milliseconds: 180), () async {
      final titles = await context.read(postRepositoryProvider).suggest(q);
      // An answer to letters since typed over is dropped.
      if (!mounted || q != _asked) return;
      setState(() => _titles = titles);
    });
  }

  @override
  void dispose() {
    _wait?.cancel();
    widget.controller.removeListener(_typed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    final typed = widget.controller.text.trim();
    final rows = typed.isEmpty
        ? _recent
        // The title already in the field needs no offer.
        : [for (final s in _titles) if (s != typed) s];
    if (rows.isEmpty) return const SizedBox.shrink();
    return Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Column(
            key: const Key('search-suggestions'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, row) in rows.take(6).indexed)
                Stagger(
                    index: i,
                    child: InkWell(
                        borderRadius: BorderRadius.circular(YRadius.row),
                        onTap: () => widget.onPick(row),
                        child: ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 44),
                            child: Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 8),
                                child: Row(children: [
                                  Icon(
                                      typed.isEmpty
                                          ? YIcons.clock
                                          : YIcons.search,
                                      size: 18,
                                      color: t.faint),
                                  const SizedBox(width: 10),
                                  Expanded(
                                      child: Text(row,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                              color: t.ink,
                                              fontSize: YFont.body))),
                                  Icon(YIcons.arrowNw,
                                      size: 16, color: t.faint),
                                ]))))),
            ]));
  }
}

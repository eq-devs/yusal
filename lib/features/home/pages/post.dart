import 'dart:async';

import 'package:yusal/features/home/repository/post_repository.dart';
import 'package:yusal/features/home/state/post.dart';
import 'package:flutter/material.dart';
import 'package:yusal/features/shared/ui/surfaces.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/features/shared/model/models.dart';
import 'package:yusal/features/shared/ui/components.dart';
import 'package:yusal/features/editor/widgets/plan_viewer.dart';
import 'package:yusal/localization/l10n.dart';
import 'package:yusal/features/shared/ui/links.dart';
import 'package:yusal/features/shared/ui/scope.dart';
import 'package:yusal/features/shared/ui/routes.dart';
import 'package:yusal/constant/theme.dart';
import 'package:yusal/features/shared/ui/widgets.dart';
import 'package:yusal/features/home/widgets/critiques.dart';
import 'package:yusal/features/home/widgets/house_card.dart';
import 'package:yusal/features/home/util/reuse.dart';
import 'package:yusal/features/shared/motion/motion.dart';
import 'package:yusal/features/trust/page.dart';
import 'package:yusal/features/shared/brand/yicon.dart';

/// One house: the plan, the facts, the story and what others think.
class PostPage extends ConsumerStatefulWidget {
  const PostPage(
      {super.key,
      required this.postId,
      this.preview,
      this.comments = false,
      this.commentId});
  final String postId;

  /// Opens at the reviews and comments (from a notice about one).
  final bool comments;

  /// With [comments], the comment to scroll to and mark.
  final String? commentId;

  /// The post as the list already had it: lets the page show its cover
  /// (and catch the shared-element flight) before the rest has loaded.
  final HousePost? preview;

  @override
  ConsumerState<PostPage> createState() => _PostPageState();
}

class _PostPageState extends ConsumerState<PostPage> {
  /// The cover, shared by the skeleton and the loaded page. When the house
  /// arrives the cover moves into the new page instead of being built
  /// again: a rebuilt cover would end the list card's flight half-way, the
  /// picture flashing at its landing spot while the flying copy fades.
  final _cover = GlobalKey();

  /// The reviews and comments, which a notice about one opens at.
  final _critiques = GlobalKey();

  /// The comment [PostPage.commentId] names, once it is built.
  final _focusComment = GlobalKey();
  bool _shownComments = false;
  final _scroll = ScrollController();

  /// True once the cover has scrolled away: the bar then names the house.
  final _collapsed = ValueNotifier(false);

  /// The cover shows the house standing instead of its plan.
  bool _standing = false;

  /// True while the bar still stands on the cover's light sheet: its
  /// buttons and the status bar are dark on it, at night too.
  final _onPaper = ValueNotifier(true);

  @override
  void initState() {
    super.initState();
    if (widget.preview case final p?) prefetchHouse(ref, p);
    _scroll.addListener(() {
      final offset = _scroll.hasClients ? _scroll.offset : 0.0;
      _collapsed.value = offset > _coverHeight - 40;
      // The bar fades to the page's colour over its last toolbar height.
      _onPaper.value = offset < _coverHeight - kToolbarHeight * 1.5;
    });
  }

  /// The route has slid in. One thing moves at a time: the page swaps the
  /// skeleton for the house only once it has, so the big build does not
  /// land in the middle of the slide and the cover's flight.
  bool _settledIn = false;
  bool _waiting = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_settledIn || _waiting) return;
    final route = ModalRoute.of(context);
    if (route?.animation?.status != AnimationStatus.forward) {
      _settledIn = true;
      return;
    }
    _waiting = true;
    _settled(route).then((_) {
      if (mounted) setState(() => _settledIn = true);
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    _collapsed.dispose();
    _onPaper.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    watchLang(context);
    final t = YTokens.of(context);
    final postId = widget.postId;
    final preview = widget.preview;
    final loading = preview == null
        ? const SkeletonPage(cover: 230)
        : _PostSkeleton(post: preview, coverKey: _cover);
    // Loads while the route slides in; shown once it has.
    ref.watch(postPageProvider(postId));
    if (!_settledIn) return loading;
    return Live<PostPageData>(
        provider: postPageProvider(postId),
        loading: loading,
        builder: (context, data) {
          final (p, liked, comments, snap) = data;
          if (p == null) {
            return PageScaffold(
                title: '',
                body: EmptyState(
                    icon: YIcons.home,
                    title: tr3(
                        '这栋房子已经不可见', 'Үй қолжетімсіз', 'Дом больше недоступен', 'The house is no longer available', ky: 'Үй мындан ары жеткиликсиз', uz: 'Uy endi mavjud emas'),
                    action: OutlinedButton(
                        onPressed: () => Navigator.of(context)
                            .pushAndRemoveUntil(
                                platformRoute<void>(
                                    (_) => pageFor(const ToShell())),
                                (_) => false),
                        child: Text(tr3('首页', 'Басты', 'Главная', 'Home', ky: 'Башкы бет', uz: 'Bosh sahifa')))));
          }
          final me = context.session.currentAccount;
          final mine = me?.id == p.ownerId;
          final image =
              p.preview == null ? null : MemoryImage(imageBytes(p.preview!));
          // Floor count is already on the fact sheet.
          final shownTags = [
            for (final tag in p.tags)
              if (tag != 'one_floor' && tag != 'two_floors') tag
          ];

          Future<void> share() async {
            final link = houseLink(p.id);
            final c = await pickOne<String>(
                context, tr3('分享这栋房子', 'Үймен бөлісу', 'Поделиться домом', 'Share the house', ky: 'Үйдү бөлүшүү', uz: 'Uyni ulashish'), [
              ('copy', tr3('复制链接', 'Сілтемені көшіру', 'Скопировать ссылку', 'Copy link', ky: 'Шилтемени көчүрүү', uz: 'Havolani nusxalash')),
              (
                'share',
                tr3('通过其他应用分享', 'Басқа қолданбамен бөлісу', 'Отправить через…', 'Send via…', ky: 'Жөнөтүү…', uz: 'Yuborish…')
              ),
            ]);
            if (c == null || !context.mounted) return;
            if (c == 'copy') {
              await Clipboard.setData(ClipboardData(text: link));
              if (context.mounted) {
                toast(
                    context,
                    tr3('已复制，任何人打开都能看', 'Көшірілді, кез келген адам аша алады',
                        'Скопировано, откроется у любого',
                        'Copied; it opens for anyone', ky: 'Көчүрүлдү; ал баарына ачылат', uz: 'Nusxalandi; u hammaga ochiladi'));
              }
            } else {
              try {
                await SharePlus.instance
                    .share(ShareParams(text: '${p.title}\n$link'));
              } catch (_) {
                // No share sheet here: the link is copied instead.
                await Clipboard.setData(ClipboardData(text: link));
                if (context.mounted) {
                  toast(
                      context,
                      tr3('此设备不支持系统分享，已复制链接', 'Сілтеме көшірілді',
                          'Ссылка скопирована',
                          'Link copied', ky: 'Шилтеме көчүрүлдү', uz: 'Havola nusxalandi'));
                }
              }
            }
          }

          Future<void> more() async {
            final c = await pickOne<String>(context, p.title, [
              if (mine) ('edit', tr3('修改标题和说明', 'Өңдеу', 'Изменить описание', 'Edit the description', ky: 'Сүрөттөмөнү түзөтүү', uz: 'Tavsifni tahrirlash')),
              if (mine) ('hide', tr3('下架这栋房子', 'Жасыру', 'Скрыть', 'Hide', ky: 'Жашыруу', uz: 'Yashirish')),
              if (!mine) ('report', tr3('举报', 'Шағымдану', 'Пожаловаться', 'Report', ky: 'Арыз берүү', uz: 'Shikoyat qilish')),
              if (!mine)
                ('block', tr3('拉黑作者', 'Авторды бұғаттау', 'Заблокировать автора', 'Block the author', ky: 'Авторду бөгөттөө', uz: 'Muallifni bloklash')),
            ]);
            if (c == null || !context.mounted) return;
            switch (c) {
              case 'edit':
                final title = await askText(
                    context, tr3('标题', 'Атауы', 'Название', 'Title', ky: 'Аталышы', uz: 'Sarlavha'),
                    initial: p.title, lines: 1);
                if (title == null || !context.mounted) return;
                final story = await askText(
                    context, tr3('说明', 'Сипаттама', 'Описание', 'Description', ky: 'Сүрөттөмө', uz: 'Tavsif'),
                    initial: p.story, required: false);
                if (!context.mounted) return;
                await attempt(
                    context,
                    () => context.read(postRepositoryProvider).updatePost(
                        p.copyWith(title: title, story: story ?? p.story)));
              case 'hide':
                if (await confirmDialog(
                        context, tr3('下架这栋房子？', 'Үйді жасыру керек пе?', 'Скрыть дом?', 'Hide the house?', ky: 'Үйдү жашырасызбы?', uz: 'Uy yashirilsinmi?'),
                        ok: tr3('下架', 'Жасыру', 'Скрыть', 'Hide', ky: 'Жашыруу', uz: 'Yashirish'),
                        danger: true) &&
                    context.mounted) {
                  final hidden = await attempt(
                      context,
                      () => context
                          .read(postRepositoryProvider)
                          .hidePost(p.id)
                          .then((_) => true));
                  // Closes only once it is hidden.
                  if (hidden == true && context.mounted) closeOwnRoute(context);
                }
              case 'report':
                await reportContent(context, ReportTarget.post, p.id);
              case 'block':
                // Offline the name may not load: block still asks, unnamed.
                Account? author;
                try {
                  author =
                      await context.read(accountProvider(p.ownerId).future);
                } catch (_) {/* Offline: asked unnamed. */}
                if (!context.mounted) return;
                if (await blockAccount(context, p.ownerId, deletedName(author)) &&
                    context.mounted) {
                  closeOwnRoute(context);
                }
            }
          }

          final fromLink = !Navigator.of(context).canPop();
          final visitorBar = !mine;
          void openPlan() {
            if (snap == null) return;
            Navigator.of(context).push(LightboxRoute<void>(
                builder: (_) =>
                    PlanViewer(snapshot: snap, threeD: _standing)));
          }

          return Scaffold(
              body: Stack(children: [
              CustomScrollView(controller: _scroll, slivers: [
                ValueListenableBuilder<bool>(
                    valueListenable: _onPaper,
                    builder: (context, onPaper, _) => SliverAppBar(
                    pinned: true,
                    systemOverlayStyle:
                        onPaper && !(t.dark && _standing)
                            ? SystemUiOverlayStyle.dark
                            : null,
                    // Pulled past the top, the cover stretches with the
                    // finger instead of leaving a gap above it.
                    stretch: !Motion.reduced(context),
                    expandedHeight: _coverHeight,
                    backgroundColor: t.bg,
                    surfaceTintColor: Colors.transparent,
                    titleSpacing: 0,
                    title: ValueListenableBuilder<bool>(
                        valueListenable: _collapsed,
                        // Built only once collapsed: while the big title
                        // is on screen there is just one title.
                        builder: (context, collapsed, _) => AnimatedSwitcher(
                            duration: const Duration(milliseconds: 160),
                            child: collapsed
                                ? Text(p.title,
                                    key: const ValueKey('bar-title'),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontSize: YFont.body,
                                        fontWeight: FontWeight.w700))
                                : const SizedBox.shrink())),
                    // Opened from a shared link: no page to go back to, so
                    // offer the home feed instead.
                    // Every control sits on a round backing: the cover is
                    // a light drawing in both themes.
                    leading: _PostLeading(fromLink: fromLink, onPaper: onPaper),
                    actions: [
                      IconAction(
                          label: tr3('分享', 'Бөлісу', 'Поделиться', 'Share', ky: 'Бөлүшүү', uz: 'Ulashish'),
                          icon: const YusalIcon(YIcon.share, size: 20),
                          onPaper: onPaper,
                          onPressed: share),
                      if (!visitorBar)
                        OptimisticLike(
                            liked: liked,
                            send: (on) => attempt(
                                context,
                                () => context
                                    .read(postRepositoryProvider)
                                    .setLike(p.id, on)),
                            builder: (context, liked, toggle) => IconAction(
                                label: liked
                                    ? tr3('取消喜欢', 'Ұнатуды алу', 'Убрать лайк', 'Unlike', ky: 'Жактырууну алып салуу', uz: 'Yoqtirishni bekor qilish')
                                    : tr3('喜欢', 'Ұнайды', 'Нравится', 'Like', ky: 'Жактыруу', uz: 'Yoqtirish'),
                                color: liked ? t.accent : null,
                                icon: PopOnActive(
                                    active: liked,
                                    child: Icon(
                                        liked
                                            ? YIcons.heartFill
                                            : YIcons.heart,
                                        size: 20)),
                                onPaper: onPaper,
                                onPressed: toggle)),
                      IconAction(
                          label: tr3('更多', 'Тағы', 'Ещё', 'More', ky: 'Дагы', uz: 'Yana'),
                          icon: const Icon(YIcons.more, size: 20),
                          onPaper: onPaper,
                          onPressed: more),
                      const SizedBox(width: YSpace.sm),
                    ],
                    flexibleSpace: FlexibleSpaceBar(
                        background: _CoverFrame(
                            onTap: snap == null ? null : openPlan,
                            view: snap?.planJson == null
                                ? null
                                : PlanOrHouse(
                                    key: const Key('cover-view'),
                                    threeD: _standing,
                                    onChanged: (v) =>
                                        setState(() => _standing = v)),
                            house: _standing && snap?.planJson != null
                                ? StandingHouse(snapshot: snap!)
                                : null,
                            child: _PostCover(
                                key: _cover, post: p, image: image))))),
                SliverToBoxAdapter(
                    child: Center(
                        child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 760),
                            child: Padding(
                                padding:
                                    const EdgeInsets.fromLTRB(20, 18, 20, 120),
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(p.title, style: display()),
                                      const SizedBox(height: 8),
                                      _MetaLine(post: p),
                                      if (shownTags.isNotEmpty ||
                                          p.reuseCount > 0)
                                        Padding(
                                            padding:
                                                const EdgeInsets.only(top: 10),
                                            child: Wrap(
                                                spacing: 6,
                                                runSpacing: 6,
                                                children: [
                                                  for (final tag in shownTags)
                                                    BrutalTag(
                                                        postTagName(tag)),
                                                  if (p.reuseCount > 0)
                                                    StatusPill(
                                                        reusedTimes(
                                                            p.reuseCount),
                                                        color: t.accent),
                                                ])),
                                      const SizedBox(height: 16),
                                      // Who and what they say, before the
                                      // numbers: the post reads like a post.
                                      _Byline(post: p, mine: mine),
                                      if (p.story.isNotEmpty) ...[
                                        const SizedBox(height: 12),
                                        _Story(text: p.story),
                                      ],
                                      const SizedBox(height: 20),
                                      _FactSheet(post: p, snapshot: snap),
                                      const SizedBox(height: 16),
                                      FeedbackAsk(post: p),
                                      PlanAttachment(snapshot: snap),
                                      // Facts from the design.
                                      if (snap != null &&
                                          snap.lines.isNotEmpty) ...[
                                        SectionTitle(tr3(
                                            '工程量', 'Көлемдер', 'Объёмы работ', 'Quantities', ky: 'Көлөмдөр', uz: 'Miqdorlar')),
                                        _Quantities(snapshot: snap),
                                      ],
                                      // Critiques.
                                      CritiqueSection(
                                          key: _critiques,
                                          focusId: widget.commentId,
                                          focusKey: _focusComment,
                                          onSettled: widget.comments
                                              ? _toComments
                                              : null,
                                          post: p,
                                          comments: comments.items,
                                          mine: mine,
                                          meId: me?.id),
                                    ]))))),
              ]),
              // How far through the house the reader is, along the
              // bottom of the bar once it has folded.
              Positioned(
                  top: MediaQuery.paddingOf(context).top + kToolbarHeight,
                  left: 0,
                  right: 0,
                  child: _ReadProgress(
                      scroll: _scroll, shown: _collapsed, color: t.accent)),
              ]),
              bottomNavigationBar: _bottomBar(context,
                  post: p,
                  mine: mine,
                  liked: liked,
                  canReuse: snap?.planJson != null,
                  share: share));
        });
  }

  /// Opened at the comments: scrolls to the comment [PostPage.commentId]
  /// names once [CritiqueSection] has loaded the pages down to it, or to
  /// the section when it is not there.
  Future<void> _toComments(List<PostComment> comments) async {
    if (_shownComments) return;
    _shownComments = true;
    final start = _scroll.hasClients ? _scroll.offset : 0.0;
    // The comment tiles grow once their authors load: wait for
    // them, or the scroll stops short of a comment far down.
    try {
      await Future.wait([
        for (final id in {for (final c in comments) c.authorId})
          ref.read(accountProvider(id).future),
      ]).timeout(const Duration(seconds: 3));
    } catch (_) {/* Scrolls now, perhaps short. */}
    await WidgetsBinding.instance.endOfFrame;
    // Not if the reader has scrolled meanwhile.
    if (!mounted ||
        (_scroll.hasClients && (_scroll.offset - start).abs() > 1)) {
      return;
    }
    // The comment itself when it is still there, in the upper
    // part of the screen clear of the bottom bar; else the
    // section.
    final one = _focusComment.currentContext;
    final at = one ?? _critiques.currentContext;
    if (at != null && at.mounted) {
      await Scrollable.ensureVisible(at,
          alignment: one == null ? 0 : 0.3,
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOutCubic);
    }
  }

  /// One fixed action bar whose main button depends on who is looking:
  /// the owner sees how the house is doing and shares it; a visitor starts
  /// their own house from this one.
  Widget? _bottomBar(BuildContext context,
      {required HousePost post,
      required bool mine,
      required bool liked,
      required bool canReuse,
      required VoidCallback share}) {
    final t = YTokens.of(context);
    // Under ~300 points of room at the reading size (320 wide at x1.3).
    final tight = MediaQuery.sizeOf(context).width /
            MediaQuery.textScalerOf(context).scale(1) <
        300;
    final String summary;
    final Widget main;
    if (mine) {
      summary = post.commentCount == 0
          ? tr3('等大家点评', 'Пікір күтілуде', 'Ждём отзывов', 'Waiting for feedback', ky: 'Пикир күтүүдө', uz: 'Fikr kutilmoqda')
          // commentCount includes replies, as the comments header does.
          : tr3(
              '${post.commentCount} 条评论和回复',
              '${post.commentCount} пікір мен жауап',
              'Комментариев и ответов: ${post.commentCount}',
              'Comments and replies: ${post.commentCount}', ky: '${post.commentCount} комментарий жана жооп', uz: 'Izohlar va javoblar: ${post.commentCount}');
      final label = tr3('分享给朋友', 'Достарға жіберу', 'Отправить друзьям', 'Send to friends', ky: 'Досторго жөнөтүү', uz: 'Doʻstlarga yuborish');
      // Full width under the summary when tight: the words, not the icon.
      main = tight
          ? FilledButton(
              key: const Key('post-main-action'),
              onPressed: share,
              child: Text(label, textAlign: TextAlign.center))
          : FilledButton.icon(
              key: const Key('post-main-action'),
              onPressed: share,
              icon: const YusalIcon(YIcon.share, size: 18, mono: true),
              label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis));
    } else {
      // A visitor: like and comment sit in the bar with their counts, as
      // in any feed; the main button starts their own house from this one.
      final like = OptimisticLike(
          liked: liked,
          send: (on) => attempt(context,
              () => context.read(postRepositoryProvider).setLike(post.id, on)),
          builder: (context, liked, toggle) => _CountAction(
              tooltip: liked
                  ? tr3('取消喜欢', 'Ұнатуды алу', 'Убрать лайк', 'Unlike', ky: 'Жактырууну алып салуу', uz: 'Yoqtirishni bekor qilish')
                  : tr3('喜欢', 'Ұнайды', 'Нравится', 'Like', ky: 'Жактыруу', uz: 'Yoqtirish'),
              count: post.likeCount,
              color: liked ? t.accent : null,
              icon: LikeBurst(
                  active: liked,
                  color: t.accent,
                  child: PopOnActive(
                      active: liked,
                      child: Icon(liked ? YIcons.heartFill : YIcons.heart,
                          size: 22, color: liked ? t.accent : null))),
              onTap: toggle));
      final comment = _CountAction(
          key: const Key('post-comment'),
          tooltip: tr3('写评论', 'Пікір жазу', 'Написать комментарий', 'Write a comment', ky: 'Комментарий жазуу', uz: 'Izoh yozish'),
          count: post.commentCount,
          icon: const Icon(YIcons.chat, size: 21),
          onTap: () => openCritiqueComposer(context, post));
      // Tight: the start button gets a row of its own under like and comment.
      if (canReuse && tight) {
        return ActionBar(
            child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
              Row(children: [like, comment]),
              const SizedBox(height: 8),
              FilledButton(
                  key: const Key('post-main-action'),
                  onPressed: () => startFromPost(context, post),
                  child: Text(startFromThis(), textAlign: TextAlign.center)),
            ]));
      }
      return ActionBar(
          child: Row(children: [
        if (canReuse) ...[
          like,
          comment,
          const SizedBox(width: 8),
          Expanded(
              child: FilledButton.icon(
                  key: const Key('post-main-action'),
                  onPressed: () => startFromPost(context, post),
                  icon: const Icon(YIcons.copy, size: 18),
                  label: Text(startFromThis(),
                      maxLines: 1, overflow: TextOverflow.ellipsis))),
        ] else ...[
          Expanded(
              child: InkWell(
                  borderRadius: BorderRadius.circular(YRadius.pill),
                  onTap: () => openCritiqueComposer(context, post),
                  child: Container(
                      height: 40,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      alignment: Alignment.centerLeft,
                      decoration: BoxDecoration(
                          color: t.surface,
                          borderRadius: BorderRadius.circular(YRadius.pill)),
                      child: Text(tr3('说说你的看法…', 'Пікіріңіз…', 'Что думаете?', 'What do you think?', ky: 'Эмне ойлойсуз?', uz: 'Nima deb oʻylaysiz?'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: t.muted))))),
          const SizedBox(width: 4),
          like,
          comment,
        ],
      ]));
    }
    // A narrow bar or large text: the summary above a full-width button.
    if (tight) {
      return ActionBar(
          child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
            Text(summary, style: const TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            main,
          ]));
    }
    return ActionBar(
        child: Row(children: [
      Expanded(
          child: Text(summary,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600))),
      const SizedBox(width: 12),
      // The button takes the width its words need (up to most of the
      // bar) rather than half of it, where a long label broke in two.
      ConstrainedBox(
          constraints:
              BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.62),
          child: main),
    ]));
  }
}

/// The house at a glance, right under the title: size, floors, rooms,
/// footprint and the estimate, so a visitor never has to scroll for them.
class _FactSheet extends StatelessWidget {
  const _FactSheet({required this.post, required this.snapshot});
  final HousePost post;
  final DesignSnapshot? snapshot;
  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    const figure = TextStyle(
        fontWeight: FontWeight.w800,
        fontSize: YFont.body,
        fontFeatures: [FontFeature.tabularFigures()]);
    // The figures count up the first time the house is seen.
    Widget cell(IconData icon, double value, String Function(double) format,
            String label) =>
        Container(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
            decoration: BoxDecoration(
                color: t.surface,
                borderRadius: BorderRadius.circular(YRadius.control)),
            child: Column(children: [
              Icon(icon, color: t.ink),
              const SizedBox(height: 4),
              CountUp(value: value, format: format, style: figure),
              Text(label,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: t.muted, fontSize: YFont.caption)),
            ]));
    final area = cell(YIcons.measure, post.area.roundToDouble(),
        (v) => '${v.round()} $sqm',
        tr3('建筑面积', 'Ауданы', 'Площадь', 'Area', ky: 'Аянт', uz: 'Maydon'));
    final floors = cell(YIcons.layers, post.floors.toDouble(),
        (v) => '${v.round()}',
        tr3('层数', 'Қабат', 'Этажей', 'Floors', ky: 'Кабаттар', uz: 'Qavatlar'));
    final rooms = cell(YIcons.door, post.rooms.toDouble(), (v) => '${v.round()}',
        tr3('房间', 'Бөлме', 'Комнат', 'Rooms', ky: 'Бөлмөлөр', uz: 'Xonalar'));
    final costLabel = tr3('预估造价', 'Болжамды құн', 'Оценка стоимости',
        'Cost estimate',
        ky: 'Болжолдуу баасы', uz: 'Narx hisobi');
    final cost = post.estimatedCost;
    final summary = snapshot?.summary ?? '';
    return LayoutBuilder(builder: (context, c) {
      // Wide enough: a bento of tiles, the estimate the big one beside
      // the three facts. Narrow: the facts in a row, the estimate under.
      final bento = cost != null &&
          c.maxWidth >= 300 * MediaQuery.textScalerOf(context).scale(1);
      final Widget tiles;
      if (bento) {
        tiles = IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(
              flex: 5,
              child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                      color: t.accentSoft,
                      borderRadius: BorderRadius.circular(YRadius.control)),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        YusalIcon(YIcon.budget, color: t.ink),
                        const SizedBox(height: 12),
                        Text(costLabel, style: TextStyle(color: t.muted)),
                        FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: CountUp(
                                value: cost.toDouble(),
                                format: (v) => '≈ ${money(v.round())}',
                                style: figure.copyWith(fontSize: YFont.title))),
                      ]))),
          const SizedBox(width: 8),
          Expanded(
              flex: 6,
              child: Column(children: [
                Expanded(child: SizedBox(width: double.infinity, child: area)),
                const SizedBox(height: 8),
                Expanded(
                    child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Expanded(child: floors),
                  const SizedBox(width: 8),
                  Expanded(child: rooms),
                ])),
              ])),
        ]));
      } else {
        tiles = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: area),
            const SizedBox(width: 8),
            Expanded(child: floors),
            const SizedBox(width: 8),
            Expanded(child: rooms),
          ]),
          if (cost != null)
            Container(
                margin: const EdgeInsets.only(top: 8),
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                    color: t.accentSoft,
                    borderRadius: BorderRadius.circular(YRadius.control)),
                child: Row(children: [
                  YusalIcon(YIcon.budget, color: t.ink),
                  const SizedBox(width: 10),
                  Expanded(
                      child: Text(costLabel, style: TextStyle(color: t.muted))),
                  const SizedBox(width: 8),
                  // The amount stays whole: it shrinks rather than overflow.
                  Flexible(
                      child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: CountUp(
                              value: cost.toDouble(),
                              format: (v) => '≈ ${money(v.round())}',
                              style: figure))),
                ])),
        ]);
      }
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        tiles,
        if (summary.isNotEmpty)
          Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(summary,
                  style: TextStyle(color: t.muted, fontSize: YFont.small))),
      ]);
    });
  }
}

/// A hairline in the accent along the folded bar, as long as the share of
/// the page read so far. Driven by the scroll; repaints only itself.
class _ReadProgress extends StatelessWidget {
  const _ReadProgress(
      {required this.scroll, required this.shown, required this.color});
  final ScrollController scroll;
  final ValueNotifier<bool> shown;
  final Color color;
  @override
  Widget build(BuildContext context) => IgnorePointer(
      child: ValueListenableBuilder<bool>(
          valueListenable: shown,
          builder: (context, on, _) => AnimatedOpacity(
              opacity: on ? 1 : 0,
              duration: Motion.fast,
              child: RepaintBoundary(
                  child: SizedBox(
                      height: 2,
                      width: double.infinity,
                      child: CustomPaint(
                          painter: _ProgressPainter(scroll, color)))))));
}

class _ProgressPainter extends CustomPainter {
  _ProgressPainter(this.scroll, this.color) : super(repaint: scroll);
  final ScrollController scroll;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    if (!scroll.hasClients || scroll.positions.length != 1) return;
    final p = scroll.position;
    if (!p.hasContentDimensions || p.maxScrollExtent <= 0) return;
    final f = (p.pixels / p.maxScrollExtent).clamp(0.0, 1.0);
    canvas.drawRect(
        Rect.fromLTWH(0, 0, size.width * f, size.height), Paint()..color = color);
  }

  @override
  bool shouldRepaint(_ProgressPainter old) =>
      old.scroll != scroll || old.color != color;
}

/// The first lines of the design's bill of quantities.
class _Quantities extends StatelessWidget {
  const _Quantities({required this.snapshot});
  final DesignSnapshot snapshot;
  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final l in snapshot.lines.take(6))
          Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(children: [
                Expanded(
                    child: Text(l.name,
                        style: const TextStyle(fontSize: YFont.label))),
                Text(
                    l.quantity == null
                        ? tr3('现场确认', 'Орнында', 'На месте', 'On site', ky: 'Объектиде', uz: 'Obyektda')
                        : '${numText(l.quantity!)} ${unitLabel(l.unit)}',
                    style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: YFont.label,
                        fontFeatures: YText.tabular)),
              ])),
      ]);
}

/// Rate and say something. One rating per person; a new one replaces it.

/// Back, or "home" when the page was opened from a shared link and has
/// nothing to go back to.
class _PostLeading extends StatelessWidget {
  const _PostLeading({required this.fromLink, this.onPaper = true});
  final bool fromLink;
  final bool onPaper;
  @override
  Widget build(BuildContext context) => Center(
      child: fromLink
          ? IconAction(
              label: tr3('首页', 'Басты бет', 'Главная', 'Home', ky: 'Башкы бет', uz: 'Bosh sahifa'),
              icon: const Icon(YIcons.home, size: 20),
              onPaper: onPaper,
              onPressed: () => Navigator.of(context).pushReplacement(
                  platformRoute((_) => pageFor(const ToShell()))))
          : IconAction(
              label: MaterialLocalizations.of(context).backButtonTooltip,
              icon: const Icon(YIcons.arrowLeft, size: 20),
              onPaper: onPaper,
              onPressed: () => Navigator.maybePop(context)));
}

/// The house page's cover: where a tapped list card's picture lands.
/// Completes once [route] has finished coming in (at once if it has).
Future<void> _settled(ModalRoute<Object?>? route) {
  final a = route?.animation;
  if (a == null || a.status != AnimationStatus.forward) return Future.value();
  final done = Completer<void>();
  void listen(AnimationStatus s) {
    if (s == AnimationStatus.forward) return;
    a.removeStatusListener(listen);
    done.complete();
  }

  a.addStatusListener(listen);
  return done.future;
}

class _PostCover extends StatelessWidget {
  const _PostCover(
      {super.key, required this.post, this.image, this.loading = false});
  final HousePost post;
  final ImageProvider? image;
  final bool loading;
  @override
  Widget build(BuildContext context) => HeroTarget(
      heroKey: houseHeroKey(post.id),
      // The plan sits contained on its sheet in both places: laid out at
      // each frame's size it morphs exactly, where cropping would make it
      // jump as the flight starts.
      cropInFlight: false,
      // With a mouse, a loupe reads the plan's sizes without opening it.
      child: HoverMagnifier(
          child: Cover(
          icon: YIcons.home,
          seed: post.id,
          height: 300,
          image: image,
          child: image == null && !loading && post.snapshotId.isNotEmpty
              ? PlanCover(snapshotId: post.snapshotId, postId: post.id)
              : null)));
}

/// While the house loads: the same app bar and cover, so the page does
/// not jump when the rest arrives.
class _PostSkeleton extends StatelessWidget {
  const _PostSkeleton({required this.post, required this.coverKey});
  final HousePost post;
  final GlobalKey coverKey;
  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    return Scaffold(
        body: CustomScrollView(slivers: [
      SliverAppBar(
          pinned: true,
          systemOverlayStyle: SystemUiOverlayStyle.dark,
          expandedHeight: _coverHeight,
          backgroundColor: t.bg,
          surfaceTintColor: Colors.transparent,
          leading: _PostLeading(fromLink: !Navigator.of(context).canPop()),
          flexibleSpace: FlexibleSpaceBar(
              background: _CoverFrame(
                  child: PostPicture(
                      post: post,
                      builder: (context, image, loading) => _PostCover(
                          key: coverKey,
                          post: post,
                          image: image,
                          loading: loading))))),
      SliverToBoxAdapter(
          child: Center(
              child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 18, 20, 120),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(post.title, style: display()),
                            const SizedBox(height: YSpace.xl),
                            const SkeletonList(count: 4),
                          ]))))),
    ]));
  }
}

/// Height of the cover while the page is at the top: the drawing gets most
/// of the first screen, as a photo does in a feed post.
const double _coverHeight = 372;

/// The cover's frame: the drawing sits below the status bar and the back /
/// share controls instead of under them, on the same paper as the sheet,
/// and a tap opens the full drawings.
class _CoverFrame extends StatelessWidget {
  const _CoverFrame({required this.child, this.onTap, this.view, this.house});
  final Widget child;

  /// The house standing, edge to edge in place of the drawing.
  final Widget? house;

  /// The plan / house switch, on its own strip under the drawing.
  final Widget? view;
  static const double _strip = 52;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top + kToolbarHeight - 8;
    return Semantics(
                button: onTap != null,
                label: onTap == null
                    ? null
                    : tr3('查看图纸', 'Сызбаны көру', 'Посмотреть чертежи', 'View drawings', ky: 'Чиймелерди көрүү', uz: 'Chizmalarni koʻrish'),
                child: GestureDetector(
                    onTap: onTap,
                    child: ColoredBox(
                        color: YTokens.paper,
                        child: Stack(children: [
                          Positioned.fill(top: top, bottom: _strip, child: child),
                          if (house case final house?)
                            Positioned.fill(child: house),
                          Positioned(
                              left: 0,
                              right: 0,
                              bottom: 0,
                              height: _strip,
                              child: Center(child: view)),
                        ]))));
  }
}

/// Region, rating and likes on one line under the title.
class _MetaLine extends StatelessWidget {
  const _MetaLine({required this.post});
  final HousePost post;
  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    final muted = TextStyle(color: t.muted, fontSize: YFont.small);
    Widget dot() => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Text('·', style: muted));
    return Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
      YusalIcon(YIcon.location, size: 15, color: t.muted),
      const SizedBox(width: 2),
      Text(regionName(post.region), style: muted),
      if (post.rating != null) ...[
        dot(),
        Icon(YIcons.starFill, size: 15, color: t.accent),
        const SizedBox(width: 2),
        Text('${post.rating!.toStringAsFixed(1)} (${post.ratingCount})',
            style: muted.copyWith(color: t.ink, fontWeight: FontWeight.w600)),
      ],
      if (post.likeCount > 0) ...[
        dot(),
        Text(
            tr3('${post.likeCount} 人喜欢', '${post.likeCount} ұнатты',
                'Нравится: ${post.likeCount}',
                'Likes: ${post.likeCount}', ky: 'Жактыруулар: ${post.likeCount}', uz: 'Yoqtirishlar: ${post.likeCount}'),
            style: muted),
      ],
    ]);
  }
}

/// The author, right under the title, with a way to write to them.
class _Byline extends StatelessWidget {
  const _Byline({required this.post, required this.mine});
  final HousePost post;
  final bool mine;
  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    return Live<Account?>(
        provider: accountProvider(post.ownerId),
        loading: const SkeletonRow(avatar: true, avatarSize: 36),
        builder: (context, a) => Row(children: [
              Avatar(a?.displayName ?? '', size: 36),
              const SizedBox(width: 10),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text(deletedName(a),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: YFont.label)),
                    Text(
                        mine
                            ? tr3('这是你的设计', 'Сіздің жобаңыз', 'Ваш проект', 'Your design', ky: 'Сиздин долбоор', uz: 'Sizning loyihangiz')
                            : tr3('设计者 · ${fmtDay(post.createdAt)} 发布', 'Автор · ${fmtDay(post.createdAt)}',
                                'Автор · ${fmtDay(post.createdAt)}',
                                'Author · ${fmtDay(post.createdAt)}', ky: 'Автор · ${fmtDay(post.createdAt)}', uz: 'Muallif · ${fmtDay(post.createdAt)}'),
                        style:
                            TextStyle(color: t.muted, fontSize: YFont.caption)),
                  ])),
            ]));
  }
}

/// The author's words. A long story folds after a few lines so the facts
/// and the drawings stay close; one tap opens the rest.
class _Story extends StatefulWidget {
  const _Story({required this.text});
  final String text;
  @override
  State<_Story> createState() => _StoryState();
}

class _StoryState extends State<_Story> {
  bool open = false;
  static const _lines = 6;
  @override
  Widget build(BuildContext context) {
    const style = TextStyle(fontSize: YFont.body, height: 1.6);
    return LayoutBuilder(builder: (context, c) {
      final tp = TextPainter(
          text: TextSpan(text: widget.text, style: style),
          maxLines: _lines,
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context))
        ..layout(maxWidth: c.maxWidth);
      final long = tp.didExceedMaxLines;
      tp.dispose();
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // The story unfolds to its full length rather than jumping there.
        AnimatedSize(
            duration: Motion.reduced(context) ? Duration.zero : Motion.base,
            curve: Motion.settle,
            alignment: Alignment.topCenter,
            child: Text(widget.text,
                style: style,
                maxLines: open || !long ? null : _lines,
                overflow: open || !long ? null : TextOverflow.ellipsis)),
        if (long)
          TextButton(
              style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  visualDensity: VisualDensity.compact),
              onPressed: () => setState(() => open = !open),
              child: Text(open
                  ? tr3('收起', 'Жию', 'Свернуть', 'Collapse', ky: 'Жыйноо', uz: 'Yigʻish')
                  : tr3('展开全文', 'Толығырақ', 'Читать полностью', 'Read more', ky: 'Толугураак', uz: 'Batafsil'))),
      ]);
    });
  }
}

/// An icon with its count beside it, as in a feed's action bar.
class _CountAction extends StatelessWidget {
  const _CountAction(
      {super.key,
      required this.tooltip,
      required this.count,
      required this.icon,
      required this.onTap,
      this.color});
  final String tooltip;
  final int count;
  final Widget icon;
  final VoidCallback onTap;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    return Tooltip(
        message: tooltip,
        child: Semantics(
            button: true,
            label: tooltip,
            excludeSemantics: true,
            child: InkWell(
                borderRadius: BorderRadius.circular(YRadius.pill),
                onTap: onTap,
                child: ConstrainedBox(
                    constraints:
                        const BoxConstraints(minHeight: 44, minWidth: 44),
                    child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          icon,
                          if (count > 0) ...[
                            const SizedBox(width: 4),
                            RollingNumber(count,
                                style: TextStyle(
                                    color: color ?? t.ink,
                                    fontWeight: FontWeight.w600,
                                    fontFeatures: YText.tabular)),
                          ],
                        ]))))));
  }
}

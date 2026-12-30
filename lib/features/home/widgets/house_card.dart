import 'package:flutter/material.dart';
import 'package:yusal/features/home/state/post.dart';
import 'package:yusal/features/home/repository/post_repository.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/features/editor/widgets/plan_viewer.dart';
import 'package:yusal/features/shared/model/models.dart';
import 'package:yusal/localization/l10n.dart';
import 'package:yusal/features/shared/ui/scope.dart';
import 'package:yusal/constant/theme.dart';
import 'package:yusal/features/shared/ui/widgets.dart';
import 'package:yusal/features/shared/ui/surfaces.dart';
import 'package:yusal/features/shared/motion/motion.dart';
import 'package:yusal/features/shared/brand/yicon.dart';

/// A house in the feed: the plan as a big picture, then the facts a
/// visitor scans first (where, how big, what it costs) and who made it.
class HouseCard extends StatelessWidget {
  const HouseCard(
      {super.key,
      required this.post,
      required this.onTap,
      this.liked = false,
      this.onLike,
      this.onReuse,
      this.onComments,
      this.compact = false,
      this.coverHeight});
  final HousePost post;

  /// The picture's height, when a staggered grid sets one per card.
  final double? coverHeight;
  final VoidCallback onTap;
  final bool liked;
  final bool compact;

  /// Toggles the like; answers the new state, or null when it failed.
  /// Sends the like state the user chose; answers the state the server
  /// holds, or null when it failed.
  final Future<bool?> Function(bool liked)? onLike;

  /// "Start from this one": copies the plan into my houses.
  final VoidCallback? onReuse;

  /// Opens the comments without leaving the list.
  final VoidCallback? onComments;

  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    final p = post;
    if (onLike == null) return _card(context, t, p, liked, null);
    // One optimistic like for the whole card: the heart on the picture,
    // the count under it and the hold menu all move together.
    return OptimisticLike(
        liked: liked,
        send: onLike!,
        builder: (context, shown, toggle) =>
            _card(context, t, p, shown, toggle));
  }

  Widget _card(BuildContext context, YTokens t, HousePost p, bool liked,
      VoidCallback? toggle) {
    // The server's count, moved by a like it has not heard of yet.
    final likes = (p.likeCount + (liked == this.liked ? 0 : (liked ? 1 : -1)))
        .clamp(0, 1 << 31);
    return Peekable(
        borderRadius: BorderRadius.circular(yRadius),
        actions: () => [
              PeekAction(
                  label: tr3('打开', 'Ашу', 'Открыть', 'Open',
                      ky: 'Ачуу', uz: 'Ochish'),
                  icon: YIcons.home,
                  onTap: onTap),
              if (toggle != null)
                PeekAction(
                    label: liked
                        ? tr3('取消喜欢', 'Ұнатуды алып тастау', 'Убрать лайк',
                            'Unlike',
                            ky: 'Жактырууну алып салуу',
                            uz: 'Yoqtirishni bekor qilish')
                        : tr3('喜欢', 'Ұнату', 'Нравится', 'Like',
                            ky: 'Жактыруу', uz: 'Yoqtirish'),
                    icon: liked ? YIcons.heartFill : YIcons.heart,
                    onTap: toggle),
              if (onReuse != null)
                PeekAction(
                    label: startFromThis(), icon: YIcons.copy, onTap: onReuse!),
            ],
        child: HeroTapArea(
            child: Pressable(
                child: InkWell(
                    onTap: onTap,
                    borderRadius: BorderRadius.circular(yRadius),
                    splashFactory: NoSplash.splashFactory,
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Stack(children: [
                            HeroSource(
                                heroKey: houseHeroKey(p.id),
                                borderRadius: BorderRadius.circular(yRadius),
                                // Lit where the mouse is; nothing on touch.
                                child: Spotlight(
                                    borderRadius: BorderRadius.circular(
                                        yRadius),
                                    child: PostPicture(
                                        post: p,
                                        builder: (context, image, loading) =>
                                            Cover(
                                                icon: YIcons.home,
                                                seed: p.id,
                                                height:
                                                    coverHeight ??
                                                        (compact ? 150 : 230),
                                                image: image,
                                                child: image ==
                                                            null &&
                                                        !loading &&
                                                        p.snapshotId.isNotEmpty
                                                    ? PlanCover(
                                                        snapshotId:
                                                            p.snapshotId,
                                                        postId: p.id)
                                                    : null)))),
                            // An editor's pick is ringed in the accent.
                            if (p.featured)
                              Positioned.fill(
                                  child: IgnorePointer(
                                      child: GradientBorder(
                                          borderRadius:
                                              BorderRadius.circular(yRadius),
                                          child: const SizedBox.expand()))),
                            if (toggle != null)
                              Positioned(
                                  top: 10,
                                  right: 10,
                                  child: Material(
                                      color: t.card.withValues(alpha: 0.9),
                                      shape: const CircleBorder(),
                                      child: InkWell(
                                          customBorder: const CircleBorder(),
                                          onTap: toggle,
                                          child: Padding(
                                              padding: const EdgeInsets.all(14),
                                              child: LikeBurst(
                                                  active: liked,
                                                  color: t.accent,
                                                  child: PopOnActive(
                                                      active: liked,
                                                      child: Icon(
                                                          liked
                                                              ? YIcons.heartFill
                                                              : YIcons.heart,
                                                          size: 20,
                                                          semanticLabel: liked
                                                              ? tr3(
                                                                  '取消喜欢',
                                                                  'Ұнатуды алып тастау',
                                                                  'Убрать лайк',
                                                                  'Unlike',
                                                                  ky:
                                                                      'Жактырууну алып салуу',
                                                                  uz:
                                                                      'Yoqtirishni bekor qilish')
                                                              : tr3(
                                                                  '喜欢', 'Ұнату', 'Нравится', 'Like',
                                                                  ky: 'Жактыруу',
                                                                  uz: 'Yoqtirish'),
                                                          color: liked ? t.accent : t.ink))))))),
                            if (p.featured)
                              Positioned(
                                  left: 10,
                                  top: 10,
                                  child: StatusPill(
                                      tr3('精选', 'Таңдаулы', 'Выбор редакции',
                                          "Editor's pick",
                                          ky: 'Редактордун тандоосу',
                                          uz: 'Muharrir tanlovi'),
                                      color: t.accent,
                                      filled: true))
                            else if (p.focus.isNotEmpty)
                              Positioned(
                                  left: 10,
                                  top: 10,
                                  child: StatusPill(
                                      tr3(
                                          '求点评 · ${p.focus.map(feedbackTopicName).join(listSep)}',
                                          'Пікір сұрайды',
                                          'Просит отзывы',
                                          'Asking for feedback',
                                          ky: 'Пикир сурайт',
                                          uz: 'Fikr soʻramoqda'),
                                      color: t.ink,
                                      filled: true)),
                          ]),
                          const SizedBox(height: 10),
                          Row(children: [
                            Expanded(
                                child: Text(p.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: display(
                                        size: compact ? 16 : 18,
                                        color: t.ink))),
                            if (p.rating != null) ...[
                              Icon(YIcons.starFill, size: 15, color: t.ink),
                              const SizedBox(width: 3),
                              Text(p.rating!.toStringAsFixed(1),
                                  style: TextStyle(
                                      fontSize: YFont.label, color: t.ink)),
                            ],
                          ]),
                          const SizedBox(height: 2),
                          Text(houseFacts(p),
                              maxLines: compact ? 1 : null,
                              overflow: compact ? TextOverflow.ellipsis : null,
                              style: TextStyle(
                                  color: t.muted, fontSize: YFont.label)),
                          if (p.estimatedCost != null)
                            Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Text(shortCost(p.estimatedCost!),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: YText.labelStrong.copyWith(
                                        color: t.ink,
                                        fontFeatures: YText.tabular))),
                          if (!compact)
                            Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: Live<Account?>(
                                    provider: accountProvider(p.ownerId),
                                    loading: const SizedBox(height: 24),
                                    builder: (context, a) => Row(children: [
                                          Avatar(a?.displayName ?? '',
                                              size: 24),
                                          const SizedBox(width: 8),
                                          Expanded(
                                              child: Text(
                                                  a == null
                                                      ? deletedName(null)
                                                      : a.displayName,
                                                  style: TextStyle(
                                                      color: t.muted,
                                                      fontSize: YFont.small))),
                                          Icon(YIcons.heartFill,
                                              size: 14, color: t.faint),
                                          const SizedBox(width: 3),
                                          RollingNumber(likes,
                                              style: TextStyle(
                                                  color: t.muted,
                                                  fontSize: YFont.small)),
                                          const SizedBox(width: 4),
                                          Semantics(
                                              button: onComments != null,
                                              label: tr3(
                                                  '${p.commentCount} 条评论',
                                                  '${p.commentCount} пікір',
                                                  'Комментарии: ${p.commentCount}',
                                                  'Comments: ${p.commentCount}',
                                                  ky:
                                                      'Комментарийлер: ${p.commentCount}',
                                                  uz:
                                                      'Izohlar: ${p.commentCount}'),
                                              excludeSemantics: true,
                                              child: InkWell(
                                                  key: Key(
                                                      'card-comments-${p.id}'),
                                                  onTap: onComments,
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                          YRadius.pill),
                                                  child: Padding(
                                                      padding: const EdgeInsets
                                                          .symmetric(
                                                          horizontal: 6,
                                                          vertical: 8),
                                                      child: Row(
                                                          mainAxisSize:
                                                              MainAxisSize.min,
                                                          children: [
                                                            Icon(YIcons.chat,
                                                                size: 14,
                                                                color: t.faint),
                                                            const SizedBox(
                                                                width: 3),
                                                            Text(
                                                                '${p.commentCount}',
                                                                style: TextStyle(
                                                                    color:
                                                                        t.muted,
                                                                    fontSize: YFont
                                                                        .small)),
                                                          ])))),
                                        ]))),
                          if (onReuse != null)
                            Padding(
                                // The rest of the gap is the button's own room.
                                padding: const EdgeInsets.only(top: 2),
                                child: Wrap(
                                    alignment: WrapAlignment.spaceBetween,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    spacing: 8,
                                    runSpacing: 4,
                                    children: [
                                      OutlinedButton.icon(
                                          onPressed: onReuse,
                                          // A small pill in a finger's room:
                                          // compact density would shrink the
                                          // room with it.
                                          style: OutlinedButton.styleFrom(
                                              minimumSize: const Size(40, 36),
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 18)),
                                          icon:
                                              const Icon(YIcons.copy, size: 16),
                                          label: Text(startFromThis())),
                                      if (p.reuseCount > 0)
                                        Text(reusedTimes(p.reuseCount),
                                            style: TextStyle(
                                                color: t.muted,
                                                fontSize: YFont.small)),
                                    ])),
                        ])))));
  }
}

/// A post's plan thumbnail: the one the post carries, or (for a post from
/// a feed, which leaves pictures out) fetched when this is first built.
/// [loading] is true only while that fetch runs.
class PostPicture extends StatefulWidget {
  const PostPicture({super.key, required this.post, required this.builder});
  final HousePost post;
  final Widget Function(
      BuildContext context, ImageProvider? image, bool loading) builder;
  @override
  State<PostPicture> createState() => _PostPictureState();
}

class _PostPictureState extends State<PostPicture> {
  ImageProvider? _image;
  bool _loading = false;
  String? _resolved;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolve();
  }

  @override
  void didUpdateWidget(PostPicture old) {
    super.didUpdateWidget(old);
    if (old.post.id != widget.post.id ||
        !identical(old.post.preview, widget.post.preview)) {
      _resolved = null;
      _resolve();
    }
  }

  void _take(List<int>? bytes) {
    _image = bytes == null ? null : MemoryImage(imageBytes(bytes));
    _loading = false;
  }

  void _resolve() {
    final id = widget.post.id;
    if (_resolved == id) return;
    _resolved = id;
    final own = widget.post.preview;
    final found = own ?? context.read(postRepositoryProvider).postPreview(id);
    if (found is! Future<List<int>?>) return _take(found);
    _image = null;
    _loading = true;
    found.then((bytes) {
      if (mounted && _resolved == id) setState(() => _take(bytes));
    }, onError: (Object _) {
      if (mounted && _resolved == id) setState(() => _take(null));
    });
  }

  @override
  Widget build(BuildContext context) =>
      widget.builder(context, _image, _loading);
}

/// Shared-element key of a house's cover, list card → house page.
String houseHeroKey(String postId) => 'house:$postId';

/// "塔尔加尔 · 130 m² · 一层 · 4 个房间"
String houseFacts(HousePost p) => [
      regionName(p.region),
      '${p.area.round()} $sqm',
      switch (p.floors) {
        1 => tr3('一层', 'Бір қабат', '1 этаж', '1 floor',
            ky: '1 кабат', uz: '1 qavat'),
        2 => tr3('两层', 'Екі қабат', '2 этажа', '2 floors',
            ky: '2 кабат', uz: '2 qavat'),
        final n => tr3('$n 层', '$n қабат', '$n этажа', '$n floors',
            ky: '$n кабат', uz: '$n qavat'),
      },
      if (p.rooms > 0)
        tr3('${p.rooms} 个房间', '${p.rooms} бөлме', '${p.rooms} комн.',
            '${p.rooms} rooms',
            ky: '${p.rooms} бөлмө', uz: '${p.rooms} xona'),
    ].join(' · ');

/// The main action on a public design.
String startFromThis() =>
    tr3('用这套开始', 'Осыдан бастау', 'Начать с этого', 'Start from this',
        ky: 'Мындан баштоо', uz: 'Shundan boshlash');

/// "已被复用 23 次"
String reusedTimes(int n) => tr3('已被复用 $n 次', '$n рет қолданылды',
    'Взяли за основу: $n', 'Used as a base: $n',
    ky: 'Негиз катары колдонулду: $n', uz: 'Asos sifatida ishlatildi: $n');

/// Shows a like at once and sends it after; goes back if the call fails,
/// and follows [liked] again once the page reloads with the server's view.
class OptimisticLike extends StatefulWidget {
  const OptimisticLike(
      {super.key,
      required this.liked,
      required this.send,
      required this.builder});
  final bool liked;

  /// Sends the state the user chose; answers the server's state, or null
  /// when the send failed.
  final Future<bool?> Function(bool liked) send;
  final Widget Function(BuildContext context, bool liked, VoidCallback toggle)
      builder;
  @override
  State<OptimisticLike> createState() => _OptimisticLikeState();
}

/// The heart answers every tap at once. Taps that come while a send is on
/// its way are buffered, not dropped: only the last choice is kept, and it
/// is sent once the first answer is back (if it still differs), so quick
/// taps end on what the user last chose and the server hears one state at
/// a time, never two crossing on the wire.
class _OptimisticLikeState extends State<OptimisticLike> {
  bool? _shown;
  bool _busy = false;

  @override
  void didUpdateWidget(OptimisticLike old) {
    super.didUpdateWidget(old);
    if (!_busy && widget.liked != old.liked) _shown = null;
  }

  void _toggle() {
    final next = !(_shown ?? widget.liked);
    if (next) Haptic.tap();
    setState(() => _shown = next);
    if (!_busy) _send(next);
  }

  Future<void> _send(bool want) async {
    _busy = true;
    final result = await widget.send(want);
    if (!mounted) return;
    final latest = _shown ?? widget.liked;
    if (result != null && latest != result) {
      // The user changed their mind while this was on its way.
      return _send(latest);
    }
    setState(() {
      _busy = false;
      // A failed send falls back to what the server last said.
      _shown = result == null || result == widget.liked ? null : result;
    });
  }

  @override
  Widget build(BuildContext context) =>
      widget.builder(context, _shown ?? widget.liked, _toggle);
}

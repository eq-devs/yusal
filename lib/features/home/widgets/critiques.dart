import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:yusal/features/shared/motion/motion.dart';
import 'package:yusal/features/home/state/post.dart';
import 'package:yusal/features/home/repository/post_repository.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/api/api_failure.dart';
import 'package:yusal/features/shared/model/models.dart';
import 'package:yusal/localization/l10n.dart';
import 'package:yusal/features/trust/page.dart';
import 'package:yusal/features/shared/ui/scope.dart';
import 'package:yusal/constant/theme.dart';
import 'package:yusal/features/editor/state/plan_cover.dart';
import 'package:yusal/features/editor/widgets/plan_viewer.dart';
import 'package:yusal/features/shared/ui/widgets.dart';
import 'package:yusal/features/shared/ui/components.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/service/funnel.dart';

/// What the author wants to hear about: the topics picked for a shared
/// house, on one line; nothing when none were.
class FeedbackAsk extends StatelessWidget {
  const FeedbackAsk({super.key, required this.post});
  final HousePost post;
  @override
  Widget build(BuildContext context) {
    if (post.focus.isEmpty) return const SizedBox.shrink();
    return Padding(
        key: const Key('feedback-ask'),
        padding: const EdgeInsets.only(top: YSpace.lg),
        child: Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                  tr3('作者想听听', 'Автор пікір сұрайды', 'Автор спрашивает',
                      'The author asks about',
                      ky: 'Автор пикир сурайт', uz: 'Muallif soʻraydi'),
                  style: YText.label
                      .copyWith(color: YTokens.of(context).muted)),
              for (final f in post.focus) StatusPill(feedbackTopicName(f)),
            ]));
  }
}

/// Comments on a house, newest first, with one level of replies. Plain
/// comments: no stars, topics or "useful" marks to sort through. Ratings
/// and topics left before are kept on the server, not shown. [comments] is
/// the first page; older pages load as the list nears its end.
class CritiqueSection extends ConsumerStatefulWidget {
  const CritiqueSection(
      {super.key,
      required this.post,
      required this.comments,
      required this.mine,
      required this.meId,
      this.focusId,
      this.focusKey,
      this.onSettled,
      this.titled = true});
  final HousePost post;
  final List<PostComment> comments;

  /// Off where the page's own title already counts the comments.
  final bool titled;
  final bool mine;
  final String? meId;

  /// The comment a notice opened the house at: marked, and keyed with
  /// [focusKey] so the page can scroll to it. Older pages are fetched
  /// until it is loaded (a bounded number of them).
  final String? focusId;
  final GlobalKey? focusKey;

  /// Called once, after the first frame or once the search for [focusId]
  /// has ended, with every comment then loaded.
  final ValueChanged<List<PostComment>>? onSettled;
  @override
  ConsumerState<CritiqueSection> createState() => _CritiqueSectionState();
}

class _CritiqueSectionState extends ConsumerState<CritiqueSection> {
  /// Older comments load when the list comes this close to its end: about
  /// a screen ahead, as the home feed does.
  static const _ahead = 700.0;

  ScrollPosition? _position;

  /// A load brought nothing (it failed, or every author was left out):
  /// no more until the reader scrolls again or the first page changes.
  bool _paused = false;
  bool _checkQueued = false;

  CommentPages get _pages => ref.read(commentPagesProvider(widget.post.id));

  /// A comment leaves the list at once, with a way back for as long as
  /// the toast is up; only then is the server told. Nothing asks first.
  void _delete(PostComment c) {
    final posts = ref.read(postRepositoryProvider);
    final pages = _pages..take(c.id);
    toast(
        context,
        tr3('已删除评论', 'Пікір жойылды', 'Комментарий удалён',
            'Comment deleted',
            ky: 'Комментарий өчүрүлдү', uz: 'Izoh oʻchirildi'),
        undo: () => pages.putBack(c.id),
        onPassed: () async {
          try {
            await posts.deleteComment(c.id);
          } on ApiFailure catch (f) {
            pages.putBack(c.id);
            // With the page gone there is nothing to say it on: the
            // comment is there when the house opens again.
            if (!mounted) return;
            Haptic.error();
            toast(context, failureText(f));
          }
        });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _settle());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final position = Scrollable.maybeOf(context)?.position;
    if (identical(position, _position)) return;
    _unlisten();
    _position = position
      ?..addListener(_check)
      ..isScrollingNotifier.addListener(_scrolling);
  }

  @override
  void didUpdateWidget(covariant CritiqueSection old) {
    super.didUpdateWidget(old);
    if (!identical(old.comments, widget.comments)) _paused = false;
  }

  @override
  void dispose() {
    _unlisten();
    super.dispose();
  }

  void _unlisten() {
    _position
      ?..removeListener(_check)
      ..isScrollingNotifier.removeListener(_scrolling);
  }

  Future<void> _settle() async {
    if (!mounted) return;
    final id = widget.focusId;
    if (id != null) await _pages.seek(id);
    if (mounted) widget.onSettled?.call(_pages.items);
  }

  void _scrolling() {
    if (_position?.isScrollingNotifier.value ?? false) _paused = false;
  }

  /// Near the end with more on the server: the next page.
  void _check() {
    final p = _position;
    if (!mounted || _paused || p == null || !p.hasContentDimensions) return;
    final pages = _pages;
    if (pages.loading || !pages.hasMore || p.extentAfter > _ahead) return;
    pages.loadMore().then((added) {
      if (!added) _paused = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    final pages = ref.watch(commentPagesProvider(widget.post.id));
    // A page came in (or the list changed): still near the end, the next.
    if (!pages.loading && pages.hasMore && !_checkQueued) {
      _checkQueued = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _checkQueued = false;
        _check();
      });
    }
    final all = pages.withOlder(widget.comments);
    final top = all.where((c) => c.parentId == null).toList();
    final replies = <String, List<PostComment>>{};
    for (final c in all.where((c) => c.parentId != null)) {
      replies.putIfAbsent(c.parentId!, () => []).add(c);
    }
    for (final r in replies.values) {
      r.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    }
    final shown = [...top]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (widget.titled)
        SectionTitle(
            '${tr3('评论', 'Пікірлер', 'Комментарии', 'Comments', ky: 'Комментарийлер', uz: 'Izohlar')} · ${pages.counted(widget.post).commentCount}'),
      if (!widget.mine) _ComposerEntry(post: widget.post),
      if (top.isEmpty)
        Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
                widget.mine
                    ? tr3('还没有评论', 'Әлі пікір жоқ', 'Комментариев пока нет', 'No comments yet', ky: 'Азырынча комментарий жок', uz: 'Hozircha izoh yoʻq')
                    : tr3(
                        '还没有评论。第一个说说看法吧。',
                        'Әлі пікір жоқ. Бірінші болып жазыңыз.',
                        'Комментариев пока нет. Будьте первым.',
                        'No comments yet. Be the first.',
                        ky: 'Азырынча комментарий жок. Биринчи болуңуз.',
                        uz: 'Hozircha izoh yoʻq. Birinchi boʻling.'),
                style: TextStyle(color: t.muted))),
      for (final c in shown) ...[
        _focus(
            c,
            t,
            _CritiqueTile(
                comment: c,
                post: widget.post,
                onDelete: widget.mine || c.authorId == widget.meId
                    ? () => _delete(c)
                    : null,
                canReply: widget.meId != null)),
        for (final r in replies[c.id] ?? const <PostComment>[])
          Padding(
              padding: const EdgeInsets.only(left: 46),
              child: _focus(
                  r,
                  t,
                  _CritiqueTile(
                      comment: r,
                      post: widget.post,
                      reply: true,
                      onDelete: widget.mine || r.authorId == widget.meId
                          ? () => _delete(r)
                          : null))),
      ],
      // The next page on its way: a row in the shape of a comment.
      if (pages.loading && pages.hasMore)
        const Padding(
            key: Key('critique-more'),
            padding: EdgeInsets.only(top: 16),
            child: SkeletonRow(avatar: true, avatarSize: 36)),
    ]);
  }

  /// The comment a notice is about, on a soft background.
  Widget _focus(PostComment c, YTokens t, Widget tile) => c.id != widget.focusId
      ? tile
      : DecoratedBox(
          key: widget.focusKey ?? Key('critique-focus-${c.id}'),
          decoration: BoxDecoration(
              color: t.accentSoft,
              borderRadius: BorderRadius.circular(YRadius.row)),
          child: tile);
}

/// Opens the critique composer in a sheet. A guest signs in first, so no
/// one types a critique only to be stopped at "send".
Future<void> openCritiqueComposer(BuildContext context, HousePost post) async {
  if (!await requireLogin(context) || !context.mounted) return;
  await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheet) => Padding(
          padding: EdgeInsets.fromLTRB(YSpace.gutter, YSpace.gutter,
              YSpace.gutter, MediaQuery.viewInsetsOf(sheet).bottom + 16),
          child: SingleChildScrollView(
              child: _CritiqueBox(
                  post: post,
                  autofocus: true,
                  onSent: () => closeOwnRoute(sheet)))));
}

/// What stands in for the composer in the list: one line that looks like
/// a field. The full composer (topic, stars, text) opens in a sheet, so the
/// critiques themselves come first, not a form.
class _ComposerEntry extends StatelessWidget {
  const _ComposerEntry({required this.post});
  final HousePost post;
  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    final me = context.session.currentAccount;
    return Semantics(
        button: true,
        label: tr3('写评论', 'Пікір жазу', 'Написать комментарий', 'Write a comment',
            ky: 'Комментарий жазуу', uz: 'Izoh yozish'),
        excludeSemantics: true,
        child: InkWell(
            key: const Key('critique-open'),
            borderRadius: BorderRadius.circular(YRadius.pill),
            onTap: () => openCritiqueComposer(context, post),
            child: Container(
                padding: const EdgeInsets.fromLTRB(6, 6, 14, 6),
                decoration: BoxDecoration(
                    color: t.surface,
                    borderRadius: BorderRadius.circular(YRadius.pill)),
                child: Row(children: [
                  me == null
                      ? SizedBox(
                          width: 28,
                          height: 28,
                          child: Icon(YIcons.edit, size: 18, color: t.muted))
                      : Avatar(me.displayName, size: 28),
                  const SizedBox(width: 10),
                  Expanded(
                      child: Text(
                          post.focus.isEmpty
                              ? tr3('说说你的看法…', 'Пікіріңіз…', 'Что думаете?',
                                  'What do you think?',
                                  ky: 'Эмне ойлойсуз?',
                                  uz: 'Nima deb oʻylaysiz?')
                              : tr3(
                                  '聊聊${post.focus.map(feedbackTopicName).join('、')}…',
                                  '${post.focus.map(feedbackTopicName).join(', ')} туралы не ойлайсыз?',
                                  'Что думаете о: ${post.focus.map(feedbackTopicName).join(', ')}?',
                                  'What do you think about: ${post.focus.map(feedbackTopicName).join(', ')}?',
                                  ky: 'Бул тууралуу эмне ойлойсуз: ${post.focus.map(feedbackTopicName).join(', ')}?',
                                  uz: 'Bu haqda nima deb oʻylaysiz: ${post.focus.map(feedbackTopicName).join(', ')}?'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: t.muted))),
                ]))));
  }
}

class _CritiqueBox extends StatefulWidget {
  const _CritiqueBox({required this.post, this.autofocus = false, this.onSent});
  final HousePost post;
  final bool autofocus;
  final VoidCallback? onSent;
  @override
  State<_CritiqueBox> createState() => _CritiqueBoxState();
}

class _CritiqueBoxState extends State<_CritiqueBox> {
  final text = TextEditingController();
  bool busy = false;

  /// The letters after an "@" being typed at the caret, or null.
  String? mention;

  /// The room the comment points at, if one was picked.
  String? room;

  /// What was written and not sent, by writer and house, for as long as
  /// the app runs: a composer closed by a slip opens with its words.
  /// Nothing of it is written to the phone.
  static final _unsent = <(String?, String), ({String text, String? room})>{};
  late final (String?, String) _draft;

  @override
  void initState() {
    super.initState();
    _draft = (context.session.currentAccount?.id, widget.post.id);
    if (_unsent[_draft] case final kept?) {
      text.text = kept.text;
      room = kept.room;
    }
    text.addListener(_typed);
  }

  void _typed() {
    final at = mentionAt(text.value);
    if (at != mention) setState(() => mention = at);
  }

  /// Puts [name] where the "@…" being typed is, with a space after it.
  void _pick(String name) {
    final caret = text.selection.baseOffset;
    final before = text.text.substring(0, caret);
    final start = before.lastIndexOf('@');
    if (start < 0) return;
    final head = '${before.substring(0, start)}@$name ';
    text.value = TextEditingValue(
        text: head + text.text.substring(caret),
        selection: TextSelection.collapsed(offset: head.length));
  }

  @override
  void dispose() {
    if (text.text.trim().isEmpty) {
      _unsent.remove(_draft);
    } else {
      _unsent[_draft] = (text: text.text, room: room);
    }
    text.dispose();
    super.dispose();
  }

  Future<void> send() async {
    if (text.text.trim().isEmpty) return;
    if (!await requireLogin(context) || !mounted) return;
    setState(() => busy = true);
    try {
      await context
          .read(postRepositoryProvider)
          .comment(widget.post.id, text.text, room: room);
      Funnel.commentPosted(reply: false);
      text.clear();
      room = null;
      if (!mounted) return;
      widget.onSent?.call();
    } on ApiFailure catch (f) {
      if (mounted) toast(context, failureText(f));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      // The field takes the full width; the button sits under it, so
      // the hint and the text being written are never squeezed.
      TextField(
          key: const Key('critique-text'),
          controller: text,
          autofocus: widget.autofocus,
          minLines: 2,
          maxLines: 5,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
              hintText: tr3(
                  '说说布局、造价、施工上的看法…',
                  'Жоспар, баға, құрылыс туралы не ойлайсыз…',
                  'Что думаете о планировке, цене, стройке…',
                  'What do you think about the layout, price, build…',
                  ky: 'План, баа, курулуш жөнүндө эмне ойлойсуз…',
                  uz: 'Reja, narx, qurilish haqida nima deb oʻylaysiz…'))),
      if (mention != null)
        _MentionChoices(post: widget.post, typed: mention!, onPick: _pick),
      // Which room it is about: one tap, or none.
      if (widget.post.snapshotId.isNotEmpty)
        Live<DesignSnapshot?>(
            provider:
                coverSnapshotProvider((widget.post.snapshotId, widget.post.id)),
            loading: const SizedBox.shrink(),
            error: (_, __) => const SizedBox.shrink(),
            builder: (context, snap) {
              final rooms = planRooms(snap);
              if (rooms.isEmpty) return const SizedBox.shrink();
              final t = YTokens.of(context);
              return Padding(
                  padding: const EdgeInsets.only(top: YSpace.sm),
                  child: SingleChildScrollView(
                      key: const Key('critique-rooms'),
                      scrollDirection: Axis.horizontal,
                      child: Row(spacing: YSpace.sm, children: [
                        for (final r in rooms)
                          Semantics(
                              button: true,
                              selected: room == r.id,
                              child: InkWell(
                                  key: Key('critique-room-${r.id}'),
                                  customBorder: const StadiumBorder(),
                                  onTap: () {
                                    Haptic.tick();
                                    setState(() =>
                                        room = room == r.id ? null : r.id);
                                  },
                                  child: ConstrainedBox(
                                      constraints: const BoxConstraints(
                                          minHeight: yTouch),
                                      child: Center(
                                          widthFactor: 1,
                                          child: DecoratedBox(
                                              decoration: ShapeDecoration(
                                                  color: room == r.id
                                                      ? t.ink
                                                      : t.surface,
                                                  shape: const StadiumBorder()),
                                              child: Padding(
                                                  padding:
                                                      const EdgeInsets.fromLTRB(
                                                          14, 8, 14, 8),
                                                  child: Text(r.name,
                                                      maxLines: 1,
                                                      style: TextStyle(
                                                          fontSize: YFont.small,
                                                          fontWeight:
                                                              FontWeight.w600,
                                                          color: room == r.id
                                                              ? t.bg
                                                              : t.ink)))))))),
                      ])));
            }),
      const SizedBox(height: YSpace.md),
      Align(
          alignment: Alignment.centerRight,
          child: FilledButton(
              key: const Key('critique-send'),
              onPressed: busy ? null : send,
              child: Text(tr3('发布', 'Жіберу', 'Отправить', 'Send',
                  ky: 'Жөнөтүү', uz: 'Yuborish')))),
    ]);
  }
}

class _CritiqueTile extends StatelessWidget {
  const _CritiqueTile(
      {required this.comment,
      required this.post,
      required this.onDelete,
      this.canReply = false,
      this.reply = false});
  final PostComment comment;
  final HousePost post;

  /// Takes the comment off the list; null for a comment that is not the
  /// reader's to delete.
  final VoidCallback? onDelete;
  final bool canReply;
  final bool reply;

  Future<void> _reply(BuildContext context) async {
    final text = await askText(
        context,
        tr3('回复', 'Жауап беру', 'Ответить', 'Reply',
            ky: 'Жооп берүү', uz: 'Javob berish'),
        hint: tr3('补充或回答', 'Жауап', 'Ответ', 'Reply',
            ky: 'Жообуңуз…', uz: 'Javobingiz…'),
        ok: tr3('发送', 'Жіберу', 'Отправить', 'Send', ky: 'Жөнөтүү', uz: 'Yuborish'));
    if (text == null || !context.mounted) return;
    final sent = await attempt(
        context,
        () => context
            .read(postRepositoryProvider)
            .comment(post.id, text, parentId: comment.id));
    if (sent != null) Funnel.commentPosted(reply: true);
  }

  @override
  Widget build(BuildContext context) => Padding(
      padding: EdgeInsets.only(top: reply ? 10 : 16),
      // A comment is answered by pulling it aside, as in a chat; the
      // Reply button under it does the same.
      child: SwipeActions(
          enabled: canReply,
          actions: () => [
                PeekAction(
                    label: tr3('回复', 'Жауап беру', 'Ответить', 'Reply',
                        ky: 'Жооп берүү', uz: 'Javob berish'),
                    icon: YIcons.chat,
                    onTap: () => _reply(context)),
              ],
          child: Live<Account?>(
              provider: accountProvider(c.authorId),
              // The words show while the author loads, and if they never do.
              loading: _tile(context, null, known: false),
              error: (context, _) => _tile(context, null, known: false),
              builder: _tile)));

  PostComment get c => comment;

  /// How far Reply and the corner mark reach over the words beside them
  /// for a finger's room: the comment is laid out as it was at 40.
  static const _reach = yTouch - 40;
  static final _cornerMark =
      IconButton.styleFrom(tapTargetSize: MaterialTapTargetSize.shrinkWrap);
  static const _cornerInset = EdgeInsetsDirectional.only(top: 2, end: 2);

  /// [known] is false while the author is loading or could not be read.
  Widget _tile(BuildContext context, Account? a, {bool known = true}) {
              final t = YTokens.of(context);
              final isAuthor = c.authorId == post.ownerId;
              return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                        label: a?.displayName,
                        child: Avatar(a?.displayName ?? '',
                            size: reply ? 28 : 36)),
                    const SizedBox(width: 10),
                    Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                          Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(known ? deletedName(a) : '…',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w700)),
                                if (isAuthor)
                                  StatusPill(
                                      tr3('作者', 'Автор', 'Автор', 'Author',
                                          ky: 'Автор', uz: 'Muallif'),
                                      color: t.ink),
                                // The house's author found it helpful.
                                if (c.helpful)
                                  StatusPill(
                                      key: Key('critique-helpful-${c.id}'),
                                      tr3('有用', 'Пайдалы', 'Полезно', 'Helpful',
                                          ky: 'Пайдалуу', uz: 'Foydali'),
                                      color: t.accent),
                                Text(ago(c.createdAt, context.now),
                                    style: TextStyle(
                                        color: t.muted,
                                        fontSize: YFont.caption)),
                                // The room it points at, by name.
                                if (c.room case final room?
                                    when post.snapshotId.isNotEmpty)
                                  RoomOnPlan(
                                      snapshotId: post.snapshotId,
                                      postId: post.id,
                                      roomId: room,
                                      builder: (context, _, name) => name == null
                                          ? const SizedBox.shrink()
                                          : StatusPill(name,
                                              key: Key('critique-room-of-${c.id}'),
                                              color: t.muted)),
                              ]),
                          if (c.text.isNotEmpty)
                            Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(c.text,
                                    style: const TextStyle(height: 1.4))),
                          if (canReply)
                            // A finger's room: the top of it lies over
                            // the foot of the words above, so the
                            // comment is no taller for it.
                            Reach(
                                over: const EdgeInsets.only(top: _reach),
                                child: TextButton(
                                    key: Key('critique-reply-${c.id}'),
                                    style: TextButton.styleFrom(
                                        padding: const EdgeInsets.only(
                                            top: _reach),
                                        // Under the words' own edge.
                                        minimumSize:
                                            const Size(yTouch, yTouch),
                                        tapTargetSize:
                                            MaterialTapTargetSize.shrinkWrap,
                                        alignment:
                                            AlignmentDirectional.centerStart,
                                        foregroundColor: t.muted),
                                    onPressed: () => _reply(context),
                                    child: Text(tr3('回复', 'Жауап беру',
                                        'Ответить', 'Reply',
                                        ky: 'Жооп берүү',
                                        uz: 'Javob berish')))),
                        ])),
                    // The small mark in the corner, drawn where it was,
                    // in a finger's room that lies a little over the
                    // words beside it.
                    Reach(
                        over: const EdgeInsetsDirectional.only(
                            start: _reach, bottom: _reach),
                        child: onDelete != null
                            ? IconButton(
                                key: Key('critique-delete-${c.id}'),
                                style: _cornerMark,
                                padding: _cornerInset,
                                alignment: AlignmentDirectional.topEnd,
                                tooltip: tr3('删除', 'Жою', 'Удалить', 'Delete',
                                    ky: 'Өчүрүү', uz: 'Oʻchirish'),
                                icon: Icon(YIcons.delete,
                                    size: 16, color: t.muted),
                                onPressed: onDelete)
                            : IconButton(
                                key: Key('critique-report-${c.id}'),
                                style: _cornerMark,
                                padding: _cornerInset,
                                alignment: AlignmentDirectional.topEnd,
                                tooltip: tr3(
                                    '举报或拉黑',
                                    'Шағым не бұғаттау',
                                    'Пожаловаться или заблокировать',
                                    'Report or block',
                                    ky: 'Арыз берүү же бөгөттөө',
                                    uz: 'Shikoyat yoki bloklash'),
                                icon: Icon(YIcons.more,
                                    size: 18, color: t.muted),
                                // Not before its author is known: it
                                // would name them "deleted".
                                onPressed: known
                                    ? () => reportOrBlock(
                                        context, ReportTarget.comment, c.id,
                                        accountId: c.authorId,
                                        name: deletedName(a))
                                    : null)),
                  ]);
  }
}

/// A house's comments over the feed, without leaving it: the sheet opens
/// at half the screen, to read a few and still see the house behind, and
/// is pulled to full height to read on or to answer. Pushed below half,
/// it closes.
Future<void> openCritiqueSheet(BuildContext context, HousePost post) =>
    showMotionSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        // The sheet below resizes by its content; the route does not also
        // slide it away under the same drag.
        enableDrag: false,
        builder: (sheet) => DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.55,
            minChildSize: 0.3,
            maxChildSize: 0.94,
            snap: true,
            snapSizes: const [0.55, 0.94],
            builder: (context, scroll) => SingleChildScrollView(
                key: const Key('critique-sheet'),
                controller: scroll,
                padding: EdgeInsets.fromLTRB(
                    YSpace.gutter,
                    0,
                    YSpace.gutter,
                    MediaQuery.viewInsetsOf(context).bottom + 24),
                child: Live<PostPageData>(
                    provider: postPageProvider(post.id),
                    loading: const SkeletonList(
                        avatar: true,
                        avatarSize: 36,
                        padding: EdgeInsets.only(top: YSpace.xl)),
                    builder: (context, data) {
                      final me = context.session.currentAccount;
                      final p = data.$1 ?? post;
                      return CritiqueSection(
                          post: p,
                          comments: data.$3.items,
                          mine: me?.id == p.ownerId,
                          meId: me?.id);
                    }))));

/// The letters typed after an "@" that the caret stands at the end of
/// (empty right after the "@"), or null when no name is being typed: the
/// "@" must start the text or follow a space, as in an address it does
/// not.
String? mentionAt(TextEditingValue value) {
  final caret = value.selection.baseOffset;
  if (caret < 0 || !value.selection.isCollapsed) return null;
  final m = RegExp(r'(?:^|\s)@([^\s@]{0,24})$')
      .firstMatch(value.text.substring(0, caret));
  return m?.group(1);
}

/// People to name while an "@" is being typed: the author of the house
/// and everyone whose comment on it is loaded, narrowed by the letters so
/// far. A tap writes the name out.
class _MentionChoices extends ConsumerWidget {
  const _MentionChoices(
      {required this.post, required this.typed, required this.onPick});
  final HousePost post;
  final String typed;
  final ValueChanged<String> onPick;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = context.session.currentAccount?.id;
    final q = typed.toLowerCase();
    final ids = <String>{
      post.ownerId,
      for (final c in ref.watch(commentPagesProvider(post.id)).items) c.authorId
    }..remove(me);
    return Padding(
        padding: const EdgeInsets.only(top: YSpace.sm),
        child: Wrap(
            key: const Key('mention-choices'),
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final id in ids.take(8))
                Live<Account?>(
                    provider: accountProvider(id),
                    loading: const SizedBox.shrink(),
                    error: (_, __) => const SizedBox.shrink(),
                    builder: (context, a) => a == null ||
                            a.displayName.isEmpty ||
                            !a.displayName.toLowerCase().contains(q)
                        ? const SizedBox.shrink()
                        : ActionChip(
                            avatar: Avatar(a.displayName, size: 22),
                            label: Text(a.displayName),
                            onPressed: () => onPick(a.displayName))),
            ]));
  }
}

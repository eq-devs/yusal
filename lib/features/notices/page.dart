import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:yusal/features/editor/widgets/plan_fan.dart';
import 'package:yusal/features/editor/widgets/plan_viewer.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:yusal/constant/theme.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/home/repository/post_repository.dart';
import 'package:yusal/features/notices/repository/notice_repository.dart';
import 'package:yusal/features/notices/state/notices.dart';
import 'package:yusal/features/shared/model/admin_models.dart';
import 'package:yusal/features/shared/model/models.dart';
import 'package:yusal/features/shared/motion/motion.dart';
import 'package:yusal/features/shared/ui/components.dart';
import 'package:yusal/features/shared/ui/routes.dart';
import 'package:yusal/features/shared/ui/scope.dart';
import 'package:yusal/features/shared/ui/widgets.dart';
import 'package:yusal/features/trust/page.dart';
import 'package:yusal/features/trust/repository/trust_repository.dart';
import 'package:yusal/service/api/api_failure.dart';
import 'package:yusal/localization/l10n.dart';
import 'package:yusal/service/settings/settings.dart';

/// [child] with the count of unread notices on its corner; nothing on it
/// signed out or with all read.
class UnreadBadge extends StatelessWidget {
  const UnreadBadge(this.child, {super.key});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    // Read out as "2 unread", not a bare number.
    Widget badge(int unread) => Semantics(
        label: unread > 0 ? _unreadLabel(unread) : null,
        child: ExcludeSemantics(
            child: Badge(
                isLabelVisible: unread > 0,
                backgroundColor: t.accent,
                textColor: t.accentInk,
                label: Text(unread > 99 ? '99+' : '$unread'),
                child: child)));
    return OnChange(
        builder: (context) => context.session.currentAccount == null
            ? badge(0)
            : Live<int>(
                provider: unreadProvider,
                loading: badge(0),
                error: (_, __) => badge(0),
                builder: (context, unread) => badge(unread)));
  }
}

/// The notices on the Me sheet: how many are new and the newest two of
/// them, all of it opening the message center.
class NoticesCard extends ConsumerStatefulWidget {
  const NoticesCard({super.key});

  @override
  ConsumerState<NoticesCard> createState() => _NoticesCardState();
}

class _NoticesCardState extends ConsumerState<NoticesCard> {
  @override
  void initState() {
    super.initState();
    // The list may be from before the app went to the background, when no
    // push reached it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) pushArrived(context);
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    final fresh = [
      for (final n in ref.watch(noticesProvider).valueOrNull ??
          const <AppNotification>[])
        if (!n.read) n
    ];
    return Material(
        color: t.card,
        shape: RoundedRectangleBorder(
            side: BorderSide(color: t.line),
            borderRadius: BorderRadius.circular(YRadius.card)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
            key: const Key('me-notices'),
            onTap: () => pushPage<void>(context, (_) => const NoticesPage()),
            child: Padding(
                padding: const EdgeInsets.all(YSpace.lg),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(children: [
                        Expanded(
                            child: Text(
                                tr3('通知', 'Хабарламалар', 'Уведомления',
                                    'Notifications',
                                    ky: 'Билдирмелер', uz: 'Bildirishnomalar'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: YText.bodyStrong)),
                        if (fresh.isNotEmpty)
                          Text(_unreadLabel(fresh.length),
                              style: YText.label.copyWith(color: t.muted)),
                        const SizedBox(width: YSpace.xs),
                        Icon(YIcons.chevronRight, size: 20, color: t.faint),
                      ]),
                      for (final n in fresh.take(2))
                        Padding(
                            padding: const EdgeInsets.only(top: YSpace.sm),
                            child: Row(children: [
                              Container(
                                  width: 6,
                                  height: 6,
                                  decoration: BoxDecoration(
                                      color: t.accent, shape: BoxShape.circle)),
                              const SizedBox(width: YSpace.sm),
                              Expanded(
                                  child: Text(noticeLine(n),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: YText.label)),
                              const SizedBox(width: YSpace.sm),
                              Text(ago(n.createdAt, context.now),
                                  style:
                                      YText.caption.copyWith(color: t.muted)),
                            ])),
                    ]))));
  }
}

/// The three kinds of notice the message center keeps apart.
enum NoticeGroup { comments, interactions, system }

NoticeGroup noticeGroup(NoticeKind k) => switch (k) {
      NoticeKind.postCommented ||
      NoticeKind.commentReplied =>
        NoticeGroup.comments,
      NoticeKind.postLiked ||
      NoticeKind.commentHelpful ||
      NoticeKind.postReused =>
        NoticeGroup.interactions,
      _ => NoticeGroup.system,
    };

String noticeGroupName(NoticeGroup g) => switch (g) {
      NoticeGroup.comments => tr3('评论', 'Пікірлер', 'Комментарии', 'Comments',
          ky: 'Комментарийлер', uz: 'Izohlar'),
      NoticeGroup.interactions => tr3(
          '互动', 'Белсенділік', 'Активность', 'Activity',
          ky: 'Активдүүлүк', uz: 'Faollik'),
      NoticeGroup.system =>
        tr3('系统', 'Жүйе', 'Система', 'System', ky: 'Система', uz: 'Tizim'),
    };

IconData _groupIcon(NoticeGroup g) => switch (g) {
      NoticeGroup.comments => YIcons.chat,
      NoticeGroup.interactions => YIcons.heart,
      NoticeGroup.system => YIcons.shield,
    };

/// One line of a notice: who said what when it is a comment that knows,
/// else what happened, said first.
String noticeLine(AppNotification n) => n.actorName.isNotEmpty &&
        n.text.isNotEmpty &&
        noticeGroup(n.kind) == NoticeGroup.comments
    ? '${n.actorName}${appLang == AppLang.zh ? '：' : ': '}${n.text}'
    : noticeEvent(n);

String _unreadLabel(int n) =>
    tr3('$n 条未读', '$n оқылмаған', 'Непрочитанных: $n', '$n unread',
        ky: '$n окулбаган', uz: '$n ta oʻqilmagan');

/// The unread count on a row, read out as "3 unread".
Widget _countBadge(YTokens t, int unread) => Semantics(
    label: _unreadLabel(unread),
    excludeSemantics: true,
    child: Badge(
        backgroundColor: t.accent,
        textColor: t.accentInk,
        label: Text(unread > 99 ? '99+' : '$unread')));

/// Signed out, a link or push to the notices asks to sign in first.
class _SignInFirst extends StatelessWidget {
  const _SignInFirst();
  @override
  Widget build(BuildContext context) => EmptyState(
      icon: YIcons.bell,
      title: tr3(
          '登录后查看通知',
          'Хабарламаларды көру үшін кіріңіз',
          'Войдите, чтобы увидеть уведомления',
          'Sign in to see your notifications',
          ky: 'Билдирмелерди көрүү үчүн кириңиз',
          uz: 'Bildirishnomalarni koʻrish uchun kiring'),
      action: FilledButton(
          onPressed: () => requireLogin(context),
          child: Text(tr3('登录', 'Кіру', 'Войти', 'Sign in',
              ky: 'Кирүү', uz: 'Kirish'))));
}

/// The message center: every notice newest first, narrowed by a pill to
/// comments, activity (likes, helpful marks, designs started from mine) or
/// system messages (moderators' decisions), each pill with its unread
/// count; each is a page, so a swipe goes from one to the next. A notice
/// comes up whole in a sheet, which opens the house or comment.
class NoticesPage extends StatefulWidget {
  const NoticesPage({super.key, this.group});

  /// The pill chosen on opening; none shows every notice.
  final NoticeGroup? group;
  @override
  State<NoticesPage> createState() => _NoticesPageState();
}

class _NoticesPageState extends State<NoticesPage> {
  final _refresh = LiveRefresh();

  /// "All", then each group: the pages, in the pills' order.
  static const _kinds = <NoticeGroup?>[null, ...NoticeGroup.values];
  late int _at = _kinds.indexOf(widget.group);
  late final _pages = PageController(initialPage: _at);
  final _pills = [for (final _ in _kinds) GlobalKey()];

  @override
  void initState() {
    super.initState();
    // The list may be from before the app went to the background, when no
    // push reached it: opening the page fetches it again.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) pushArrived(context);
    });
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  /// A pill slides its page in, as a swipe would.
  void _show(int i) {
    if (!_pages.hasClients) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _pages.jumpToPage(i);
    } else {
      _pages.animateToPage(i,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic);
    }
  }

  @override
  // Rebuilt on sign-in and sign-out.
  Widget build(BuildContext context) => OnChange(builder: _build);

  Widget _build(BuildContext context) {
    watchLang(context);
    final t = YTokens.of(context);
    final title = Text(tr3('通知', 'Хабарламалар', 'Уведомления', 'Notifications',
        ky: 'Билдирмелер', uz: 'Bildirishnomalar'));
    if (context.session.currentAccount == null) {
      return Scaffold(appBar: AppBar(title: title), body: const _SignInFirst());
    }
    return Live<List<AppNotification>>(
        fadeIn: true,
        refresh: _refresh,
        loading: Scaffold(
            appBar: AppBar(title: title),
            body: const SkeletonList(
                padding: EdgeInsets.fromLTRB(20, 20, 20, 0))),
        provider: noticesProvider,
        builder: (context, list) {
          final unread = list.where((n) => !n.read).length;
          Widget page(NoticeGroup? g) {
            final shown = [
              for (final n in list)
                if (g == null || noticeGroup(n.kind) == g) n
            ];
            return BrandRefresh(
                onRefresh: _refresh.call,
                child: ListView(
                    key: PageStorageKey('notices-${g?.name ?? 'all'}'),
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: EdgeInsets.only(
                        bottom: 8 + MediaQuery.paddingOf(context).bottom),
                    children: [
                      if (shown.isEmpty)
                        Padding(
                            padding: const EdgeInsets.only(top: 80),
                            child: EmptyState(
                                icon: g == null ? YIcons.bell : _groupIcon(g),
                                art: PlanFan(
                                    badge: g == null
                                        ? YIcons.bell
                                        : _groupIcon(g)),
                                title: tr3('还没有通知', 'Хабар жоқ', 'Пока пусто',
                                    'Nothing yet',
                                    ky: 'Азырынча бош', uz: 'Hozircha boʻsh')))
                      else
                        for (final (i, n) in shown.indexed)
                          AccordionItem(
                              trails: true,
                              child: Column(children: [
                                if (i > 0)
                                  const Divider(indent: 68, endIndent: 20),
                                Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 20),
                                    child: _NoticeRow(n: n, t: t)),
                              ])),
                    ]));
          }

          return Scaffold(
              appBar: AppBar(title: title, actions: [
                IconButton(
                    key: const Key('notices-read-all'),
                    onPressed: unread == 0
                        ? null
                        : () async {
                            // A second tap while the first is out does
                            // nothing.
                            if (_readingAll) return;
                            _readingAll = true;
                            final Object? done;
                            try {
                              done = await attempt(context, () async {
                                await context
                                    .read(notificationRepositoryProvider)
                                    .markAllRead();
                                return true;
                              },
                                  success: tr3('已全部标为已读', 'Барлығы оқылды',
                                      'Все прочитаны', 'All marked read',
                                      ky: 'Баары окулду',
                                      uz: 'Hammasi oʻqildi'));
                            } finally {
                              _readingAll = false;
                            }
                            if (done != null && context.mounted) {
                              pushArrived(context);
                            }
                          },
                    // Off with nothing unread; a long label would not fit
                    // the bar at large text sizes.
                    tooltip: tr3('全部标为已读', 'Бәрін оқылды деп белгілеу',
                        'Отметить все прочитанными', 'Mark all read',
                        ky: 'Баарын окулду деп белгилөө',
                        uz: 'Hammasini oʻqildi deb belgilash'),
                    icon: const Icon(YIcons.check)),
                const SizedBox(width: YSpace.xs),
              ]),
              body: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // One row, whatever the text size: the list keeps the
                    // page, and the pill of the page shown slides into view.
                    SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
                        child: Row(spacing: YSpace.sm, children: [
                          for (final (i, g) in _kinds.indexed)
                            KeyedSubtree(
                                key: _pills[i],
                                child: _GroupPill(
                                    key:
                                        Key('notice-group-${g?.name ?? 'all'}'),
                                    label: g == null
                                        ? tr3('全部', 'Барлығы', 'Все', 'All',
                                            ky: 'Баары', uz: 'Hammasi')
                                        : noticeGroupName(g),
                                    unread: g == null
                                        ? 0
                                        : list
                                            .where((n) =>
                                                !n.read &&
                                                noticeGroup(n.kind) == g)
                                            .length,
                                    selected: _at == i,
                                    onTap: () => _show(i))),
                        ])),
                    // Each kind is a page: a swipe goes to the next one.
                    Expanded(
                        child: PageView(
                            key: const Key('notice-pages'),
                            controller: _pages,
                            onPageChanged: (i) {
                              setState(() => _at = i);
                              final pill = _pills[i].currentContext;
                              if (pill != null) {
                                Scrollable.ensureVisible(pill,
                                    alignment: 0.5,
                                    duration:
                                        const Duration(milliseconds: 200));
                              }
                            },
                            children: [for (final g in _kinds) page(g)])),
                  ]));
        });
  }
}

/// A pill that narrows the list to one group, with its unread count.
class _GroupPill extends StatelessWidget {
  const _GroupPill(
      {super.key,
      required this.label,
      required this.unread,
      required this.selected,
      required this.onTap});
  final String label;
  final int unread;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    return Semantics(
        button: true,
        selected: selected,
        child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: () {
              Haptic.tick();
              onTap();
            },
            child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: yTouch),
                child: Center(
                    widthFactor: 1,
                    child: AnimatedContainer(
                        duration: MediaQuery.disableAnimationsOf(context)
                            ? Duration.zero
                            : const Duration(milliseconds: 200),
                        decoration: ShapeDecoration(
                            color: selected ? t.ink : t.surface,
                            shape: const StadiumBorder()),
                        child: Padding(
                            padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
                            child:
                                Row(mainAxisSize: MainAxisSize.min, children: [
                              Flexible(
                                  child: Text(label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                          fontSize: YFont.small,
                                          fontWeight: FontWeight.w600,
                                          color: selected ? t.bg : t.ink))),
                              if (unread > 0) ...[
                                const SizedBox(width: 6),
                                _countBadge(t, unread),
                              ],
                            ])))))));
  }
}

/// A notice in its group: an unread dot, what happened, what they said,
/// and the house and when.
class _NoticeRow extends StatelessWidget {
  const _NoticeRow({required this.n, required this.t});
  final AppNotification n;
  final YTokens t;

  @override
  Widget build(BuildContext context) {
    final row = Semantics(
        button: true,
        label: n.read
            ? null
            : tr3('未读', 'Оқылмаған', 'Не прочитано', 'Unread',
                ky: 'Окулбаган', uz: 'Oʻqilmagan'),
        child: InkWell(
            key: Key('notice-${n.id}'),
            onTap: () => showNotice(context, n),
            child: Padding(
                padding: const EdgeInsets.symmetric(vertical: YSpace.md),
                child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                          width: 36,
                          child: Stack(clipBehavior: Clip.none, children: [
                            // Who did it; a moderator's decision has no face.
                            if (n.actorName.isNotEmpty)
                              ExcludeSemantics(
                                  child: Avatar(n.actorName, size: 36))
                            else
                              Container(
                                  width: 36,
                                  height: 36,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                      color: t.surface, shape: BoxShape.circle),
                                  child: Icon(noticeIcon(n.kind),
                                      size: 18, color: t.ink)),
                            if (!n.read)
                              Positioned(
                                  right: 0,
                                  top: -2,
                                  child: Container(
                                      key: Key('notice-unread-${n.id}'),
                                      width: 8,
                                      height: 8,
                                      decoration: BoxDecoration(
                                          color: t.accent,
                                          shape: BoxShape.circle))),
                          ])),
                      const SizedBox(width: YSpace.md),
                      Expanded(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                            // All of it is in the sheet the row opens.
                            Text(noticeEvent(n),
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    fontSize: YFont.body,
                                    fontWeight: n.read
                                        ? FontWeight.w400
                                        : FontWeight.w700)),
                            if (n.text.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(_said(n),
                                  maxLines: 4,
                                  overflow: TextOverflow.ellipsis,
                                  style: YText.body.copyWith(color: t.muted)),
                            ],
                            const SizedBox(height: 2),
                            // The time first: a long house name gives way.
                            Text(
                                [
                                  ago(n.createdAt, context.now),
                                  // A removed comment's title is its own
                                  // words, already quoted above.
                                  if (n.title.isNotEmpty &&
                                      n.kind != NoticeKind.accountRestricted &&
                                      !(n.kind == NoticeKind.contentRemoved &&
                                          n.commentId.isNotEmpty))
                                    noticeGroup(n.kind) == NoticeGroup.system
                                        ? reasonText(n.title)
                                        : n.title,
                                ].join(' · '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: YText.caption.copyWith(color: t.muted)),
                          ])),
                      // The house it is about, as its drawing; at large text
                      // the words get the whole row.
                      if (n.refType == RefType.post &&
                          n.kind != NoticeKind.contentRemoved &&
                          MediaQuery.textScalerOf(context).scale(1) <= 1.3)
                        Padding(
                            padding: const EdgeInsetsDirectional.only(
                                start: YSpace.md),
                            child: _HousePicture(n.refId, size: 52)),
                    ]))));
    return row;
  }
}

/// The drawing of the house a notice is about; nothing while it loads or
/// when the house has none.
class _HousePicture extends StatefulWidget {
  const _HousePicture(this.postId, {this.size, this.height});
  final String postId;

  /// A square of this side, or with [height] a strip as wide as it gets.
  final double? size;
  final double? height;
  @override
  State<_HousePicture> createState() => _HousePictureState();
}

class _HousePictureState extends State<_HousePicture> {
  ImageProvider? _image;

  @override
  void initState() {
    super.initState();
    void take(List<int>? bytes) {
      if (bytes == null || bytes.isEmpty) return;
      _image = MemoryImage(Uint8List.fromList(bytes));
    }

    final found =
        context.read(postRepositoryProvider).postPreview(widget.postId);
    if (found is! Future<List<int>?>) {
      take(found);
    } else {
      found.then((bytes) {
        if (mounted) setState(() => take(bytes));
      }, onError: (Object _) {
        // No picture is shown as no picture.
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    final image = _image;
    if (image == null) return const SizedBox.shrink();
    return ExcludeSemantics(
        child: Container(
            width: widget.size,
            height: widget.height ?? widget.size,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
                color: t.surface,
                borderRadius: BorderRadius.circular(
                    widget.height != null ? YRadius.card : YRadius.control)),
            child: Image(
                image: image,
                fit: widget.height != null ? BoxFit.contain : BoxFit.cover,
                gaplessPlayback: true)));
  }
}

IconData noticeIcon(NoticeKind k) => switch (k) {
      NoticeKind.postLiked => YIcons.heart,
      NoticeKind.postReused => YIcons.copy,
      NoticeKind.postCommented || NoticeKind.commentReplied => YIcons.chat,
      NoticeKind.commentHelpful => YIcons.thumb,
      NoticeKind.contentRemoved ||
      NoticeKind.accountRestricted =>
        YIcons.shield,
      NoticeKind.reportResolved => YIcons.flag,
      NoticeKind.accountRestored || NoticeKind.appealAnswered => YIcons.gavel,
      _ => YIcons.bell,
    };

/// A notice tapped in the list comes up whole over the list: who, all of
/// what they said, the house, and what can be done about it.
Future<void> showNotice(BuildContext context, AppNotification n) {
  // Opening it reads it; the mark follows in the background.
  if (!n.read) {
    context.read(notificationRepositoryProvider).markRead(n.id).then((_) {
      if (context.mounted) pushArrived(context);
    }, onError: (Object _) {});
  }
  return showMotionSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => NoticeSheet(n));
}

/// What [showNotice] shows.
class NoticeSheet extends StatelessWidget {
  const NoticeSheet(this.n, {super.key});
  final AppNotification n;
  @override
  Widget build(BuildContext context) => SafeArea(
      child: Padding(
          padding:
              EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
          child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
              child: _NoticeDetail(n))));
}

/// Opens what a tapped push is about: its notice's detail, or with older
/// pushes that name no notice, the notices list.
Future<void> openPush(BuildContext context, Map<String, dynamic> data) async {
  // Two taps at once (or a push and its copy) would each ask to sign in:
  // the later one waits and is opened after the sign-in. Signed in, each
  // opens at once.
  final nav = Navigator.of(context);
  final busy = _signingIn;
  if (busy != null &&
      busy.mounted &&
      identical(busy, nav) &&
      context.session.currentAccount == null) {
    _waiting.add(data);
    return;
  }
  // Only a call that signs in starts the queue; one already signed in
  // leaves taps waiting on another sign-in to it.
  final signedIn = context.session.currentAccount != null;
  _signingIn = nav;
  if (!signedIn) _waiting.clear();
  try {
    // Signed out (the push came for the account used before): sign in first.
    if (!await requireLogin(context) || !context.mounted) return;
  } finally {
    if (identical(_signingIn, nav)) _signingIn = null;
  }
  // Every tap made during the sign-in opens, the newest on top.
  final all = [data, if (!signedIn) ..._waiting];
  if (!signedIn) _waiting.clear();
  // A notice tapped twice opens where its last tap put it.
  final seen = <Object?>{};
  final taps = [
    for (final tap in all.reversed)
      if (tap['notice_id'] is! String || seen.add(tap['notice_id'])) tap
  ].reversed;
  for (final tap in taps) {
    if (!context.mounted) return;
    unawaited(_openTapped(context, tap));
  }
}

Future<void> _openTapped(
    BuildContext context, Map<String, dynamic> data) async {
  final id = data['notice_id'];
  // The same notice tapped again while its page is open.
  final route = id is String
      ? NoticeDetailPage.open[id]?.where((r) => r.isActive).lastOrNull
      : null;
  // On top already: it is there. Under other pages (perhaps one with
  // unsaved work) a fresh one opens above them instead.
  if (route != null && route.isCurrent) return;
  // Two taps in one frame: the first page has not registered itself yet.
  if (id is String && !_opening.add(id)) return;
  if (id is String) {
    WidgetsBinding.instance.addPostFrameCallback((_) => _opening.remove(id));
  }
  final Destination to =
      id is String && id.isNotEmpty ? ToNotice(id) : const ToNotices();
  await pushPage<void>(context, (_) => pageFor(to));
}

/// A notice's quoted text: people's words as written, a moderator's preset
/// reason in words.
String _said(AppNotification n) =>
    noticeGroup(n.kind) == NoticeGroup.comments ? n.text : reasonText(n.text);

bool _readingAll = false;

NavigatorState? _signingIn;
final _waiting = <Map<String, dynamic>>[];
final _opening = <String>{};

/// A push arrived while the app is open: the bell and the list count it
/// at once.
void pushArrived(BuildContext context) =>
    ProviderScope.containerOf(context, listen: false)
        .invalidate(noticesProvider);

/// One notice: what happened, who did it and what they said, the house it
/// is about, and the way in (the house, the comment, or an appeal).
class NoticeDetailPage extends StatefulWidget {
  const NoticeDetailPage({super.key, required this.noticeId, this.notice});
  final String noticeId;
  final AppNotification? notice;

  /// The notices whose page is open now, and the routes of those pages.
  static final open = <String, List<ModalRoute<Object?>>>{};

  @override
  State<NoticeDetailPage> createState() => _NoticeDetailPageState();
}

class _NoticeDetailPageState extends State<NoticeDetailPage> {
  late Future<AppNotification> _notice;
  ModalRoute<Object?>? _route;

  /// The account the notice was fetched for: after a sign-in (a saved
  /// session that had run out) it is fetched again.
  String? _fetchedFor;

  @override
  void dispose() {
    final routes = NoticeDetailPage.open[widget.noticeId];
    routes?.remove(_route);
    if (routes != null && routes.isEmpty) {
      NoticeDetailPage.open.remove(widget.noticeId);
    }
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route != null && route != _route) {
      NoticeDetailPage.open.putIfAbsent(widget.noticeId, () => [])
        ..remove(_route)
        ..add(route);
      _route = route;
    }
  }

  @override
  void initState() {
    super.initState();
    _fetch(known: widget.notice);
  }

  void _fetch({required AppNotification? known}) {
    final repo = context.read(notificationRepositoryProvider);
    _fetchedFor = context.session.currentAccount?.id;
    _notice = known != null
        ? Future.value(known)
        : repo.notification(widget.noticeId);
    // Opening it reads it; the mark follows in the background.
    _notice.then((n) {
      if (n.read) return;
      repo.markRead(n.id).then((_) {
        if (mounted) pushArrived(context);
      }, onError: (Object _) {});
    }, onError: (Object _) {});
  }

  @override
  // Rebuilt on sign-in and sign-out.
  Widget build(BuildContext context) => OnChange(builder: _build);

  Widget _build(BuildContext context) {
    watchLang(context);
    final account = context.session.currentAccount?.id;
    // Signed out (a session that ran out): the next sign-in fetches again,
    // whichever account it is.
    if (account == null) {
      _fetchedFor = null;
    } else if (account != _fetchedFor) {
      _fetch(known: null);
    }
    return PageScaffold(
        title: tr3('通知', 'Хабарлама', 'Уведомление', 'Notification',
            ky: 'Билдирме', uz: 'Bildirishnoma'),
        body: context.session.currentAccount == null
            ? const _SignInFirst()
            : FutureBuilder<AppNotification>(
                // A new fetch (retry, another account) starts from loading,
                // not from the last answer.
                key: ObjectKey(_notice),
                future: _notice,
                builder: (context, snap) {
                  final e = snap.error;
                  if (e is ApiFailure && e.code == ApiCodes.notFound) {
                    return EmptyState(
                        icon: YIcons.bell,
                        title: tr3(
                            '这条通知已不存在',
                            'Бұл хабарлама жоқ',
                            'Этого уведомления больше нет',
                            'This notification is gone',
                            ky: 'Бул билдирме жок',
                            uz: 'Bu bildirishnoma yoʻq'));
                  }
                  if (e != null) {
                    // Offline or the server failed: say so, and try again.
                    return EmptyState(
                        icon: YIcons.bell,
                        title: failureText(e),
                        action: OutlinedButton(
                            key: const Key('notice-detail-retry'),
                            onPressed: () =>
                                setState(() => _fetch(known: null)),
                            child: Text(retryText)));
                  }
                  final n = snap.data;
                  if (n == null) return const SkeletonList(count: 2);
                  return _NoticeDetail(n,
                      key: ValueKey('${n.id}/$_fetchedFor'));
                }));
  }
}

class _NoticeDetail extends StatefulWidget {
  const _NoticeDetail(this.n, {super.key});
  final AppNotification n;
  @override
  State<_NoticeDetail> createState() => _NoticeDetailState();
}

class _NoticeDetailState extends State<_NoticeDetail> {
  AppNotification get n => widget.n;

  /// An appeal was filed from this page: the button says so.
  bool _appealed = false;

  /// An appeal is being written or sent: a second tap waits.
  bool _sending = false;

  /// For an answered appeal, the appeal: its outcome is said here.
  Appeal? _answer;

  String get _appealTarget =>
      n.kind == NoticeKind.accountRestricted ? 'account' : n.refType.name;

  @override
  void initState() {
    super.initState();
    // An appeal already waiting on this decision: say so, not "Appeal".
    context.read(moderationRepositoryProvider).myAppeals().then((list) {
      if (n.kind == NoticeKind.appealAnswered && mounted) {
        setState(
            () => _answer = list.where((a) => a.id == n.refId).firstOrNull);
      }
      final waiting = list.any((a) =>
          a.status == AppealStatus.open &&
          a.target == _appealTarget &&
          (a.target == 'account' || a.targetId == n.refId));
      if (waiting && mounted) setState(() => _appealed = true);
    }, onError: (Object _) {});
    if (_answerable) {
      // Not found (deleted since, or far back): the start of it stays.
      _find().catchError((Object _) {});
    }
  }

  bool get _aboutComment => n.commentId.isNotEmpty;

  /// Someone's words on a house, which can be answered here.
  bool get _answerable =>
      _aboutComment &&
      (n.kind == NoticeKind.postCommented ||
          n.kind == NoticeKind.commentReplied);

  /// The comment itself, once found: the notice carries only its start.
  PostComment? _comment;

  /// The plan the house was published with, for a comment about a room.
  String? _snapshotId;
  final _reply = TextEditingController();
  bool _replying = false;

  @override
  void dispose() {
    _reply.dispose();
    super.dispose();
  }

  Future<void> _find() async {
    final posts = context.read(postRepositoryProvider);
    String? before;
    // The newest pages: a notice is about something recent.
    for (var i = 0; i < 3; i++) {
      final page = await posts.commentPage(n.refId, before: before);
      final found = page.items.where((c) => c.id == n.commentId).firstOrNull;
      if (found != null) {
        if (mounted) setState(() => _comment = found);
        if (found.room != null) {
          final post = await posts.post(n.refId);
          if (mounted && post != null && post.snapshotId.isNotEmpty) {
            setState(() => _snapshotId = post.snapshotId);
          }
        }
        return;
      }
      before = page.next;
      if (before == null) return;
    }
  }

  Future<void> _sendReply() async {
    final c = _comment;
    final text = _reply.text.trim();
    if (c == null || text.isEmpty || _replying) return;
    setState(() => _replying = true);
    try {
      final sent = await attempt(
          context,
          () => context
              .read(postRepositoryProvider)
              .comment(n.refId, text, parentId: c.parentId ?? c.id),
          success: tr3(
              '已回复', 'Жауап жіберілді', 'Ответ отправлен', 'Reply sent',
              ky: 'Жооп жөнөтүлдү', uz: 'Javob yuborildi'));
      if (sent != null && mounted) {
        _reply.clear();
        FocusScope.of(context).unfocus();
      }
    } finally {
      if (mounted) setState(() => _replying = false);
    }
  }

  Future<void> _markHelpful() async {
    final c = _comment;
    if (c == null) return;
    Haptic.tick();
    final done = await attempt(
        context,
        () =>
            context.read(postRepositoryProvider).markHelpful(c.id, !c.helpful));
    if (done != null && mounted) setState(() => _comment = done);
  }

  /// A notice about someone's act on my house, with their name known.
  bool get _named =>
      n.actorName.isNotEmpty &&
      const {
        NoticeKind.postLiked,
        NoticeKind.postReused,
        NoticeKind.postCommented,
        NoticeKind.commentReplied,
        NoticeKind.commentHelpful,
      }.contains(n.kind);

  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    final restricted = n.kind == NoticeKind.accountRestricted;
    final removed = n.kind == NoticeKind.contentRemoved;
    // A removed house no longer opens; a removed review's house still does.
    final open = restricted || (removed && !_aboutComment)
        ? null
        : refDestination(n.refType, n.refId);
    final Destination? to = switch (open) {
      ToPost(:final postId) => ToPost(postId,
          comments: _aboutComment && !removed,
          commentId: removed ? null : n.commentId),
      _ => open,
    };
    // Appeals are filed against a house or an account; a removed review
    // has no appeal of its own yet.
    final canAppeal = restricted || (removed && !_aboutComment);
    final openLabel = switch (to) {
      ToPost() when _aboutComment && !removed => tr3(
          '查看这条评论', 'Пікірді ашу', 'Открыть комментарий', 'Open the comment',
          ky: 'Комментарийди ачуу', uz: 'Izohni ochish'),
      ToPost() => tr3('查看房子', 'Үйді ашу', 'Открыть дом', 'Open the house',
          ky: 'Үйдү ачуу', uz: 'Uyni ochish'),
      ToAppeals() => tr3(
          '查看我的申诉', 'Апелляцияларым', 'Мои обжалования', 'My appeals',
          ky: 'Менин даттанууларым', uz: 'Mening apellyatsiyalarim'),
      _ => tr3('打开', 'Ашу', 'Открыть', 'Open', ky: 'Ачуу', uz: 'Ochish'),
    };
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(noticeIcon(n.kind), color: t.accent, size: 28),
        const SizedBox(width: YSpace.md),
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          // Who did it, when known, then the house it is about.
          Text(_named ? noticeEvent(n) : noticeText(n),
              key: const Key('notice-detail-text'), style: YText.bodyStrong),
          if (_named && n.title.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(quoteTitle(n.title), style: YText.body),
          ],
          const SizedBox(height: YSpace.xs),
          Text(ago(n.createdAt, context.now),
              style: YText.caption.copyWith(color: t.muted)),
        ])),
      ]),
      if (n.actorName.isNotEmpty && !_named) ...[
        const SizedBox(height: YSpace.lg),
        Row(children: [
          Icon(YIcons.profile, size: 18, color: t.muted),
          const SizedBox(width: YSpace.sm),
          Expanded(
              child: Text(n.actorName,
                  key: const Key('notice-detail-actor'), style: YText.body)),
        ]),
      ],
      if (n.text.isNotEmpty) ...[
        const SizedBox(height: YSpace.md),
        // A helpful mark quotes my own comment, not the one who marked it.
        if (n.kind == NoticeKind.commentHelpful)
          Padding(
              padding: const EdgeInsets.only(bottom: YSpace.xs),
              child: Text(
                  tr3('你的评论', 'Сіздің пікіріңіз', 'Ваш комментарий',
                      'Your comment',
                      ky: 'Сиздин комментарийиңиз', uz: 'Sizning izohingiz'),
                  style: YText.caption.copyWith(color: t.muted))),
        // A moderator's reason or outcome is labelled, not quoted like
        // someone's words.
        if (n.kind == NoticeKind.reportResolved ||
            (n.kind == NoticeKind.contentRemoved && n.commentId.isEmpty))
          Text(
              key: const Key('notice-detail-quote'),
              '${n.kind == NoticeKind.reportResolved ? tr3('结果', 'Нәтижесі', 'Итог', 'Outcome', ky: 'Жыйынтыгы', uz: 'Natija') : tr3('原因', 'Себебі', 'Причина', 'Reason', ky: 'Себеби', uz: 'Sababi')}${appLang == AppLang.zh ? '：' : ': '}${_said(n)}',
              style: YText.body)
        else
          YCard(
              key: const Key('notice-detail-quote'),
              child: Text(_comment?.text ?? _said(n), style: YText.body)),
      ],
      // The house, as its drawing.
      if (n.refType == RefType.post && !removed) ...[
        const SizedBox(height: YSpace.md),
        // The room they mean, marked on its floor; else the whole house.
        if ((_comment?.room, _snapshotId) case (final room?, final snap?))
          RoomOnPlan(
              snapshotId: snap,
              postId: n.refId,
              roomId: room,
              builder: (context, plan, name) => plan == null
                  ? _HousePicture(n.refId, height: 168)
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                          ClipRRect(
                              borderRadius: BorderRadius.circular(YRadius.card),
                              child: SizedBox(
                                  key: const Key('notice-detail-room'),
                                  height: 200,
                                  width: double.infinity,
                                  child: ExcludeSemantics(child: plan))),
                          const SizedBox(height: YSpace.xs),
                          Text(name!,
                              style: YText.caption.copyWith(color: t.muted)),
                        ]))
        else
          _HousePicture(n.refId, height: 168),
      ],
      if (_comment case final c?) ...[
        const SizedBox(height: YSpace.md),
        Row(children: [
          Expanded(
              child: TextField(
                  key: const Key('notice-detail-reply'),
                  controller: _reply,
                  minLines: 1,
                  maxLines: 4,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _sendReply(),
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                      hintText: tr3(
                          '回复 ${n.actorName}',
                          '${n.actorName} — жауап',
                          'Ответить ${n.actorName}',
                          'Reply to ${n.actorName}',
                          ky: '${n.actorName} — жооп',
                          uz: '${n.actorName}ga javob')))),
          const SizedBox(width: YSpace.sm),
          IconButton.filled(
              key: const Key('notice-detail-send'),
              tooltip: sendText,
              onPressed:
                  _reply.text.trim().isEmpty || _replying ? null : _sendReply,
              icon: const Icon(YIcons.send)),
        ]),
        // Only the house's author says a critique was useful.
        if (n.kind == NoticeKind.postCommented && c.parentId == null) ...[
          const SizedBox(height: YSpace.sm),
          Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                  key: const Key('notice-detail-helpful'),
                  style: TextButton.styleFrom(padding: EdgeInsets.zero),
                  onPressed: _markHelpful,
                  icon: Icon(YIcons.thumb,
                      size: 18, color: c.helpful ? t.accent : null),
                  label: Text(c.helpful
                      ? tr3('已标为有用', 'Пайдалы деп белгіленді',
                          'Отмечено полезным', 'Marked useful',
                          ky: 'Пайдалуу деп белгиленди',
                          uz: 'Foydali deb belgilandi')
                      : tr3('有用', 'Пайдалы', 'Полезно', 'Useful',
                          ky: 'Пайдалуу', uz: 'Foydali')))),
        ],
      ],
      if (_answer case final a?) ...[
        const SizedBox(height: YSpace.md),
        Text(appealStatusText(a.status),
            key: const Key('notice-detail-outcome'), style: YText.bodyStrong),
        if (a.resolution.isNotEmpty) ...[
          const SizedBox(height: YSpace.xs),
          Text(reasonText(a.resolution), style: YText.body),
        ],
      ],
      // A restriction's reason, or the note it was lifted with.
      if ((restricted || n.kind == NoticeKind.accountRestored) &&
          n.title.isNotEmpty) ...[
        const SizedBox(height: YSpace.md),
        Text(
            '${restricted ? tr3('原因', 'Себебі', 'Причина', 'Reason', ky: 'Себеби', uz: 'Sababi') : tr3('说明', 'Түсіндірме', 'Пояснение', 'Note', ky: 'Түшүндүрмө', uz: 'Izoh')}${appLang == AppLang.zh ? '：' : ': '}${reasonText(n.title)}',
            style: YText.body),
      ],
      const SizedBox(height: YSpace.xl),
      if (canAppeal)
        FilledButton(
            key: const Key('notice-detail-appeal'),
            style: FilledButton.styleFrom(minimumSize: const Size(0, yTouch)),
            onPressed: _appealed || _sending
                ? null
                : () async {
                    setState(() => _sending = true);
                    var sent = false;
                    try {
                      sent =
                          await appealDecision(context, _appealTarget, n.refId);
                    } finally {
                      if (mounted) setState(() => _sending = false);
                    }
                    if (sent && mounted) setState(() => _appealed = true);
                  },
            child: Text(_appealed
                ? tr3('已申诉', 'Апелляция жіберілді', 'Обжалование отправлено',
                    'Appeal sent',
                    ky: 'Даттануу жөнөтүлдү', uz: 'Apellyatsiya yuborildi')
                : tr3('申诉', 'Апелляция беру', 'Обжаловать', 'Appeal',
                    ky: 'Даттануу', uz: 'Apellyatsiya berish'))),
      if (to != null) ...[
        if (canAppeal) const SizedBox(height: YSpace.sm),
        if (canAppeal)
          OutlinedButton(
              key: const Key('notice-detail-open'),
              style:
                  OutlinedButton.styleFrom(minimumSize: const Size(0, yTouch)),
              onPressed: () => pushPage<void>(context, (_) => pageFor(to)),
              child: Text(openLabel))
        else
          FilledButton(
              key: const Key('notice-detail-open'),
              style: FilledButton.styleFrom(minimumSize: const Size(0, yTouch)),
              onPressed: () => pushPage<void>(context, (_) => pageFor(to)),
              child: Text(openLabel)),
      ],
    ]);
  }
}

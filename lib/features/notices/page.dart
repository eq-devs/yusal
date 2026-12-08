import 'dart:async';

import 'package:flutter/material.dart';
import 'package:yusal/features/editor/widgets/plan_fan.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:yusal/constant/theme.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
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

/// Bell button with the count of unread notices; signed out it asks to
/// sign in first.
class NoticesButton extends StatelessWidget {
  const NoticesButton({super.key});
  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    Widget button(int unread) => IconButton(
        key: const Key('notices-button'),
        tooltip: tr3('通知', 'Хабарламалар', 'Уведомления', 'Notifications', ky: 'Билдирмелер', uz: 'Bildirishnomalar'),
        onPressed: () async {
          if (await requireLogin(context) && context.mounted) {
            await pushPage<void>(context, (_) => const NoticesPage());
          }
        },
        // Read out as "2 unread", not a bare number.
        icon: Semantics(
            label: unread > 0 ? _unreadLabel(unread) : null,
            child: ExcludeSemantics(
                child: Badge(
                    isLabelVisible: unread > 0,
                    backgroundColor: t.accent,
                    textColor: t.accentInk,
                    label: Text(unread > 99 ? '99+' : '$unread'),
                    child: const Icon(YIcons.bell)))));
    return OnChange(
        builder: (context) => context.session.currentAccount == null
            ? button(0)
            : Live<int>(
                provider: unreadProvider,
                loading: button(0),
                error: (_, __) => button(0),
                builder: (context, unread) => button(unread)));
  }
}

/// The three kinds of notice the message center keeps apart.
enum NoticeGroup { comments, interactions, system }

NoticeGroup noticeGroup(NoticeKind k) => switch (k) {
      NoticeKind.postCommented || NoticeKind.commentReplied =>
        NoticeGroup.comments,
      NoticeKind.postLiked ||
      NoticeKind.commentHelpful ||
      NoticeKind.postReused =>
        NoticeGroup.interactions,
      _ => NoticeGroup.system,
    };

String noticeGroupName(NoticeGroup g) => switch (g) {
      NoticeGroup.comments => tr3('评论', 'Пікірлер', 'Комментарии', 'Comments', ky: 'Комментарийлер', uz: 'Izohlar'),
      NoticeGroup.interactions => tr3('互动', 'Белсенділік', 'Активность', 'Activity', ky: 'Активдүүлүк', uz: 'Faollik'),
      NoticeGroup.system => tr3('系统消息', 'Жүйелік хабарлар', 'Системные сообщения', 'System messages', ky: 'Системалык билдирүүлөр', uz: 'Tizim xabarlari'),
    };

IconData _groupIcon(NoticeGroup g) => switch (g) {
      NoticeGroup.comments => YIcons.chat,
      NoticeGroup.interactions => YIcons.heart,
      NoticeGroup.system => YIcons.shield,
    };

/// What an empty group will hold.
String _groupEmpty(NoticeGroup g) => switch (g) {
      NoticeGroup.comments => tr3('有人评论你的房子或回复你的评论时，会在这里告诉你。',
          'Үйіңізге пікір не пікіріңізге жауап келсе, осында көрсетіледі.',
          'Здесь появятся комментарии к вашим домам и ответы на ваши комментарии.',
          'Comments on your houses and replies to your comments show up here.',
          ky: 'Үйлөрүңүзгө комментарийлер жана комментарийиңизге жооптор ушул жерде көрүнөт.',
          uz: 'Uylaringizga izohlar va izohingizga javoblar shu yerda koʻrinadi.'),
      NoticeGroup.interactions => tr3('有人喜欢你的房子、觉得你的评论有用或用你的房子开始设计时，会在这里告诉你。',
          'Үйіңіз ұнаса, пікіріңізді пайдалы деп белгілесе не үйіңізден жоба басталса, осында көрсетіледі.',
          'Здесь появятся лайки, отметки «полезно» и проекты по вашим домам.',
          'Likes, helpful marks and designs started from your houses show up here.',
          ky: 'Жактыруулар, пайдалуу белгилер жана үйүңүздөн башталган долбоорлор ушул жерде көрүнөт.',
          uz: 'Yoqtirishlar, foydali belgilar va uyingizdan boshlangan loyihalar shu yerda koʻrinadi.'),
      NoticeGroup.system => tr3('审核结果、举报处理和申诉结果会在这里告诉你。',
          'Тексеру, шағым және апелляция нәтижелері осында көрсетіледі.',
          'Здесь появятся решения модераторов, ответы на жалобы и обжалования.',
          "Moderators' decisions and answers to your reports and appeals show up here.",
          ky: 'Модераторлордун чечимдери, арыздарга жана даттанууларга жооптор ушул жерде көрүнөт.',
          uz: 'Moderatorlar qarorlari, shikoyat va apellyatsiyalarga javoblar shu yerda koʻrinadi.'),
    };

/// One line of a notice: who said what when it is a comment that knows,
/// else what happened, said first.
String noticeLine(AppNotification n) => n.actorName.isNotEmpty &&
        n.text.isNotEmpty &&
        noticeGroup(n.kind) == NoticeGroup.comments
    ? '${n.actorName}${appLang == AppLang.zh ? '：' : ': '}${n.text}'
    : noticeEvent(n);

String _unreadLabel(int n) => tr3('$n 条未读', '$n оқылмаған', 'Непрочитанных: $n', '$n unread', ky: '$n окулбаган', uz: '$n ta oʻqilmagan');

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
      title: tr3('登录后查看通知', 'Хабарламаларды көру үшін кіріңіз', 'Войдите, чтобы увидеть уведомления', 'Sign in to see your notifications', ky: 'Билдирмелерди көрүү үчүн кириңиз', uz: 'Bildirishnomalarni koʻrish uchun kiring'),
      action: FilledButton(
          onPressed: () => requireLogin(context),
          child: Text(tr3('登录', 'Кіру', 'Войти', 'Sign in', ky: 'Кирүү', uz: 'Kirish'))));
}

/// The message center: comments, activity (likes, helpful marks, designs
/// started from mine) and system messages (moderators' decisions), each
/// with its unread count and latest line. A group opens its list; a
/// notice opens its detail; the detail opens the house or comment.
class NoticesPage extends StatefulWidget {
  const NoticesPage({super.key});
  @override
  State<NoticesPage> createState() => _NoticesPageState();
}

class _NoticesPageState extends State<NoticesPage> {
  final _refresh = LiveRefresh();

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
  // Rebuilt on sign-in and sign-out.
  Widget build(BuildContext context) =>
      OnChange(builder: _build);

  Widget _build(BuildContext context) {
    watchLang(context);
    final t = YTokens.of(context);
    final title = Text(tr3('通知', 'Хабарламалар', 'Уведомления', 'Notifications', ky: 'Билдирмелер', uz: 'Bildirishnomalar'));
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
                                success: tr3('已全部标为已读', 'Барлығы оқылды', 'Все прочитаны', 'All marked read', ky: 'Баары окулду', uz: 'Hammasi oʻqildi'));
                            } finally {
                              _readingAll = false;
                            }
                            if (done != null && context.mounted) {
                              pushArrived(context);
                            }
                          },
                    // Off with nothing unread; a long label would not fit
                    // the bar at large text sizes.
                    tooltip: tr3('全部标为已读', 'Бәрін оқылды деп белгілеу', 'Отметить все прочитанными', 'Mark all read', ky: 'Баарын окулду деп белгилөө', uz: 'Hammasini oʻqildi deb belgilash'),
                    icon: const Icon(YIcons.check)),
                const SizedBox(width: YSpace.xs),
              ]),
              body: BrandRefresh(
                  onRefresh: _refresh.call,
                  child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: EdgeInsets.fromLTRB(20, 8, 20,
                          8 + MediaQuery.paddingOf(context).bottom),
                      children: [
                        for (final g in NoticeGroup.values) ...[
                          _GroupRow(
                              group: g,
                              notices: [
                                for (final n in list)
                                  if (noticeGroup(n.kind) == g) n
                              ],
                              t: t),
                          if (g != NoticeGroup.values.last)
                            const Divider(indent: 56),
                        ],
                      ])));
        });
  }
}

class _GroupRow extends StatelessWidget {
  const _GroupRow({required this.group, required this.notices, required this.t});
  final NoticeGroup group;
  final List<AppNotification> notices;
  final YTokens t;

  @override
  Widget build(BuildContext context) {
    final unread = notices.where((n) => !n.read).length;
    final latest = notices.firstOrNull;
    // Name and time on one line, the latest notice under them.
    return InkWell(
        key: Key('notice-group-${group.name}'),
        onTap: () => pushPage<void>(
            context, (_) => NoticeGroupPage(group: group)),
        child: Padding(
            padding: const EdgeInsets.symmetric(vertical: YSpace.md),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              CircleAvatar(
                  backgroundColor: t.accentSoft,
                  child: Icon(_groupIcon(group), color: t.accent, size: 20)),
              const SizedBox(width: YSpace.lg),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    // The time goes under the name when both do not fit.
                    Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: YSpace.sm,
                        children: [
                          Text(noticeGroupName(group),
                              style: TextStyle(
                                  fontSize: YFont.body,
                                  fontWeight: unread > 0
                                      ? FontWeight.w700
                                      : FontWeight.w600)),
                          if (latest != null)
                            Text(ago(latest.createdAt, context.now),
                                style: YText.caption.copyWith(color: t.muted)),
                        ]),
                    const SizedBox(height: 2),
                    Row(children: [
                      Expanded(
                          child: Text(
                              latest == null
                                  ? tr3('暂无消息', 'Хабар жоқ', 'Пока пусто', 'Nothing yet', ky: 'Азырынча бош', uz: 'Hozircha boʻsh')
                                  : noticeLine(latest),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: YText.label.copyWith(color: t.muted))),
                      if (unread > 0) ...[
                        const SizedBox(width: YSpace.sm),
                        _countBadge(t, unread),
                      ],
                    ]),
                  ])),
            ])));
  }
}

/// One group's notices, newest first; each opens its detail.
class NoticeGroupPage extends StatelessWidget {
  const NoticeGroupPage({super.key, required this.group});
  final NoticeGroup group;

  @override
  Widget build(BuildContext context) {
    watchLang(context);
    final refresh = LiveRefresh();
    final t = YTokens.of(context);
    return Scaffold(
        appBar: AppBar(title: Text(noticeGroupName(group))),
        body: Live<List<AppNotification>>(
            fadeIn: true,
            refresh: refresh,
            loading: const SkeletonList(
                count: 4, padding: EdgeInsets.fromLTRB(20, 20, 20, 0)),
            provider: noticesProvider,
            builder: (context, all) {
              final list = [
                for (final n in all)
                  if (noticeGroup(n.kind) == group) n
              ];
              return list.isEmpty
                  ? EmptyState(
                      icon: _groupIcon(group),
                      art: PlanFan(badge: _groupIcon(group)),
                      title: tr3('暂无消息', 'Хабар жоқ', 'Пока пусто', 'Nothing yet', ky: 'Азырынча бош', uz: 'Hozircha boʻsh'),
                      body: _groupEmpty(group))
                  : BrandRefresh(
                      onRefresh: refresh.call,
                      child: ListView.separated(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: EdgeInsets.fromLTRB(20, 8, 20,
                              8 + MediaQuery.paddingOf(context).bottom),
                          itemCount: list.length,
                          separatorBuilder: (_, __) =>
                              const Divider(indent: 40),
                          itemBuilder: (context, i) =>
                              _NoticeRow(n: list[i], t: t)));
            }));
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
      label: n.read ? null : tr3('未读', 'Оқылмаған', 'Не прочитано', 'Unread', ky: 'Окулбаган', uz: 'Oʻqilmagan'),
      child: InkWell(
          key: Key('notice-${n.id}'),
          onTap: () => openNotice(context, n),
          child: Padding(
              padding: const EdgeInsets.symmetric(vertical: YSpace.md),
              child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                        width: 28,
                        child: Stack(clipBehavior: Clip.none, children: [
                          Icon(noticeIcon(n.kind),
                              size: 22, color: n.read ? t.muted : t.accent),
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
                          Text(noticeEvent(n),
                              style: TextStyle(
                                  fontSize: YFont.body,
                                  fontWeight: n.read
                                      ? FontWeight.w400
                                      : FontWeight.w700)),
                          if (n.text.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(_said(n),
                                maxLines: 2,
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
                  ]))));
    // Swiped aside, an unread notice can be marked read without opening
    // it; opening it still does the same.
    return SwipeActions(
        enabled: !n.read,
        actions: () => [
              PeekAction(
                  label: tr3('标为已读', 'Оқылды деп белгілеу',
                      'Отметить прочитанным', 'Mark read',
                      ky: 'Окулду деп белгилөө',
                      uz: 'Oʻqilgan deb belgilash'),
                  icon: YIcons.check,
                  onTap: () {
                    Haptic.tick();
                    context
                        .read(notificationRepositoryProvider)
                        .markRead(n.id)
                        .then((_) {
                      if (context.mounted) pushArrived(context);
                    }, onError: (Object _) {});
                  }),
            ],
        child: row);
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
      NoticeKind.accountRestored ||
      NoticeKind.appealAnswered =>
        YIcons.gavel,
      _ => YIcons.bell,
    };

/// Opens a notice's detail page.
Future<void> openNotice(BuildContext context, AppNotification n) =>
    pushPage<void>(context, (_) => pageFor(ToNotice(n.id, notice: n)));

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

Future<void> _openTapped(BuildContext context, Map<String, dynamic> data) async {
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
  final Destination to = id is String && id.isNotEmpty
      ? ToNotice(id)
      : const ToNotices();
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
  Widget build(BuildContext context) =>
      OnChange(builder: _build);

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
        title: tr3('通知', 'Хабарлама', 'Уведомление', 'Notification', ky: 'Билдирме', uz: 'Bildirishnoma'),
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
                    title: tr3('这条通知已不存在', 'Бұл хабарлама жоқ', 'Этого уведомления больше нет', 'This notification is gone', ky: 'Бул билдирме жок', uz: 'Bu bildirishnoma yoʻq'));
              }
              if (e != null) {
                // Offline or the server failed: say so, and try again.
                return EmptyState(
                    icon: YIcons.bell,
                    title: failureText(e),
                    action: OutlinedButton(
                        key: const Key('notice-detail-retry'),
                        onPressed: () => setState(() => _fetch(known: null)),
                        child: Text(tr3('重试', 'Қайталау', 'Повторить', 'Retry', ky: 'Кайталоо', uz: 'Qayta urinish'))));
              }
              final n = snap.data;
              if (n == null) return const SkeletonList(count: 2);
              return _NoticeDetail(n, key: ValueKey('${n.id}/$_fetchedFor'));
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
        setState(() => _answer = list.where((a) => a.id == n.refId).firstOrNull);
      }
      final waiting = list.any((a) =>
          a.status == AppealStatus.open &&
          a.target == _appealTarget &&
          (a.target == 'account' || a.targetId == n.refId));
      if (waiting && mounted) setState(() => _appealed = true);
    }, onError: (Object _) {});
  }

  bool get _aboutComment => n.commentId.isNotEmpty;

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
      ToPost() when _aboutComment && !removed => tr3('查看这条评论', 'Пікірді ашу', 'Открыть комментарий', 'Open the comment', ky: 'Комментарийди ачуу', uz: 'Izohni ochish'),
      ToPost() => tr3('查看房子', 'Үйді ашу', 'Открыть дом', 'Open the house', ky: 'Үйдү ачуу', uz: 'Uyni ochish'),
      ToAppeals() => tr3('查看我的申诉', 'Апелляцияларым', 'Мои обжалования', 'My appeals', ky: 'Менин даттанууларым', uz: 'Mening apellyatsiyalarim'),
      _ => tr3('打开', 'Ашу', 'Открыть', 'Open', ky: 'Ачуу', uz: 'Ochish'),
    };
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(noticeIcon(n.kind), color: t.accent, size: 28),
        const SizedBox(width: YSpace.md),
        Expanded(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
              // Who did it, when known, then the house it is about.
              Text(_named ? noticeEvent(n) : noticeText(n),
                  key: const Key('notice-detail-text'),
                  style: YText.bodyStrong),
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
                  key: const Key('notice-detail-actor'),
                  style: YText.body)),
        ]),
      ],
      if (n.text.isNotEmpty) ...[
        const SizedBox(height: YSpace.md),
        // A helpful mark quotes my own comment, not the one who marked it.
        if (n.kind == NoticeKind.commentHelpful)
          Padding(
              padding: const EdgeInsets.only(bottom: YSpace.xs),
              child: Text(
                  tr3('你的评论', 'Сіздің пікіріңіз', 'Ваш комментарий', 'Your comment', ky: 'Сиздин комментарийиңиз', uz: 'Sizning izohingiz'),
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
              child: Text(_said(n), style: YText.body)),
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
                      sent = await appealDecision(
                          context, _appealTarget, n.refId);
                    } finally {
                      if (mounted) setState(() => _sending = false);
                    }
                    if (sent && mounted) setState(() => _appealed = true);
                  },
            child: Text(_appealed
                ? tr3('已申诉', 'Апелляция жіберілді', 'Обжалование отправлено', 'Appeal sent', ky: 'Даттануу жөнөтүлдү', uz: 'Apellyatsiya yuborildi')
                : tr3('申诉', 'Апелляция беру', 'Обжаловать', 'Appeal', ky: 'Даттануу', uz: 'Apellyatsiya berish'))),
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
              style:
                  FilledButton.styleFrom(minimumSize: const Size(0, yTouch)),
              onPressed: () => pushPage<void>(context, (_) => pageFor(to)),
              child: Text(openLabel)),
      ],
    ]);
  }
}

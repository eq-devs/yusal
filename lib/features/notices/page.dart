import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:yusal/constant/theme.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/notices/repository/notice_repository.dart';
import 'package:yusal/features/notices/state/notices.dart';
import 'package:yusal/features/shared/model/models.dart';
import 'package:yusal/features/shared/motion/motion.dart';
import 'package:yusal/features/shared/ui/components.dart';
import 'package:yusal/features/shared/ui/routes.dart';
import 'package:yusal/features/shared/ui/scope.dart';
import 'package:yusal/features/shared/ui/widgets.dart';
import 'package:yusal/features/trust/page.dart';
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
        icon: Badge(
            isLabelVisible: unread > 0,
            backgroundColor: t.accent,
            textColor: t.accentInk,
            label: Text(unread > 99 ? '99+' : '$unread'),
            child: const Icon(YIcons.bell)));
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
      NoticeGroup.comments => tr3('评论', 'Пікірлер', 'Комментарии', 'Comments', ky: 'Пикирлер', uz: 'Izohlar'),
      NoticeGroup.interactions => tr3('互动', 'Әрекеттер', 'Активность', 'Activity', ky: 'Аракеттер', uz: 'Faollik'),
      NoticeGroup.system => tr3('系统消息', 'Жүйелік хабарлар', 'Системные', 'System', ky: 'Системалык', uz: 'Tizim xabarlari'),
    };

IconData _groupIcon(NoticeGroup g) => switch (g) {
      NoticeGroup.comments => YIcons.chat,
      NoticeGroup.interactions => YIcons.heart,
      NoticeGroup.system => YIcons.shield,
    };

/// One line of a notice: who and what they said when the notice knows,
/// else what happened.
String noticeLine(AppNotification n) =>
    n.actorName.isNotEmpty && n.text.isNotEmpty
        ? '${n.actorName}: ${n.text}'
        : noticeText(n);

/// The message center: comments, activity (likes, helpful marks, designs
/// started from mine) and system messages (moderators' decisions), each
/// with its unread count and latest line. A group opens its list; a
/// notice opens its detail; the detail opens the house or comment.
class NoticesPage extends StatelessWidget {
  const NoticesPage({super.key});

  @override
  Widget build(BuildContext context) {
    watchLang(context);
    final refresh = LiveRefresh();
    final t = YTokens.of(context);
    return Scaffold(
        appBar: AppBar(
            title: Text(tr3('通知', 'Хабарламалар', 'Уведомления', 'Notifications', ky: 'Билдирмелер', uz: 'Bildirishnomalar')),
            actions: [
              IconButton(
                  tooltip: tr3('全部已读', 'Барлығы оқылды', 'Прочитать всё', 'Mark all read', ky: 'Баарын окулду деп белгилөө', uz: 'Hammasini oʻqildi deb belgilash'),
                  icon: const Icon(YIcons.check),
                  onPressed: () async {
                    await attempt(
                        context,
                        () => context
                            .read(notificationRepositoryProvider)
                            .markAllRead());
                    if (context.mounted) pushArrived(context);
                  }),
              const SizedBox(width: YSpace.xs),
            ]),
        body: Live<List<AppNotification>>(
            fadeIn: true,
            refresh: refresh,
            loading: const SkeletonList(
                padding: EdgeInsets.fromLTRB(20, 20, 20, 0)),
            provider: noticesProvider,
            builder: (context, list) => BrandRefresh(
                onRefresh: refresh.call,
                child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: EdgeInsets.fromLTRB(
                        20, 8, 20, 8 + MediaQuery.paddingOf(context).bottom),
                    children: [
                      for (final g in NoticeGroup.values)
                        _GroupRow(
                            group: g,
                            notices: [
                              for (final n in list)
                                if (noticeGroup(n.kind) == g) n
                            ],
                            t: t),
                    ]))));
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
    return ListTile(
        key: Key('notice-group-${group.name}'),
        contentPadding: const EdgeInsets.symmetric(vertical: 4),
        leading: Badge(
            isLabelVisible: unread > 0,
            backgroundColor: t.accent,
            textColor: t.accentInk,
            label: Text(unread > 99 ? '99+' : '$unread'),
            child: CircleAvatar(
                backgroundColor: t.accentSoft,
                child: Icon(_groupIcon(group), color: t.accent, size: 20))),
        title: Text(noticeGroupName(group),
            style: TextStyle(
                fontWeight: unread > 0 ? FontWeight.w700 : FontWeight.w600)),
        subtitle: Text(
            latest == null
                ? tr3('暂无消息', 'Хабар жоқ', 'Пока пусто', 'Nothing yet', ky: 'Азырынча бош', uz: 'Hozircha boʻsh')
                : noticeLine(latest),
            maxLines: 1,
            overflow: TextOverflow.ellipsis),
        trailing: latest == null
            ? null
            : Text(ago(latest.createdAt, context.now),
                style: YText.caption.copyWith(color: t.muted)),
        onTap: () => pushPage<void>(
            context, (_) => NoticeGroupPage(group: group)));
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
                      icon: YIcons.bell,
                      title: tr3('暂无消息', 'Хабар жоқ', 'Пока пусто', 'Nothing yet', ky: 'Азырынча бош', uz: 'Hozircha boʻsh'),
                      body: tr3(
                          '有人点赞、评论你发布的房子时，会在这里告诉你。',
                          'Жарияланған үйіңізді біреу ұнатса не пікір қалдырса, осында көрсетіледі.',
                          'Здесь появится, когда ваш опубликованный дом лайкнут или прокомментируют.',
                          'When someone likes or comments on a house you published, it shows up here.',
                          ky: 'Жарыяланган үйүңүздү кимдир бирөө жактырса же комментарий калтырса, ушул жерде көрүнөт.',
                          uz: 'Eʼlon qilgan uyingizni kimdir yoqtirsa yoki izoh qoldirsa, shu yerda koʻrinadi.'))
                  : BrandRefresh(
                      onRefresh: refresh.call,
                      child: ListView.separated(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: EdgeInsets.fromLTRB(20, 8, 20,
                              8 + MediaQuery.paddingOf(context).bottom),
                          itemCount: list.length,
                          separatorBuilder: (_, __) => const Divider(),
                          itemBuilder: (context, i) {
                            final n = list[i];
                            return ListTile(
                                key: Key('notice-${n.id}'),
                                leading: Icon(noticeIcon(n.kind),
                                    color: n.read ? t.muted : t.accent),
                                title: Text(noticeLine(n),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                        fontWeight: n.read
                                            ? FontWeight.w400
                                            : FontWeight.w700)),
                                subtitle: Text([
                                  if (n.actorName.isNotEmpty &&
                                      n.text.isNotEmpty)
                                    noticeText(n),
                                  ago(n.createdAt, context.now),
                                ].join(' · ')),
                                onTap: () => openNotice(context, n));
                          }));
            }));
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
Future<void> openPush(BuildContext context, Map<String, dynamic> data) {
  final id = data['notice_id'];
  final Destination to = id is String && id.isNotEmpty
      ? ToNotice(id)
      : const ToNotices();
  return pushPage<void>(context, (_) => pageFor(to));
}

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
  @override
  State<NoticeDetailPage> createState() => _NoticeDetailPageState();
}

class _NoticeDetailPageState extends State<NoticeDetailPage> {
  late final Future<AppNotification> _notice;

  @override
  void initState() {
    super.initState();
    final repo = context.read(notificationRepositoryProvider);
    final known = widget.notice;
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
  Widget build(BuildContext context) {
    watchLang(context);
    return PageScaffold(
        title: tr3('通知详情', 'Хабарлама', 'Уведомление', 'Notification', ky: 'Билдирме', uz: 'Bildirishnoma'),
        body: FutureBuilder<AppNotification>(
            future: _notice,
            builder: (context, snap) {
              if (snap.hasError) {
                return EmptyState(
                    icon: YIcons.bell,
                    title: tr3('这条通知已不存在', 'Бұл хабарлама жоқ', 'Этого уведомления больше нет', 'This notification is gone', ky: 'Бул билдирме жок', uz: 'Bu bildirishnoma yoʻq'));
              }
              final n = snap.data;
              if (n == null) return const SkeletonList(count: 2);
              return _NoticeDetail(n);
            }));
  }
}

class _NoticeDetail extends StatelessWidget {
  const _NoticeDetail(this.n);
  final AppNotification n;

  bool get _aboutComment => n.commentId.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    final restricted = n.kind == NoticeKind.accountRestricted;
    final removed = n.kind == NoticeKind.contentRemoved;
    final open = restricted ? null : refDestination(n.refType, n.refId);
    final Destination? to = switch (open) {
      ToPost(:final postId) => ToPost(postId, comments: _aboutComment),
      _ => open,
    };
    final openLabel = switch (to) {
      ToPost() when _aboutComment => tr3('查看这条评论', 'Пікірді ашу', 'Открыть отзыв', 'Open the comment', ky: 'Пикирди ачуу', uz: 'Sharhni ochish'),
      ToPost() => tr3('查看房子', 'Үйді ашу', 'Открыть дом', 'Open the house', ky: 'Үйдү ачуу', uz: 'Uyni ochish'),
      ToAppeals() => tr3('查看我的申诉', 'Шағымдарым', 'Мои обжалования', 'My appeals', ky: 'Даттанууларым', uz: 'Apellyatsiyalarim'),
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
              Text(noticeText(n),
                  key: const Key('notice-detail-text'),
                  style: YText.bodyStrong),
              const SizedBox(height: YSpace.xs),
              Text(ago(n.createdAt, context.now),
                  style: YText.caption.copyWith(color: t.muted)),
            ])),
      ]),
      if (n.actorName.isNotEmpty) ...[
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
        YCard(
            key: const Key('notice-detail-quote'),
            child: Text(n.text, style: YText.body)),
      ],
      if (restricted && n.title.isNotEmpty) ...[
        const SizedBox(height: YSpace.md),
        Text(
            '${tr3('原因', 'Себебі', 'Причина', 'Reason', ky: 'Себеби', uz: 'Sababi')}: ${reasonText(n.title)}',
            style: YText.body),
      ],
      const SizedBox(height: YSpace.xl),
      if (to != null)
        FilledButton(
            key: const Key('notice-detail-open'),
            style: FilledButton.styleFrom(minimumSize: const Size(0, yTouch)),
            onPressed: () => pushPage<void>(context, (_) => pageFor(to)),
            child: Text(openLabel)),
      if (restricted || removed) ...[
        const SizedBox(height: YSpace.sm),
        OutlinedButton(
            key: const Key('notice-detail-appeal'),
            style:
                OutlinedButton.styleFrom(minimumSize: const Size(0, yTouch)),
            onPressed: () => appealDecision(
                context, restricted ? 'account' : n.refType.name, n.refId),
            child: Text(tr3('申诉', 'Шағымдану', 'Обжаловать', 'Appeal', ky: 'Даттануу', uz: 'Apellyatsiya'))),
      ],
    ]);
  }
}

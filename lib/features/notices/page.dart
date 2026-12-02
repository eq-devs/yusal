import 'package:flutter/material.dart';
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

/// Likes, comments and replies on my houses, and moderators' decisions.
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
                  onPressed: () => attempt(
                      context,
                      () => context
                          .read(notificationRepositoryProvider)
                          .markAllRead())),
              const SizedBox(width: YSpace.xs),
            ]),
        body: Live<List<AppNotification>>(
            fadeIn: true,
            refresh: refresh,
            loading: const SkeletonList(
                count: 4, padding: EdgeInsets.fromLTRB(20, 20, 20, 0)),
            provider: noticesProvider,
            builder: (context, list) => list.isEmpty
                ? EmptyState(
                    icon: YIcons.bell,
                    title: tr3('暂无通知', 'Хабарлама жоқ', 'Нет уведомлений', 'No notifications', ky: 'Билдирмелер жок', uz: 'Bildirishnomalar yoʻq'),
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
                        padding: EdgeInsets.fromLTRB(
                            20, 8, 20, 8 + MediaQuery.paddingOf(context).bottom),
                        itemCount: list.length,
                        separatorBuilder: (_, __) => const Divider(),
                        itemBuilder: (context, i) {
                          final n = list[i];
                          return ListTile(
                              leading: Icon(noticeIcon(n.kind),
                                  color: n.read ? t.muted : t.accent),
                              title: Text(noticeText(n),
                                  style: TextStyle(
                                      fontWeight: n.read
                                          ? FontWeight.w400
                                          : FontWeight.w700)),
                              subtitle: Text(ago(n.createdAt, context.now)),
                              onTap: () {
                                // Open at once; the read mark follows in the
                                // background instead of holding the tap.
                                if (!n.read) {
                                  context
                                      .read(notificationRepositoryProvider)
                                      .markRead(n.id)
                                      .catchError((Object _) {});
                                }
                                openNotice(context, n);
                              });
                        }))));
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

/// Opens the object a notice points to; closed or missing objects show
/// their own clear state on the target page.
Future<void> openNotice(BuildContext context, AppNotification n) async {
  if (n.kind == NoticeKind.contentRemoved ||
      n.kind == NoticeKind.accountRestricted) {
    // A moderator's decision about my own record: say so and offer an appeal.
    final target =
        n.kind == NoticeKind.accountRestricted ? 'account' : n.refType.name;
    final restricted = n.kind == NoticeKind.accountRestricted;
    final v = await showDialog<String>(
        context: context,
        builder: (context) => PlatformTheme(
                child: AlertDialog(
                    title: Text(noticeText(n)),
                    content: restricted && n.title.isNotEmpty
                        ? Text(
                            '${tr3('原因', 'Себебі', 'Причина', 'Reason', ky: 'Себеби', uz: 'Sababi')}: ${reasonText(n.title)}')
                        : null,
                    actions: [
                  if (!restricted)
                    TextButton(
                        onPressed: () => Navigator.pop(context, 'open'),
                        child: Text(tr3('查看', 'Ашу', 'Открыть', 'Open', ky: 'Ачуу', uz: 'Ochish'))),
                  FilledButton(
                      onPressed: () => Navigator.pop(context, 'appeal'),
                      child: Text(tr3('申诉', 'Шағымдану', 'Обжаловать', 'Appeal', ky: 'Даттануу', uz: 'Apellyatsiya'))),
                ])));
    if (!context.mounted) return;
    if (v == 'appeal') return appealDecision(context, target, n.refId);
    if (v == 'open') return openRef(context, n.refType, n.refId);
    return;
  }
  return openRef(context, n.refType, n.refId);
}

import 'package:yusal/features/trust/repository/trust_repository.dart';
import 'package:yusal/features/trust/state/trust.dart';
import 'package:flutter/material.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/features/shared/model/models.dart';
import 'package:yusal/features/shared/model/admin_models.dart';
import 'package:yusal/features/shared/ui/components.dart';
import 'package:yusal/localization/l10n.dart';
import 'package:yusal/features/shared/ui/scope.dart';
import 'package:yusal/constant/theme.dart';
import 'package:yusal/features/shared/ui/widgets.dart';
import 'package:yusal/features/shared/brand/yicon.dart';

// User-facing trust and safety: reporting, blocking, appeals and push
// settings.

/// The reasons a user picks from when reporting; sent as `code:<name>`.
const _reportReasons = ['fake', 'abuse', 'spam', 'contact', 'illegal'];

/// Asks why and reports [targetId]; preset reasons need no typing.
Future<void> reportContent(
    BuildContext context, ReportTarget target, String targetId) async {
  if (!await requireLogin(context) || !context.mounted) return;
  final code = await pickOne<String>(
      context, tr3('举报原因', 'Шағым себебі', 'Причина жалобы', 'Reason for the report', ky: 'Арыздын себеби', uz: 'Shikoyat sababi'), [
    for (final c in _reportReasons) (c, reasonCodeText(c)),
    ('other', tr3('其他，自己填写', 'Басқа', 'Другое', 'Other', ky: 'Башка', uz: 'Boshqa')),
  ]);
  if (code == null || !context.mounted) return;
  var reason = 'code:$code';
  // Drafts are the signed-in account's own; a report goes out as the
  // account that wrote it, or not at all.
  final me = context.session.currentAccount?.id;
  final key = '$me/report/$targetId';
  if (code == 'other') {
    final text = await askText(
        context, tr3('举报原因', 'Шағым себебі', 'Причина жалобы', 'Reason for the report', ky: 'Арыздын себеби', uz: 'Shikoyat sababi'),
        hint: tr3('说明发生了什么', 'Не болғанын жазыңыз', 'Опишите, что произошло', 'Describe what happened', ky: 'Эмне болгонун сүрөттөңүз', uz: 'Nima boʻlganini tasvirlang'),
        ok: tr3('提交', 'Жіберу', 'Отправить', 'Send', ky: 'Жөнөтүү', uz: 'Yuborish'),
        initial: _drafts[key] ?? '',
        watch: context.session.changes,
        stillValid: () =>
            context.mounted && context.session.currentAccount?.id == me);
    if (text == null || !context.mounted) return;
    reason = text;
    _drafts[key] = text;
  }
  if (context.session.currentAccount?.id != me) return;
  final sent = await attempt(
      context,
      () => context
          .read(moderationRepositoryProvider)
          .report(target, targetId, reason)
          .then((_) => true),
      success: tr3('已提交，审核人员会处理并告诉你结果', 'Жіберілді, нәтижесін хабарлаймыз',
          'Жалоба отправлена, мы сообщим о результате',
          "Report sent; we'll let you know the outcome", ky: 'Арыз жөнөтүлдү; жыйынтыгын билдиребиз', uz: 'Shikoyat yuborildi; natijasini maʼlum qilamiz'));
  if (sent == true) _drafts.remove(key);
}

/// Offers to report [targetId] or to block [accountId], its author.
Future<void> reportOrBlock(
    BuildContext context, ReportTarget target, String targetId,
    {required String accountId, required String name}) async {
  final c = await pickOne<String>(context, name, [
    ('report', tr3('举报', 'Шағымдану', 'Пожаловаться', 'Report', ky: 'Арыз берүү', uz: 'Shikoyat qilish')),
    ('block', tr3('拉黑这个人', 'Бұл адамды бұғаттау', 'Заблокировать', 'Block this person', ky: 'Бул адамды бөгөттөө', uz: 'Bu odamni bloklash')),
  ]);
  if (c == null || !context.mounted) return;
  if (c == 'report') return reportContent(context, target, targetId);
  await blockAccount(context, accountId, name);
}

/// Asks, then blocks [accountId]: their houses and comments are hidden
/// from the caller. Undone under 我的 → 隐私与拉黑.
/// Asks first; true once the account is blocked.
Future<bool> blockAccount(
    BuildContext context, String accountId, String name) async {
  if (!await requireLogin(context) || !context.mounted) return false;
  // Signed in just now as the very account: nothing to block.
  if (context.session.currentAccount?.id == accountId) return false;
  if (!await confirmDialog(
          context,
          // The name stays as written: no case endings to get wrong.
          tr3('拉黑「$name」？', '«$name» пайдаланушысын бұғаттау керек пе?',
              'Заблокировать пользователя «$name»?', 'Block $name?',
              ky: '«$name» колдонуучусун бөгөттөйсүзбү?',
              uz: '«$name» foydalanuvchisi bloklansinmi?'),
          body: tr3(
              '你将看不到对方的房子和评论，对方也看不到你的。可以在“我的 → 隐私与拉黑”里取消。',
              'Оның үйлері мен пікірлерін көрмейсіз, ол да сіздікін көрмейді. «Менің → Құпиялық» бөлімінде қайтаруға болады.',
              'Вы не увидите дома и комментарии этого человека, а он не увидит ваши. Отменить можно в «Профиль → Приватность».',
              "You won't see their houses or comments, and they won't see yours. Undo it under Profile → Privacy.",
              ky: 'Анын үйлөрүн жана комментарийлерин көрбөйсүз, ал да сиздикин көрбөйт. «Профиль → Купуялык» бөлүмүндө жокко чыгарсаңыз болот.',
              uz: 'Uning uylari va izohlarini koʻrmaysiz, u ham sizniklarini koʻrmaydi. «Profil → Maxfiylik» boʻlimida bekor qilish mumkin.'),
          ok: tr3('拉黑', 'Бұғаттау', 'Заблокировать', 'Block', ky: 'Бөгөттөө', uz: 'Bloklash'),
          danger: true) ||
      !context.mounted) {
    return false;
  }
  final done = await attempt(
      context,
      () => context
          .read(moderationRepositoryProvider)
          .block(accountId)
          .then((_) => true),
      success: tr3('已拉黑', 'Бұғатталды', 'Заблокирован', 'Blocked', ky: 'Бөгөттөлдү', uz: 'Bloklandi'));
  return done ?? false;
}

/// Asks the owner why a decision was wrong and files the appeal; true
/// once it is filed.
Future<bool> appealDecision(
    BuildContext context, String target, String targetId) async {
  // Drafts are the signed-in account's own; an appeal goes out as the
  // account that wrote it, or not at all.
  final me = context.session.currentAccount?.id;
  final key = '$me/appeal/$targetId';
  final text = await askText(context, tr3('申诉', 'Апелляция беру', 'Обжаловать', 'Appeal', ky: 'Даттануу', uz: 'Apellyatsiya'),
      hint: tr3('说明为什么这个处理有误，审核人员会重新查看', 'Неге қате екенін жазыңыз',
          'Объясните, почему решение ошибочно',
          'Explain why the decision is wrong', ky: 'Чечим эмне үчүн туура эмес экенин түшүндүрүңүз', uz: 'Qaror nima uchun notoʻgʻri ekanini tushuntiring'),
      ok: tr3('提交', 'Жіберу', 'Отправить', 'Send', ky: 'Жөнөтүү', uz: 'Yuborish'),
      initial: _drafts[key] ?? '',
      watch: context.session.changes,
      stillValid: () =>
          context.mounted && context.session.currentAccount?.id == me,
      lines: 5);
  if (text == null ||
      !context.mounted ||
      context.session.currentAccount?.id != me) {
    return false;
  }
  // Kept until it is filed: a failed send does not lose what was written.
  _drafts[key] = text;
  final sent = await attempt(
      context,
      () => context
          .read(moderationRepositoryProvider)
          .fileAppeal(target, targetId, text)
          .then((_) => true),
      success:
          tr3('申诉已提交，处理后会通知你', 'Апелляция жіберілді', 'Обжалование отправлено', 'Appeal sent', ky: 'Даттануу жөнөтүлдү', uz: 'Apellyatsiya yuborildi'));
  if (sent == true) _drafts.remove(key);
  return sent ?? false;
}

/// Appeal and report texts not sent yet, by what they are about.
final _drafts = <String, String>{};

String appealStatusText(AppealStatus s) => switch (s) {
      AppealStatus.open => tr3('处理中', 'Қаралуда', 'На рассмотрении', 'Under review', ky: 'Каралууда', uz: 'Koʻrib chiqilmoqda'),
      AppealStatus.accepted =>
        tr3('已恢复', 'Қалпына келтірілді', 'Восстановлено', 'Restored', ky: 'Калыбына келтирилди', uz: 'Tiklandi'),
      AppealStatus.rejected =>
        tr3('维持原处理', 'Шешім өзгеріссіз қалды', 'Решение оставлено в силе', 'Decision upheld', ky: 'Чечим күчүндө калды', uz: 'Qaror kuchda qoldi'),
    };

/// The appeals I have filed and their answers.
class MyAppealsPage extends StatelessWidget {
  const MyAppealsPage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: Text(tr3('我的申诉', 'Апелляцияларым', 'Мои обжалования', 'My appeals', ky: 'Менин даттанууларым', uz: 'Mening apellyatsiyalarim'))),
      body: Live<List<Appeal>>(
          provider: myAppealsProvider,
          builder: (context, list) => list.isEmpty
              ? EmptyState(
                  icon: YIcons.gavel,
                  title: tr3('没有申诉记录', 'Апелляция жоқ', 'Обжалований нет', 'No appeals', ky: 'Даттануулар жок', uz: 'Apellyatsiyalar yoʻq'))
              : ListView(
                  padding: const EdgeInsets.all(YSpace.gutter),
                  children: [
                      for (final a in list)
                        Padding(
                            padding: const EdgeInsets.only(bottom: YSpace.md),
                            child: YCard(
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                  // The status goes under a long title
                                  // rather than squeezing it.
                                  Wrap(
                                      alignment: WrapAlignment.spaceBetween,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      spacing: YSpace.sm,
                                      runSpacing: YSpace.xs,
                                      children: [
                                    Text(
                                            // Your own account: not your name.
                                            a.targetTitle.isEmpty || a.target == 'account'
                                                ? tr3('我的账号', 'Аккаунтым',
                                                    'Мой аккаунт',
                                                    'My account', ky: 'Менин аккаунтум', uz: 'Mening akkauntim')
                                                : a.targetTitle,
                                            style: YText.bodyStrong),
                                    StatusPill(appealStatusText(a.status)),
                                  ]),
                                  const SizedBox(height: YSpace.xs),
                                  Text(a.text, style: YText.body),
                                  if (a.resolution.isNotEmpty) ...[
                                    const SizedBox(height: YSpace.sm),
                                    Hint(reasonText(a.resolution)),
                                  ],
                                ]))),
                    ])));
}

/// Which pushes I get; the inbox keeps everything either way.
class NotificationSettingsPage extends StatelessWidget {
  const NotificationSettingsPage({super.key});

  Future<void> _save(BuildContext context, NotificationSettings s) => attempt(
      context,
      () => context.read(trustRepositoryProvider).saveNotificationSettings(s));

  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    return Scaffold(
        appBar: AppBar(title: Text(tr3('通知设置', 'Хабарламалар', 'Уведомления', 'Notifications', ky: 'Билдирмелер', uz: 'Bildirishnomalar'))),
        body: Live<NotificationSettings>(
            provider: notificationSettingsProvider,
            builder: (context, s) {
              bool on(String c) => !s.muted.contains(c);
              NotificationSettings toggled(String c, bool v) =>
                  NotificationSettings(muted: [
                    for (final m in s.muted)
                      if (m != c) m,
                    if (!v) c
                  ], quietStart: s.quietStart, quietEnd: s.quietEnd);
              return ListView(
                  padding:
                      const EdgeInsets.symmetric(horizontal: YSpace.gutter),
                  children: [
                    SettingsGroup(
                        title:
                            tr3('推送到手机', 'Телефонға жіберу', 'Пуш-уведомления', 'Push notifications', ky: 'Push-билдирмелер', uz: 'Push-bildirishnomalar'),
                        children: [
                          SettingsRow(
                              icon: YIcons.chat,
                              title: tr3(
                                  '点赞与评论', 'Ұнату мен пікір', 'Лайки и комментарии', 'Likes and comments', ky: 'Жактыруулар жана комментарийлер', uz: 'Yoqtirishlar va izohlar'),
                              trailing: SoftSwitch(
                                  value: on(PushCategory.community),
                                  onChanged: (v) => _save(context,
                                      toggled(PushCategory.community, v)))),
                        ]),
                    Padding(
                        padding: const EdgeInsets.all(YSpace.sm),
                        child: Text(
                            tr3(
                                '关掉的通知仍会出现在消息里，只是不推送到手机。',
                                'Өшірілгендер хабарламалар тізімінде қалады.',
                                'Отключённые уведомления остаются во входящих.',
                                'Turned-off notifications stay in your inbox.', ky: 'Өчүрүлгөн билдирмелер кирүүчү кутуңузда калат.', uz: 'Oʻchirilgan bildirishnomalar kiruvchi qutingizda qoladi.'),
                            style: YText.caption.copyWith(color: t.muted))),
                  ]);
            }));
  }
}

/// Entry rows for "我的": push settings and appeals.
/// The row into notification settings, for the profile's settings.
Widget notificationSettingsRow(BuildContext context, {Color? tint}) =>
    SettingsRow(
          key: const Key('me-notification-settings'),
          tint: tint,
          icon: YIcons.bell,
          title: tr3('通知设置', 'Хабарламалар', 'Уведомления', 'Notifications', ky: 'Билдирмелер', uz: 'Bildirishnomalar'),
          onTap: () =>
              pushPage<void>(context, (_) => const NotificationSettingsPage()));

/// The row into my appeals, for the profile's help group.
Widget appealsRow(BuildContext context, Account account, {Color? tint}) =>
    SettingsRow(
          key: const Key('me-appeals'),
          tint: tint,
          icon: YIcons.gavel,
          title: tr3('我的申诉', 'Апелляцияларым', 'Мои обжалования', 'My appeals', ky: 'Менин даттанууларым', uz: 'Mening apellyatsiyalarim'),
          subtitle: account.restricted
              ? tr3('账号受限中，可在这里申诉', 'Аккаунт шектелген', 'Аккаунт ограничен', 'Account restricted', ky: 'Аккаунт чектелген', uz: 'Akkaunt cheklangan')
              : null,
          onTap: () => pushPage<void>(context, (_) => const MyAppealsPage()));

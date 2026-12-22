import 'package:flutter/material.dart';
import 'package:yusal/features/shared/motion/morph_confirm.dart';
import 'package:yusal/features/shared/ui/shell_nav.dart';
import 'package:yusal/features/shared/ui/surfaces.dart';
import 'package:yusal/features/shared/motion/pointer.dart' show Magnetic;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:yusal/features/auth/repository/auth_repository.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/features/shared/model/models.dart';
import 'package:yusal/features/shared/ui/components.dart';
import 'package:yusal/features/home/widgets/house_card.dart';
import 'package:yusal/localization/l10n.dart';
import 'package:yusal/features/shared/ui/scope.dart';
import 'package:yusal/features/shared/ui/routes.dart';
import 'package:yusal/constant/theme.dart';
import 'package:yusal/features/shared/ui/widgets.dart';
import 'package:yusal/features/me/pages/feedback.dart';
import 'package:yusal/features/me/pages/settings.dart';
import 'package:yusal/features/me/state/me.dart';
import 'package:yusal/features/vision/state/vision.dart';
import 'package:yusal/service/storage/project_store.dart';
import 'package:yusal/features/notices/page.dart';
import 'package:yusal/features/notices/state/notices.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/editor/widgets/plan_fan.dart';

/// Last tab: who I am, what my houses gathered, what I saved and what I
/// published. Settings and the account are behind the gear.
class MePage extends ConsumerWidget {
  const MePage({super.key});

  /// Asks first; the confirmation grows out of the button of [context].
  static Future<void> _signOut(BuildContext context) async {
    if (await confirmFrom(
            context,
            tr3(
                '退出登录？',
                'Шығасыз ба?',
                'Выйти из аккаунта?',
                'Sign out of the account?', ky: 'Аккаунттан чыгасызбы?', uz: 'Akkauntdan chiqasizmi?'),
            body: tr3(
                '本机的设计会保留，再次登录即可继续。',
                'Құрылғыдағы жобалар сақталады, қайта кірсеңіз жалғастырасыз.',
                'Проекты на этом устройстве сохранятся, войдите снова, чтобы продолжить.',
                'Designs on this device are kept; sign in again to continue.', ky: 'Бул түзмөктөгү долбоорлор сакталат; улантуу үчүн кайра кириңиз.', uz: 'Bu qurilmadagi loyihalar saqlanadi; davom etish uchun qayta kiring.'),
            icon: YIcons.logout,
            ok: tr3('退出', 'Шығу',
                'Выйти',
                'Sign out', ky: 'Чыгуу', uz: 'Chiqish')) &&
        context.mounted) {
      await attempt(
          context,
          () => context
              .read(
                  authRepositoryProvider)
              .signOut());
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // The page is in the settings' language.
    ref.watch(settingsProvider);
    return OnChange(builder: (context) {
      final account = context.session.currentAccount;
      return Scaffold(
          body: SafeArea(
              // At the top, not centred: signed out the page is shorter than
              // the screen and sat halfway down it.
              child: Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 760),
                      // Built in one go, not lazily: the sections load
                      // their own data, and a lazy list rebuilt (and
                      // reloaded) the ones at the edge of its cache over and
                      // over while their height changed.
                      child: SingleChildScrollView(
                          // The SafeArea already keeps the floating tab
                          // bar's room at the end.
                          padding: const EdgeInsets.fromLTRB(YSpace.gutter,
                              YSpace.md, YSpace.gutter, YSpace.huge),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(children: [
                                  // Me opens over the shell, from the
                                  // avatar on either page.
                                  if (Navigator.canPop(context))
                                    const BackButton(),
                                  Expanded(
                                      child: Semantics(
                                          header: true,
                                          child: Text(tr3('我的', 'Менің', 'Профиль', 'Profile', ky: 'Профиль', uz: 'Profil'),
                                              style: display(size: 28)))),
                                  // Everything to set up is one page away,
                                  // so this one is the person and their
                                  // houses.
                                  IconButton(
                                      key: const Key('me-settings'),
                                      tooltip: settingsName(),
                                      icon: const Icon(YIcons.settings),
                                      onPressed: () {
                                        // The shell is not above a pushed
                                        // page: hand its palette over.
                                        final palette =
                                            ShellNav.maybeOf(context)?.palette;
                                        pushPage<void>(
                                            context,
                                            (_) => MeSettingsPage(
                                                palette: palette));
                                      }),
                                ]),
                                const SizedBox(height: YSpace.lg),
                                if (account == null)
                                  const _GuestCard()
                                else
                                  _AccountHeader(account: account),
                                if (account != null) ...[
                                  const _NextStep(),
                                  const _Stats(),
                                  const SizedBox(height: YSpace.md),
                                  SettingsGroup(children: [
                                    SettingsRow(
                                        icon: YIcons.heart,
                                        title:
                                            tr3('收藏', 'Таңдаулы', 'Избранное', 'Favourites', ky: 'Тандалгандар', uz: 'Sevimlilar'),
                                        onTap: () {
                                          final nav = ShellNav.maybeOf(context);
                                          pushPage<void>(
                                              context,
                                              (_) => FavouritesPage(
                                                  onBrowse: nav == null
                                                      ? null
                                                      : () => nav.go(
                                                          ShellTab.explore)));
                                        }),
                                    SettingsRow(
                                        icon: YIcons.cloud,
                                        title: tr3('设计备份与恢复', 'Сақтық көшірме',
                                            'Резервные копии',
                                            'Backups', ky: 'Резервдик көчүрмөлөр', uz: 'Zaxira nusxalar'),
                                        onTap: () => pushPage<void>(context,
                                            (_) => pageFor(const ToBackup()))),
                                  ]),
                                  SectionTitle(tr3('我发布的房子',
                                      'Жарияланған үйлерім', 'Мои публикации', 'My posts', ky: 'Менин жарыяларым', uz: 'Mening eʼlonlarim')),
                                  const _MyPosts(),
                                ],
                              ]))))));
    });
  }

}

/// Me, on a sheet over whichever tab the avatar was tapped on: who is
/// signed in, then the few places that are one's own (the houses one
/// published, favourites, backups, settings) and the ways to talk to us.
class MeSheet extends ConsumerWidget {
  const MeSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // The sheet is in the settings' language.
    ref.watch(settingsProvider);
    return OnChange(builder: (context) {
      final account = context.session.currentAccount;
      final nav = ShellNav.maybeOf(context);
      final t = YTokens.of(context);
      // The rows' figures arrive after the rows: a row never waits.
      final counts =
          account == null ? null : ref.watch(meCountsProvider).valueOrNull;
      final votes = ref.watch(visionVotesProvider).valueOrNull?.mine.length ?? 0;
      String? count(int? n) => n == null || n == 0 ? null : '$n';
      return SafeArea(
          child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                  YSpace.gutter, 0, YSpace.gutter, YSpace.md),
              child: Column(
                  key: const Key('me-sheet'),
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(children: [
                      Expanded(
                          child: account == null
                              ? Text(tr3('我的', 'Менің', 'Профиль', 'Profile', ky: 'Профиль', uz: 'Profil'),
                                  style: YText.title)
                              : _AccountHeader(account: account, edit: false)),
                      IconButton.filledTonal(
                          key: const Key('me-settings'),
                          tooltip: settingsName(),
                          onPressed: () => pushPage<void>(context,
                              (_) => MeSettingsPage(palette: nav?.palette)),
                          icon: const Icon(YIcons.settings)),
                    ]),
                    const SizedBox(height: YSpace.lg),
                    if (account == null)
                      const _GuestCard()
                    else
                      const NoticesCard(),
                    const SizedBox(height: YSpace.md),
                    // What people change most, changed right here.
                    const ThemePick(),
                    const LanguagePick(),
                    const Divider(height: YSpace.lg),
                    if (account != null) ...[
                      SettingsRow(
                          key: const Key('me-profile'),
                          icon: YIcons.home,
                          title: tr3('我发布的房子', 'Жарияланған үйлерім',
                              'Мои публикации', 'My posts',
                              ky: 'Менин жарыяларым',
                              uz: 'Mening eʼlonlarim'),
                          value: count(counts?.posts),
                          onTap: () => pushPage<void>(
                              context,
                              (_) => nav == null
                                  ? const MePage()
                                  : ShellNav(
                                      go: nav.go,
                                      drafting: nav.drafting,
                                      palette: nav.palette,
                                      newDesign: nav.newDesign,
                                      child: const MePage()))),
                      SettingsRow(
                          key: const Key('me-favourites'),
                          icon: YIcons.heart,
                          title: tr3('收藏', 'Таңдаулы', 'Избранное',
                              'Favourites',
                              ky: 'Тандалгандар', uz: 'Sevimlilar'),
                          value: count(counts?.favourites),
                          onTap: () => pushPage<void>(
                              context,
                              (_) => FavouritesPage(
                                  onBrowse: nav == null
                                      ? null
                                      : () => nav.go(ShellTab.explore)))),
                      SettingsRow(
                          key: const Key('me-backup'),
                          icon: YIcons.cloud,
                          title: tr3('备份', 'Сақтық көшірме',
                              'Резервные копии', 'Backups',
                              ky: 'Резервдик көчүрмөлөр',
                              uz: 'Zaxira nusxalar'),
                          value: switch (counts?.backedUp) {
                            final at? => ago(at, context.now),
                            null => null,
                          },
                          onTap: () => pushPage<void>(
                              context, (_) => pageFor(const ToBackup()))),
                    ],
                    SettingsRow(
                        key: const Key('me-vision'),
                        icon: YIcons.idea,
                        title: _visionTitle(),
                        value: votes == 0
                            ? null
                            : tr3('投了 $votes 票', '$votes дауыс', 'Голосов: $votes', '$votes voted', ky: '$votes добуш', uz: '$votes ovoz'),
                        onTap: () => pushPage<void>(
                            context, (_) => pageFor(const ToVision()))),
                    SettingsRow(
                        key: const Key('me-feedback'),
                        icon: YIcons.chat,
                        title: tr3('意见反馈', 'Пікір қалдыру',
                            'Обратная связь', 'Feedback',
                            ky: 'Пикир-сунуш', uz: 'Fikr-mulohaza'),
                        onTap: () => pushPage<void>(
                            context, (_) => const FeedbackPage())),
                    // Leaving is last and quiet: not one more row to
                    // mistake for a setting.
                    if (account != null) ...[
                      const SizedBox(height: YSpace.sm),
                      Center(
                          child: Builder(
                              builder: (context) => TextButton(
                                  key: const Key('me-sign-out'),
                                  style: TextButton.styleFrom(
                                      foregroundColor: t.muted,
                                      minimumSize: const Size(0, yTouch)),
                                  onPressed: () => MePage._signOut(context),
                                  child: Text(tr3('退出登录', 'Шығу', 'Выйти', 'Sign out', ky: 'Чыгуу', uz: 'Chiqish'))))),
                    ],
                  ])));
    });
  }
}

/// What my houses have gathered, from my published houses (kept on the
/// phone, so it shows offline too): three numbers under the name.
class _Stats extends StatelessWidget {
  const _Stats();
  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    return Live<List<HousePost>>(
        provider: myPostsProvider,
        loading: const SizedBox.shrink(),
        error: (_, __) => const SizedBox.shrink(),
        builder: (context, posts) {
          if (posts.isEmpty) return const SizedBox.shrink();
          final likes = posts.fold<int>(0, (s, p) => s + p.likeCount);
          final comments = posts.fold<int>(0, (s, p) => s + p.commentCount);
          Widget stat(int n, String label) => Expanded(
              child: Semantics(
                  label: '$n $label',
                  excludeSemantics: true,
                  child: Column(children: [
                    Text('$n',
                        style: YText.title
                            .copyWith(fontFeatures: YText.tabular)),
                    Text(label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: YText.caption.copyWith(color: t.muted)),
                  ])));
          return Padding(
              padding: const EdgeInsets.only(top: YSpace.lg),
              child: YCard(
                  key: const Key('me-stats'),
                  padding: const EdgeInsets.symmetric(
                      horizontal: YSpace.sm, vertical: YSpace.md),
                  child: Row(children: [
                    stat(posts.length, tr3('房子', 'Үй', 'Дома', 'Houses', ky: 'Үй', uz: 'Uy')),
                    stat(likes, tr3('被收藏', 'Таңдаулыда', 'В избранном', 'Saves', ky: 'Тандалган', uz: 'Saqlangan')),
                    stat(comments, tr3('点评', 'Пікір', 'Отзывы', 'Reviews', ky: 'Пикир', uz: 'Sharh')),
                  ])));
        });
  }
}

/// Signed out: what an account is for, and the way in.
class _GuestCard extends StatelessWidget {
  const _GuestCard();
  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    // The welcome card: warm light and paper grain behind it, the
    // shadow outside the light.
    return DecoratedBox(
        decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(yRadius),
            boxShadow: t.softShadow),
        child: AuroraBackdrop(
            child: YCard(
        color: Colors.transparent,
        padding: const EdgeInsets.all(YSpace.xl),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(
              tr3('登录后可以分享作品、评论和备份设计', 'Кіріп, бөлісіңіз, пікір жазыңыз және сақтаңыз',
                  'Войдите, чтобы делиться, комментировать и сохранять',
                  'Sign in to share, comment and back up', ky: 'Бөлүшүү, комментарий жазуу жана сактоо үчүн кириңиз', uz: 'Ulashish, izoh yozish va saqlash uchun kiring'),
              style: YText.heading),
          const SizedBox(height: YSpace.xs),
          Text(
              tr3('浏览和画图不需要账号。', 'Қарау мен сызу үшін аккаунт қажет емес.',
                  'Смотреть и чертить можно без аккаунта.',
                  'You can browse and draw without an account.', ky: 'Аккаунтсуз эле карап чыгып, чийсеңиз болот.', uz: 'Akkauntsiz ham koʻrib, chizishingiz mumkin.'),
              style: YText.label.copyWith(color: t.muted)),
          const SizedBox(height: YSpace.lg),
          Magnetic(
              child: Glow(
                  strength: 0.8,
                  child: FilledButton(
                  onPressed: () => requireLogin(context),
                  child: Text(tr3('登录或注册', 'Кіру', 'Войти', 'Sign in', ky: 'Кирүү', uz: 'Kirish'))))),
        ]))));
  }
}

class _AccountHeader extends StatelessWidget {
  _AccountHeader({required this.account, this.edit = true});
  final Account account;

  /// Whether the name is changed from here.
  final bool edit;
  late final _houses = ProjectStore.app.listProjects();
  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    return Row(children: [
      // No ring around it: a ring reads as "something new", and there
      // is nothing behind it.
      Avatar(account.displayName, size: 60),
      const SizedBox(width: YSpace.lg),
      Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(account.displayName,
            maxLines: 1, overflow: TextOverflow.ellipsis, style: YText.title),
        // What is theirs here: the houses on this device. The sign-in is
        // in the settings.
        FutureBuilder<List<ProjectEntry>>(
            future: _houses,
            builder: (context, snap) {
              final n = snap.data?.length ?? 0;
              return n == 0
                  ? const SizedBox.shrink()
                  : Text(
                      tr3('$n 套房子', '$n үй', 'Домов: $n', n == 1 ? '1 house' : '$n houses', ky: '$n үй', uz: '$n ta uy'),
                      key: const Key('me-houses'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: YText.label.copyWith(color: t.muted));
            }),

      ])),
      if (edit) IconButton(
          tooltip: tr3('改称呼', 'Атын өзгерту', 'Изменить имя', 'Change the name', ky: 'Атын өзгөртүү', uz: 'Ismni oʻzgartirish'),
          icon: const Icon(YIcons.edit),
          onPressed: () async {
            final name = await askText(context, tr3('称呼', 'Аты', 'Имя', 'Name', ky: 'Аты', uz: 'Ism'),
                initial: account.displayName, lines: 1);
            if (name != null && context.mounted) {
              await attempt(context,
                  () => context.read(authRepositoryProvider).updateName(name));
            }
          }),
    ]);
  }
}

/// Houses I published: one at the page's width, more two to a row.
class _MyPosts extends StatelessWidget {
  const _MyPosts();
  @override
  Widget build(BuildContext context) {
    return Live<List<HousePost>>(
        provider: myPostsProvider,
        loading: const Skeleton(height: 150, radius: YRadius.card),
        builder: (context, list) => list.isEmpty
            ? const _NoPosts()
            // A row that is as tall as its cards: a person has a handful
            // of published houses, so nothing needs to be lazy, and no
            // height has to be guessed for every language and text size.
            // One takes the width; more go two to a row, as the feed's
            // grid does, so several are in sight at once.
            : list.length == 1
                ? card(context, list.single, 150)
                : LayoutBuilder(builder: (context, c) {
                    const gap = YSpace.md;
                    final width = (c.maxWidth - gap) / 2;
                    return Wrap(
                        key: const Key('me-posts-grid'),
                        spacing: gap,
                        runSpacing: YSpace.lg,
                        children: [
                          for (final post in list)
                            SizedBox(
                                width: width,
                                child: card(context, post, 120)),
                        ]);
                  }));
  }

  static Widget card(BuildContext context, HousePost post, double cover) =>
      HouseCard(
          compact: true,
          coverHeight: cover,
          post: post,
          onTap: () => pushPage<void>(
              context, (_) => pageFor(ToPost(post.id, preview: post))));
}

/// Nothing published yet: example plans fanned out where my houses will
/// be, and the way to My houses, where a design is published from.
class _NoPosts extends StatelessWidget {
  const _NoPosts();
  @override
  Widget build(BuildContext context) {
    final nav = ShellNav.maybeOf(context);
    return EmptyState(
        key: const Key('me-posts-empty'),
        icon: YIcons.houseAdd,
        art: const PlanFan(),
        title: tr3('把你的第一栋房子发出来', 'Алғашқы үйіңізді жариялаңыз',
            'Опубликуйте свой первый дом', 'Publish your first house',
            ky: 'Биринчи үйүңүздү жарыялаңыз', uz: 'Birinchi uyingizni eʼlon qiling'),
        action: nav == null
            ? null
            : FilledButton(
                key: const Key('me-posts-empty-go'),
                onPressed: () => nav.go(ShellTab.houses),
                child: Text(tr3('去我的家', 'Үйіме өту', 'Открыть мой дом',
                    'Open My home',
                    ky: 'Үйүмө өтүү', uz: 'Uyimni ochish'))));
  }
}

/// The one thing worth doing now, above everything else: unread notices.
/// Nothing to do, nothing shown. (Publishing a first house is asked
/// where the houses will be, under "My posts".)
class _NextStep extends ConsumerWidget {
  const _NextStep();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = YTokens.of(context);
    final unread = ref.watch(unreadProvider).valueOrNull ?? 0;
    final String title;
    final String body;
    final IconData icon;
    final VoidCallback onTap;
    if (unread > 0) {
      icon = YIcons.bell;
      title = tr3('有 $unread 条新消息', '$unread жаңа хабарлама',
          'Новых уведомлений: $unread', '$unread new notifications',
          ky: '$unread жаңы билдирме', uz: '$unread ta yangi bildirishnoma');
      body = tr3('看看大家对你的房子说了什么', 'Үйіңіз туралы не айтқанын қараңыз',
          'Посмотрите, что пишут о вашем доме',
          'See what people said about your house',
          ky: 'Үйүңүз жөнүндө эмне дешкенин көрүңүз',
          uz: 'Uyingiz haqida nima deyishganini koʻring');
      onTap = () => pushPage<void>(context, (_) => const NoticesPage());
    } else {
      return const SizedBox.shrink();
    }
    return Padding(
        padding: const EdgeInsets.only(top: YSpace.lg),
        child: YCard(
            key: const Key('me-next'),
            color: t.accentSoft,
            onTap: onTap,
            child: Row(children: [
              Icon(icon, color: t.ink),
              const SizedBox(width: YSpace.md),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text(title, style: YText.heading),
                    Text(body,
                        style: YText.label.copyWith(color: t.muted)),
                  ])),
              Icon(YIcons.chevronRight, color: t.muted),
            ])));
  }
}

/// The houses I hearted, on the feed or on a house page.
class FavouritesPage extends StatelessWidget {
  const FavouritesPage({super.key, this.onBrowse});

  /// Opens the feed, for the empty page's way to find houses. The shell
  /// is not above a pushed page, so the page that opens this hands it in.
  final VoidCallback? onBrowse;
  @override
  Widget build(BuildContext context) {
    watchLang(context);
    return PageScaffold(
        title: tr3('收藏', 'Таңдаулы', 'Избранное', 'Favourites', ky: 'Тандалгандар', uz: 'Sevimlilar'),
        body: Live<List<HousePost>>(
            provider: favouritesProvider,
            builder: (context, houses) {
              if (houses.isEmpty) {
                return EmptyState(
                    icon: YIcons.heart,
                    art: const PlanFan(badge: YIcons.heart),
                    title: tr3('把喜欢的房子收藏起来', 'Ұнаған үйлерді сақтаңыз',
                        'Сохраняйте понравившиеся дома', 'Save houses you like',
                        ky: 'Жаккан үйлөрдү сактаңыз', uz: 'Yoqqan uylarni saqlang'),
                    action: onBrowse == null
                        ? null
                        : FilledButton(
                        key: const Key('fav-empty-browse'),
                        onPressed: () {
                          // Pushed above the shell: back to it, on the feed.
                          Navigator.of(context).pop();
                          onBrowse!();
                        },
                        child: Text(tr3('去看看房子', 'Үйлерді қарау',
                            'Смотреть дома', 'Browse houses',
                            ky: 'Үйлөрдү көрүү', uz: 'Uylarni koʻrish'))),
                    body: tr3(
                        '在房子上点 ♡，就会出现在这里',
                        'Үйдегі ♡ белгісін басыңыз',
                        'Нажмите ♡ на доме, и он появится здесь',
                        'Tap ♡ on a house and it shows up here', ky: 'Үйдөгү ♡ белгисин бассаңыз, ал ушул жерде көрүнөт', uz: 'Uydagi ♡ ni bossangiz, u shu yerda koʻrinadi'));
              }
              return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final p in houses)
                      Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: HouseCard(
                              key: Key('fav-house-${p.id}'),
                              compact: true,
                              post: p,
                              liked: true,
                              onTap: () => pushPage<void>(context,
                                  (_) => pageFor(ToPost(p.id, preview: p))))),
                  ]);
            }));
  }
}

/// "愿景": what Üisal will add next, each as a coming-soon concept people
/// can vote for.
String _visionTitle() =>
    tr3('接下来要做的功能', 'Келесі мүмкіндіктер', 'Что мы сделаем дальше', "What we'll build next", ky: 'Кийинки мүмкүнчүлүктөр', uz: 'Keyingi imkoniyatlar');

import 'package:flutter/material.dart';
import 'package:yusal/features/shared/ui/onboarding.dart';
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
import 'package:yusal/features/shared/ui/links.dart';
import 'package:yusal/features/voice/widgets/voice_overlay.dart'
    show voiceBuiltIn, voicePlatform;
import 'package:yusal/features/auth/pages/sign_in_methods.dart';
import 'package:yusal/features/me/pages/feedback.dart';
import 'package:yusal/features/me/pages/voice_settings.dart';
import 'package:yusal/features/trust/page.dart';
import 'package:yusal/features/trust/repository/trust_repository.dart';
import 'package:yusal/features/trust/state/trust.dart';
import 'package:yusal/features/me/state/me.dart';
import 'package:yusal/features/shared/brand/yicon.dart';

/// Last tab: who I am, what I published, what is coming next (Vision),
/// settings and the account itself, each as its own group.
class MePage extends ConsumerWidget {
  const MePage({super.key});

  static const _langs = languageNames;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(settingsProvider);
    final choose = ref.read(settingsProvider.notifier);
    final themes = [
      (ThemeChoice.auto, tr3('跟随系统', 'Жүйе бойынша', 'Как в системе', 'System', ky: 'Система', uz: 'Tizim')),
      (ThemeChoice.day, tr3('日间', 'Күндіз', 'Светлая', 'Light', ky: 'Жарык', uz: 'Yorugʻ')),
      (ThemeChoice.night, tr3('夜间', 'Түн', 'Тёмная', 'Dark', ky: 'Караңгы', uz: 'Qorongʻi')),
    ];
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
                                Semantics(
                                    header: true,
                                    child: Text(tr3('我的', 'Менің', 'Профиль', 'Profile', ky: 'Профиль', uz: 'Profil'),
                                        style: display(size: 28))),
                                const SizedBox(height: YSpace.lg),
                                if (account == null)
                                  const _GuestCard()
                                else
                                  _AccountHeader(account: account),
                                if (account != null) ...[
                                  SectionTitle(tr3('我发布的房子',
                                      'Жарияланған үйлерім', 'Мои публикации', 'My posts', ky: 'Менин жарыяларым', uz: 'Mening eʼlonlarim')),
                                  const _MyPosts(),
                                  const SizedBox(height: YSpace.xl),
                                  SettingsGroup(children: [
                                    SettingsRow(
                                        icon: YIcons.heart,
                                        title:
                                            tr3('收藏', 'Таңдаулы', 'Избранное', 'Favourites', ky: 'Тандалгандар', uz: 'Sevimlilar'),
                                        onTap: () => pushPage<void>(context,
                                            (_) => const FavouritesPage())),
                                    SettingsRow(
                                        icon: YIcons.cloud,
                                        title: tr3('设计备份与恢复', 'Сақтық көшірме',
                                            'Резервные копии',
                                            'Backups', ky: 'Резервдик көчүрмөлөр', uz: 'Zaxira nusxalar'),
                                        onTap: () => pushPage<void>(context,
                                            (_) => pageFor(const ToBackup()))),
                                  ]),
                                ],
                                SettingsGroup(
                                    title: tr3('设置', 'Баптаулар', 'Настройки', 'Settings', ky: 'Жөндөөлөр', uz: 'Sozlamalar'),
                                    children: [
                                      SettingsRow(
                                          key: const Key('me-language'),
                                          icon: YIcons.globe,
                                          title: tr3('语言', 'Тіл', 'Язык', 'Language', ky: 'Тил', uz: 'Til'),
                                          value: _langs
                                              .firstWhere(
                                                  (l) => l.$1 == app.lang)
                                              .$2,
                                          onTap: () async {
                                            final v = await pickOne<AppLang>(
                                                context,
                                                tr3('语言', 'Тіл', 'Язык', 'Language', ky: 'Тил', uz: 'Til'),
                                                _langs,
                                                selected: app.lang);
                                            if (v != null) choose.setLang(v);
                                          }),
                                      SettingsRow(
                                          key: const Key('me-theme'),
                                          icon: YIcons.theme,
                                          title: tr3('外观', 'Көрініс', 'Тема', 'Theme', ky: 'Тема', uz: 'Mavzu'),
                                          value: themes
                                              .firstWhere(
                                                  (c) => c.$1 == app.theme)
                                              .$2,
                                          onTap: () async {
                                            final v = await pickOne<
                                                    ThemeChoice>(
                                                context,
                                                tr3('外观', 'Көрініс', 'Тема', 'Theme', ky: 'Тема', uz: 'Mavzu'),
                                                themes,
                                                selected: app.theme);
                                            if (v != null && context.mounted) {
                                              ThemeReveal.run(context,
                                                  () => choose.setTheme(v));
                                            }
                                          }),
                                      if (ShellNav.maybeOf(context)?.palette
                                          case final palette?)
                                        SettingsRow(
                                            key: const Key('me-commands'),
                                            icon: YIcons.bolt,
                                            title: tr3('快捷指令', 'Жылдам әрекеттер',
                                                'Быстрые действия',
                                                'Quick actions',
                                                ky: 'Тез аракеттер',
                                                uz: 'Tezkor amallar'),
                                            onTap: () => palette(context)),
                                      if (voiceBuiltIn && voicePlatform)
                                        SettingsRow(
                                            key: const Key('me-voice'),
                                            icon: YIcons.mic,
                                            title: tr3('语音', 'Дауыс', 'Голос',
                                                'Voice', ky: 'Үн', uz: 'Ovoz'),
                                            onTap: () => pushPage<void>(
                                                context,
                                                (_) =>
                                                    const VoiceSettingsPage())),
                                      if (account != null) ...[
                                        notificationSettingsRow(context),
                                      SettingsRow(
                                          icon: YIcons.block,
                                          title: tr3('隐私与拉黑', 'Құпиялық',
                                              'Приватность и блокировки',
                                              'Privacy and blocking', ky: 'Купуялык жана бөгөттөө', uz: 'Maxfiylik va bloklash'),
                                          onTap: () => pushPage<void>(context,
                                              (_) => const PrivacyPage())),
                                      ],
                                    ]),
                                SettingsGroup(
                                    title: tr3('帮助与条款', 'Көмек және шарттар', 'Помощь и условия', 'Help and terms', ky: 'Жардам жана шарттар', uz: 'Yordam va shartlar'),
                                    children: [
                                      const _VisionEntry(),
                                      SettingsRow(
                                          key: const Key('me-onboarding'),
                                          icon: YIcons.idea,
                                          title: tr3('新手引导', 'Таныстыру',
                                              'Знакомство с приложением',
                                              'Getting started',
                                              ky: 'Тааныштыруу',
                                              uz: 'Tanishtiruv'),
                                          onTap: () =>
                                              OnboardingPage.show(context)),
                                      SettingsRow(
                                          key: const Key('me-feedback'),
                                          icon: YIcons.chat,
                                          title: tr3('意见反馈', 'Пікір қалдыру',
                                              'Обратная связь',
                                              'Feedback', ky: 'Пикир-сунуш', uz: 'Fikr-mulohaza'),
                                          onTap: () => pushPage<void>(context,
                                              (_) => const FeedbackPage())),
                                      SettingsRow(
                                          key: const Key('me-privacy-policy'),
                                          icon: YIcons.shield,
                                          title: tr3('隐私政策', 'Құпиялық саясаты',
                                              'Политика конфиденциальности',
                                              'Privacy policy', ky: 'Купуялык саясаты', uz: 'Maxfiylik siyosati'),
                                          trailing: const Icon(YIcons.openExternal, size: 18),
                                          onTap: () => openLink(privacyPolicyUrl)),
                                      SettingsRow(
                                          key: const Key('me-terms'),
                                          icon: YIcons.doc,
                                          title: tr3('用户协议', 'Пайдалану шарттары',
                                              'Условия использования',
                                              'Terms of use', ky: 'Колдонуу шарттары', uz: 'Foydalanish shartlari'),
                                          trailing: const Icon(YIcons.openExternal, size: 18),
                                          onTap: () => openLink(termsUrl)),
                                      if (account != null)
                                        appealsRow(context, account),
                                    ]),
                                if (account != null &&
                                    account.can(AdminPerms.read))
                                  SettingsGroup(children: [
                                      SettingsRow(
                                          key: const Key('me-admin'),
                                          icon: YIcons.verified,
                                          title: tr3(
                                              '管理后台', 'Әкімшілік', 'Админка', 'Admin', ky: 'Админ', uz: 'Admin'),
                                          onTap: () => pushPage<void>(context,
                                              (_) => pageFor(const ToAdmin()))),
                                  ]),
                                if (account != null)
                                  SettingsGroup(
                                      title: tr3('账号', 'Аккаунт', 'Аккаунт', 'Account', ky: 'Аккаунт', uz: 'Akkaunt'),
                                      children: [
                                        if (context.read(authRepositoryProvider)
                                            case final HttpAuthRepository api)
                                          SettingsRow(
                                              key: const Key(
                                                  'me-sign-in-methods'),
                                              icon: YIcons.lock,
                                              title: tr3(
                                                  '登录方式',
                                                  'Кіру тәсілдері',
                                                  'Способы входа',
                                                  'Sign-in methods', ky: 'Кирүү ыкмалары', uz: 'Kirish usullari'),
                                              onTap: () => pushPage<void>(
                                                  context,
                                                  (_) => SignInMethodsPage(
                                                      api: api))),
                                        SettingsRow(
                                            key: const Key('me-sign-out'),
                                            icon: YIcons.logout,
                                            title: tr3('退出登录', 'Шығу', 'Выйти', 'Sign out', ky: 'Чыгуу', uz: 'Chiqish'),
                                            trailing: const SizedBox.shrink(),
                                            onTap: () async {
                                              if (await confirmDialog(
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
                                            }),
                                        SettingsRow(
                                            key: const Key('me-delete-account'),
                                            icon: YIcons.delete,
                                            danger: true,
                                            title: tr3('注销账号', 'Аккаунтты жою',
                                                'Удалить аккаунт',
                                                'Delete the account', ky: 'Аккаунтту өчүрүү', uz: 'Akkauntni oʻchirish'),
                                            onTap: () =>
                                                _deleteAccount(context)),
                                      ]),
                              ]))))));
    });
  }

  static Future<void> _deleteAccount(BuildContext context) async {
    if (await confirmDialog(
            context, tr3('注销账号？', 'Аккаунтты жою?', 'Удалить аккаунт?', 'Delete the account?', ky: 'Аккаунтту өчүрөсүзбү?', uz: 'Akkaunt oʻchirilsinmi?'),
            body: tr3(
                '你发布的房子会下架，云端设计备份会删除，评论显示为“已注销用户”。本机设计不受影响。',
                'Жарияланған үйлеріңіз алынады, бұлттағы көшірмелер жойылады. Жергілікті жобалар қалады.',
                'Опубликованные дома будут сняты, облачные копии удалены. Локальные проекты останутся.',
                'Published houses will be taken down and cloud copies deleted. Local designs stay.', ky: 'Жарыяланган үйлөр алынып салынат, булуттагы көчүрмөлөр өчүрүлөт. Түзмөктөгү долбоорлор калат.', uz: 'Eʼlon qilingan uylar olib tashlanadi, bulutdagi nusxalar oʻchiriladi. Qurilmadagi loyihalar qoladi.'),
            ok: tr3('注销', 'Жою', 'Удалить', 'Delete', ky: 'Өчүрүү', uz: 'Oʻchirish'),
            danger: true) &&
        context.mounted) {
      await attempt(
          context, () => context.read(authRepositoryProvider).deleteAccount(),
          success: tr3('账号已注销', 'Аккаунт жойылды', 'Аккаунт удалён', 'Account deleted', ky: 'Аккаунт өчүрүлдү', uz: 'Akkaunt oʻchirildi'));
    }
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
  const _AccountHeader({required this.account});
  final Account account;
  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    return Row(children: [
      // The face of the page sits in a ring of the brand's light.
      GradientBorder(
          width: 2.5,
          borderRadius: BorderRadius.circular(YRadius.pill),
          child: Padding(
              padding: const EdgeInsets.all(5),
              child: Avatar(account.displayName, size: 60))),
      const SizedBox(width: YSpace.lg),
      Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(account.displayName,
            maxLines: 1, overflow: TextOverflow.ellipsis, style: YText.title),
        // The sign-in it was made with; no phone number is asked for.
        if (account.email.isNotEmpty)
          Text(account.email,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: YText.label.copyWith(color: t.muted)),

        // What my houses have gathered, from the list below (kept on the
        // phone, so it shows offline too).
        Live<List<HousePost>>(
            provider: myPostsProvider,
            loading: const SizedBox.shrink(),
            error: (_, __) => const SizedBox.shrink(),
            builder: (context, posts) {
              if (posts.isEmpty) return const SizedBox.shrink();
              final likes = posts.fold<int>(0, (s, p) => s + p.likeCount);
              final comments =
                  posts.fold<int>(0, (s, p) => s + p.commentCount);
              return Padding(
                  padding: const EdgeInsets.only(top: YSpace.xs),
                  child: Text(
                      key: const Key('me-stats'),
                      tr3('${posts.length} 套房子 · $likes 个收藏 · $comments 条点评',
                          '${posts.length} үй · $likes таңдаулы · $comments пікір',
                          'Домов: ${posts.length} · в избранном: $likes · отзывов: $comments',
                          '${posts.length} houses · $likes saves · $comments reviews',
                          ky: '${posts.length} үй · $likes тандалган · $comments пикир',
                          uz: '${posts.length} uy · $likes saqlangan · $comments sharh'),
                      style: YText.caption.copyWith(
                          color: t.muted, fontFeatures: YText.tabular)));
            }),
      ])),
      IconButton(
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

/// Houses I published, side by side; sized to the card so no gap is left
/// under it.
class _MyPosts extends StatelessWidget {
  const _MyPosts();
  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    return Live<List<HousePost>>(
        provider: myPostsProvider,
        loading: const Skeleton(height: 150, radius: YRadius.card),
        builder: (context, list) => list.isEmpty
            ? Text(
                tr3(
                    '还没有发布过设计。在“我的房子”里打开设计的菜单，选“发布作品”。',
                    'Әлі жарияланбаған. «Үйлерім» бөлімінде жоба мәзірінен «Жобаны жариялау» таңдаңыз.',
                    'Пока ничего не опубликовано. В «Моих домах» откройте меню проекта и выберите «Опубликовать».',
                    "Nothing published yet. In “My houses”, open a design's menu and choose “Publish”.", ky: 'Азырынча эч нерсе жарыяланган жок. «Менин үйлөрүм» бөлүмүндө долбоордун менюсун ачып, «Жарыялоону» тандаңыз.', uz: 'Hozircha hech narsa eʼlon qilinmagan. “Mening uylarim” boʻlimida loyiha menyusini ochib, “Eʼlon qilish” ni tanlang.'),
                style: YText.label.copyWith(color: t.muted))
            // A row that is as tall as its cards: a person has a handful
            // of published houses, so nothing needs to be lazy, and no
            // height has to be guessed for every language and text size.
            : list.length == 1
                // One house takes the width, with a low picture: no
                // empty half beside it.
                ? HouseCard(
                    compact: true,
                    coverHeight: 150,
                    post: list.single,
                    onTap: () => pushPage<void>(
                        context,
                        (_) => pageFor(
                            ToPost(list.single.id, preview: list.single))))
                : SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    clipBehavior: Clip.none,
                    child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final (i, post) in list.indexed)
                            Padding(
                                padding: EdgeInsets.only(
                                    left: i == 0 ? 0 : YSpace.md),
                                child: SizedBox(
                                    // Wide enough for a city, area, floors and rooms on one line.
                                    width: 260,
                                    child: HouseCard(
                                        compact: true,
                                        coverHeight: 150,
                                        post: post,
                                        onTap: () => pushPage<void>(
                                            context,
                                            (_) => pageFor(ToPost(post.id,
                                                preview: post)))))),
                        ])));
  }
}

/// The houses I hearted, on the feed or on a house page.
class FavouritesPage extends StatelessWidget {
  const FavouritesPage({super.key});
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
                    title: tr3('还没有收藏', 'Бос', 'Пусто', 'Empty', ky: 'Бош', uz: 'Boʻsh'),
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

class PrivacyPage extends StatelessWidget {
  const PrivacyPage({super.key});
  @override
  Widget build(BuildContext context) {
    watchLang(context);
    return PageScaffold(
        title: tr3('隐私与拉黑', 'Құпиялық', 'Приватность', 'Privacy', ky: 'Купуялык', uz: 'Maxfiylik'),
        body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Hint(tr3('拉黑的人看不到你的房子和评论，你也看不到他们的。',
              'Бұғатталғандар сіздің үйлеріңіз бен пікірлеріңізді көрмейді.',
              'Заблокированные не видят ваши дома и комментарии, а вы — их.',
              "People you block don't see your houses or comments, and you don't see theirs.", ky: 'Бөгөттөлгөндөр сиздин үйлөрүңүздү жана комментарийлериңизди көрбөйт.', uz: 'Bloklanganlar sizning uylaringiz va izohlaringizni koʻrmaydi.')),
          SectionTitle(tr3('已拉黑', 'Бұғатталғандар', 'Заблокированные', 'Blocked', ky: 'Бөгөттөлгөндөр', uz: 'Bloklanganlar')),
          Live<List<Account?>>(
              provider: blockedAccountsProvider,
              loading: const SkeletonList(count: 2, avatar: true),
              builder: (context, list) => Column(children: [
                    if (list.isEmpty)
                      Text(tr3('没有拉黑任何人', 'Ешкім жоқ', 'Никого нет', 'No one', ky: 'Эч ким', uz: 'Hech kim')),
                    for (final a in list.whereType<Account>())
                      ListTile(
                          leading: Avatar(a.displayName, size: 36),
                          title: Text(deletedName(a)),
                          trailing: TextButton(
                              onPressed: () => attempt(
                                  context,
                                  () => context
                                      .read(moderationRepositoryProvider)
                                      .unblock(a.id)),
                              child: Text(
                                  tr3('取消拉黑', 'Шығару', 'Разблокировать', 'Unblock', ky: 'Бөгөттөн чыгаруу', uz: 'Blokdan chiqarish')))),
                  ])),
        ]));
  }
}

/// "愿景": what Yusal will add next, each as a coming-soon concept people
/// can vote for.
class _VisionEntry extends StatelessWidget {
  const _VisionEntry();
  @override
  Widget build(BuildContext context) =>
            SettingsRow(
                key: const Key('me-vision'),
                icon: YIcons.idea,
                title: tr3('接下来要做的功能', 'Келесі мүмкіндіктер', 'Что мы сделаем дальше', "What we'll build next", ky: 'Кийинки мүмкүнчүлүктөр', uz: 'Keyingi imkoniyatlar'),
                subtitle: tr3('告诉我们哪些你需要、哪些不需要', 'Қайсысы керек, қайсысы керек емес екенін айтыңыз', 'Скажите, что вам нужно, а что нет', "Tell us what you need and what you don't", ky: 'Кайсынысы керек, кайсынысы керек эмес экенин айтыңыз', uz: 'Qaysi biri kerak, qaysi biri kerak emasligini ayting'),
                onTap: () => pushPage<void>(
                    context, (_) => pageFor(const ToVision())));
}

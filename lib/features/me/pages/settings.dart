import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:yusal/constant/theme.dart';
import 'package:yusal/features/auth/pages/sign_in_methods.dart';
import 'package:yusal/features/auth/repository/auth_repository.dart';
import 'package:yusal/features/me/pages/intro.dart';
import 'package:yusal/features/me/pages/voice_settings.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/shared/model/models.dart';
import 'package:yusal/features/shared/motion/morph_confirm.dart';
import 'package:yusal/features/shared/ui/components.dart';
import 'package:yusal/features/shared/ui/links.dart';
import 'package:yusal/features/shared/ui/routes.dart';
import 'package:yusal/features/shared/ui/scope.dart';
import 'package:yusal/features/shared/ui/widgets.dart';
import 'package:yusal/features/trust/page.dart';
import 'package:yusal/features/trust/repository/trust_repository.dart';
import 'package:yusal/features/trust/state/trust.dart';
import 'package:yusal/features/voice/widgets/voice_overlay.dart'
    show voiceBuiltIn, voicePlatform;
import 'package:yusal/localization/l10n.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/voice/voice_settings.dart';

String settingsName() => tr3('设置', 'Баптаулар', 'Настройки', 'Settings', ky: 'Жөндөөлөр', uz: 'Sozlamalar');

String _themeName(ThemeChoice c) => switch (c) {
      ThemeChoice.auto => tr3('跟随系统', 'Жүйе бойынша', 'Как в системе', 'System', ky: 'Система', uz: 'Tizim'),
      ThemeChoice.day => tr3('日间', 'Күндіз', 'Светлая', 'Light', ky: 'Жарык', uz: 'Yorugʻ'),
      ThemeChoice.night => tr3('夜间', 'Түн', 'Тёмная', 'Dark', ky: 'Караңгы', uz: 'Qorongʻi'),
    };

String _languageName(AppLang lang) =>
    languageNames.firstWhere((l) => l.$1 == lang).$2;

/// Day, night or as the phone is: picked in place, on the Me sheet and in
/// the settings alike.
class ThemePick extends ConsumerWidget {
  const ThemePick({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      SegmentedButton<ThemeChoice>(
          key: const Key('me-theme'),
          showSelectedIcon: false,
          segments: [
            for (final c in ThemeChoice.values)
              ButtonSegment(
                  value: c,
                  label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(_themeName(c), maxLines: 1))),
          ],
          selected: {ref.watch(settingsProvider).theme},
          onSelectionChanged: (v) =>
              ref.read(settingsProvider.notifier).setTheme(v.single));
}

/// The language the app speaks, and the list to change it.
class LanguagePick extends ConsumerWidget {
  const LanguagePick({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = ref.watch(settingsProvider).lang;
    return SettingsRow(
        key: const Key('me-language'),
        icon: YIcons.globe,
        title: tr3('语言', 'Тіл', 'Язык', 'Language', ky: 'Тил', uz: 'Til'),
        value: _languageName(lang),
        onTap: () async {
          final v = await pickOne<AppLang>(
              context,
              tr3('语言', 'Тіл', 'Язык', 'Language', ky: 'Тил', uz: 'Til'),
              languageNames,
              selected: lang);
          if (v != null) ref.read(settingsProvider.notifier).setLang(v);
        });
  }
}

/// Everything to set up, in five rows that each say how they stand: a
/// glance answers "is it on", a tap changes it. The account is above them,
/// the back office below for those with a role.
class MeSettingsPage extends ConsumerWidget {
  const MeSettingsPage({super.key, this.palette});

  /// Opens the quick actions, where the shell offers them.
  final void Function(BuildContext)? palette;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(settingsProvider);
    return OnChange(builder: (context) {
      final account = context.session.currentAccount;
      final muted = account == null
          ? null
          : ref.watch(notificationSettingsProvider).valueOrNull?.muted.length;
      final blocked = account == null
          ? 0
          : ref.watch(blockedAccountsProvider).valueOrNull?.length ?? 0;
      void open(Widget page) => pushPage<void>(context, (_) => page);
      final rows = [
        if (account != null)
          SettingsRow(
              key: const Key('me-notification-settings'),
              icon: YIcons.bell,
              title: tr3('通知', 'Хабарламалар', 'Уведомления', 'Notifications', ky: 'Билдирмелер', uz: 'Bildirishnomalar'),
              subtitle: switch (muted) {
                null => null,
                0 => tr3('都开着', 'Бәрі қосулы', 'Все включены', 'All on', ky: 'Баары күйүк', uz: 'Hammasi yoqilgan'),
                final n => tr3('关了 $n 类', 'Өшірілгені: $n', 'Выключено: $n', '$n off', ky: 'Өчүрүлгөнү: $n', uz: 'Oʻchirilgan: $n'),
              },
              onTap: () => open(const NotificationSettingsPage())),
        if (voiceBuiltIn && voicePlatform)
          SettingsRow(
              key: const Key('me-voice'),
              icon: YIcons.mic,
              title: tr3('语音', 'Дауыс', 'Голос', 'Voice', ky: 'Үн', uz: 'Ovoz'),
              subtitle: voiceSummary(VoiceSettings.instance),
              onTap: () => open(VoiceSettingsPage(palette: palette))),
        SettingsRow(
            key: const Key('me-look'),
            icon: YIcons.globe,
            title: _LookPage.name,
            subtitle: [_languageName(app.lang), _themeName(app.theme)]
                .join(' · '),
            onTap: () => open(const _LookPage())),
        if (account != null)
          SettingsRow(
              key: const Key('me-privacy'),
              icon: YIcons.shield,
              title: tr3('隐私', 'Құпиялық', 'Приватность', 'Privacy', ky: 'Купуялык', uz: 'Maxfiylik'),
              subtitle: account.restricted
                  ? tr3('账号受限中，可在这里申诉', 'Аккаунт шектелген', 'Аккаунт ограничен', 'Account restricted', ky: 'Аккаунт чектелген', uz: 'Akkaunt cheklangan')
                  : blocked > 0
                      ? tr3('拉黑了 $blocked 人', 'Бұғатталған: $blocked', 'Заблокировано: $blocked', '$blocked blocked', ky: 'Бөгөттөлгөн: $blocked', uz: 'Bloklangan: $blocked')
                      : tr3('没有拉黑任何人', 'Бұғатталған ешкім жоқ', 'Никто не заблокирован', 'No one blocked', ky: 'Эч ким бөгөттөлгөн эмес', uz: 'Hech kim bloklanmagan'),
              onTap: () => open(const PrivacyPage())),
        _Version(
            builder: (version) => SettingsRow(
                key: const Key('me-about'),
                icon: YIcons.info,
                title: _AboutPage.name,
                subtitle: version,
                onTap: () => open(const _AboutPage()))),
        if (account != null && account.can(AdminPerms.read))
          SettingsRow(
              key: const Key('me-admin'),
              icon: YIcons.verified,
              title: tr3('管理后台', 'Әкімшілік', 'Админка', 'Admin', ky: 'Админ', uz: 'Admin'),
              onTap: () => open(pageFor(const ToAdmin()))),
      ];
      return PageScaffold(
          title: settingsName(),
          body: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (account != null) _AccountRow(account: account),
                for (final row in rows) ...[
                  if (row != rows.first || account != null)
                    const Divider(height: 1),
                  row,
                ],
              ]));
    });
  }
}

/// How the app looks, speaks and feels.
class _LookPage extends ConsumerWidget {
  const _LookPage();

  static String get name => tr3('语言和外观', 'Тіл және көрініс', 'Язык и тема', 'Language and look', ky: 'Тил жана көрүнүш', uz: 'Til va koʻrinish');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(settingsProvider);
    final choose = ref.read(settingsProvider.notifier);
    return PageScaffold(
        title: name,
        body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const ThemePick(),
              const SizedBox(height: YSpace.md),
              const LanguagePick(),
              const Divider(height: 1),
              SettingsRow(
                  key: const Key('me-haptics'),
                  icon: YIcons.tap,
                  title: tr3('触感反馈', 'Діріл', 'Тактильный отклик', 'Haptics',
                      ky: 'Титирөө', uz: 'Tebranish'),
                  trailing: SoftSwitch(
                      value: app.haptics, onChanged: choose.setHaptics),
                  onTap: () => choose.setHaptics(!app.haptics)),
            ]));
  }
}

/// What the app is and the papers that go with it.
class _AboutPage extends StatelessWidget {
  const _AboutPage();

  static String get name => tr3('关于', 'Қолданба туралы', 'О приложении', 'About', ky: 'Колдонмо жөнүндө', uz: 'Ilova haqida');

  @override
  Widget build(BuildContext context) {
    watchLang(context);
    return PageScaffold(
        title: name,
        body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SettingsRow(
                  key: const Key('me-intro'),
                  icon: YIcons.discover,
                  title: tr3('看一遍介绍', 'Таныстыруды көру',
                      'Посмотреть знакомство', 'Watch the intro',
                      ky: 'Тааныштырууну көрүү', uz: 'Tanishtiruvni koʻrish'),
                  onTap: () =>
                      pushPage<void>(context, (_) => const IntroPage())),
              const Divider(height: 1),
              SettingsRow(
                  key: const Key('me-privacy-policy'),
                  icon: YIcons.shield,
                  title: tr3('隐私政策', 'Құпиялық саясаты',
                      'Политика конфиденциальности', 'Privacy policy',
                      ky: 'Купуялык саясаты', uz: 'Maxfiylik siyosati'),
                  trailing: const Icon(YIcons.openExternal, size: 18),
                  onTap: () => openLink(privacyPolicyUrl)),
              const Divider(height: 1),
              SettingsRow(
                  key: const Key('me-terms'),
                  icon: YIcons.doc,
                  title: tr3('用户协议', 'Пайдалану шарттары',
                      'Условия использования', 'Terms of use',
                      ky: 'Колдонуу шарттары', uz: 'Foydalanish shartlari'),
                  trailing: const Icon(YIcons.openExternal, size: 18),
                  onTap: () => openLink(termsUrl)),
              _Version(
                  builder: (version) => version == null
                      ? const SizedBox.shrink()
                      : Padding(
                          padding: const EdgeInsets.only(top: YSpace.lg),
                          child: Text(version,
                              key: const Key('me-version'),
                              textAlign: TextAlign.center,
                              style: YText.caption.copyWith(
                                  color: YTokens.of(context).muted)))),
            ]));
  }
}

/// The app's version, what support asks for first; null until the platform
/// tells, and where it does not.
class _Version extends StatelessWidget {
  const _Version({required this.builder});
  final Widget Function(String? version) builder;
  static final Future<String?> _read = PackageInfo.fromPlatform()
      .then<String?>((p) =>
          'Üisal ${p.buildNumber.isEmpty ? p.version : '${p.version} (${p.buildNumber})'}')
      .catchError((Object _) => null);
  @override
  Widget build(BuildContext context) => FutureBuilder<String?>(
      future: _read, builder: (context, v) => builder(v.data));
}

/// Who is signed in, at the top of the settings; where the API offers
/// them, a tap opens the ways to sign in.
class _AccountRow extends StatelessWidget {
  const _AccountRow({required this.account});
  final Account account;
  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    final api = switch (context.read(authRepositoryProvider)) {
      final HttpAuthRepository api => api,
      _ => null,
    };
    return InkWell(
        key: const Key('me-sign-in-methods'),
        onTap: api == null
            ? null
            : () =>
                pushPage<void>(context, (_) => SignInMethodsPage(api: api)),
        child: Padding(
            padding: const EdgeInsets.symmetric(
                horizontal: YSpace.lg, vertical: YSpace.md),
            child: Row(children: [
              Avatar(account.displayName, size: 48),
              const SizedBox(width: YSpace.md),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text(account.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: YText.heading),
                    Text(
                        account.email.isNotEmpty
                            ? account.email
                            : tr3('登录方式', 'Кіру тәсілдері', 'Способы входа', 'Sign-in methods', ky: 'Кирүү ыкмалары', uz: 'Kirish usullari'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: YText.label.copyWith(color: t.muted)),
                  ])),
              if (api != null) Icon(YIcons.chevronRight, color: t.faint),
            ])));
  }
}

/// Who I blocked, my appeals, and leaving for good.
class PrivacyPage extends StatelessWidget {
  const PrivacyPage({super.key});
  @override
  Widget build(BuildContext context) {
    watchLang(context);
    return PageScaffold(
        title: tr3('隐私', 'Құпиялық', 'Приватность', 'Privacy', ky: 'Купуялык', uz: 'Maxfiylik'),
        body: OnChange(builder: (context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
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
          if (context.session.currentAccount case final account?) ...[
            const SizedBox(height: YSpace.xl),
            const Divider(height: 1),
            appealsRow(context, account),
            const Divider(height: 1),
            const SizedBox(height: YSpace.xl),
            Center(
                child: Builder(
                    builder: (context) => TextButton(
                        key: const Key('me-delete-account'),
                        style: TextButton.styleFrom(
                            foregroundColor: YTokens.of(context).crit),
                        onPressed: () => _deleteAccount(context),
                        child: Text(tr3('注销账号', 'Аккаунтты жою', 'Удалить аккаунт', 'Delete the account', ky: 'Аккаунтту өчүрүү', uz: 'Akkauntni oʻchirish'))))),
          ],
        ])));
  }
}

Future<void> _deleteAccount(BuildContext context) async {
  if (await confirmFrom(
          context, tr3('注销账号？', 'Аккаунтты жою?', 'Удалить аккаунт?', 'Delete the account?', ky: 'Аккаунтту өчүрөсүзбү?', uz: 'Akkaunt oʻchirilsinmi?'),
          body: tr3(
              '你发布的房子会下架，云端设计备份会删除，评论显示为“已注销用户”。本机设计不受影响。',
              'Жарияланған үйлеріңіз алынады, бұлттағы көшірмелер жойылады. Жергілікті жобалар қалады.',
              'Опубликованные дома будут сняты, облачные копии удалены. Локальные проекты останутся.',
              'Published houses will be taken down and cloud copies deleted. Local designs stay.', ky: 'Жарыяланган үйлөр алынып салынат, булуттагы көчүрмөлөр өчүрүлөт. Түзмөктөгү долбоорлор калат.', uz: 'Eʼlon qilingan uylar olib tashlanadi, bulutdagi nusxalar oʻchiriladi. Qurilmadagi loyihalar qoladi.'),
          ok: tr3('注销', 'Жою', 'Удалить', 'Delete', ky: 'Өчүрүү', uz: 'Oʻchirish'),
          icon: YIcons.delete,
          danger: true) &&
      context.mounted) {
    await attempt(
        context, () => context.read(authRepositoryProvider).deleteAccount(),
        success: tr3('账号已注销', 'Аккаунт жойылды', 'Аккаунт удалён', 'Account deleted', ky: 'Аккаунт өчүрүлдү', uz: 'Akkaunt oʻchirildi'));
  }
}

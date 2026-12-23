import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/features/voice/widgets/voice_overlay.dart';
import 'package:yusal/features/auth/repository/auth_repository.dart';
import 'package:yusal/service/api/api_failure.dart';
import 'package:yusal/features/shared/ui/scope.dart';
import 'package:yusal/constant/theme.dart';
import 'package:yusal/features/shared/ui/widgets.dart';
import 'package:yusal/features/auth/repository/social_sign_in.dart';
import 'package:yusal/features/shared/brand/brand.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/shared/ui/links.dart';
import 'package:yusal/service/funnel.dart';
import 'package:yusal/features/shared/motion/motion_tokens.dart';

/// Sign-in: Google / Apple or email and password, plus the one-tap test
/// accounts while the app is in development. Pops `true` once signed in so the caller continues the
/// action that needed an account (publish, apply, contact, back up).
/// Whether the sign-in page offers test accounts: never in a release build
/// unless asked for with --dart-define=YUSAL_DEV_LOGIN=true.
const showDevLogin =
    bool.fromEnvironment('YUSAL_DEV_LOGIN', defaultValue: kDebugMode);

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final name = TextEditingController();
  final email = TextEditingController();
  final password = TextEditingController();
  final emailName = TextEditingController();

  /// Email form: false signs in, true creates the account.
  bool registering = false;
  bool showPassword = false;

  /// The email form, opened on demand where Google or Apple sign in with
  /// one tap; where neither can (the web), it is the only way and is open.
  late bool emailOpen =
      !SocialSignIn.appleAvailable && !SocialSignIn.googleAvailable;
  final emailFocus = FocusNode();

  /// What is wrong with the email or the password, said under the field
  /// that has it until that field is typed in again.
  String? emailError;
  String? passwordError;

  static final _emailShape = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  /// Email and password, checked here first so the common slips get a
  /// plain message instead of a round trip.
  Future<void> emailSignIn(HttpAuthRepository api) async {
    final e = email.text.trim();
    if (!_emailShape.hasMatch(e)) {
      setState(() => emailError =
          tr3('请输入正确的邮箱', 'Поштаны дұрыс енгізіңіз', 'Введите верную почту', 'Enter a valid email', ky: 'Туура email киргизиңиз', uz: 'Toʻgʻri email kiriting'));
      return;
    }
    if (password.text.isEmpty || (registering && password.text.length < 8)) {
      setState(() => passwordError = tr3('密码至少 8 位', 'Құпиясөз кемінде 8 таңба',
              'Пароль не короче 8 символов',
              'Password must be at least 8 characters', ky: 'Сырсөз кеминде 8 белгиден турушу керек', uz: 'Parol kamida 8 ta belgidan iborat boʻlishi kerak'));
      return;
    }
    final register = registering;
    final account = await attempt(
        context,
        () => api.signInWithEmail(e, password.text,
            register: register, name: emailName.text));
    if (account != null) Funnel.signIn(SignInVia.email, register: register);
    if (account != null && mounted) closeOwnRoute(context, true);
  }

  /// Google / Apple through the native SDK, then the backend.
  Future<void> social(HttpAuthRepository api, String provider) async {
    final account = await attempt(context, () async {
      ({String idToken, String? name})? r;
      try {
        r = provider == 'apple'
            ? await SocialSignIn.apple()
            : await SocialSignIn.google();
      } catch (e) {
        throw ApiFailure(ApiCodes.network, '$e');
      }
      if (r == null) return null; // cancelled
      return api.signInWithProvider(provider, r.idToken, name: r.name);
    });
    if (account != null) {
      Funnel.signIn(provider == 'apple' ? SignInVia.apple : SignInVia.google);
    }
    if (account != null && mounted) closeOwnRoute(context, true);
  }

  /// One-tap test accounts, by role. Each is a real account on the backend
  /// with real history, filled by yusal-api `tool/seed/seed.py` (the keys
  /// must match its PEOPLE). "Test Admin" is the superadmin the backend makes
  /// with DEV_ADMIN=true; "Test Owner" stays an empty new account.
  static const testPersonaGroups = [
    (
      '业主',
      [
        ('seed:aigerim', 'Айгерім · 施工中', YIcons.home),
        ('seed:dinara', 'Динара · 已完工', YIcons.home),
        ('seed:asel', 'Асель · 比价中', YIcons.budget),
        ('seed:zhanar', 'Жанар · 求点评', YIcons.chat),
        ('Test Owner', '新用户 · 空账号', YIcons.personAdd),
      ]
    ),
    (
      '师傅与团队',
      [
        ('seed:bolat', 'Болат · 瓦工 · 已认证', YIcons.tools),
        ('seed:erlan', 'Ерлан · 电工', YIcons.bolt),
        ('seed:ruslan', 'Руслан · 认证审核中', YIcons.water),
        ('seed:gulnar', 'Гүлнар · 工程师', YIcons.design),
        ('seed:nurlan', 'Нұрлан · 施工队', YIcons.people),
        ('seed:samat', 'Самат · 屋面队', YIcons.roof),
      ]
    ),
    (
      '后台',
      [
        ('Test Admin', '超级管理员', YIcons.verified),
        ('seed:moderator', '审核员', YIcons.gavel),
        ('seed:operator', '运营', YIcons.megaphone),
        ('seed:viewer', '只读', YIcons.eye),
      ]
    ),
    (
      '受限',
      [
        ('seed:spam', 'Стройбаза · 受限 · 申诉中', YIcons.block),
      ]
    ),
  ];

  Future<void> devSignIn(HttpAuthRepository api, [String? persona]) async {
    final n = (persona ?? name.text).trim();
    if (n.isEmpty) return;
    final account =
        await attempt(context, () => api.signInWithProvider('dev', n, name: n));
    if (account != null && mounted) closeOwnRoute(context, true);
  }

  Widget _socialBody(BuildContext context, HttpAuthRepository api) {
    final t = YTokens.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 8),
      const Align(
          alignment: Alignment.centerLeft, child: YusalMark(height: 56)),
      const SizedBox(height: 16),
      Text(
          tr3('欢迎来到 Üisal', 'Üisal-ға қош келдіңіз',
              'Добро пожаловать в Üisal',
              'Welcome to Üisal', ky: "Üisal'га кош келиңиз", uz: 'Üisal ga xush kelibsiz'),
          style: const TextStyle(
              fontSize: YFont.display, fontWeight: FontWeight.w700)),
      const SizedBox(height: 20),
      if (SocialSignIn.appleAvailable) ...[
        // Apple's own button (black, or white in dark mode), as the Human
        // Interface Guidelines require for Sign in with Apple.
        SignInWithAppleButton(
            key: const Key('sign-in-apple'),
            text: tr3('通过 Apple 登录', 'Apple арқылы кіру', 'Войти через Apple', 'Sign in with Apple', ky: 'Apple менен кирүү', uz: 'Apple orqali kirish'),
            height: yButton,
            borderRadius: const BorderRadius.all(Radius.circular(YRadius.pill)),
            style: Theme.of(context).brightness == Brightness.dark
                ? SignInWithAppleButtonStyle.white
                : SignInWithAppleButtonStyle.black,
            onPressed: () => social(api, 'apple')),
        const SizedBox(height: 12),
      ],
      if (SocialSignIn.googleAvailable)
        BusyButton(
            label:
                tr3('通过 Google 登录', 'Google арқылы кіру', 'Войти через Google', 'Sign in with Google', ky: 'Google менен кирүү', uz: 'Google orqali kirish'),
            outlined: SocialSignIn.appleAvailable,
            onPressed: () => social(api, 'google')),
      // Opening the form grows it in place under the button that asked.
      AnimatedSize(
          duration: Motion.reduced(context) ? Duration.zero : Motion.base,
          curve: Motion.settle,
          alignment: Alignment.topCenter,
          child: emailOpen
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: _emailForm(context, api))
              : Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: TextButton(
                      key: const Key('email-open'),
                      onPressed: () {
                        setState(() => emailOpen = true);
                        emailFocus.requestFocus();
                      },
                      child: Text(tr3('用邮箱登录', 'Поштамен кіру',
                          'Войти по почте', 'Continue with email',
                          ky: 'Email менен кирүү',
                          uz: 'Email orqali kirish'))))),
      const SizedBox(height: 8),
      const _Consent(),
      // Test sign-in: by name, and one tap per role. Debug builds only (or
      // --dart-define=YUSAL_DEV_LOGIN=true); the backend must also run with
      // DEV_LOGIN=true. Store builds never show it.
      if (showDevLogin) ...[
      const SectionTitle('开发登录 · Dev', top: 28),
      TextField(
          key: const Key('dev-login-name'),
          controller: name,
          decoration: const InputDecoration(labelText: 'Name')),
      const SizedBox(height: 12),
      BusyButton(
          key: const Key('dev-login'),
          label: 'Dev sign in',
          outlined: true,
          onPressed: () => devSignIn(api)),
      const SizedBox(height: 16),
      Text('测试账号 · Test accounts', style: TextStyle(color: t.muted)),
      for (final (group, personas) in testPersonaGroups) ...[
        const SizedBox(height: 12),
        Text(group, style: TextStyle(color: t.muted, fontSize: YFont.caption)),
        const SizedBox(height: 6),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final (id, label, icon) in personas)
            ActionChip(
                key: Key('test-login-$id'),
                avatar: Icon(icon, size: 18),
                label: Text(label),
                onPressed: () => devSignIn(api, id)),
        ]),
      ],
      ],
    ]);
  }

  List<Widget> _emailForm(BuildContext context, HttpAuthRepository api) {
    final t = YTokens.of(context);
    final social = SocialSignIn.appleAvailable || SocialSignIn.googleAvailable;
    return [
      const SizedBox(height: 24),
      if (social) ...[
      Row(children: [
        const Expanded(child: Divider()),
        Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text(tr3('或用邮箱', 'немесе поштамен', 'или по почте', 'or with email', ky: 'же email менен', uz: 'yoki email orqali'),
                style: TextStyle(color: t.muted, fontSize: YFont.caption))),
        const Expanded(child: Divider()),
      ]),
      const SizedBox(height: 16),
      ],
      AutofillGroup(
          child: Column(children: [
        if (registering) ...[
          TextField(
              key: const Key('email-name'),
              controller: emailName,
              textInputAction: TextInputAction.next,
              textCapitalization: TextCapitalization.words,
              autofillHints: const [AutofillHints.name],
              inputFormatters: [LengthLimitingTextInputFormatter(40)],
              decoration: InputDecoration(
                  labelText: tr3('称呼（选填）', 'Атыңыз (міндетті емес)',
                      'Имя (необязательно)',
                      'Name (optional)', ky: 'Аты (милдеттүү эмес)', uz: 'Ism (ixtiyoriy)'))),
          const SizedBox(height: 12),
        ],
        TextField(
            key: const Key('email-address'),
            controller: email,
            focusNode: emailFocus,
            onChanged: (_) {
              if (emailError != null) setState(() => emailError = null);
            },
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            autocorrect: false,
            enableSuggestions: false,
            autofillHints: const [AutofillHints.email],
            decoration: InputDecoration(
                labelText: tr3('邮箱', 'Пошта', 'Почта', 'Email',
                    ky: 'Email', uz: 'Email'),
                errorText: emailError)),
        const SizedBox(height: 12),
        TextField(
            key: const Key('email-password'),
            controller: password,
            obscureText: !showPassword,
            autocorrect: false,
            enableSuggestions: false,
            textInputAction: TextInputAction.done,
            autofillHints: [
              registering ? AutofillHints.newPassword : AutofillHints.password
            ],
            inputFormatters: [LengthLimitingTextInputFormatter(72)],
            onSubmitted: (_) => emailSignIn(api),
            onChanged: (_) {
              if (passwordError != null) setState(() => passwordError = null);
            },
            decoration: InputDecoration(
                errorText: passwordError,
                labelText: registering
                    ? tr3('密码（至少 8 位）', 'Құпиясөз (кемінде 8 таңба)',
                        'Пароль (от 8 символов)',
                        'Password (8+ characters)', ky: 'Сырсөз (8+ белги)', uz: 'Parol (8+ belgi)')
                    : tr3('密码', 'Құпиясөз', 'Пароль', 'Password', ky: 'Сырсөз', uz: 'Parol'),
                suffixIcon: IconButton(
                    tooltip: showPassword
                        ? tr3('隐藏密码', 'Жасыру', 'Скрыть пароль', 'Hide password', ky: 'Сырсөздү жашыруу', uz: 'Parolni yashirish')
                        : tr3('显示密码', 'Көрсету', 'Показать пароль', 'Show password', ky: 'Сырсөздү көрсөтүү', uz: 'Parolni koʻrsatish'),
                    icon: Icon(showPassword
                        ? YIcons.eyeOff
                        : YIcons.eye),
                    onPressed: () =>
                        setState(() => showPassword = !showPassword)))),
      ])),
      const SizedBox(height: 16),
      BusyButton(
          key: const Key('email-submit'),
          label: registering
              ? tr3('注册', 'Тіркелу', 'Зарегистрироваться', 'Sign up', ky: 'Катталуу', uz: 'Roʻyxatdan oʻtish')
              : tr3('登录', 'Кіру', 'Войти', 'Sign in', ky: 'Кирүү', uz: 'Kirish'),
          // The page's main button where email is the only way in.
          outlined: social,
          onPressed: () => emailSignIn(api)),
      TextButton(
          key: const Key('email-toggle'),
          onPressed: () => setState(() {
                registering = !registering;
                passwordError = null;
              }),
          child: Text(registering
              ? tr3(
                  '已有账号？去登录', 'Аккаунт бар ма? Кіру', 'Уже есть аккаунт? Войти', 'Already have an account? Sign in', ky: 'Аккаунтуңуз барбы? Кириңиз', uz: 'Akkauntingiz bormi? Kiring')
              : tr3('没有账号？用邮箱注册', 'Аккаунт жоқ па? Тіркелу',
                  'Нет аккаунта? Зарегистрироваться',
                  'No account? Sign up', ky: 'Аккаунт жокпу? Катталыңыз', uz: 'Akkaunt yoʻqmi? Roʻyxatdan oʻting'))),
    ];
  }

  // The voice orb would cover the test accounts at the bottom.
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance
        .addPostFrameCallback((_) => VoiceSlot.hidden.value++);
  }

  @override
  void dispose() {
    WidgetsBinding.instance
        .addPostFrameCallback((_) => VoiceSlot.hidden.value--);
    name.dispose();
    email.dispose();
    password.dispose();
    emailName.dispose();
    emailFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PageScaffold(
        title: tr3('登录或注册', 'Кіру не тіркелу', 'Вход или регистрация', 'Sign in or sign up', ky: 'Кирүү же катталуу', uz: 'Kirish yoki roʻyxatdan oʻtish'),
        body: switch (context.read(authRepositoryProvider)) {
          final HttpAuthRepository api => _socialBody(context, api),
          _ => Hint(tr3(
              '暂时无法登录。', 'Қазір кіру мүмкін емес.', 'Вход сейчас недоступен.', "Sign-in isn't available right now.", ky: 'Азыр кирүү мүмкүн эмес.', uz: 'Hozir kirib boʻlmaydi.')),
        });
  }
}

/// "By continuing you agree to the Terms of use and Privacy policy", with
/// both opening in the browser. Signing in or up with any method counts as
/// agreeing; the terms forbid objectionable content and abusive users.
class _Consent extends StatelessWidget {
  const _Consent();

  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    final style = TextStyle(color: t.muted, fontSize: YFont.caption);
    Widget link(String label, String url, Key key) => InkWell(
        key: key,
        onTap: () => openLink(url),
        child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Text(label,
                style: style.copyWith(
                    color: t.ink, decoration: TextDecoration.underline))));
    final agree = tr3('继续即表示你同意', 'Жалғастыру арқылы сіз келісесіз:',
        'Продолжая, вы принимаете', 'By continuing you agree to the',
        ky: 'Улантуу менен сиз макулсуз:',
        uz: 'Davom etib, siz rozilik bildirasiz:');
    final and = tr3('和', 'және', 'и', 'and', ky: 'жана', uz: 'va');
    return Semantics(
        container: true,
        child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text('$agree ', style: style),
          link(
              tr3('用户协议', 'Пайдалану шарттары', 'Условия использования',
                  'Terms of use',
                  ky: 'Колдонуу шарттары', uz: 'Foydalanish shartlari'),
              termsUrl,
              const Key('consent-terms')),
          Text(' $and ', style: style),
          link(
              tr3('隐私政策', 'Құпиялық саясаты', 'Политику конфиденциальности',
                  'Privacy policy',
                  ky: 'Купуялык саясаты', uz: 'Maxfiylik siyosati'),
              privacyPolicyUrl,
              const Key('consent-privacy')),
        ]));
  }
}

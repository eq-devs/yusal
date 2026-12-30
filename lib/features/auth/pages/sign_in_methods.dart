import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/features/auth/repository/auth_repository.dart';
import 'package:yusal/service/api/api_failure.dart';
import 'package:yusal/features/shared/ui/components.dart';
import 'package:yusal/features/shared/ui/scope.dart';
import 'package:yusal/features/shared/ui/widgets.dart';
import 'package:yusal/features/auth/repository/social_sign_in.dart';
import 'package:yusal/features/shared/brand/yicon.dart';

/// The ways the signed-in account can sign in: link Google or Apple, set an
/// email password, or remove one. The last way cannot be removed.
class SignInMethodsPage extends StatefulWidget {
  const SignInMethodsPage({super.key, required this.api});
  final HttpAuthRepository api;
  @override
  State<SignInMethodsPage> createState() => _SignInMethodsPageState();
}

class _SignInMethodsPageState extends State<SignInMethodsPage> {
  late Future<List<SignInMethod>?> _load = _fetch();
  List<SignInMethod>? _methods;

  Future<List<SignInMethod>?> _fetch() async {
    final m = await attempt(context, widget.api.signInMethods);
    if (m != null && mounted) setState(() => _methods = m);
    return m;
  }

  /// Applies a change, keeping the list the server sent back.
  Future<void> _apply(Future<List<SignInMethod>> Function() change,
      {String? success}) async {
    final m = await attempt(context, change, success: success);
    if (m != null && mounted) setState(() => _methods = m);
  }

  SignInMethod? _find(String provider) =>
      _methods?.where((m) => m.provider == provider).firstOrNull;

  Future<void> _link(String provider) async {
    // The native sheet first: cancelling it is not an error and says nothing.
    final r = await attempt(context, () async {
      try {
        return provider == 'apple'
            ? await SocialSignIn.apple()
            : await SocialSignIn.google();
      } catch (e) {
        throw ApiFailure(ApiCodes.network, '$e');
      }
    });
    if (r == null || !mounted) return;
    await _apply(() => widget.api.linkSignIn(provider, r.idToken),
        success: tr3('已绑定', 'Қосылды', 'Привязано', 'Linked',
            ky: 'Байланган', uz: 'Ulangan'));
  }

  Future<void> _unlink(String provider, String name) async {
    if (!await confirmDialog(
            context,
            tr3('解绑$name？', '$name ажырату керек пе?', 'Отвязать $name?',
                'Unlink $name?',
                ky: '$name ажыратылсынбы?', uz: '$name uzilsinmi?'),
            body: tr3(
                '解绑后不能再用它登录这个账号。',
                'Онымен бұл аккаунтқа кіре алмайсыз.',
                'Войти в этот аккаунт через него больше не получится.',
                "You won't be able to sign in to this account with it any more.",
                ky: 'Мындан ары аны менен бул аккаунтка кире албайсыз.',
                uz: 'Bundan buyon u orqali bu akkauntga kira olmaysiz.'),
            ok: tr3('解绑', 'Ажырату', 'Отвязать', 'Unlink',
                ky: 'Ажыратуу', uz: 'Uzish'),
            danger: true) ||
        !mounted) {
      return;
    }
    await _apply(() => widget.api.unlinkSignIn(provider),
        success: tr3('已解绑', 'Ажыратылды', 'Отвязано', 'Unlinked',
            ky: 'Ажыратылды', uz: 'Uzildi'));
  }

  Future<void> _password() async {
    final pw = await showDialog<String>(
        context: context, builder: (_) => const _PasswordDialog());
    if (pw == null || !mounted) return;
    await _apply(() => widget.api.setPassword(pw),
        success: tr3(
            '密码已保存', 'Құпиясөз сақталды', 'Пароль сохранён', 'Password saved',
            ky: 'Сырсөз сакталды', uz: 'Parol saqlandi'));
  }

  Widget _row(
      {required Key key,
      required IconData icon,
      required String provider,
      required String name}) {
    final m = _find(provider);
    final linked = m != null;
    return SettingsRow(
        key: key,
        icon: icon,
        title: name,
        subtitle: linked
            ? (m.email.isEmpty
                ? tr3('已绑定', 'Қосылған', 'Привязан', 'Linked',
                    ky: 'Байланган', uz: 'Ulangan')
                : m.email)
            : tr3('未绑定', 'Қосылмаған', 'Не привязан', 'Not linked',
                ky: 'Байланган эмес', uz: 'Ulanmagan'),
        trailing: TextButton(
            key: Key('$key-action'),
            onPressed:
                linked ? () => _unlink(provider, name) : () => _link(provider),
            child: Text(linked
                ? tr3('解绑', 'Ажырату', 'Отвязать', 'Unlink',
                    ky: 'Ажыратуу', uz: 'Uzish')
                : tr3('绑定', 'Қосу', 'Привязать', 'Link',
                    ky: 'Байлоо', uz: 'Ulash'))));
  }

  @override
  Widget build(BuildContext context) {
    final me = context.session.currentAccount;
    final email = _find('email');
    return PageScaffold(
        title: tr3('登录方式', 'Кіру тәсілдері', 'Способы входа', 'Sign-in methods',
            ky: 'Кирүү ыкмалары', uz: 'Kirish usullari'),
        body: FutureBuilder(
            future: _load,
            builder: (context, snap) {
              if (_methods == null) {
                return snap.connectionState == ConnectionState.done
                    ? Center(
                        child: TextButton(
                            onPressed: () => setState(() => _load = _fetch()),
                            child: Text(retryText)))
                    : const SkeletonList(count: 2);
              }
              return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SettingsGroup(children: [
                      if (SocialSignIn.appleAvailable || _find('apple') != null)
                        _row(
                            key: const Key('method-apple'),
                            icon: Icons.apple,
                            provider: 'apple',
                            name: 'Apple'),
                      if (SocialSignIn.googleAvailable ||
                          _find('google') != null)
                        _row(
                            key: const Key('method-google'),
                            icon: YIcons.profile,
                            provider: 'google',
                            name: 'Google'),
                      SettingsRow(
                          key: const Key('method-email'),
                          icon: YIcons.mail,
                          title: tr3('邮箱和密码', 'Пошта мен құпиясөз',
                              'Почта и пароль', 'Email and password',
                              ky: 'Email жана сырсөз', uz: 'Email va parol'),
                          subtitle: email != null
                              ? email.email
                              : (me?.email.isNotEmpty ?? false)
                                  ? tr3('未设置密码', 'Құпиясөз жоқ',
                                      'Пароль не задан', 'No password set',
                                      ky: 'Сырсөз коюлган эмес',
                                      uz: 'Parol oʻrnatilmagan')
                                  : tr3(
                                      '账号没有邮箱',
                                      'Аккаунтта пошта жоқ',
                                      'У аккаунта нет почты',
                                      'The account has no email',
                                      ky: 'Аккаунтта email жок',
                                      uz: 'Akkauntda email yoʻq'),
                          trailing:
                              Row(mainAxisSize: MainAxisSize.min, children: [
                            if (me?.email.isNotEmpty ?? false)
                              TextButton(
                                  key: const Key('method-email-password'),
                                  onPressed: _password,
                                  child: Text(email != null
                                      ? tr3(
                                          '改密码', 'Өзгерту', 'Сменить', 'Change',
                                          ky: 'Өзгөртүү', uz: 'Oʻzgartirish')
                                      : tr3('设密码', 'Орнату', 'Задать', 'Set',
                                          ky: 'Коюу', uz: 'Oʻrnatish'))),
                            if (email != null)
                              TextButton(
                                  key: const Key('method-email-remove'),
                                  onPressed: () => _unlink(
                                      'email',
                                      tr3('邮箱登录', 'Пошта', 'почту', 'email',
                                          ky: 'email', uz: 'email')),
                                  child: Text(tr3(
                                      '移除', 'Алу', 'Убрать', 'Remove',
                                      ky: 'Алып салуу', uz: 'Olib tashlash'))),
                          ])),
                    ]),
                  ]);
            }));
  }
}

class _PasswordDialog extends StatefulWidget {
  const _PasswordDialog();
  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final _pw = TextEditingController();
  bool _show = false;

  @override
  void dispose() {
    _pw.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ok = _pw.text.length >= 8;
    return AlertDialog(
        title: Text(tr3(
            '设置登录密码', 'Құпиясөз орнату', 'Пароль для входа', 'Sign-in password',
            ky: 'Кирүү сырсөзү', uz: 'Kirish paroli')),
        content: TextField(
            key: const Key('method-password-field'),
            controller: _pw,
            autofocus: true,
            obscureText: !_show,
            autocorrect: false,
            enableSuggestions: false,
            autofillHints: const [AutofillHints.newPassword],
            inputFormatters: [LengthLimitingTextInputFormatter(72)],
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
                labelText: tr3('至少 8 位', 'Кемінде 8 таңба',
                    'Не короче 8 символов', 'At least 8 characters',
                    ky: 'Кеминде 8 белги', uz: 'Kamida 8 ta belgi'),
                suffixIcon: IconButton(
                    tooltip: _show
                        ? tr3(
                            '隐藏密码', 'Құпиясөзді жасыру', 'Скрыть пароль', 'Hide password',
                            ky: 'Сырсөздү жашыруу', uz: 'Parolni yashirish')
                        : tr3(
                            '显示密码', 'Құпиясөзді көрсету', 'Показать пароль', 'Show password',
                            ky: 'Сырсөздү көрсөтүү', uz: 'Parolni koʻrsatish'),
                    icon: Icon(_show ? YIcons.eyeOff : YIcons.eye),
                    onPressed: () => setState(() => _show = !_show)))),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context), child: Text(cancelText)),
          FilledButton(
              key: const Key('method-password-save'),
              onPressed: ok ? () => Navigator.pop(context, _pw.text) : null,
              child: Text(tr3('保存', 'Сақтау', 'Сохранить', 'Save',
                  ky: 'Сактоо', uz: 'Saqlash'))),
        ]);
  }
}

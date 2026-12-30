import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:yusal/service/api/api_client.dart';
import 'package:yusal/service/api/account_json.dart';
import 'package:yusal/service/push/push_setup.dart';
import 'package:yusal/service/api/api_failure.dart';
import 'package:yusal/features/shared/model/models.dart';
import 'package:yusal/utils/json.dart';
import 'package:yusal/service/storage/project_store.dart';

/// Signing in and the signed-in account.

/// One way an account signs in: `google`, `apple`, `email` or `dev`, with
/// the address it uses ('' when unknown).
class SignInMethod {
  const SignInMethod(this.provider, this.email);
  final String provider;
  final String email;
}

abstract interface class AuthRepository {
  Account? get currentAccount;
  Future<void> signOut();
  Future<Account> updateName(String name);

  /// The number shown when the caller shares it in a chat; "" clears it.
  Future<Account> updatePhone(String phone);

  /// Takes profiles and open demands down; cooperation records stay, shown
  /// with an anonymous name.
  Future<void> deleteAccount();
  Future<Account?> account(String id);
}

final authRepositoryProvider =
    Provider<AuthRepository>((ref) => HttpAuthRepository(ApiClient.app));

/// [AuthRepository] over yusal-api.
final class HttpAuthRepository implements AuthRepository {
  /// The designs on this phone, given back when the account is deleted.
  final ProjectStore projects;
  HttpAuthRepository(this.api, {ProjectStore? projects})
      : projects = projects ?? ProjectStore.app {
    // Who is signed in changes what an account looks like (one deleted by
    // the account that is signing out, a block), so start over.
    api.onForget.add(() {
      _accounts.clear();
      _accountAt.clear();
    });
  }
  final ApiClient api;

  @override
  Account? get currentAccount => api.currentAccount;

  /// Public account views, kept for [_fresh] so the many rows that name the
  /// same person (cards, comments, chats) ask the server once, not once
  /// each and again after every change.
  final _accounts = <String, Account?>{};
  final _accountAt = <String, DateTime>{};
  final _accountLoads = <String, Future<Account?>>{};
  static const _fresh = Duration(minutes: 1);

  @override
  Future<Account?> account(String id) async {
    if (id == api.currentId) return api.currentAccount;
    final at = _accountAt[id];
    if (at != null && DateTime.now().difference(at) < _fresh) {
      return _accounts[id];
    }
    return _accountLoads[id] ??= _loadAccount(id).whenComplete(() {
      _accountLoads.remove(id);
    });
  }

  Future<Account?> _loadAccount(String id) async {
    try {
      final a = accountFrom(await api.request('GET', '/client/accounts/$id')
          as Map<String, dynamic>);
      _accountAt[id] = DateTime.now();
      return _accounts[id] = a;
    } on ApiFailure catch (e) {
      if (e.code != ApiCodes.notFound) rethrow;
      _accountAt[id] = DateTime.now();
      return _accounts[id];
    }
  }

  /// Google / Apple sign-in: [idToken] comes from the native SDK. [name] is
  /// a fallback display name (Apple shares it only on the first sign-in).
  Future<Account> signInWithProvider(String provider, String idToken,
      {String? name}) async {
    final data = await api.request('POST', '/auth/oauth/$provider',
        body: {'id_token': idToken, if (name != null) 'name': name},
        auth: false) as Map<String, dynamic>;
    return _signedIn(data);
  }

  /// Email sign-in; [register] creates the account first. [name] is the
  /// display name of a new account (the server falls back to the email's
  /// local part).
  Future<Account> signInWithEmail(String email, String password,
      {bool register = false, String? name}) async {
    final data =
        await api.request('POST', register ? '/auth/register' : '/auth/login',
            body: {
              'email': email.trim(),
              'password': password,
              if (register && name != null && name.trim().isNotEmpty)
                'name': name.trim(),
            },
            auth: false) as Map<String, dynamic>;
    return _signedIn(data);
  }

  /// Whether this server can mail a code for a forgotten password. False
  /// when it cannot be asked: the way in is then simply not offered.
  Future<bool> canResetPassword() async {
    try {
      final data =
          await api.request('GET', '/auth/password/reset', auth: false);
      return data is Map && data['on'] == true;
    } on ApiFailure {
      // Offline, or a server from before it could.
      return false;
    }
  }

  /// Mails a code to [email]. The answer is the same whether or not an
  /// account has it. [lang] is the language of the letter.
  Future<void> sendPasswordCode(String email, String lang) =>
      api.request('POST', '/auth/password/code',
          body: {'email': email.trim(), 'lang': lang}, auth: false);

  /// Sets a new password with the [code] from the email and signs in.
  Future<Account> resetPassword(
          String email, String code, String password) async =>
      _signedIn(await api.request('POST', '/auth/password/reset',
          body: {'email': email.trim(), 'code': code, 'password': password},
          auth: false) as Map<String, dynamic>);

  Future<Account> _signedIn(Map<String, dynamic> data) async {
    api.takeTokens(data);
    await api.saveTokens();
    final account = api.setMe(data['user'] as Map<String, dynamic>);
    api.notify();
    return account;
  }

  /// How the signed-in account signs in.
  Future<List<SignInMethod>> signInMethods() async =>
      _methods(await api.request('GET', '/client/auth/methods'));

  /// Adds a Google or Apple identity ([idToken] from the native SDK).
  Future<List<SignInMethod>> linkSignIn(
          String provider, String idToken) async =>
      _methods(await api.request('POST', '/client/auth/methods/$provider',
          body: {'id_token': idToken}));

  /// Removes one way to sign in; `email` drops the password.
  Future<List<SignInMethod>> unlinkSignIn(String provider) async =>
      _methods(await api.request('DELETE', '/client/auth/methods/$provider'));

  /// Turns email sign-in on, or changes its password.
  Future<List<SignInMethod>> setPassword(String password) async =>
      _methods(await api.request('PUT', '/client/auth/password',
          body: {'password': password}));

  static List<SignInMethod> _methods(Object? data) => [
        for (final m in jsonMaps(data))
          SignInMethod(m['provider'] as String, m['email'] as String? ?? ''),
      ];

  @override
  Future<void> signOut() async {
    final token = PushSetup.token;
    if (token != null && api.accessToken != null) {
      try {
        await api.request('DELETE', '/client/devices', body: {'token': token});
      } on ApiFailure {
        // Offline: the server drops the token once FCM calls it dead.
      }
    }
    await api.logout();
    await api.forget();
  }

  @override
  Future<Account> updateName(String name) async {
    final a = api.setMe(await api.request('PATCH', '/client/auth/me',
        body: {'display_name': name}) as Map<String, dynamic>);
    api.notify();
    return a;
  }

  @override
  Future<Account> updatePhone(String phone) async {
    final a = api.setMe(
        await api.request('PATCH', '/client/auth/me', body: {'phone': phone})
            as Map<String, dynamic>);
    api.notify();
    return a;
  }

  @override
  Future<void> deleteAccount() async {
    final id = api.currentAccount?.id;
    await api.request('DELETE', '/client/auth/account');
    // The houses on this phone outlive the account: handed back to being
    // signed out, not kept for an account that will never sign in again.
    if (id != null) await projects.releaseOwner(id);
    await api.forget();
  }
}

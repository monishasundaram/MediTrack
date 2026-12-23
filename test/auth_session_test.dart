import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meditrack/core/constants/app_strings.dart';
import 'package:meditrack/core/network/api_client.dart';
import 'package:meditrack/features/authentication/data/remote_auth_repository.dart';
import 'package:meditrack/features/authentication/domain/auth_exception.dart';
import 'package:meditrack/features/authentication/domain/auth_session.dart';
import 'package:meditrack/features/authentication/presentation/providers/auth_provider.dart';

import 'fakes.dart';

Future<ProviderContainer> start(FakeAuthRepository repo) async {
  final c = ProviderContainer(
      overrides: [authRepositoryProvider.overrideWithValue(repo)]);
  addTearDown(c.dispose);
  c.read(authControllerProvider); // builds the controller, starts restoration
  await pumpEventQueue();
  return c;
}

void main() {
  group('AuthController', () {
    test('restores a saved session on startup', () async {
      final c = await start(
          FakeAuthRepository(restored: const AuthSession(accessToken: 't')));
      expect(c.read(authControllerProvider).status, AuthStatus.authenticated);
    });

    test('no saved session means unauthenticated', () async {
      final c = await start(FakeAuthRepository());
      expect(c.read(authControllerProvider).status, AuthStatus.unauthenticated);
    });

    test('login success authenticates', () async {
      final c = await start(FakeAuthRepository());
      await c
          .read(authControllerProvider.notifier)
          .login(email: 'a@b.com', password: 'Passw0rd1');
      final s = c.read(authControllerProvider);
      expect(s.status, AuthStatus.authenticated);
      expect(s.errorMessage, isNull);
    });

    test('login failure shows a readable error and stays signed out', () async {
      final repo = FakeAuthRepository()
        ..loginError = const AuthException(AuthFailure.invalidCredentials);
      final c = await start(repo);
      await c
          .read(authControllerProvider.notifier)
          .login(email: 'a@b.com', password: 'wrong');
      final s = c.read(authControllerProvider);
      expect(s.status, AuthStatus.unauthenticated);
      expect(s.errorMessage, AppStrings.errInvalidCredentials);
      expect(s.isLoading, isFalse);
    });

    test('a second login while one is running is ignored', () async {
      final repo = FakeAuthRepository()
        ..loginGate =
            (() => Future<void>.delayed(const Duration(milliseconds: 20)));
      final c = await start(repo);
      final n = c.read(authControllerProvider.notifier);
      final first = n.login(email: 'a@b.com', password: 'x');
      final second = n.login(email: 'a@b.com', password: 'x');
      await Future.wait([first, second]);
      expect(repo.loginCalls, 1);
    });

    test('logout clears the session', () async {
      final repo = FakeAuthRepository(restored: const AuthSession(accessToken: 't'));
      final c = await start(repo);
      await c.read(authControllerProvider.notifier).logout();
      expect(repo.logoutCalls, 1);
      expect(c.read(authControllerProvider).status, AuthStatus.unauthenticated);
    });

    test('expired token (401) signs the user out and flags it', () async {
      final repo = FakeAuthRepository(restored: const AuthSession(accessToken: 't'));
      final c = await start(repo);
      await c.read(authControllerProvider.notifier).expireSession();
      final s = c.read(authControllerProvider);
      expect(s.status, AuthStatus.unauthenticated);
      expect(s.sessionExpired, isTrue);
      expect(repo.logoutCalls, 1);
    });

    test('expireSession does nothing when already signed out', () async {
      final repo = FakeAuthRepository();
      final c = await start(repo);
      await c.read(authControllerProvider.notifier).expireSession();
      expect(c.read(authControllerProvider).sessionExpired, isFalse);
      expect(repo.logoutCalls, 0);
    });
  });

  group('RemoteAuthRepository.restoreSession (token validation)', () {
    FakeSessionStorage storageWith(String? token) =>
        FakeSessionStorage()..stored = token == null ? null : AuthSession(accessToken: token);

    test('valid token is kept', () async {
      final repo = RemoteAuthRepository(
          FakeApiClient(onGet: (_, _) => {'id': 'u'}), storageWith('good'));
      expect((await repo.restoreSession())?.accessToken, 'good');
    });

    test('token rejected with 401 is cleared', () async {
      final storage = storageWith('expired');
      final repo = RemoteAuthRepository(
        FakeApiClient(onGet: (_, _) => throw const ApiException(statusCode: 401)),
        storage,
      );
      expect(await repo.restoreSession(), isNull);
      expect(storage.cleared, isTrue);
    });

    test('offline keeps the session instead of logging out', () async {
      final storage = storageWith('good');
      final repo = RemoteAuthRepository(
        FakeApiClient(onGet: (_, _) => throw const ApiException(isNetwork: true)),
        storage,
      );
      expect((await repo.restoreSession())?.accessToken, 'good');
      expect(storage.cleared, isFalse);
    });

    test('nothing stored means no session', () async {
      final repo = RemoteAuthRepository(FakeApiClient(), storageWith(null));
      expect(await repo.restoreSession(), isNull);
    });
  });
}

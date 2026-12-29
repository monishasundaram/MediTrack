import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/protected_api.dart';
import '../authentication/domain/auth_session.dart';
import '../authentication/presentation/providers/auth_provider.dart';
import '../authentication/presentation/providers/protected_api_provider.dart';

final accountRepositoryProvider = Provider<AccountRepository>(
  (ref) => AccountRepository(ref, ref.watch(protectedApiProvider)),
);

class AccountRepository {
  AccountRepository(this._ref, this._api);
  final Ref _ref;
  final ProtectedApi _api;

  Future<void> updateProfile(String fullName, String phone) async {
    await _api.patch(
      '/api/users/me',
      body: {'full_name': fullName, 'phone': phone},
    );
  }

  /// The server revokes every older token, so the new one must be stored.
  Future<void> changePassword(String current, String next) async {
    final json = await _api.post(
      '/api/users/me/password',
      body: {'current_password': current, 'new_password': next},
    );
    final storage = _ref.read(sessionStorageProvider);
    final old = await storage.read();
    await storage.save(
      AuthSession(
        accessToken: json['access_token'] as String,
        refreshToken: old?.refreshToken,
        accountId: old?.accountId,
      ),
    );
  }

  Future<void> logoutEverywhere() async {
    await _api.post('/api/users/me/logout-all');
    await _ref.read(authControllerProvider.notifier).logout();
  }
}

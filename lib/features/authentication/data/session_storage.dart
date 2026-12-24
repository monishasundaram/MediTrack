import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../domain/auth_session.dart';

/// Persists tokens in the platform keystore (never SharedPreferences).
class SessionStorage {
  SessionStorage([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;
  static const _accessKey = 'access_token';
  static const _refreshKey = 'refresh_token';
  static const _accountIdKey = 'account_id';

  Future<void> save(AuthSession s) async {
    await _storage.write(key: _accessKey, value: s.accessToken);
    if (s.refreshToken != null) {
      await _storage.write(key: _refreshKey, value: s.refreshToken);
    }
    if (s.accountId != null && s.accountId!.isNotEmpty) {
      await _storage.write(key: _accountIdKey, value: s.accountId);
    } else {
      await _storage.delete(key: _accountIdKey);
    }
  }

  Future<AuthSession?> read() async {
    final access = await _storage.read(key: _accessKey);
    if (access == null || access.isEmpty) return null;
    return AuthSession(
      accessToken: access,
      refreshToken: await _storage.read(key: _refreshKey),
      accountId: await _storage.read(key: _accountIdKey),
    );
  }

  Future<void> clear() async {
    await _storage.delete(key: _accessKey);
    await _storage.delete(key: _refreshKey);
    await _storage.delete(key: _accountIdKey);
  }
}

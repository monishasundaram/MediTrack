import '../../../core/network/api_client.dart';
import '../domain/auth_exception.dart';
import '../domain/auth_repository.dart';
import '../domain/auth_session.dart';
import 'session_storage.dart';

/// FastAPI-backed implementation (see backend/README.md).
///
///   POST /api/auth/login     {email, password}
///        -> 200 {access_token, token_type, expires_in, user}
///           401 invalid_credentials, 422 validation_error
///   POST /api/auth/register  {full_name, email, phone, password}
///        -> 201 same shape; 409 email_already_registered, 422 validation_error
///   GET  /api/auth/me        Bearer token -> 200 user; 401 token_invalid/expired
///
/// Forgot/reset password endpoints are NOT implemented on the backend yet.
/// Until they exist the app reports a server error instead of pretending an
/// email was sent.
///
/// If API_BASE_URL is not provided at run time every call fails with
/// AuthFailure.notConfigured. Nothing is faked.
class RemoteAuthRepository implements AuthRepository {
  RemoteAuthRepository(this._api, this._storage);

  final ApiClient _api;
  final SessionStorage _storage;

  static const loginPath = '/api/auth/login';
  static const registerPath = '/api/auth/register';
  static const mePath = '/api/auth/me';
  static const forgotPasswordPath = '/api/auth/forgot-password';
  static const resetPasswordPath = '/api/auth/reset-password';

  /// FastAPI answers unknown routes with these codes.
  static bool _routeMissing(ApiException e) =>
      e.code == 'http_404' || e.code == 'http_405';

  @override
  Future<AuthSession> login({
    required String email,
    required String password,
  }) async {
    final json = await _post(
      loginPath,
      {'email': email, 'password': password},
      (e) {
        if (e.code == 'invalid_credentials' ||
            e.statusCode == 400 ||
            e.statusCode == 401 ||
            e.statusCode == 403) {
          return AuthFailure.invalidCredentials;
        }
        if (e.statusCode == 422) return AuthFailure.invalidInput;
        return null;
      },
    );
    return _saveSession(json);
  }

  @override
  Future<AuthSession> register({
    required String fullName,
    required String email,
    required String phone,
    required String password,
  }) async {
    final json = await _post(
      registerPath,
      {
        'full_name': fullName,
        'email': email,
        'phone': phone,
        'password': password,
      },
      (e) {
        if (e.code == 'email_already_registered' || e.statusCode == 409) {
          return AuthFailure.emailAlreadyRegistered;
        }
        if (e.statusCode == 400 || e.statusCode == 422) {
          return AuthFailure.invalidInput;
        }
        return null;
      },
    );
    return _saveSession(json);
  }

  @override
  Future<void> requestPasswordReset(String email) async {
    if (!_api.isConfigured) {
      throw const AuthException(AuthFailure.notConfigured);
    }
    try {
      await _api.postJson(forgotPasswordPath, {'email': email});
    } on ApiException catch (e) {
      if (e.isNetwork) throw const AuthException(AuthFailure.network);
      // The endpoint itself is missing: do NOT claim an email was sent.
      if (_routeMissing(e)) throw const AuthException(AuthFailure.server);
      final s = e.statusCode ?? 0;
      if (s == 429) throw const AuthException(AuthFailure.tooManyRequests);
      if (s >= 500) throw const AuthException(AuthFailure.server);
      // Any other 4xx (e.g. unknown email) is deliberately treated as
      // success so the app never reveals whether an account exists.
    }
  }

  @override
  Future<void> resetPassword({
    required String token,
    required String newPassword,
  }) async {
    await _post(
      resetPasswordPath,
      {'token': token, 'new_password': newPassword},
      (e) {
        if (_routeMissing(e)) return AuthFailure.server;
        if (e.code == 'token_expired' || e.statusCode == 410) {
          return AuthFailure.expiredResetToken;
        }
        if (e.code == 'token_invalid' ||
            e.statusCode == 400 ||
            e.statusCode == 404) {
          return AuthFailure.invalidResetToken;
        }
        if (e.statusCode == 422) return AuthFailure.invalidInput;
        return null;
      },
    );
  }

  /// Validates the saved token with the server on app start.
  /// - 401 (expired / invalid / user deleted): clear it and show Welcome.
  /// - offline or server trouble: keep the session so users aren't signed
  ///   out just because they have no signal.
  @override
  Future<AuthSession?> restoreSession() async {
    final stored = await _storage.read();
    if (stored == null || !_api.isConfigured) return stored;
    try {
      final me = await _api.getJson(mePath, bearerToken: stored.accessToken);
      final id = me['id'];
      if (id is String && id.isNotEmpty) {
        final refreshed = AuthSession(
          accessToken: stored.accessToken,
          refreshToken: stored.refreshToken,
          accountId: id,
        );
        await _storage.save(refreshed);
        return refreshed;
      }
      return stored;
    } on ApiException catch (e) {
      if (e.statusCode == 401) {
        await _storage.clear();
        return null;
      }
      return stored;
    }
  }

  @override
  Future<void> logout() => _storage.clear();

  // ---- helpers ----

  Future<Map<String, dynamic>> _post(
    String path,
    Map<String, dynamic> body,
    AuthFailure? Function(ApiException) mapStatus,
  ) async {
    if (!_api.isConfigured) {
      throw const AuthException(AuthFailure.notConfigured);
    }
    try {
      return await _api.postJson(path, body);
    } on ApiException catch (e) {
      throw AuthException(mapStatus(e) ?? _generic(e));
    }
  }

  AuthFailure _generic(ApiException e) {
    if (e.isNetwork) return AuthFailure.network;
    if ((e.statusCode ?? 0) == 429) return AuthFailure.tooManyRequests;
    if ((e.statusCode ?? 0) >= 500) return AuthFailure.server;
    return AuthFailure.unknown;
  }

  Future<AuthSession> _saveSession(Map<String, dynamic> json) async {
    final access = json['access_token'];
    if (access is! String || access.isEmpty) {
      throw const AuthException(AuthFailure.server);
    }
    final refresh = json['refresh_token'];
    final user = json['user'];
    final accountId = user is Map ? user['id'] : null;
    final session = AuthSession(
      accessToken: access,
      refreshToken: refresh is String ? refresh : null,
      accountId: accountId is String ? accountId : null,
    );
    await _storage.save(session);
    return session;
  }
}

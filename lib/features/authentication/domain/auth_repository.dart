import 'auth_session.dart';

/// Contract between the UI/state layer and any authentication backend.
/// All methods throw [AuthException] on failure.
abstract interface class AuthRepository {
  Future<AuthSession> login({required String email, required String password});

  /// Creates the account and returns a signed-in session.
  Future<AuthSession> register({
    required String fullName,
    required String email,
    required String phone,
    required String password,
  });

  /// Asks the backend to email a reset link. Must complete normally whether
  /// or not the address has an account (no account enumeration).
  Future<void> requestPasswordReset(String email);

  /// Completes a reset using the token from the emailed link.
  /// Throws invalidResetToken / expiredResetToken for bad links.
  Future<void> resetPassword({
    required String token,
    required String newPassword,
  });

  Future<AuthSession?> restoreSession();

  Future<void> logout();
}

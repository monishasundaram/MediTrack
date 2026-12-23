import '../../../core/constants/app_strings.dart';

enum AuthFailure {
  invalidCredentials,
  emailAlreadyRegistered,
  invalidInput,
  invalidResetToken,
  expiredResetToken,
  tooManyRequests,
  network,
  server,
  notConfigured,
  unknown,
}

class AuthException implements Exception {
  const AuthException(this.failure);
  final AuthFailure failure;

  /// User-friendly message safe to show in the UI.
  String get message => switch (failure) {
        AuthFailure.invalidCredentials => AppStrings.errInvalidCredentials,
        AuthFailure.emailAlreadyRegistered => AppStrings.errEmailTaken,
        AuthFailure.invalidInput => AppStrings.errInvalidInput,
        AuthFailure.invalidResetToken => AppStrings.errInvalidToken,
        AuthFailure.expiredResetToken => AppStrings.errExpiredToken,
        AuthFailure.tooManyRequests => AppStrings.errTooManyRequests,
        AuthFailure.network => AppStrings.errNetwork,
        AuthFailure.server => AppStrings.errServer,
        AuthFailure.notConfigured => AppStrings.errNotConfigured,
        AuthFailure.unknown => AppStrings.errUnknown,
      };

  @override
  String toString() => 'AuthException($failure)';
}

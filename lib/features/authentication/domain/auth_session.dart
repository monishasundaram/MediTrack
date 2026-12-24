class AuthSession {
  const AuthSession({
    required this.accessToken,
    this.refreshToken,
    this.accountId,
  });
  final String accessToken;
  final String? refreshToken;

  /// Stable server user ID; safe to use as a local database partition key.
  final String? accountId;
}

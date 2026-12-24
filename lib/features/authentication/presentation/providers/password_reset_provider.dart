import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/auth_exception.dart';
import 'auth_provider.dart';

class PasswordResetState {
  const PasswordResetState({
    this.isLoading = false,
    this.errorMessage,
    this.emailSent = false,
    this.submittedEmail = '',
    this.passwordChanged = false,
    this.linkFailure,
  });

  final bool isLoading;
  final String? errorMessage;
  final bool emailSent;
  final String submittedEmail;
  final bool passwordChanged;

  /// Set to invalidResetToken / expiredResetToken for bad reset links.
  final AuthFailure? linkFailure;
}

final passwordResetControllerProvider =
    NotifierProvider<PasswordResetController, PasswordResetState>(
      PasswordResetController.new,
    );

class PasswordResetController extends Notifier<PasswordResetState> {
  @override
  PasswordResetState build() => const PasswordResetState();

  void reset() => state = const PasswordResetState();

  void clearError() {
    if (state.errorMessage != null) state = const PasswordResetState();
  }

  Future<void> requestReset(String email) async {
    if (state.isLoading) return;
    state = const PasswordResetState(isLoading: true);
    try {
      await ref.read(authRepositoryProvider).requestPasswordReset(email);
      state = PasswordResetState(emailSent: true, submittedEmail: email);
    } on AuthException catch (e) {
      state = PasswordResetState(errorMessage: e.message);
    } catch (_) {
      state = PasswordResetState(
        errorMessage: const AuthException(AuthFailure.unknown).message,
      );
    }
  }

  Future<void> resetPassword({
    required String token,
    required String newPassword,
  }) async {
    if (state.isLoading) return;
    state = const PasswordResetState(isLoading: true);
    try {
      await ref
          .read(authRepositoryProvider)
          .resetPassword(token: token, newPassword: newPassword);
      state = const PasswordResetState(passwordChanged: true);
    } on AuthException catch (e) {
      final linkProblem =
          e.failure == AuthFailure.invalidResetToken ||
          e.failure == AuthFailure.expiredResetToken;
      state = linkProblem
          ? PasswordResetState(linkFailure: e.failure)
          : PasswordResetState(errorMessage: e.message);
    } catch (_) {
      state = PasswordResetState(
        errorMessage: const AuthException(AuthFailure.unknown).message,
      );
    }
  }
}

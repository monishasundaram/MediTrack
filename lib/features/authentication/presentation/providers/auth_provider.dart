import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/api_client.dart';
import '../../../emergency/presentation/providers/emergency_providers.dart';
import '../../data/remote_auth_repository.dart';
import '../../data/session_storage.dart';
import '../../domain/auth_exception.dart';
import '../../domain/auth_repository.dart';

enum AuthStatus { unknown, authenticated, unauthenticated }

class AuthState {
  const AuthState({
    this.status = AuthStatus.unknown,
    this.isLoading = false,
    this.errorMessage,
    this.profileSetupPending = false,
    this.sessionExpired = false,
  });

  final AuthStatus status;
  final bool isLoading;
  final String? errorMessage;

  /// True right after registration until Profile Setup is finished.
  final bool profileSetupPending;

  /// True when the server rejected the saved token (expired / invalid).
  final bool sessionExpired;

  AuthState copyWith({
    AuthStatus? status,
    bool? isLoading,
    String? errorMessage,
    bool clearError = false,
    bool? profileSetupPending,
    bool? sessionExpired,
  }) => AuthState(
    status: status ?? this.status,
    isLoading: isLoading ?? this.isLoading,
    errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    profileSetupPending: profileSetupPending ?? this.profileSetupPending,
    sessionExpired: sessionExpired ?? this.sessionExpired,
  );
}

final sessionStorageProvider = Provider<SessionStorage>(
  (_) => SessionStorage(),
);

/// Swap this implementation (or override it in tests) to change backend.
final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => RemoteAuthRepository(
    ref.watch(apiClientProvider),
    ref.watch(sessionStorageProvider),
  ),
);

final authControllerProvider = NotifierProvider<AuthController, AuthState>(
  AuthController.new,
);

class AuthController extends Notifier<AuthState> {
  AuthRepository get _repo => ref.read(authRepositoryProvider);

  @override
  AuthState build() {
    Future.microtask(_restore);
    return const AuthState();
  }

  Future<void> _restore() async {
    try {
      final session = await _repo.restoreSession();
      state = state.copyWith(
        status: session != null
            ? AuthStatus.authenticated
            : AuthStatus.unauthenticated,
      );
    } catch (_) {
      state = state.copyWith(status: AuthStatus.unauthenticated);
    }
  }

  Future<void> login({required String email, required String password}) async {
    if (state.isLoading) return; // block repeated submissions
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      await _repo.login(email: email, password: password);
      state = state.copyWith(
        isLoading: false,
        status: AuthStatus.authenticated,
        sessionExpired: false,
      );
    } on AuthException catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: e.message);
    } catch (_) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: const AuthException(AuthFailure.unknown).message,
      );
    }
  }

  Future<void> register({
    required String fullName,
    required String email,
    required String phone,
    required String password,
  }) async {
    if (state.isLoading) return;
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      await _repo.register(
        fullName: fullName,
        email: email,
        phone: phone,
        password: password,
      );
      state = state.copyWith(
        isLoading: false,
        status: AuthStatus.authenticated,
        profileSetupPending: true,
      );
    } on AuthException catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: e.message);
    } catch (_) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: const AuthException(AuthFailure.unknown).message,
      );
    }
  }

  /// Call when the Profile Setup screen is finished (or skipped).
  void completeProfileSetup() =>
      state = state.copyWith(profileSetupPending: false);

  void clearError() {
    if (state.errorMessage != null) state = state.copyWith(clearError: true);
  }

  /// Called when the backend answers 401 to a protected request.
  /// Clears the stored token and returns the user to Login.
  Future<void> expireSession() async {
    if (state.status != AuthStatus.authenticated) return;
    await _repo.logout();
    state = const AuthState(
      status: AuthStatus.unauthenticated,
      sessionExpired: true,
    );
  }

  Future<void> logout() async {
    final emergencyData = ref.read(emergencyStoreProvider);
    await _repo.logout();
    state = const AuthState(status: AuthStatus.unauthenticated);
    // Cached emergency contacts must not outlive an explicit sign-out.
    try {
      await emergencyData.clearAll();
    } catch (_) {}
  }
}

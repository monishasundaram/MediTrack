import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meditrack/core/constants/app_strings.dart';
import 'package:meditrack/core/router/app_router.dart';
import 'package:meditrack/core/widgets/app_button.dart';
import 'package:meditrack/features/authentication/domain/auth_exception.dart';
import 'package:meditrack/features/authentication/domain/auth_repository.dart';
import 'package:meditrack/features/authentication/domain/auth_session.dart';
import 'package:meditrack/features/authentication/presentation/providers/auth_provider.dart';
import 'package:meditrack/features/authentication/presentation/screens/forgot_password_screen.dart';
import 'package:meditrack/features/authentication/presentation/screens/login_screen.dart';
import 'package:meditrack/features/authentication/presentation/screens/register_screen.dart';
import 'package:meditrack/features/authentication/presentation/screens/reset_password_screen.dart';

class FakeAuthRepository implements AuthRepository {
  int registerCalls = 0;
  int resetRequests = 0;
  String? lastResetEmail;
  AuthException? resetPasswordError;

  @override
  Future<AuthSession> login(
          {required String email, required String password}) async =>
      throw const AuthException(AuthFailure.unknown);

  @override
  Future<AuthSession> register({
    required String fullName,
    required String email,
    required String phone,
    required String password,
  }) async {
    registerCalls++;
    return const AuthSession(accessToken: 'test');
  }

  @override
  Future<void> requestPasswordReset(String email) async {
    resetRequests++;
    lastResetEmail = email;
  }

  @override
  Future<void> resetPassword(
      {required String token, required String newPassword}) async {
    if (resetPasswordError != null) throw resetPasswordError!;
  }

  @override
  Future<AuthSession?> restoreSession() async => null;

  @override
  Future<void> logout() async {}
}

Widget harness(
  FakeAuthRepository repo, {
  String initial = AppRoutes.register,
  String? resetToken,
}) {
  final router = GoRouter(initialLocation: initial, routes: [
    GoRoute(path: AppRoutes.login, builder: (_, _) => const LoginScreen()),
    GoRoute(
        path: AppRoutes.register, builder: (_, _) => const RegisterScreen()),
    GoRoute(
        path: AppRoutes.forgotPassword,
        builder: (_, _) => const ForgotPasswordScreen()),
    GoRoute(
        path: AppRoutes.resetPassword,
        builder: (_, _) => ResetPasswordScreen(token: resetToken)),
    GoRoute(
        path: AppRoutes.profileSetup,
        builder: (_, _) => const Scaffold(body: Text('profile setup page'))),
  ]);
  return ProviderScope(
    overrides: [authRepositoryProvider.overrideWithValue(repo)],
    child: MaterialApp.router(routerConfig: router),
  );
}

void useSmallPhone(WidgetTester tester) {
  tester.view.devicePixelRatio = 2.0;
  tester.view.physicalSize = const Size(320 * 2, 568 * 2); // 320x568 dp
  addTearDown(tester.view.reset);
}

Future<void> tapVisible(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Future<void> fillRegister(
  WidgetTester tester, {
  String confirm = 'GoodPass123',
}) async {
  final fields = find.byType(TextFormField);
  await tester.enterText(fields.at(0), 'Monish Kumar');
  await tester.enterText(fields.at(1), 'monish@example.com');
  await tester.enterText(fields.at(2), '9876543210');
  await tester.enterText(fields.at(3), 'GoodPass123');
  await tester.enterText(fields.at(4), confirm);
}

final createButton = find.widgetWithText(AppButton, AppStrings.createAccount);

void main() {
  group('Create Account', () {
    testWidgets('renders on a small phone without overflow', (tester) async {
      useSmallPhone(tester);
      await tester.pumpWidget(harness(FakeAuthRepository()));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.registerHeading), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('empty submit shows field-specific errors', (tester) async {
      final repo = FakeAuthRepository();
      await tester.pumpWidget(harness(repo));
      await tapVisible(tester, createButton);
      expect(find.text(AppStrings.nameRequired), findsOneWidget);
      expect(find.text(AppStrings.emailRequired), findsOneWidget);
      expect(find.text(AppStrings.phoneRequired), findsOneWidget);
      expect(find.text(AppStrings.passwordRequired), findsOneWidget);
      expect(find.text(AppStrings.confirmRequired), findsOneWidget);
      expect(find.text(AppStrings.termsRequired), findsOneWidget);
      expect(repo.registerCalls, 0);
    });

    testWidgets('mismatched passwords block submission', (tester) async {
      final repo = FakeAuthRepository();
      await tester.pumpWidget(harness(repo));
      await fillRegister(tester, confirm: 'Different123');
      await tapVisible(tester, find.byType(Checkbox));
      await tapVisible(tester, createButton);
      expect(find.text(AppStrings.passwordsMismatch), findsOneWidget);
      expect(repo.registerCalls, 0);
    });

    testWidgets('terms must be accepted', (tester) async {
      final repo = FakeAuthRepository();
      await tester.pumpWidget(harness(repo));
      await fillRegister(tester);
      await tapVisible(tester, createButton);
      expect(find.text(AppStrings.termsRequired), findsOneWidget);
      expect(repo.registerCalls, 0);
    });

    testWidgets('valid form registers and opens Profile Setup',
        (tester) async {
      final repo = FakeAuthRepository();
      await tester.pumpWidget(harness(repo));
      await fillRegister(tester);
      await tapVisible(tester, find.byType(Checkbox));
      await tapVisible(tester, createButton);
      expect(repo.registerCalls, 1);
      expect(find.text('profile setup page'), findsOneWidget);
    });

    testWidgets('"Login" link goes to the login screen', (tester) async {
      await tester.pumpWidget(harness(FakeAuthRepository()));
      await tapVisible(
          tester, find.widgetWithText(TextButton, AppStrings.loginLink));
      expect(find.byType(LoginScreen), findsOneWidget);
    });
  });

  group('Login navigation', () {
    testWidgets('Register here opens Create Account', (tester) async {
      await tester.pumpWidget(
          harness(FakeAuthRepository(), initial: AppRoutes.login));
      await tapVisible(
          tester, find.widgetWithText(TextButton, AppStrings.registerHere));
      expect(find.byType(RegisterScreen), findsOneWidget);
    });

    testWidgets('Forgot Password? opens the recovery screen', (tester) async {
      await tester.pumpWidget(
          harness(FakeAuthRepository(), initial: AppRoutes.login));
      await tapVisible(
          tester, find.widgetWithText(TextButton, AppStrings.forgotPassword));
      expect(find.byType(ForgotPasswordScreen), findsOneWidget);
    });
  });

  group('Forgot Password', () {
    final sendButton =
        find.widgetWithText(AppButton, AppStrings.sendResetLink);

    testWidgets('invalid email is rejected', (tester) async {
      final repo = FakeAuthRepository();
      await tester.pumpWidget(
          harness(repo, initial: AppRoutes.forgotPassword));
      await tester.enterText(find.byType(TextFormField), 'not-an-email');
      await tapVisible(tester, sendButton);
      expect(find.text(AppStrings.emailInvalid), findsOneWidget);
      expect(repo.resetRequests, 0);
    });

    testWidgets('valid email shows a neutral confirmation', (tester) async {
      final repo = FakeAuthRepository();
      await tester.pumpWidget(
          harness(repo, initial: AppRoutes.forgotPassword));
      await tester.enterText(find.byType(TextFormField), 'a@b.com');
      await tapVisible(tester, sendButton);
      expect(repo.resetRequests, 1);
      expect(find.text(AppStrings.emailSentHeading), findsOneWidget);
      expect(find.textContaining('If an account exists'), findsOneWidget);
    });

    testWidgets('Back to Login returns to login', (tester) async {
      await tester.pumpWidget(harness(FakeAuthRepository(),
          initial: AppRoutes.forgotPassword));
      await tapVisible(
          tester, find.widgetWithText(TextButton, AppStrings.backToLogin));
      expect(find.byType(LoginScreen), findsOneWidget);
    });
  });

  group('Reset Password links', () {
    testWidgets('missing token shows invalid-link state', (tester) async {
      await tester.pumpWidget(harness(FakeAuthRepository(),
          initial: AppRoutes.resetPassword));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.linkInvalidHeading), findsOneWidget);
    });

    testWidgets('expired token from the server shows expired state',
        (tester) async {
      final repo = FakeAuthRepository()
        ..resetPasswordError =
            const AuthException(AuthFailure.expiredResetToken);
      await tester.pumpWidget(harness(repo,
          initial: AppRoutes.resetPassword, resetToken: 'abc'));
      await tester.pumpAndSettle();
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'GoodPass123');
      await tester.enterText(fields.at(1), 'GoodPass123');
      await tapVisible(tester,
          find.widgetWithText(AppButton, AppStrings.resetPasswordButton));
      expect(find.text(AppStrings.linkExpiredHeading), findsOneWidget);
    });
  });
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meditrack/core/constants/health_strings.dart';
import 'package:meditrack/core/router/app_router.dart';
import 'package:meditrack/features/appointments/presentation/providers/appointment_provider.dart';
import 'package:meditrack/features/authentication/domain/auth_session.dart';
import 'package:meditrack/features/authentication/presentation/providers/auth_provider.dart';
import 'package:meditrack/features/authentication/presentation/screens/login_screen.dart';
import 'package:meditrack/features/dashboard/presentation/providers/dashboard_provider.dart';
import 'package:meditrack/features/dashboard/presentation/screens/dashboard_screen.dart';
import 'package:meditrack/features/medications/presentation/providers/medication_provider.dart';
import 'package:meditrack/features/notifications/presentation/providers/notification_provider.dart';
import 'package:meditrack/features/profile/presentation/providers/profile_provider.dart';
import 'package:meditrack/features/welcome/presentation/screens/welcome_screen.dart';

import 'fakes.dart';

class _App extends ConsumerWidget {
  const _App();
  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      MaterialApp.router(routerConfig: ref.watch(routerProvider));
}

Future<ProviderContainer> pumpApp(
  WidgetTester tester, {
  AuthSession? savedSession,
  FakeAuthRepository? auth,
}) async {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = const Size(400, 2600);
  addTearDown(tester.view.reset);

  final repo = auth ?? FakeAuthRepository(restored: savedSession);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      authRepositoryProvider.overrideWithValue(repo),
      dashboardRepositoryProvider
          .overrideWithValue(FakeDashboardRepository((_) async => sampleSummary())),
      medicationRepositoryProvider.overrideWithValue(FakeMedicationRepository()),
      appointmentRepositoryProvider.overrideWithValue(FakeAppointmentRepository()),
      notificationRepositoryProvider.overrideWithValue(FakeNotificationRepository()),
      profileRepositoryProvider.overrideWithValue(FakeProfileRepository()),
    ],
    child: const _App(),
  ));
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(tester.element(find.byType(_App)));
}

Future<void> closeApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox()); // dispose timers
}

void main() {
  testWidgets('saved session goes straight to the Dashboard', (tester) async {
    await pumpApp(tester, savedSession: const AuthSession(accessToken: 't'));
    expect(find.byType(DashboardScreen), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(WelcomeScreen), findsNothing);
    await closeApp(tester);
  });

  testWidgets('no session shows Welcome', (tester) async {
    await pumpApp(tester);
    expect(find.byType(WelcomeScreen), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('signed-out users cannot open protected screens', (tester) async {
    final c = await pumpApp(tester);
    final router = c.read(routerProvider);
    for (final path in [
      AppRoutes.dashboard,
      AppRoutes.medicines,
      AppRoutes.appointments,
      AppRoutes.profile,
      AppRoutes.addMedicine,
      AppRoutes.notifications,
      AppRoutes.medicineDetailsPath('abc'),
    ]) {
      router.go(path);
      await tester.pumpAndSettle();
      expect(find.byType(WelcomeScreen), findsOneWidget, reason: path);
      expect(find.byType(DashboardScreen), findsNothing, reason: path);
    }
    await closeApp(tester);
  });

  testWidgets('an expired token returns the user to Login with a notice',
      (tester) async {
    final c = await pumpApp(tester, savedSession: const AuthSession(accessToken: 't'));
    expect(find.byType(DashboardScreen), findsOneWidget);

    await c.read(authControllerProvider.notifier).expireSession();
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.text(HealthStrings.sessionExpired), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('logout leaves the signed-in area', (tester) async {
    final c = await pumpApp(tester, savedSession: const AuthSession(accessToken: 't'));
    await c.read(authControllerProvider.notifier).logout();
    await tester.pumpAndSettle();
    expect(find.byType(WelcomeScreen), findsOneWidget);
    expect(find.byType(DashboardScreen), findsNothing);
    await closeApp(tester);
  });

  testWidgets('bottom navigation opens each module without duplicates',
      (tester) async {
    await pumpApp(tester, savedSession: const AuthSession(accessToken: 't'));
    Finder nav(String label) => find.descendant(
        of: find.byType(NavigationBar), matching: find.text(label));

    await tester.tap(nav(HealthStrings.navMedicines));
    await tester.pumpAndSettle();
    expect(find.text(HealthStrings.noMedicines), findsOneWidget);

    await tester.tap(nav(HealthStrings.navAppointments));
    await tester.pumpAndSettle();
    expect(find.text(HealthStrings.noAppointments), findsOneWidget);

    await tester.tap(nav(HealthStrings.navProfile));
    await tester.pumpAndSettle();
    expect(find.text('asha@example.com'), findsOneWidget);

    await tester.tap(nav(HealthStrings.navHome));
    await tester.pumpAndSettle();
    expect(find.byType(DashboardScreen), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
    await closeApp(tester);
  });
}

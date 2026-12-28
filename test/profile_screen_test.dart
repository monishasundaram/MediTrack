import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meditrack/core/constants/health_strings.dart';
import 'package:meditrack/core/router/app_router.dart';
import 'package:meditrack/features/authentication/domain/auth_session.dart';
import 'package:meditrack/features/authentication/presentation/providers/auth_provider.dart';
import 'package:meditrack/features/notifications/presentation/screens/notifications_screen.dart';
import 'package:meditrack/features/profile/presentation/providers/profile_provider.dart';
import 'package:meditrack/features/profile/presentation/screens/profile_screen.dart';
import 'package:meditrack/features/settings/presentation/screens/settings_screen.dart';

import 'app_routing_test.dart' show closeApp, pumpApp;
import 'fakes.dart';

void _tallView(WidgetTester tester) {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = const Size(400, 2600);
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('every shortcut opens its route', (tester) async {
    _tallView(tester);
    final shortcuts = {
      'Health Records': AppRoutes.healthRecords,
      'Medicine intelligence': AppRoutes.medicineSearch,
      'Family & Caregivers': AppRoutes.family,
      'Notifications': AppRoutes.notifications,
      'Offline sync': '/offline-sync',
      'Settings': AppRoutes.settings,
    };
    final router = GoRouter(
      initialLocation: AppRoutes.profile,
      routes: [
        GoRoute(
          path: AppRoutes.profile,
          builder: (_, _) => const ProfileScreen(),
        ),
        for (final path in shortcuts.values)
          GoRoute(
            path: path,
            builder: (_, _) => Scaffold(body: Text('page $path')),
          ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          profileRepositoryProvider.overrideWithValue(FakeProfileRepository()),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    for (final entry in shortcuts.entries) {
      await tester.tap(find.text(entry.key));
      await tester.pumpAndSettle();
      expect(find.text('page ${entry.value}'), findsOneWidget);
      router.go(AppRoutes.profile);
      await tester.pumpAndSettle();
    }
  });

  testWidgets('logout asks first', (tester) async {
    _tallView(tester);
    final auth = FakeAuthRepository(
      restored: const AuthSession(accessToken: 't'),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(auth),
          profileRepositoryProvider.overrideWithValue(FakeProfileRepository()),
        ],
        child: const MaterialApp(home: ProfileScreen()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text(HealthStrings.logout));
    await tester.pumpAndSettle();
    expect(find.text(HealthStrings.logoutConfirm), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, HealthStrings.cancel));
    await tester.pumpAndSettle();
    expect(auth.logoutCalls, 0);

    await tester.tap(find.text(HealthStrings.logout));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, HealthStrings.logout));
    await tester.pumpAndSettle();
    expect(auth.logoutCalls, 1);
  });

  testWidgets('the real router opens Settings and the inbox', (tester) async {
    await pumpApp(tester, savedSession: const AuthSession(accessToken: 't'));
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text(HealthStrings.navProfile),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);
    await tester.tap(find.text('Notification inbox'));
    await tester.pumpAndSettle();
    expect(find.byType(NotificationsScreen), findsOneWidget);
    await closeApp(tester);
  });
}

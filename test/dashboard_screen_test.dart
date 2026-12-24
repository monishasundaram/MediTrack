import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meditrack/core/constants/app_strings.dart';
import 'package:meditrack/core/constants/health_strings.dart';
import 'package:meditrack/core/network/api_client.dart';
import 'package:meditrack/core/router/app_router.dart';
import 'package:meditrack/features/appointments/presentation/widgets/appointment_tile.dart';
import 'package:meditrack/features/dashboard/domain/dashboard_summary.dart';
import 'package:meditrack/features/dashboard/presentation/providers/dashboard_provider.dart';
import 'package:meditrack/features/dashboard/presentation/screens/dashboard_screen.dart';
import 'package:meditrack/features/dashboard/presentation/widgets/today_schedule_section.dart';
import 'package:meditrack/features/medications/domain/medication.dart';
import 'package:meditrack/features/medications/presentation/providers/medication_provider.dart';
import 'package:meditrack/features/medications/presentation/widgets/dose_actions.dart';

import 'fakes.dart';

Widget harness(
  FakeDashboardRepository dashboard, {
  FakeMedicationRepository? meds,
}) {
  Widget marker(String name) => Scaffold(body: Text('page:$name'));
  final router = GoRouter(initialLocation: AppRoutes.dashboard, routes: [
    GoRoute(path: AppRoutes.dashboard, builder: (_, _) => const DashboardScreen()),
    GoRoute(path: AppRoutes.profile, builder: (_, _) => marker('profile')),
    GoRoute(path: AppRoutes.appointments, builder: (_, _) => marker('appointments')),
    GoRoute(path: AppRoutes.notifications, builder: (_, _) => marker('notifications')),
    GoRoute(path: AppRoutes.addMedicine, builder: (_, _) => marker('add-medicine')),
    GoRoute(path: AppRoutes.addAppointment, builder: (_, _) => marker('add-appointment')),
    GoRoute(path: AppRoutes.medicineSearch, builder: (_, _) => marker('search')),
    GoRoute(
        path: AppRoutes.medicineDetails,
        builder: (_, s) => marker('medicine:${s.pathParameters['id']}')),
    GoRoute(
        path: AppRoutes.appointmentDetails,
        builder: (_, s) => marker('appointment:${s.pathParameters['id']}')),
  ]);
  return ProviderScope(
    overrides: [
      dashboardRepositoryProvider.overrideWithValue(dashboard),
      medicationRepositoryProvider.overrideWithValue(meds ?? FakeMedicationRepository()),
    ],
    child: MaterialApp.router(routerConfig: router),
  );
}

void tallPhone(WidgetTester tester) {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = const Size(400, 2600);
  addTearDown(tester.view.reset);
}

void main() {
  group('Dashboard data', () {
    testWidgets('shows the signed-in user\'s data from the API', (tester) async {
      tallPhone(tester);
      final repo = FakeDashboardRepository((_) async => sampleSummary());
      await tester.pumpWidget(harness(repo));
      await tester.pumpAndSettle();

      expect(find.textContaining('Asha'), findsWidgets); // greeting
      expect(find.text('Thursday, 17 December'), findsOneWidget);
      expect(find.text('33%'), findsOneWidget);
      expect(find.text('1 of 3 doses taken'), findsOneWidget);
      // Twice: the adherence stat and the appointment's status badge.
      expect(find.text(HealthStrings.statScheduled), findsNWidgets(2));
      expect(
          find.descendant(
              of: find.byType(AppointmentStatusBadge),
              matching: find.text('Scheduled')),
          findsOneWidget);
      expect(find.text(HealthStrings.statCompleted), findsOneWidget);
      expect(find.text(HealthStrings.statRemaining), findsOneWidget);
      expect(find.text('Aspirin'), findsOneWidget);
      expect(find.text('Metformin'), findsOneWidget); // schedule only
      expect(find.text('Only 3 left'), findsOneWidget);
      expect(find.text('Cardiology check-up'), findsOneWidget);
      expect(find.text('Taken'), findsWidgets);
      expect(find.text('Upcoming'), findsWidgets);
    });

    testWidgets('has no duplicate add buttons or quick-actions block',
        (tester) async {
      tallPhone(tester);
      final repo = FakeDashboardRepository((_) async => sampleSummary());
      await tester.pumpWidget(harness(repo));
      await tester.pumpAndSettle();

      expect(find.text(HealthStrings.quickActions), findsNothing);
      expect(find.text(HealthStrings.addMedicine), findsNothing);
      expect(find.text(HealthStrings.addAppointment), findsNothing);
      expect(find.text(HealthStrings.addFirstMedicine), findsNothing);
      expect(find.text(HealthStrings.scheduleAppointment), findsNothing);
    });

    testWidgets('loads once, not repeatedly', (tester) async {
      tallPhone(tester);
      final repo = FakeDashboardRepository((_) async => sampleSummary());
      await tester.pumpWidget(harness(repo));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 5));
      expect(repo.calls, 1);
    });

    testWidgets('empty dashboard shows one add action per empty section',
        (tester) async {
      tallPhone(tester);
      final repo = FakeDashboardRepository((_) async => emptySummary());
      await tester.pumpWidget(harness(repo));
      await tester.pumpAndSettle();

      expect(find.text(HealthStrings.nothingScheduled), findsOneWidget);
      expect(find.text('%'), findsNothing);
      expect(find.text(HealthStrings.noMedicinesToday), findsOneWidget);
      expect(find.text(HealthStrings.noAppointments), findsOneWidget);
      expect(find.text(HealthStrings.lowStock), findsNothing);
      expect(find.text(HealthStrings.addFirstMedicine), findsOneWidget);
      expect(find.text(HealthStrings.scheduleAppointment), findsOneWidget);
      expect(find.text(HealthStrings.quickActions), findsNothing);
      expect(find.text(HealthStrings.addMedicine), findsNothing);
      expect(find.text(HealthStrings.addAppointment), findsNothing);
    });

    testWidgets('network error shows a message and Try again works',
        (tester) async {
      tallPhone(tester);
      final repo = FakeDashboardRepository((call) async {
        if (call == 1) throw const ApiException(isNetwork: true);
        return sampleSummary();
      });
      await tester.pumpWidget(harness(repo));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.errNetwork), findsOneWidget);

      await tester.tap(find.text(HealthStrings.retry));
      await tester.pumpAndSettle();
      expect(repo.calls, 2);
      expect(find.text('33%'), findsOneWidget);
    });

    testWidgets('server error is understandable and never shows raw details',
        (tester) async {
      tallPhone(tester);
      final repo = FakeDashboardRepository(
          (_) async => throw const ApiException(statusCode: 500));
      await tester.pumpWidget(harness(repo));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.errServer), findsOneWidget);
    });

    testWidgets('marking a dose taken from its menu calls the API and refetches',
        (tester) async {
      tallPhone(tester);
      final meds = FakeMedicationRepository();
      final repo = FakeDashboardRepository((_) async => sampleSummary());
      await tester.pumpWidget(harness(repo, meds: meds));
      await tester.pumpAndSettle();

      final metforminTile = find.widgetWithText(DoseTile, 'Metformin');
      await tester.tap(
          find.descendant(of: metforminTile, matching: find.byType(DoseMenu)));
      await tester.pumpAndSettle();
      await tester.tap(find.text(HealthStrings.doseTaken));
      await tester.pumpAndSettle();
      expect(meds.doseUpdates, [('s2', DoseStatus.taken)]);
      expect(repo.calls, 2);
    });

    testWidgets('provider cache is dropped when nobody listens (account switch)',
        (tester) async {
      final repo = FakeDashboardRepository((_) async => sampleSummary());
      final container = ProviderContainer(
          overrides: [dashboardRepositoryProvider.overrideWithValue(repo)]);
      addTearDown(container.dispose);

      final sub = container.listen(dashboardSummaryProvider, (_, _) {});
      await container.read(dashboardSummaryProvider.future);
      sub.close();
      await tester.pump(const Duration(milliseconds: 10));
      await container.read(dashboardSummaryProvider.future);
      expect(repo.calls, 2); // fresh fetch, not a stale previous-user cache
    });
  });

  group('Health overview', () {
    testWidgets('My medicines and Health records are both tappable',
        (tester) async {
      tallPhone(tester);
      await tester.pumpWidget(
          harness(FakeDashboardRepository((_) async => sampleSummary())));
      await tester.pumpAndSettle();

      expect(find.text(HealthStrings.healthOverview), findsOneWidget);
      expect(find.text(HealthStrings.comingSoon), findsNothing);

      InkWell inkFor(String label) => tester.widget<InkWell>(find
          .ancestor(of: find.text(label), matching: find.byType(InkWell))
          .first);
      expect(inkFor(HealthStrings.myMedicines).onTap, isNotNull);
      expect(inkFor(HealthStrings.healthRecords).onTap, isNotNull);
    });

    testWidgets('View all medicines link is shown only when there are doses',
        (tester) async {
      tallPhone(tester);
      await tester.pumpWidget(
          harness(FakeDashboardRepository((_) async => sampleSummary())));
      await tester.pumpAndSettle();
      expect(find.text(HealthStrings.viewAllMedicines), findsOneWidget);

      await tester.pumpWidget(
          harness(FakeDashboardRepository((_) async => emptySummary())));
      await tester.pumpAndSettle();
      expect(find.text(HealthStrings.viewAllMedicines), findsNothing);
    });
  });

  group('Dashboard navigation', () {
    Future<void> open(
      WidgetTester tester, [
      DashboardSummary Function()? build,
    ]) async {
      tallPhone(tester);
      final make = build ?? sampleSummary;
      await tester.pumpWidget(harness(FakeDashboardRepository((_) async => make())));
      await tester.pumpAndSettle();
    }

    testWidgets('notification icon opens the notification centre', (tester) async {
      await open(tester);
      expect(find.byTooltip('Notifications, 2 unread'), findsOneWidget);
      await tester.tap(find.byTooltip('Notifications, 2 unread'));
      await tester.pumpAndSettle();
      expect(find.text('page:notifications'), findsOneWidget);
    });

    testWidgets('profile avatar opens the profile', (tester) async {
      await open(tester);
      await tester.tap(find.byType(CircleAvatar));
      await tester.pumpAndSettle();
      expect(find.text('page:profile'), findsOneWidget);
    });

    testWidgets('Add your first medicine opens Add Medicine', (tester) async {
      await open(tester, emptySummary);
      await tester.tap(find.text(HealthStrings.addFirstMedicine));
      await tester.pumpAndSettle();
      expect(find.text('page:add-medicine'), findsOneWidget);
    });

    testWidgets('Schedule appointment opens Add Appointment', (tester) async {
      await open(tester, emptySummary);
      await tester.tap(find.text(HealthStrings.scheduleAppointment));
      await tester.pumpAndSettle();
      expect(find.text('page:add-appointment'), findsOneWidget);
    });

    testWidgets('AI search entry opens the medicine search', (tester) async {
      await open(tester);
      await tester.tap(find.text(HealthStrings.searchHint));
      await tester.pumpAndSettle();
      expect(find.text('page:search'), findsOneWidget);
    });

    testWidgets('medication card opens that medicine\'s details', (tester) async {
      await open(tester);
      await tester.tap(find.text('Aspirin'));
      await tester.pumpAndSettle();
      expect(find.text('page:medicine:m-s1'), findsOneWidget);
    });

    testWidgets('low-stock card opens that medicine\'s details', (tester) async {
      await open(tester);
      await tester.tap(find.text('Only 3 left'));
      await tester.pumpAndSettle();
      expect(find.text('page:medicine:m3'), findsOneWidget);
    });

    testWidgets('appointment card opens appointment details', (tester) async {
      await open(tester);
      await tester.tap(find.text('Cardiology check-up'));
      await tester.pumpAndSettle();
      expect(find.text('page:appointment:a1'), findsOneWidget);
    });

    testWidgets('See all opens the appointments tab', (tester) async {
      await open(tester);
      await tester.tap(find.text(HealthStrings.seeAll));
      await tester.pumpAndSettle();
      expect(find.text('page:appointments'), findsOneWidget);
    });
  });
}

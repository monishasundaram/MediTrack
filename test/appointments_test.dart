import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meditrack/core/constants/health_strings.dart';
import 'package:meditrack/core/network/api_client.dart';
import 'package:meditrack/core/network/protected_api.dart';
import 'package:meditrack/core/router/app_router.dart';
import 'package:meditrack/core/widgets/app_button.dart';
import 'package:meditrack/features/appointments/data/remote_appointment_repository.dart';
import 'package:meditrack/features/appointments/domain/appointment.dart';
import 'package:meditrack/features/appointments/presentation/providers/appointment_provider.dart';
import 'package:meditrack/features/appointments/presentation/screens/appointment_browser_screen.dart';
import 'package:meditrack/features/appointments/presentation/screens/appointment_details_screen.dart';
import 'package:meditrack/features/appointments/presentation/screens/appointment_form_screen.dart';
import 'package:meditrack/features/appointments/presentation/screens/appointments_screen.dart';
import 'package:meditrack/features/appointments/presentation/widgets/appointment_tile.dart';
import 'package:meditrack/features/dashboard/presentation/widgets/appointments_section.dart';
import 'package:meditrack/features/doses/presentation/providers/dose_providers.dart';
import 'package:meditrack/features/reminders/reminder_coordinator.dart';
import 'package:meditrack/features/reminders/reminder_plan.dart';
import 'package:meditrack/features/reminders/reminder_scheduler.dart';
import 'package:meditrack/features/stock/presentation/providers/stock_providers.dart';

import 'fakes.dart';
import 'phase3_test.dart' show FakeDoseRepository, FakeScheduler;
import 'stock_fakes.dart';

Appointment visit({
  String id = 'a1',
  DateTime? startsAt,
  AppointmentStatus status = AppointmentStatus.scheduled,
  List<int> reminders = const [1440, 60, 30],
}) =>
    Appointment(
      id: id,
      title: 'Cardiology check-up',
      startsAt: startsAt ?? DateTime(2099, 1, 10, 10, 30),
      doctorName: 'Dr. Mehta',
      location: 'City Hospital',
      speciality: 'Cardiology',
      reason: 'Yearly review',
      type: AppointmentType.specialist,
      status: status,
      reminderMinutes: reminders,
    );

ProviderContainer container(
    FakeAppointmentRepository repo, FakeScheduler scheduler) {
  final c = ProviderContainer(overrides: [
    appointmentRepositoryProvider.overrideWithValue(repo),
    doseRepositoryProvider.overrideWithValue(FakeDoseRepository()),
    stockRepositoryProvider.overrideWithValue(FakeStockRepository()),
    reminderSchedulerProvider.overrideWithValue(scheduler),
  ]);
  addTearDown(c.dispose);
  return c;
}

/// Each screen is pushed on top of a start page, so "save then pop" works.
Future<void> open(WidgetTester tester, FakeAppointmentRepository repo,
    String path) async {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = const Size(400, 2800);
  addTearDown(tester.view.reset);
  final router = GoRouter(initialLocation: '/start', routes: [
    GoRoute(
        path: '/start',
        builder: (_, _) => const Scaffold(body: Text('page:start'))),
    GoRoute(path: '/tab', builder: (_, _) => const AppointmentsScreen()),
    GoRoute(
        path: AppRoutes.allAppointments,
        builder: (_, _) => const AppointmentBrowserScreen()),
    GoRoute(
        path: AppRoutes.appointmentHistory,
        builder: (_, _) => const AppointmentBrowserScreen(history: true)),
    GoRoute(
        path: AppRoutes.addAppointment,
        builder: (_, _) => const AddAppointmentScreen()),
    GoRoute(
        path: AppRoutes.editAppointment,
        builder: (_, s) =>
            EditAppointmentScreen(appointmentId: s.pathParameters['id']!)),
    GoRoute(
        path: AppRoutes.appointmentDetails,
        builder: (_, s) =>
            AppointmentDetailsScreen(appointmentId: s.pathParameters['id']!)),
  ]);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      appointmentRepositoryProvider.overrideWithValue(repo),
      doseRepositoryProvider.overrideWithValue(FakeDoseRepository()),
      stockRepositoryProvider.overrideWithValue(FakeStockRepository()),
      reminderSchedulerProvider.overrideWithValue(FakeScheduler()),
    ],
    child: MaterialApp.router(routerConfig: router),
  ));
  await tester.pumpAndSettle();
  router.push(path);
  await tester.pumpAndSettle();
}

void main() {
  group('data', () {
    test('parses the server response and builds requests', () async {
      final api = FakeApiClient(onSend: (_) => {'items': [], 'total': 0});
      final repo = RemoteAppointmentRepository(ProtectedApi(
        api: api,
        readToken: () async => 'tok',
        onUnauthorized: () async {},
        utcOffsetMinutes: () => 330,
      ));
      await repo.search(
          AppointmentFilter(
              view: AppointmentView.history,
              doctor: 'mehta',
              type: AppointmentType.followUp,
              from: DateTime(2026, 12, 1),
              to: DateTime(2026, 12, 31)),
          offset: 20);
      expect(api.calls.single.path, '/api/appointments/history');
      expect(api.calls.single.query, {
        'utc_offset': 330,
        'type': 'follow_up',
        'doctor': 'mehta',
        'date_from': '2026-12-01',
        'date_to': '2026-12-31',
        'limit': 20,
        'offset': 20,
      });
    });

    test('an unchanged time is left out of an edit', () {
      final data = NewAppointment(
          title: 't', startsAt: DateTime(2026, 1, 1), keepTime: true);
      expect(data.toUpdateJson().containsKey('starts_at'), isFalse);
      expect(data.toUpdateJson()['notes'], isNull);
      expect(data.toJson().containsKey('starts_at'), isTrue);
    });
  });

  group('reminders', () {
    final at = DateTime(2026, 12, 30, 10);

    test('one alarm per chosen offset, with stable ids', () {
      final plan =
          planAppointmentReminders([visit(startsAt: at)], DateTime(2026, 12, 1));
      expect(plan.map((r) => r.at), [
        DateTime(2026, 12, 29, 10),
        DateTime(2026, 12, 30, 9),
        DateTime(2026, 12, 30, 9, 30),
      ]);
      expect(plan.map((r) => r.id).toSet(), hasLength(3));
      expect(plan.first.id, appointmentReminderId('a1', 1440));
      expect(decodeAppointmentPayload(plan.first.payload), 'a1');
      expect(reminderKindOf(plan.first.payload), ReminderKind.appointment);
    });

    test('nothing for past offsets or closed visits', () {
      expect(
          planAppointmentReminders(
              [visit(startsAt: at)], DateTime(2026, 12, 30, 9, 15)),
          hasLength(1));
      for (final status in [
        AppointmentStatus.completed,
        AppointmentStatus.cancelled
      ]) {
        expect(
            planAppointmentReminders(
                [visit(startsAt: at, status: status)], DateTime(2026, 12, 1)),
            isEmpty);
      }
    });

    test('rescheduling replaces alarms; cancelling removes them', () async {
      final repo = FakeAppointmentRepository([visit()]);
      final scheduler = FakeScheduler();
      final coordinator =
          container(repo, scheduler).read(reminderCoordinatorProvider);
      await coordinator.sync();
      expect(scheduler.alarms, hasLength(3));
      repo.items = [visit(startsAt: DateTime(2099, 2, 1), reminders: [60])];
      await coordinator.sync();
      expect(scheduler.alarms.keys, [appointmentReminderId('a1', 60)]);
      await coordinator.cancelAppointment('a1');
      expect(scheduler.alarms, isEmpty);
    });

    test('a failed fetch keeps the alarms already scheduled', () async {
      final repo = FakeAppointmentRepository([visit()]);
      final scheduler = FakeScheduler();
      final coordinator =
          container(repo, scheduler).read(reminderCoordinatorProvider);
      await coordinator.sync();
      repo.readError = const ApiException(isNetwork: true);
      await coordinator.sync();
      expect(scheduler.alarms, hasLength(3));
    });
  });

  group('actions', () {
    test('a double tap submits once', () async {
      final gate = Completer<void>();
      final repo = FakeAppointmentRepository()..writeGate = () => gate.future;
      final c = container(repo, FakeScheduler());
      final actions = c.read(appointmentActionsProvider.notifier);
      final data = NewAppointment(title: 't', startsAt: DateTime(2099));
      final first = actions.create(data);
      expect(await actions.create(data), isFalse);
      gate.complete();
      expect(await first, isTrue);
      expect(repo.created, hasLength(1));
    });
  });

  group('screens', () {
    testWidgets('tab shows the next visit', (tester) async {
      await open(tester, FakeAppointmentRepository([visit()]), '/tab');
      expect(find.text(HealthStrings.nextAppointment), findsOneWidget);
      expect(find.text(HealthStrings.upcomingCount(1)), findsOneWidget);
      expect(find.text('Dr. Mehta · City Hospital'), findsOneWidget);
    });

    testWidgets('list shows rows and searches on the server', (tester) async {
      final repo = FakeAppointmentRepository([visit()]);
      await open(tester, repo, AppRoutes.allAppointments);
      expect(find.byType(AppointmentTile), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'meh');
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(repo.searches.last.$1.doctor, 'meh');
    });

    testWidgets('load more asks for the next page', (tester) async {
      final repo = FakeAppointmentRepository([visit()])..total = 30;
      await open(tester, repo, AppRoutes.allAppointments);
      await tester.tap(find.text(HealthStrings.loadMore));
      await tester.pumpAndSettle();
      expect(repo.searches.last.$2, appointmentPageSize);
    });

    testWidgets('history filters by status', (tester) async {
      final repo = FakeAppointmentRepository();
      await open(tester, repo, AppRoutes.appointmentHistory);
      expect(repo.searches.last.$1.view, AppointmentView.history);
      await tester.tap(find.text('Cancelled'));
      await tester.pumpAndSettle();
      expect(repo.searches.last.$1.status, AppointmentStatus.cancelled);
    });

    testWidgets('an error offers retry', (tester) async {
      final repo = FakeAppointmentRepository([visit()])
        ..readError = const ApiException(isNetwork: true);
      await open(tester, repo, AppRoutes.allAppointments);
      expect(find.text(HealthStrings.retry), findsOneWidget);
      repo.readError = null;
      await tester.tap(find.text(HealthStrings.retry));
      await tester.pumpAndSettle();
      expect(find.byType(AppointmentTile), findsOneWidget);
    });

    testWidgets('the form requires its fields', (tester) async {
      final repo = FakeAppointmentRepository();
      await open(tester, repo, AppRoutes.addAppointment);
      await tester.tap(find.widgetWithText(AppButton, HealthStrings.saveAppointment));
      await tester.pumpAndSettle();
      expect(find.text('This field is required.'), findsNWidgets(5));
      expect(find.text('Please choose a type.'), findsOneWidget);
      expect(find.text('Please choose a date and time.'), findsOneWidget);
      expect(repo.created, isEmpty);
    });

    testWidgets('editing saves the change and keeps the time', (tester) async {
      final repo = FakeAppointmentRepository([visit()]);
      await open(tester, repo, AppRoutes.editAppointmentPath('a1'));
      await tester.enterText(find.byType(TextFormField).at(1), 'Dr. Rao');
      await tester.tap(find.widgetWithText(AppButton, HealthStrings.saveChanges));
      await tester.pumpAndSettle();
      final (id, sent) = repo.updated.single;
      expect(id, 'a1');
      expect(sent.doctorName, 'Dr. Rao');
      expect(sent.keepTime, isTrue);
      expect(find.text('page:start'), findsOneWidget);
    });

    testWidgets('a future visit can be cancelled but not completed',
        (tester) async {
      final repo = FakeAppointmentRepository([visit()]);
      await open(tester, repo, AppRoutes.appointmentDetailsPath('a1'));
      expect(find.text('Yearly review'), findsOneWidget);
      expect(find.text(HealthStrings.markCompleted), findsNothing);
      await tester.tap(find.text(HealthStrings.cancelAppointment));
      await tester.pumpAndSettle();
      expect(repo.statuses, isEmpty); // confirmation first
      await tester.tap(find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text(HealthStrings.cancelAppointment)).last);
      await tester.pumpAndSettle();
      expect(repo.statuses, [('a1', AppointmentStatus.cancelled)]);
    });

    testWidgets('a past visit can be marked completed', (tester) async {
      final repo =
          FakeAppointmentRepository([visit(startsAt: DateTime(2020, 1, 1))]);
      await open(tester, repo, AppRoutes.appointmentDetailsPath('a1'));
      await tester.tap(find.text(HealthStrings.markCompleted));
      await tester.pumpAndSettle();
      expect(repo.statuses, [('a1', AppointmentStatus.completed)]);
    });

    testWidgets('delete asks first', (tester) async {
      final repo = FakeAppointmentRepository([visit()]);
      await open(tester, repo, AppRoutes.appointmentDetailsPath('a1'));
      await tester.tap(find.text(HealthStrings.deleteAppointment));
      await tester.pumpAndSettle();
      expect(repo.deleted, isEmpty);
      await tester.tap(find.text(HealthStrings.delete));
      await tester.pumpAndSettle();
      expect(repo.deleted, ['a1']);
    });

    testWidgets('dashboard section shows the count and hospital', (tester) async {
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(
              body: AppointmentsSection(appointments: [visit()], total: 4))));
      expect(find.text(HealthStrings.upcomingCount(4)), findsOneWidget);
      expect(find.text('Dr. Mehta · City Hospital'), findsOneWidget);
      expect(find.text('Scheduled'), findsOneWidget);
    });
  });
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meditrack/core/constants/app_info.dart';
import 'package:meditrack/features/reminders/reminder_coordinator.dart';
import 'package:meditrack/features/reminders/reminder_plan.dart';
import 'package:meditrack/features/reminders/reminder_scheduler.dart';
import 'package:meditrack/features/settings/presentation/screens/settings_screen.dart';

class _Scheduler implements ReminderScheduler {
  _Scheduler(this.current, {ReminderPermission? afterRequest})
    : afterRequest = afterRequest ?? current;

  ReminderPermission current;
  final ReminderPermission afterRequest;
  int requests = 0;

  @override
  Future<ReminderPermission> permission() async => current;

  @override
  Future<void> requestPermission() async {
    requests++;
    current = afterRequest;
  }

  @override
  Future<void> start(void Function(String?) onTap) async {}

  @override
  Future<void> replaceAll(
    List<Reminder> reminders, {
    Set<ReminderKind> keep = const {},
  }) async {}

  @override
  Future<void> cancel(int id) async {}

  @override
  Future<void> cancelAll() async {}
}

class _Coordinator extends ReminderCoordinator {
  _Coordinator(super.ref);

  @override
  Future<void> sync() async {}
}

Future<void> _pump(WidgetTester tester, _Scheduler scheduler) async {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = const Size(400, 3000);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        reminderSchedulerProvider.overrideWithValue(scheduler),
        reminderCoordinatorProvider.overrideWith(_Coordinator.new),
      ],
      child: const MaterialApp(home: SettingsScreen()),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('every section is shown', (tester) async {
    await _pump(tester, _Scheduler(ReminderPermission.granted));
    for (final title in [
      'Notifications and reminders',
      'Privacy and security',
      'About MediTrack',
      'Help and support',
      'Account',
    ]) {
      expect(find.text(title), findsOneWidget, reason: title);
    }
    expect(find.textContaining('Version $appVersion'), findsOneWidget);
  });

  testWidgets('granted shows both as on, with no button', (tester) async {
    await _pump(tester, _Scheduler(ReminderPermission.granted));
    expect(find.text('Allowed'), findsOneWidget);
    expect(find.text('Enabled'), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing);
  });

  testWidgets('inexact offers exact alarms', (tester) async {
    await _pump(tester, _Scheduler(ReminderPermission.inexact));
    expect(find.text('Not enabled'), findsOneWidget);
    expect(find.text('Allow exact alarms'), findsOneWidget);
  });

  testWidgets('unsupported shows unavailable', (tester) async {
    await _pump(tester, _Scheduler(ReminderPermission.unsupported));
    expect(find.text('Unavailable'), findsNWidgets(2));
  });

  testWidgets('a request that changes nothing explains Android Settings', (
    tester,
  ) async {
    final scheduler = _Scheduler(ReminderPermission.denied);
    await _pump(tester, scheduler);
    await tester.tap(find.text('Allow notifications'));
    await tester.pumpAndSettle();
    expect(scheduler.requests, 1);
    expect(find.text('Notifications are still off'), findsOneWidget);
  });

  testWidgets('a successful request refreshes the status', (tester) async {
    await _pump(
      tester,
      _Scheduler(
        ReminderPermission.denied,
        afterRequest: ReminderPermission.granted,
      ),
    );
    await tester.tap(find.text('Allow notifications'));
    await tester.pumpAndSettle();
    expect(find.text('Notifications are still off'), findsNothing);
    expect(find.text('Allowed'), findsOneWidget);
  });
}

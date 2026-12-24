import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meditrack/core/constants/health_strings.dart';
import 'package:meditrack/features/appointments/presentation/providers/appointment_provider.dart';
import 'package:meditrack/features/doses/domain/adherence_history.dart';
import 'package:meditrack/features/doses/domain/dose_repository.dart';
import 'package:meditrack/features/doses/presentation/providers/dose_providers.dart';
import 'package:meditrack/features/doses/presentation/screens/dose_details_screen.dart';
import 'package:meditrack/features/medications/domain/medication.dart';
import 'package:meditrack/features/medications/presentation/providers/medication_provider.dart';
import 'package:meditrack/features/reminders/reminder_coordinator.dart';
import 'package:meditrack/features/reminders/reminder_plan.dart';
import 'package:meditrack/features/reminders/reminder_scheduler.dart';
import 'package:meditrack/features/stock/presentation/providers/stock_providers.dart';

import 'fakes.dart';
import 'stock_fakes.dart';

DoseItem dose(
  String id,
  DateTime day,
  String time, {
  DoseStatus status = DoseStatus.pending,
  DateTime? snoozedUntil,
}) =>
    DoseItem(
      scheduleId: id,
      medicationId: 'm1',
      medicationName: 'Metformin',
      dosage: '500 mg',
      form: MedicationForm.tablet,
      time: time,
      status: status,
      scheduledDate: day,
      snoozedUntil: snoozedUntil,
    );

class FakeScheduler implements ReminderScheduler {
  final alarms = <int, Reminder>{};
  final log = <String>[];

  @override
  Future<void> start(void Function(String?) onTap) async {}

  @override
  Future<void> replaceAll(List<Reminder> reminders,
      {Set<ReminderKind> keep = const {}}) async {
    log.add('replace');
    final stale = staleReminderIds(
        [for (final e in alarms.entries) (e.key, e.value.payload)],
        {for (final r in reminders) r.id},
        keep);
    stale.forEach(alarms.remove);
    alarms.addEntries(reminders.map((r) => MapEntry(r.id, r)));
  }

  @override
  Future<void> cancel(int id) async => alarms.remove(id);

  @override
  Future<void> cancelAll() async {
    log.add('cancelAll');
    alarms.clear();
  }

  @override
  Future<ReminderPermission> permission() async => ReminderPermission.granted;

  @override
  Future<void> requestPermission() async {}
}

class FakeDoseRepository implements DoseRepository {
  List<DoseItem> pending = [];
  List<DoseItem> past = [];
  Object? error;

  @override
  Future<List<DoseItem>> today() async => pending;

  @override
  Future<List<DoseItem>> upcoming({required int hours}) async {
    if (error != null) throw error!;
    return pending;
  }

  @override
  Future<List<DoseItem>> history(
          {required DateTime start, required DateTime end}) async =>
      past;

  @override
  Future<AdherenceHistory> adherence({required int days}) =>
      throw UnimplementedError();

  @override
  Future<void> snooze(String scheduleId, int minutes) async {}

  @override
  Future<List<Medication>> pausedMedicines() async => [];

  @override
  Future<void> setActive(String medicationId, bool active) async {}
}

void main() {
  final now = DateTime(2026, 12, 22, 9);
  final today = DateTime(2026, 12, 22);
  final tomorrow = DateTime(2026, 12, 23);

  group('reminder planning', () {
    test('one alarm per pending dose, at the saved times', () {
      final plan = planReminders(
          [dose('a', today, '13:00'), dose('a', tomorrow, '13:00'), dose('b', today, '20:00')],
          now);
      expect(plan.map((r) => r.at), [
        DateTime(2026, 12, 22, 13),
        DateTime(2026, 12, 22, 20),
        DateTime(2026, 12, 23, 13),
      ]);
      expect(plan.first.body, '500 mg · scheduled for 1:00 PM');
    });

    test('past, taken and skipped doses get no alarm', () {
      final plan = planReminders([
        dose('a', today, '08:00'),
        dose('b', today, '13:00', status: DoseStatus.taken),
        dose('c', today, '14:00', status: DoseStatus.skipped),
      ], now);
      expect(plan, isEmpty);
    });

    test('snooze moves the same alarm instead of adding one', () {
      final before = planReminders([dose('a', today, '09:30')], now).single;
      final until = DateTime(2026, 12, 22, 9, 45);
      final after = planReminders(
          [dose('a', today, '09:30', snoozedUntil: until.toUtc())], now).single;
      expect(after.id, before.id);
      expect(after.at, until);
      expect(after.body, contains('9:30 AM'));
    });

    test('duplicates collapse, and the payload round-trips', () {
      final plan = planReminders(
          [dose('a', today, '13:00'), dose('a', today, '13:00')], now);
      expect(plan, hasLength(1));
      expect(decodePayload(plan.single.payload),
          (scheduleId: 'a', date: '2026-12-22'));
      expect(decodePayload('not json'), isNull);
    });
  });

  group('reminder coordinator', () {
    late FakeDoseRepository repo;
    late FakeScheduler scheduler;
    late ReminderCoordinator coordinator;

    setUp(() {
      repo = FakeDoseRepository()
        ..pending = [dose('a', DateTime(2099), '08:00')];
      scheduler = FakeScheduler();
      final container = ProviderContainer(overrides: [
        doseRepositoryProvider.overrideWithValue(repo),
        reminderSchedulerProvider.overrideWithValue(scheduler),
        stockRepositoryProvider.overrideWithValue(FakeStockRepository()),
        appointmentRepositoryProvider
            .overrideWithValue(FakeAppointmentRepository()),
      ]);
      addTearDown(container.dispose);
      coordinator = container.read(reminderCoordinatorProvider);
    });

    test('syncing twice does not duplicate; removed medicines are cancelled',
        () async {
      await coordinator.sync();
      await coordinator.sync();
      expect(scheduler.alarms, hasLength(1));

      repo.pending = []; // deleted or paused
      await coordinator.sync();
      expect(scheduler.alarms, isEmpty);
    });

    test('being offline keeps the existing alarms', () async {
      await coordinator.sync();
      repo.error = Exception('offline');
      await coordinator.sync();
      expect(scheduler.alarms, hasLength(1));
    });

    test('logout runs after a sync that started earlier', () async {
      coordinator.sync();
      await coordinator.cancelAll();
      expect(scheduler.log, ['replace', 'cancelAll']);
      expect(scheduler.alarms, isEmpty);
    });
  });

  testWidgets('a past dose cannot be marked from its details', (tester) async {
    final repo = FakeDoseRepository()
      ..past = [dose('a', DateTime(2020, 1, 1), '08:00', status: DoseStatus.missed)];
    await tester.pumpWidget(ProviderScope(
      overrides: [
        doseRepositoryProvider.overrideWithValue(repo),
        medicationRepositoryProvider.overrideWithValue(FakeMedicationRepository()),
      ],
      child: const MaterialApp(
          home: DoseDetailsScreen(scheduleId: 'a', date: '2020-01-01')),
    ));
    await tester.pumpAndSettle();
    expect(find.text(HealthStrings.onlyTodayActions), findsOneWidget);
    expect(find.text(HealthStrings.doseTaken), findsNothing);
    expect(find.text(HealthStrings.doseSkip), findsNothing);
  });
}

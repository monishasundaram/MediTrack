import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/no_retry.dart';
import '../../core/utils/date_format.dart';
import '../doses/presentation/providers/dose_providers.dart';
import '../stock/presentation/providers/stock_providers.dart';
import 'reminder_plan.dart';
import 'reminder_scheduler.dart';

/// Keeps the phone's alarms equal to the server's pending doses (next 14 days)
/// and pending refill alerts.
/// Every operation runs one after another, so a logout can never be overtaken
/// by a sync that started earlier.
class ReminderCoordinator {
  ReminderCoordinator(this._ref);
  final Ref _ref;
  Future<void> _tail = Future<void>.value();

  Future<void> _queue(Future<void> Function() job) =>
      _tail = _tail.then((_) async {
        try {
          await job();
        } catch (e) {
          // Offline or signed out: keep the alarms already on the phone.
          debugPrint('Reminder update skipped: ${e.runtimeType}');
        }
      });

  Future<void> sync() => _queue(() async {
        final doses =
            await _ref.read(doseRepositoryProvider).upcoming(hours: 336);
        final refills = await _refillReminders();
        await _ref
            .read(reminderSchedulerProvider)
            .replaceAll([...planReminders(doses, DateTime.now()), ...refills]);
      });

  /// A failure here must not stop the dose reminders; the next sync restores
  /// any refill alert. Without notification permission nothing is requested,
  /// so the once-per-episode alert is not used up.
  Future<List<Reminder>> _refillReminders() async {
    try {
      final permission =
          await _ref.read(reminderSchedulerProvider).permission();
      if (permission == ReminderPermission.denied ||
          permission == ReminderPermission.unsupported) {
        return const [];
      }
      final alerts = await _ref.read(stockRepositoryProvider).syncAlerts();
      return planRefillReminders(alerts, DateTime.now());
    } catch (e) {
      debugPrint('Refill reminders skipped: ${e.runtimeType}');
      return const [];
    }
  }

  /// Removes the alarm (and any shown notification) of one dose.
  Future<void> cancelDose(String scheduleId, DateTime day) => _queue(() => _ref
      .read(reminderSchedulerProvider)
      .cancel(reminderId(scheduleId, isoDate(day))));

  Future<void> cancelAll() =>
      _queue(() => _ref.read(reminderSchedulerProvider).cancelAll());
}

final reminderCoordinatorProvider =
    Provider<ReminderCoordinator>(ReminderCoordinator.new);

final reminderPermissionProvider =
    FutureProvider.autoDispose<ReminderPermission>(
  (ref) async {
    try {
      return await ref.watch(reminderSchedulerProvider).permission();
    } catch (_) {
      return ReminderPermission.unsupported;
    }
  },
  retry: noRetry,
);

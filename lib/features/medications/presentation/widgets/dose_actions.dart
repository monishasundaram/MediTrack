import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/health_strings.dart';
import '../../../../core/network/api_error_message.dart';
import '../../../../core/utils/date_format.dart';
import '../../../dashboard/presentation/providers/dashboard_provider.dart';
import '../../../doses/presentation/providers/dose_providers.dart';
import '../../../doses/presentation/widgets/dose_widgets.dart';
import '../../../reminders/reminder_coordinator.dart';
import '../../domain/medication.dart';
import '../../../sync/presentation/offline_sync_providers.dart';
import '../providers/medication_provider.dart';

/// Records a dose outcome, then refreshes every screen that shows it.
Future<void> updateDoseStatus(
  BuildContext context,
  WidgetRef ref,
  DoseItem dose,
  DoseStatus status,
) async {
  final messenger = ScaffoldMessenger.of(context);
  if (_isStale(ref, messenger, dose)) return;
  final coordinator = ref.read(reminderCoordinatorProvider);
  final refresh = ref.read(healthDataRefresherProvider);
  try {
    await ref
        .read(medicationRepositoryProvider)
        .setDoseStatus(dose.scheduleId, status);
    if (status != DoseStatus.pending) {
      coordinator.cancelDose(
        dose.scheduleId,
        dose.scheduledDate ?? DateTime.now(),
      );
    }
    refresh();
  } on OfflineDoseQueuedException {
    refresh();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text(
            'Dose action saved on this device. Sync it when you are online.',
          ),
        ),
      );
  } catch (e) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(describeApiError(e))));
  }
}

/// The server records against the current day, so a list loaded yesterday must
/// not be allowed to mark today's dose.
bool _isStale(WidgetRef ref, ScaffoldMessengerState messenger, DoseItem dose) {
  final day = dose.scheduledDate;
  if (day == null || isoDate(day) == isoDate(DateTime.now())) return false;
  refreshHealthData(ref);
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(const SnackBar(content: Text(HealthStrings.listOutOfDate)));
  return true;
}

/// True once the scheduled time has arrived (snoozing earlier would do nothing).
bool isDue(DoseItem dose, DateTime now) {
  final parts = dose.time.split(':');
  final day = dose.scheduledDate ?? now;
  final due = DateTime(
    day.year,
    day.month,
    day.day,
    int.parse(parts[0]),
    int.parse(parts[1]),
  );
  return !now.isBefore(due);
}

Future<void> snoozeDose(
  BuildContext context,
  WidgetRef ref,
  DoseItem dose,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final repo = ref.read(doseRepositoryProvider);
  final coordinator = ref.read(reminderCoordinatorProvider);
  final refresh = ref.read(healthDataRefresherProvider);
  final minutes = await pickSnoozeMinutes(context);
  if (minutes == null || !context.mounted) return;
  if (_isStale(ref, messenger, dose)) return;
  try {
    await repo.snooze(dose.scheduleId, minutes);
    // Dismiss the shown notification; the refresh schedules the new time.
    coordinator.cancelDose(
      dose.scheduleId,
      dose.scheduledDate ?? DateTime.now(),
    );
    refresh();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text('Reminder moved by $minutes minutes')),
      );
  } catch (e) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(describeApiError(e))));
  }
}

/// Three-dot menu on a dose: taken / snooze / skip / undo.
class DoseMenu extends ConsumerWidget {
  const DoseMenu({super.key, required this.dose});
  final DoseItem dose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final canSnooze =
        dose.status == DoseStatus.pending && isDue(dose, DateTime.now());
    return PopupMenuButton<DoseStatus?>(
      tooltip: 'Dose options for ${dose.medicationName}',
      icon: const Icon(Icons.more_vert_rounded),
      // A null value cannot be selected in a popup menu, so snooze uses onTap.
      onSelected: (s) => updateDoseStatus(context, ref, dose, s!),
      itemBuilder: (_) => [
        if (dose.status != DoseStatus.taken)
          const PopupMenuItem(
            value: DoseStatus.taken,
            child: Text(HealthStrings.doseTaken),
          ),
        if (canSnooze)
          PopupMenuItem(
            onTap: () => snoozeDose(context, ref, dose),
            child: const Text(HealthStrings.doseSnooze),
          ),
        if (dose.status != DoseStatus.skipped)
          const PopupMenuItem(
            value: DoseStatus.skipped,
            child: Text(HealthStrings.doseSkip),
          ),
        if (dose.status == DoseStatus.taken ||
            dose.status == DoseStatus.skipped)
          const PopupMenuItem(
            value: DoseStatus.pending,
            child: Text(HealthStrings.doseUndo),
          ),
      ],
    );
  }
}

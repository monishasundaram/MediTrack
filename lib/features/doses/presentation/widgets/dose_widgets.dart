import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/health_strings.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../reminders/reminder_coordinator.dart';
import '../../../reminders/reminder_scheduler.dart';

class TrackingNotice extends StatelessWidget {
  const TrackingNotice({super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Text(
      HealthStrings.trackingNotice,
      textAlign: TextAlign.center,
      style: Theme.of(context).textTheme.bodySmall
          ?.copyWith(color: AppColors.secondary),
    ),
  );
}

/// Shown only while reminders cannot work properly. Permission is asked when
/// the user taps the button, never out of the blue.
class ReminderPermissionBanner extends ConsumerWidget {
  const ReminderPermissionBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final permission = ref.watch(reminderPermissionProvider).value;
    final message = switch (permission) {
      ReminderPermission.denied => HealthStrings.remindersOff,
      ReminderPermission.inexact => HealthStrings.remindersInexact,
      _ => null,
    };
    if (message == null) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AppCard(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.notifications_off_outlined,
                  color: AppColors.primary,
                ),
                const SizedBox(width: 12),
                Expanded(child: Text(message)),
              ],
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () async {
                  final scheduler = ref.read(reminderSchedulerProvider);
                  final coordinator = ref.read(reminderCoordinatorProvider);
                  final messenger = ScaffoldMessenger.of(context);
                  try {
                    await scheduler.requestPermission();
                  } catch (_) {
                    messenger.showSnackBar(
                      const SnackBar(
                        content: Text(HealthStrings.remindersSettingsHint),
                      ),
                    );
                  }
                  if (context.mounted) {
                    ref.invalidate(reminderPermissionProvider);
                  }
                  await coordinator.sync();
                },
                child: const Text(HealthStrings.allowReminders),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Returns the chosen number of minutes, or null if dismissed.
Future<int?> pickSnoozeMinutes(BuildContext context) =>
    showModalBottomSheet<int>(
      context: context,
      backgroundColor: AppColors.surface,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                HealthStrings.snoozeTitle,
                style: Theme.of(ctx).textTheme.titleMedium,
              ),
              for (final m in const [5, 10, 15, 30, 60])
                ListTile(
                  title: Text('$m minutes', textAlign: TextAlign.center),
                  onTap: () => Navigator.pop(ctx, m),
                ),
            ],
          ),
        ),
      ),
    );

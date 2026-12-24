import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/health_strings.dart';
import '../../../../core/network/api_error_message.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/date_format.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/state_views.dart';
import '../../../dashboard/presentation/widgets/today_schedule_section.dart';
import '../../../medications/domain/medication.dart';
import '../../../medications/presentation/providers/medication_provider.dart';
import '../../../medications/presentation/widgets/dose_actions.dart';
import '../providers/dose_providers.dart';
import '../widgets/dose_widgets.dart';

class DoseDetailsScreen extends ConsumerWidget {
  const DoseDetailsScreen({
    super.key,
    required this.scheduleId,
    required this.date,
  });
  final String scheduleId;
  final String date; // yyyy-mm-dd

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final DoseKey key = (scheduleId: scheduleId, date: date);
    final dose = ref.watch(doseDetailProvider(key));

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Text(
          HealthStrings.doseDetails,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
      ),
      body: SafeArea(
        child: dose.when(
          skipLoadingOnReload: true,
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => ErrorRetryView(
            message: describeApiError(e),
            onRetry: () => ref.invalidate(doseDetailProvider(key)),
          ),
          data: (d) => d == null
              ? const EmptyStateView(
                  icon: Icons.event_busy_outlined,
                  title: HealthStrings.doseNotFound,
                  message: HealthStrings.doseNotFoundBody,
                )
              : _Body(dose: d, isToday: date == isoDate(DateTime.now())),
        ),
      ),
    );
  }
}

class _Body extends ConsumerWidget {
  const _Body({required this.dose, required this.isToday});
  final DoseItem dose;
  final bool isToday;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final medicine = ref
        .watch(medicineDetailsProvider(dose.medicationId))
        .value;
    final open = dose.status == DoseStatus.pending;
    final recorded =
        dose.status == DoseStatus.taken || dose.status == DoseStatus.skipped;
    final due = isDue(dose, DateTime.now());

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      children: [
        Text(dose.medicationName, style: text.headlineSmall),
        const SizedBox(height: 4),
        Text(
          '${dose.dosage} · ${dose.form.label}',
          style: text.bodyMedium?.copyWith(color: AppColors.secondary),
        ),
        const SizedBox(height: 16),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Scheduled: ${dose.scheduledDate == null ? '' : '${formatShortDate(dose.scheduledDate!)} · '}'
                '${formatHhmm(dose.time)}',
                style: text.titleMedium,
              ),
              const SizedBox(height: 8),
              DoseStatusChip(status: dose.status),
              if (dose.recordedAt != null) ...[
                const SizedBox(height: 8),
                Text('Recorded ${formatDateTime(dose.recordedAt!.toLocal())}'),
              ],
              if (open && dose.snoozedUntil != null) ...[
                const SizedBox(height: 8),
                Text(
                  'Snoozed until ${formatDateTime(dose.snoozedUntil!.toLocal())}',
                ),
              ],
              if (medicine?.instructions != null) ...[
                const SizedBox(height: 12),
                Text('Your instructions: ${medicine!.instructions}'),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (!isToday)
          const Text(
            HealthStrings.onlyTodayActions,
            textAlign: TextAlign.center,
          )
        else ...[
          if (dose.status != DoseStatus.taken)
            FilledButton.icon(
              onPressed: () =>
                  updateDoseStatus(context, ref, dose, DoseStatus.taken),
              icon: const Icon(Icons.check_rounded),
              label: const Text(HealthStrings.doseTaken),
            ),
          if (open) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: due ? () => snoozeDose(context, ref, dose) : null,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
              ),
              icon: const Icon(Icons.snooze_rounded),
              label: const Text(HealthStrings.doseSnooze),
            ),
            if (!due)
              Text(
                HealthStrings.snoozeWhenDue,
                textAlign: TextAlign.center,
                style: text.bodySmall,
              ),
          ],
          if (dose.status != DoseStatus.skipped) ...[
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: () =>
                  updateDoseStatus(context, ref, dose, DoseStatus.skipped),
              icon: const Icon(Icons.skip_next_rounded),
              label: const Text(HealthStrings.doseSkip),
            ),
          ],
          if (recorded)
            TextButton(
              onPressed: () =>
                  updateDoseStatus(context, ref, dose, DoseStatus.pending),
              child: const Text(HealthStrings.doseUndo),
            ),
        ],
        TextButton(
          onPressed: () =>
              context.push(AppRoutes.medicineDetailsPath(dose.medicationId)),
          child: const Text(HealthStrings.medicineDetails),
        ),
        const TrackingNotice(),
      ],
    );
  }
}

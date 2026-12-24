import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/health_strings.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/date_format.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/state_views.dart';
import '../../../doses/presentation/widgets/dose_widgets.dart';
import '../../../medications/domain/medication.dart';
import '../../../medications/presentation/widgets/dose_actions.dart';
import 'dashboard_navigation.dart';

class TodayScheduleSection extends StatelessWidget {
  const TodayScheduleSection({super.key, required this.doses});
  final List<DoseItem> doses;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          HealthStrings.todaysSchedule,
          actionLabel: HealthStrings.openSchedule,
          onAction: () => context.push(AppRoutes.schedule),
        ),
        if (doses.isNotEmpty) const ReminderPermissionBanner(),
        if (doses.isEmpty)
          AppCard(
            child: EmptyStateView(
              compact: true,
              icon: Icons.medication_outlined,
              title: HealthStrings.noMedicinesToday,
              message: HealthStrings.noMedicinesTodayBody,
              actionLabel: HealthStrings.addFirstMedicine,
              onAction: () => context.push(AppRoutes.addMedicine),
            ),
          )
        else ...[
          for (final d in doses)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: DoseTile(dose: d),
            ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => openMedicinesTab(context),
              child: const Text(HealthStrings.viewAllMedicines),
            ),
          ),
        ],
      ],
    );
  }
}

class DoseTile extends StatelessWidget {
  const DoseTile({super.key, required this.dose});
  final DoseItem dose;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
      onTap: () => context.push(
        dose.scheduledDate == null
            ? AppRoutes.medicineDetailsPath(dose.medicationId)
            : AppRoutes.doseDetailsPath(
                dose.scheduleId,
                isoDate(dose.scheduledDate!),
              ),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 64,
            child: Text(
              formatHhmm(dose.time),
              style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  dose.medicationName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  dose.dosage,
                  style: text.bodySmall?.copyWith(color: AppColors.secondary),
                ),
              ],
            ),
          ),
          DoseStatusChip(status: dose.status),
          DoseMenu(dose: dose),
        ],
      ),
    );
  }
}

class DoseStatusChip extends StatelessWidget {
  const DoseStatusChip({super.key, required this.status});
  final DoseStatus status;

  @override
  Widget build(BuildContext context) {
    final (label, icon, color) = switch (status) {
      DoseStatus.taken => (
        'Taken',
        Icons.check_circle_rounded,
        AppColors.primary,
      ),
      DoseStatus.pending => (
        'Upcoming',
        Icons.schedule_rounded,
        AppColors.secondary,
      ),
      DoseStatus.missed => (
        'Missed',
        Icons.error_outline_rounded,
        AppColors.error,
      ),
      DoseStatus.skipped => (
        'Skipped',
        Icons.skip_next_rounded,
        AppColors.secondary,
      ),
    };
    return Semantics(
      label: 'Status: $label',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: color, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

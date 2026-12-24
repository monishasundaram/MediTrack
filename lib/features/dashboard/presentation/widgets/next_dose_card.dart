import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/health_strings.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/date_format.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../medications/domain/medication.dart';
import '../../../medications/presentation/widgets/dose_actions.dart';

class NextDoseCard extends ConsumerWidget {
  const NextDoseCard({
    super.key,
    required this.nextDose,
    required this.hasDosesToday,
  });
  final DoseItem? nextDose;
  final bool hasDosesToday;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dose = nextDose;
    if (dose == null) {
      if (!hasDosesToday) return const SizedBox.shrink();
      return const Padding(
        padding: EdgeInsets.only(top: 16),
        child: AppCard(
          child: Row(
            children: [
              Icon(Icons.celebration_outlined, color: AppColors.secondary),
              SizedBox(width: 12),
              Expanded(child: Text(HealthStrings.allCaughtUp)),
            ],
          ),
        ),
      );
    }

    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: AppCard(
        onTap: () =>
            context.push(AppRoutes.medicineDetailsPath(dose.medicationId)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              HealthStrings.nextMedicine,
              style: text.bodySmall?.copyWith(
                color: AppColors.secondary,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: AppColors.accent.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(
                    Icons.medication_rounded,
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(width: 12),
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
                      Text(
                        '${dose.dosage} · ${formatHhmm(dose.time)}',
                        style: text.bodySmall?.copyWith(
                          color: AppColors.secondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
              ),
              onPressed: () =>
                  updateDoseStatus(context, ref, dose, DoseStatus.taken),
              icon: const Icon(Icons.check_rounded),
              label: const Text(HealthStrings.markTaken),
            ),
          ],
        ),
      ),
    );
  }
}

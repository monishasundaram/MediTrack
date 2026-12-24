import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/date_format.dart';
import '../../../../core/utils/quantity.dart';
import '../../../../core/widgets/app_card.dart';
import '../../domain/medication.dart';

class MedicationTile extends StatelessWidget {
  const MedicationTile({super.key, required this.medication});
  final Medication medication;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final m = medication;
    return AppCard(
      onTap: () => context.push(AppRoutes.medicineDetailsPath(m.id)),
      child: Row(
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
                  m.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  '${m.dosage} · ${m.times.map(formatHhmm).join(', ')}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: text.bodySmall?.copyWith(color: AppColors.secondary),
                ),
                if (m.isLowStock)
                  Text(
                    m.stockQuantity == 0
                        ? 'Out of stock'
                        : 'Only ${formatQty(m.stockQuantity)} left',
                    style: text.bodySmall?.copyWith(color: AppColors.error),
                  ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded, color: AppColors.secondary),
        ],
      ),
    );
  }
}

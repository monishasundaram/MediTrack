import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/health_strings.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/date_format.dart';
import '../../../../core/utils/quantity.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/state_views.dart';
import '../../../stock/domain/stock.dart';
import '../../domain/dashboard_summary.dart';

class LowStockSection extends StatelessWidget {
  const LowStockSection({super.key, required this.items, this.nearestRunOut});
  final List<LowStockItem> items;
  final NearestRunOut? nearestRunOut;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          items.isEmpty ? HealthStrings.medicineStock : HealthStrings.lowStock,
          actionLabel: HealthStrings.manageStock,
          onAction: () => context.push(AppRoutes.stock),
        ),
        if (items.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              HealthStrings.runningLow(items.length),
              style: text.bodySmall,
            ),
          ),
        if (nearestRunOut != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              'Next to run out: ${nearestRunOut!.name}, '
              '${formatFullDate(nearestRunOut!.date)}',
              style: text.bodySmall,
            ),
          ),
        for (final m in items)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: AppCard(
              onTap: () =>
                  context.push(AppRoutes.medicineDetailsPath(m.medicationId)),
              child: Row(
                children: [
                  const Icon(
                    Icons.warning_amber_rounded,
                    color: AppColors.error,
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
                          m.stockQuantity == 0
                              ? 'Out of stock'
                              : 'Only ${formatQty(m.stockQuantity)} left',
                          style: text.bodySmall?.copyWith(
                            color: AppColors.error,
                          ),
                        ),
                        if (m.runOutDate != null)
                          Text(
                            'Runs out ${formatFullDate(m.runOutDate!)}',
                            style: text.bodySmall,
                          ),
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: AppColors.secondary,
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

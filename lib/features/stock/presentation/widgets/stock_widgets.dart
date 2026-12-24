import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/date_format.dart';
import '../../../../core/utils/quantity.dart';
import '../../domain/stock.dart';

String stockAmount(StockItem item) =>
    '${formatQty(item.quantity)} ${item.unit}';

/// Plain words for the server's estimate; never a guess when there is none.
String runOutText(StockItem item) {
  final date = item.runOutDate;
  if (date != null) {
    final days = item.daysLeft ?? 0;
    final when = days <= 0
        ? 'today'
        : days == 1
        ? 'tomorrow'
        : 'in $days days';
    return '${formatFullDate(date)} ($when)';
  }
  return switch (item.estimateStatus) {
    'covers_course' => 'Enough to finish the course',
    'long' => 'More than 10 years of stock',
    'not_tracked' => 'Not estimated: bottles are updated by hand',
    'paused' => 'Not estimated while paused',
    'ended' => 'Not estimated: the course has ended',
    _ => 'Not estimated',
  };
}

class StockStatusBadge extends StatelessWidget {
  const StockStatusBadge(this.status, {super.key});
  final StockStatus status;

  @override
  Widget build(BuildContext context) {
    final alert = status != StockStatus.ok;
    final color = alert ? AppColors.error : AppColors.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: alert
            ? AppColors.error.withValues(alpha: 0.1)
            : AppColors.accent.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        status.label,
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(color: color, fontWeight: FontWeight.w600),
      ),
    );
  }
}

class StockInfoRow extends StatelessWidget {
  const StockInfoRow(this.label, this.value, {super.key});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 2,
            child: Text(
              label,
              style: text.bodySmall?.copyWith(color: AppColors.secondary),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 3,
            child: Text(
              value,
              style: text.bodyMedium?.copyWith(
                color: AppColors.primary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

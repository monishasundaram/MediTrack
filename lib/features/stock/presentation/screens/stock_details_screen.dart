import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/health_strings.dart';
import '../../../../core/network/api_error_message.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/date_format.dart';
import '../../../../core/utils/quantity.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/state_views.dart';
import '../../domain/stock.dart';
import '../providers/stock_providers.dart';
import '../widgets/stock_widgets.dart';

class StockDetailsScreen extends ConsumerWidget {
  const StockDetailsScreen({super.key, required this.medicineId});
  final String medicineId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = ref.watch(stockDetailProvider(medicineId));
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Text(
          HealthStrings.stockDetails,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
      ),
      body: SafeArea(
        child: detail.when(
          skipLoadingOnReload: true,
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => ErrorRetryView(
            message: describeApiError(e),
            onRetry: () => ref.invalidate(stockDetailProvider(medicineId)),
          ),
          data: (d) => _Content(detail: d),
        ),
      ),
    );
  }
}

class _Content extends StatelessWidget {
  const _Content({required this.detail});
  final StockDetail detail;

  String _alertText(StockItem item) {
    if (!item.reminderEnabled) return 'Off';
    final time = item.reminderTime;
    return time == null ? 'No time chosen' : 'At ${formatHhmm(time)}';
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final item = detail.item;
    final id = item.medicationId;
    final updated = detail.lastUpdatedAt?.toLocal();
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      children: [
        Row(
          children: [
            Expanded(child: Text(item.name, style: text.headlineSmall)),
            StockStatusBadge(item.status),
          ],
        ),
        Text(
          item.dosage,
          style: text.bodyMedium?.copyWith(color: AppColors.secondary),
        ),
        const SizedBox(height: 16),
        AppCard(
          child: Column(
            children: [
              StockInfoRow('Remaining', stockAmount(item)),
              StockInfoRow(
                'Total purchased',
                '${formatQty(detail.totalPurchased)} ${item.unit}',
              ),
              StockInfoRow(
                'Per dose',
                item.deductsAutomatically
                    ? '${formatQty(item.unitsPerDose)} ${item.unit}'
                    : 'Updated by hand',
              ),
              if (item.deductsAutomatically && item.dailyConsumption != null)
                StockInfoRow(
                  'Daily use',
                  '${formatQty(item.dailyConsumption!)} ${item.unit}',
                ),
              StockInfoRow('Estimated run-out', runOutText(item)),
              StockInfoRow(
                'Low-stock level',
                '${formatQty(item.threshold)} ${item.unit}',
              ),
              StockInfoRow('Refill alert', _alertText(item)),
              if (updated != null)
                StockInfoRow('Last updated', formatDateTime(updated)),
            ],
          ),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: () => context.push(AppRoutes.refillFormPath(id)),
          icon: const Icon(Icons.add_shopping_cart_rounded),
          label: const Text(HealthStrings.addRefill),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () => context.push(AppRoutes.updateStockPath(id)),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(52),
            foregroundColor: AppColors.primary,
            side: const BorderSide(color: AppColors.secondary),
          ),
          icon: const Icon(Icons.tune_rounded),
          label: const Text(HealthStrings.refill),
        ),
        const SizedBox(height: 8),
        TextButton.icon(
          onPressed: () => context.push(AppRoutes.stockHistoryPath(id)),
          icon: const Icon(Icons.history_rounded),
          label: Text('${HealthStrings.refillHistory} (${detail.refillCount})'),
        ),
      ],
    );
  }
}

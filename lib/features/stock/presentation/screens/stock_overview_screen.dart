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
import '../../domain/stock.dart';
import '../providers/stock_providers.dart';
import '../widgets/stock_widgets.dart';

class StockOverviewScreen extends ConsumerWidget {
  const StockOverviewScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final overview = ref.watch(stockOverviewProvider);
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Text(
          HealthStrings.stockOverview,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
      ),
      body: SafeArea(
        child: overview.when(
          skipLoadingOnReload: true,
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => ErrorRetryView(
            message: describeApiError(e),
            onRetry: () => ref.invalidate(stockOverviewProvider),
          ),
          data: (o) => o.items.isEmpty
              ? EmptyStateView(
                  icon: Icons.inventory_2_outlined,
                  title: HealthStrings.noMedicines,
                  message: HealthStrings.noMedicinesBody,
                  actionLabel: HealthStrings.addMedicine,
                  onAction: () => context.push(AppRoutes.addMedicine),
                )
              : RefreshIndicator(
                  onRefresh: () => ref.refresh(stockOverviewProvider.future),
                  child: _Content(overview: o),
                ),
        ),
      ),
    );
  }
}

class _Content extends StatelessWidget {
  const _Content({required this.overview});
  final StockOverview overview;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final low = overview.items.where((i) => i.needsAttention).toList();
    final others = overview.items.where((i) => !i.needsAttention).toList();
    final nearest = overview.nearestRunOut;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      children: [
        AppCard(
          color: AppColors.accent,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                HealthStrings.runningLow(low.length),
                style: text.titleMedium?.copyWith(fontWeight: FontWeight.w600),
              ),
              if (nearest != null) ...[
                const SizedBox(height: 4),
                Text(
                  'Next to run out: ${nearest.name}, ${formatFullDate(nearest.date)}',
                  style: text.bodySmall,
                ),
              ],
            ],
          ),
        ),
        if (low.isNotEmpty) ...[
          const SectionHeader(HealthStrings.lowStock),
          for (final item in low) _StockTile(item),
        ],
        if (others.isNotEmpty) ...[
          const SectionHeader(HealthStrings.otherMedicines),
          for (final item in others) _StockTile(item),
        ],
      ],
    );
  }
}

class _StockTile extends StatelessWidget {
  const _StockTile(this.item);
  final StockItem item;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: AppCard(
        onTap: () =>
            context.push(AppRoutes.stockDetailsPath(item.medicationId)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    item.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                StockStatusBadge(item.status),
              ],
            ),
            const SizedBox(height: 4),
            Text('${stockAmount(item)} left', style: text.bodyMedium),
            Text(
              item.runOutDate != null
                  ? 'Runs out ${runOutText(item)}'
                  : runOutText(item),
              style: text.bodySmall?.copyWith(color: AppColors.secondary),
            ),
          ],
        ),
      ),
    );
  }
}

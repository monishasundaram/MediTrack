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

class RefillHistoryScreen extends ConsumerWidget {
  const RefillHistoryScreen({super.key, required this.medicineId});
  final String medicineId;

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    Refill refill,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text(HealthStrings.deleteRefill),
        content: Text(
          '${formatQty(refill.quantity)} will be removed from the current stock.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text(HealthStrings.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              HealthStrings.delete,
              style: TextStyle(color: AppColors.error),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final ok = await ref
        .read(stockActionsProvider.notifier)
        .deleteRefill(medicineId, refill.id);
    if (!context.mounted) return;
    final error = ref.read(stockActionsProvider).errorMessage;
    if (!ok && error == null) return;
    messenger.showSnackBar(
      SnackBar(content: Text(ok ? HealthStrings.refillDeleted : error!)),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final refills = ref.watch(refillsProvider(medicineId));
    final history = ref.watch(stockHistoryProvider(medicineId));
    final busy = ref.watch(stockActionsProvider.select((s) => s.isSaving));
    final text = Theme.of(context).textTheme;

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          title: Text(HealthStrings.refillHistory, style: text.headlineSmall),
          bottom: const TabBar(
            tabs: [
              Tab(text: HealthStrings.refillsTab),
              Tab(text: HealthStrings.allChangesTab),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            refills.when(
              skipLoadingOnReload: true,
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => ErrorRetryView(
                message: describeApiError(e),
                onRetry: () => ref.invalidate(refillsProvider(medicineId)),
              ),
              data: (list) => list.isEmpty
                  ? EmptyStateView(
                      icon: Icons.add_shopping_cart_rounded,
                      title: HealthStrings.noRefills,
                      actionLabel: HealthStrings.addRefill,
                      onAction: () =>
                          context.push(AppRoutes.refillFormPath(medicineId)),
                    )
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
                      children: [
                        for (final r in list)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: AppCard(
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '+${formatQty(r.quantity)}',
                                          style: text.titleMedium,
                                        ),
                                        Text(
                                          formatFullDate(r.date),
                                          style: text.bodySmall,
                                        ),
                                        if (r.notes != null)
                                          Text(r.notes!, style: text.bodySmall),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: HealthStrings.editRefill,
                                    onPressed: busy
                                        ? null
                                        : () => context.push(
                                            AppRoutes.refillFormPath(
                                              medicineId,
                                              refillId: r.id,
                                            ),
                                          ),
                                    icon: const Icon(Icons.edit_outlined),
                                  ),
                                  IconButton(
                                    tooltip: HealthStrings.deleteRefill,
                                    onPressed: busy
                                        ? null
                                        : () => _delete(context, ref, r),
                                    icon: const Icon(
                                      Icons.delete_outline_rounded,
                                      color: AppColors.error,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
            ),
            history.when(
              skipLoadingOnReload: true,
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => ErrorRetryView(
                message: describeApiError(e),
                onRetry: () => ref.invalidate(stockHistoryProvider(medicineId)),
              ),
              data: (list) => ListView.separated(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
                itemCount: list.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (_, i) {
                  final e = list[i];
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(e.label),
                    subtitle: Text(
                      [
                        formatDateTime(e.createdAt.toLocal()),
                        ?e.note,
                      ].join('\n'),
                    ),
                    trailing: Text(
                      '${e.change > 0 ? '+' : ''}${formatQty(e.change)}'
                      ' → ${formatQty(e.balanceAfter)}',
                      style: text.bodyMedium,
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

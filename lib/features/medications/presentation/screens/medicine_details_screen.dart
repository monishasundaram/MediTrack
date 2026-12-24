import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/health_strings.dart';
import '../../../../core/network/api_error_message.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/date_format.dart';
import '../../../../core/utils/quantity.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/state_views.dart';
import '../../../dashboard/presentation/providers/dashboard_provider.dart';
import '../../../doses/presentation/providers/dose_providers.dart';
import '../../domain/medication.dart';
import '../providers/medication_actions_provider.dart';
import '../providers/medication_provider.dart';

class MedicineDetailsScreen extends ConsumerWidget {
  const MedicineDetailsScreen({super.key, required this.medicineId});
  final String medicineId;

  void _showFailure(BuildContext context, WidgetRef ref) {
    final message = ref.read(medicationActionsProvider).errorMessage;
    if (message == null) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    Medication m,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text(HealthStrings.deleteMedicine),
        content: const Text(HealthStrings.deleteMedicineBody),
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
    final ok = await ref.read(medicationActionsProvider.notifier).delete(m.id);
    if (!context.mounted) return;
    if (!ok) return _showFailure(context, ref);
    messenger.showSnackBar(
      const SnackBar(content: Text(HealthStrings.medicineDeleted)),
    );
    context.canPop() ? context.pop() : context.go(AppRoutes.medicines);
  }

  Future<void> _pause(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text(HealthStrings.pauseMedicine),
        content: const Text(HealthStrings.pauseMedicineBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text(HealthStrings.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(HealthStrings.pause),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);
    // Read before leaving: `ref` is unusable once this screen is gone.
    final refresh = ref.read(healthDataRefresherProvider);
    try {
      await ref.read(doseRepositoryProvider).setActive(medicineId, false);
      router.canPop() ? router.pop() : router.go(AppRoutes.medicines);
      refresh(); // also cancels this medicine's reminders
      messenger.showSnackBar(
        const SnackBar(content: Text(HealthStrings.medicinePaused)),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(describeApiError(e))));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final med = ref.watch(medicineDetailsProvider(medicineId));
    final busy = ref.watch(medicationActionsProvider.select((s) => s.isSaving));
    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Text(HealthStrings.medicineDetails, style: text.headlineSmall),
        actions: [
          if (med.hasValue)
            IconButton(
              tooltip: HealthStrings.pauseMedicine,
              onPressed: busy ? null : () => _pause(context, ref),
              icon: const Icon(Icons.pause_circle_outline_rounded),
            ),
          if (med.hasValue)
            IconButton(
              tooltip: HealthStrings.editMedicine,
              onPressed: busy
                  ? null
                  : () => context.push(AppRoutes.editMedicinePath(medicineId)),
              icon: const Icon(Icons.edit_outlined),
            ),
        ],
      ),
      body: SafeArea(
        child: med.when(
          skipLoadingOnReload: true,
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => ErrorRetryView(
            message: describeApiError(e),
            onRetry: () => ref.invalidate(medicineDetailsProvider(medicineId)),
          ),
          data: (m) => ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
            children: [
              Text(m.name, style: text.headlineSmall),
              const SizedBox(height: 4),
              Text(
                '${m.dosage} · ${m.form.label}',
                style: text.bodyMedium?.copyWith(color: AppColors.secondary),
              ),
              const SizedBox(height: 20),
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _Row(
                      Icons.schedule_rounded,
                      'Daily times',
                      m.times.map(formatHhmm).join(', '),
                    ),
                    _Row(
                      Icons.inventory_2_outlined,
                      'In stock',
                      '${formatQty(m.stockQuantity)} ${m.stockUnit} '
                          '(alert at ${formatQty(m.lowStockThreshold)})',
                      highlight: m.isLowStock,
                    ),
                    _Row(
                      Icons.event_outlined,
                      'Started',
                      formatFullDate(m.startDate),
                    ),
                    if (m.endDate != null)
                      _Row(
                        Icons.event_busy_outlined,
                        'Ends',
                        formatFullDate(m.endDate!),
                      ),
                    if (m.instructions != null)
                      _Row(
                        Icons.notes_rounded,
                        'Instructions',
                        m.instructions!,
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: busy
                    ? null
                    : () => context.push(AppRoutes.editMedicinePath(m.id)),
                icon: const Icon(Icons.edit_outlined),
                label: const Text(HealthStrings.editMedicine),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: busy
                    ? null
                    : () => context.push(AppRoutes.stockDetailsPath(m.id)),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                  foregroundColor: AppColors.primary,
                  side: const BorderSide(color: AppColors.secondary),
                ),
                icon: const Icon(Icons.inventory_rounded),
                label: const Text(HealthStrings.stockAndRefills),
              ),
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: busy ? null : () => _delete(context, ref, m),
                style: TextButton.styleFrom(foregroundColor: AppColors.error),
                icon: const Icon(Icons.delete_outline_rounded),
                label: const Text(HealthStrings.deleteMedicine),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.icon, this.label, this.value, {this.highlight = false});
  final IconData icon;
  final String label;
  final String value;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            icon,
            size: 20,
            color: highlight ? AppColors.error : AppColors.secondary,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: text.bodySmall?.copyWith(color: AppColors.secondary),
                ),
                Text(
                  value,
                  style: text.bodyMedium?.copyWith(
                    color: highlight ? AppColors.error : AppColors.primary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

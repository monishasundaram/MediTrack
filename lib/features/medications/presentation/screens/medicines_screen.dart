import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/health_strings.dart';
import '../../../../core/network/api_error_message.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/widgets/state_views.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../dashboard/presentation/providers/dashboard_provider.dart';
import '../../../doses/presentation/providers/dose_providers.dart';
import '../../domain/medication.dart';
import '../providers/medication_provider.dart';
import '../widgets/medication_tile.dart';

class MedicinesScreen extends ConsumerWidget {
  const MedicinesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final meds = ref.watch(medicationsProvider);
    final paused =
        ref.watch(pausedMedicinesProvider).value ?? const <Medication>[];

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Text(
          HealthStrings.myMedicines,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        actions: [
          IconButton(
            tooltip: HealthStrings.stockOverview,
            onPressed: () => context.push(AppRoutes.stock),
            icon: const Icon(Icons.inventory_2_outlined),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push(AppRoutes.addMedicine),
        icon: const Icon(Icons.add_rounded),
        label: const Text(HealthStrings.addMedicine),
      ),
      body: meds.when(
        skipLoadingOnReload: true,
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorRetryView(
          message: describeApiError(e),
          onRetry: () => ref.invalidate(medicationsProvider),
        ),
        data: (list) => list.isEmpty && paused.isEmpty
            ? EmptyStateView(
                icon: Icons.medication_outlined,
                title: HealthStrings.noMedicines,
                message: HealthStrings.noMedicinesBody,
                actionLabel: HealthStrings.addMedicine,
                onAction: () => context.push(AppRoutes.addMedicine),
              )
            : RefreshIndicator(
                onRefresh: () => ref.refresh(medicationsProvider.future),
                child: ListView.separated(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 96),
                  itemCount:
                      list.length + (paused.isEmpty ? 0 : paused.length + 1),
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, i) {
                    if (i < list.length) {
                      return MedicationTile(medication: list[i]);
                    }
                    if (i == list.length) {
                      return const SectionHeader(HealthStrings.pausedMedicines);
                    }
                    return _PausedTile(medication: paused[i - list.length - 1]);
                  },
                ),
              ),
      ),
    );
  }
}

class _PausedTile extends ConsumerWidget {
  const _PausedTile({required this.medication});
  final Medication medication;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AppCard(
      child: Row(
        children: [
          Expanded(child: Text('${medication.name} · ${medication.dosage}')),
          TextButton(
            onPressed: () async {
              final messenger = ScaffoldMessenger.of(context);
              final refresh = ref.read(healthDataRefresherProvider);
              try {
                await ref
                    .read(doseRepositoryProvider)
                    .setActive(medication.id, true);
                refresh();
              } catch (e) {
                messenger.showSnackBar(
                  SnackBar(content: Text(describeApiError(e))),
                );
              }
            },
            child: const Text(HealthStrings.resume),
          ),
        ],
      ),
    );
  }
}

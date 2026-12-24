import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/health_strings.dart';
import '../../../../core/network/api_error_message.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/widgets/state_views.dart';
import '../../../dashboard/presentation/widgets/today_schedule_section.dart';
import '../../../medications/domain/medication.dart';
import '../providers/dose_providers.dart';
import '../widgets/dose_widgets.dart';

class ScheduleScreen extends ConsumerWidget {
  const ScheduleScreen({super.key});

  static const _periods = {
    'morning': 'Morning',
    'afternoon': 'Afternoon',
    'evening': 'Evening',
    'night': 'Night',
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final doses = ref.watch(todayDosesProvider);

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Text(
          HealthStrings.todaysSchedule,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        actions: [
          IconButton(
            tooltip: HealthStrings.history,
            onPressed: () => context.push(AppRoutes.history),
            icon: const Icon(Icons.history_rounded),
          ),
          IconButton(
            tooltip: HealthStrings.adherence,
            onPressed: () => context.push(AppRoutes.adherence),
            icon: const Icon(Icons.insights_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: doses.when(
          skipLoadingOnReload: true,
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => ErrorRetryView(
            message: describeApiError(e),
            onRetry: () => ref.invalidate(todayDosesProvider),
          ),
          data: (list) => RefreshIndicator(
            onRefresh: () => ref.refresh(todayDosesProvider.future),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
              children: list.isEmpty
                  ? const [
                      EmptyStateView(
                        icon: Icons.medication_outlined,
                        title: HealthStrings.noMedicinesToday,
                        message: HealthStrings.noMedicinesTodayBody,
                      ),
                    ]
                  : [
                      const ReminderPermissionBanner(),
                      for (final p in _periods.entries)
                        ..._group(
                          p.value,
                          list.where((d) => d.period == p.key).toList(),
                        ),
                      const TrackingNotice(),
                    ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _group(String title, List<DoseItem> doses) => [
    if (doses.isNotEmpty) SectionHeader(title),
    for (final d in doses)
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: DoseTile(dose: d),
      ),
  ];
}

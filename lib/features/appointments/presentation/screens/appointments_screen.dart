import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/health_strings.dart';
import '../../../../core/network/api_error_message.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/state_views.dart';
import '../providers/appointment_provider.dart';
import '../widgets/appointment_tile.dart';

/// The Appointments tab: next visit, what follows, and the way to everything.
class AppointmentsScreen extends ConsumerWidget {
  const AppointmentsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final overview = ref.watch(appointmentOverviewProvider);
    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Text(HealthStrings.navAppointments, style: text.headlineSmall),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push(AppRoutes.addAppointment),
        icon: const Icon(Icons.add_rounded),
        label: const Text(HealthStrings.addAppointment),
      ),
      body: overview.when(
        skipLoadingOnReload: true,
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorRetryView(
          message: describeApiError(e),
          onRetry: () => ref.invalidate(appointmentOverviewProvider),
        ),
        data: (page) => RefreshIndicator(
          onRefresh: () => ref.refresh(appointmentOverviewProvider.future),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 96),
            children: [
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => context.push(AppRoutes.allAppointments),
                      icon: const Icon(Icons.list_rounded),
                      label: const Text(HealthStrings.allAppointments),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () =>
                          context.push(AppRoutes.appointmentHistory),
                      icon: const Icon(Icons.history_rounded),
                      label: const Text(HealthStrings.appointmentHistory),
                    ),
                  ),
                ],
              ),
              if (page.items.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 48),
                  child: EmptyStateView(
                    icon: Icons.event_available_outlined,
                    title: HealthStrings.noAppointments,
                    message: HealthStrings.noAppointmentsBody,
                    actionLabel: HealthStrings.scheduleAppointment,
                    onAction: () => context.push(AppRoutes.addAppointment),
                  ),
                )
              else ...[
                const SectionHeader(HealthStrings.nextAppointment),
                AppointmentTile(appointment: page.items.first),
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    HealthStrings.upcomingCount(page.total),
                    style: text.bodySmall?.copyWith(color: AppColors.secondary),
                  ),
                ),
                if (page.items.length > 1) ...[
                  const SectionHeader(HealthStrings.later),
                  for (final a in page.items.skip(1))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: AppointmentTile(appointment: a),
                    ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

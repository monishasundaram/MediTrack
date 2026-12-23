import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/health_strings.dart';
import '../../../../core/network/api_error_message.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/widgets/state_views.dart';
import '../providers/appointment_provider.dart';
import '../widgets/appointment_tile.dart';

class AppointmentsScreen extends ConsumerWidget {
  const AppointmentsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(upcomingAppointmentsProvider);

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Text(HealthStrings.upcomingAppointments,
            style: Theme.of(context).textTheme.headlineSmall),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push(AppRoutes.addAppointment),
        icon: const Icon(Icons.add_rounded),
        label: const Text(HealthStrings.addAppointment),
      ),
      body: items.when(
        skipLoadingOnReload: true,
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorRetryView(
          message: describeApiError(e),
          onRetry: () => ref.invalidate(upcomingAppointmentsProvider),
        ),
        data: (list) => list.isEmpty
            ? EmptyStateView(
                icon: Icons.event_available_outlined,
                title: HealthStrings.noAppointments,
                message: HealthStrings.noAppointmentsBody,
                actionLabel: HealthStrings.addAppointment,
                onAction: () => context.push(AppRoutes.addAppointment),
              )
            : RefreshIndicator(
                onRefresh: () => ref.refresh(upcomingAppointmentsProvider.future),
                child: ListView.separated(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 96),
                  itemCount: list.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, i) => AppointmentTile(appointment: list[i]),
                ),
              ),
      ),
    );
  }
}

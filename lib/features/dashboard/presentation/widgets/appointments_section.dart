import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/health_strings.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/state_views.dart';
import '../../../appointments/domain/appointment.dart';
import '../../../appointments/presentation/widgets/appointment_tile.dart';

class AppointmentsSection extends StatelessWidget {
  const AppointmentsSection({
    super.key,
    required this.appointments,
    this.total = 0,
  });
  final List<Appointment> appointments;
  final int total; // all upcoming, not only those shown

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          HealthStrings.upcomingAppointments,
          actionLabel: appointments.isEmpty ? null : HealthStrings.seeAll,
          onAction: () => context.go(AppRoutes.appointments),
        ),
        if (total > 0)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              HealthStrings.upcomingCount(total),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        if (appointments.isEmpty)
          AppCard(
            child: EmptyStateView(
              compact: true,
              icon: Icons.event_available_outlined,
              title: HealthStrings.noAppointments,
              message: HealthStrings.noAppointmentsBody,
              actionLabel: HealthStrings.scheduleAppointment,
              onAction: () => context.push(AppRoutes.addAppointment),
            ),
          )
        else
          for (final a in appointments)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: AppointmentTile(appointment: a),
            ),
      ],
    );
  }
}

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/health_strings.dart';
import '../../../../core/network/api_error_message.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/date_format.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/state_views.dart';
import '../../domain/appointment.dart';
import '../providers/appointment_provider.dart';
import '../widgets/appointment_tile.dart';

class AppointmentDetailsScreen extends ConsumerWidget {
  const AppointmentDetailsScreen({super.key, required this.appointmentId});
  final String appointmentId;

  Future<bool> _confirm(
    BuildContext context,
    String title,
    String body,
    String action,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text(HealthStrings.keepIt),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(action, style: const TextStyle(color: AppColors.error)),
          ),
        ],
      ),
    );
    return ok == true;
  }

  void _showFailure(ScaffoldMessengerState messenger, WidgetRef ref) {
    final message = ref.read(appointmentActionsProvider).errorMessage;
    if (message != null) {
      messenger.showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _setStatus(
    BuildContext context,
    WidgetRef ref,
    AppointmentStatus status,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final ok = await ref
        .read(appointmentActionsProvider.notifier)
        .setStatus(appointmentId, status);
    if (!ok && context.mounted) _showFailure(messenger, ref);
  }

  Future<void> _cancel(BuildContext context, WidgetRef ref) async {
    final yes = await _confirm(
      context,
      HealthStrings.cancelAppointment,
      HealthStrings.cancelAppointmentBody,
      HealthStrings.cancelAppointment,
    );
    if (yes && context.mounted) {
      await _setStatus(context, ref, AppointmentStatus.cancelled);
    }
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final yes = await _confirm(
      context,
      HealthStrings.deleteAppointment,
      HealthStrings.deleteAppointmentBody,
      HealthStrings.delete,
    );
    if (!yes || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);
    final ok = await ref
        .read(appointmentActionsProvider.notifier)
        .delete(appointmentId);
    if (!context.mounted) return;
    if (!ok) return _showFailure(messenger, ref);
    messenger.showSnackBar(
      const SnackBar(content: Text(HealthStrings.appointmentDeleted)),
    );
    router.pop();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appt = ref.watch(appointmentDetailsProvider(appointmentId));
    final busy = ref.watch(
      appointmentActionsProvider.select((s) => s.isSaving),
    );
    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Text(
          HealthStrings.appointmentDetails,
          style: text.headlineSmall,
        ),
      ),
      body: SafeArea(
        child: appt.when(
          skipLoadingOnReload: true,
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => ErrorRetryView(
            message: describeApiError(e),
            onRetry: () =>
                ref.invalidate(appointmentDetailsProvider(appointmentId)),
          ),
          data: (a) => _content(context, ref, a, busy),
        ),
      ),
    );
  }

  Widget _content(
    BuildContext context,
    WidgetRef ref,
    Appointment a,
    bool busy,
  ) {
    final text = Theme.of(context).textTheme;
    final now = DateTime.now();
    final due = !DateTime(
      a.startsAt.year,
      a.startsAt.month,
      a.startsAt.day,
    ).isAfter(DateTime(now.year, now.month, now.day));
    final scheduled = a.status == AppointmentStatus.scheduled;
    final reminders = [for (final m in a.reminderMinutes) ?reminderChoices[m]];

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      children: [
        Row(
          children: [
            Expanded(child: Text(a.title, style: text.headlineSmall)),
            AppointmentStatusBadge(a.status),
          ],
        ),
        const SizedBox(height: 16),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Line(Icons.event_rounded, 'When', formatDateTime(a.startsAt)),
              _Line(Icons.category_outlined, 'Type', a.type.label),
              if (a.doctorName != null)
                _Line(Icons.person_outline_rounded, 'Doctor', a.doctorName!),
              if (a.location != null)
                _Line(
                  Icons.local_hospital_outlined,
                  'Hospital or clinic',
                  a.location!,
                ),
              if (a.speciality != null)
                _Line(
                  Icons.medical_services_outlined,
                  'Speciality',
                  a.speciality!,
                ),
              if (a.reason != null)
                _Line(Icons.help_outline_rounded, 'Reason', a.reason!),
              if (a.contactNumber != null)
                _Line(Icons.phone_outlined, 'Contact number', a.contactNumber!),
              if (a.notes != null)
                _Line(Icons.notes_rounded, 'Notes', a.notes!),
              _Line(
                Icons.notifications_outlined,
                'Reminders',
                reminders.isEmpty ? 'None' : reminders.join(', '),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        if (a.createdAt != null)
          Text(
            'Created ${formatDateTime(a.createdAt!)}',
            style: text.bodySmall,
          ),
        if (a.updatedAt != null)
          Text(
            'Last changed ${formatDateTime(a.updatedAt!)}',
            style: text.bodySmall,
          ),
        const SizedBox(height: 16),
        if (scheduled && due) ...[
          FilledButton.icon(
            onPressed: busy
                ? null
                : () => _setStatus(context, ref, AppointmentStatus.completed),
            icon: const Icon(Icons.check_circle_outline_rounded),
            label: const Text(HealthStrings.markCompleted),
          ),
          const SizedBox(height: 8),
        ],
        FilledButton.tonalIcon(
          onPressed: busy
              ? null
              : () => context.push(AppRoutes.editAppointmentPath(a.id)),
          icon: const Icon(Icons.edit_outlined),
          label: const Text(HealthStrings.editAppointment),
        ),
        const SizedBox(height: 8),
        if (scheduled)
          TextButton.icon(
            onPressed: busy ? null : () => _cancel(context, ref),
            icon: const Icon(Icons.event_busy_outlined),
            label: const Text(HealthStrings.cancelAppointment),
          )
        else
          TextButton.icon(
            onPressed: busy
                ? null
                : () => _setStatus(context, ref, AppointmentStatus.scheduled),
            icon: const Icon(Icons.restore_rounded),
            label: const Text(HealthStrings.markScheduled),
          ),
        TextButton.icon(
          onPressed: busy ? null : () => _delete(context, ref),
          style: TextButton.styleFrom(foregroundColor: AppColors.error),
          icon: const Icon(Icons.delete_outline_rounded),
          label: const Text(HealthStrings.deleteAppointment),
        ),
      ],
    );
  }
}

class _Line extends StatelessWidget {
  const _Line(this.icon, this.label, this.value);
  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: AppColors.secondary),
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
                  style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w500),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

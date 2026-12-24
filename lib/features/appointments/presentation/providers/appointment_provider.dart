import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/api_error_message.dart';
import '../../../../core/network/no_retry.dart';
import '../../../authentication/presentation/providers/protected_api_provider.dart';
import '../../../dashboard/presentation/providers/dashboard_provider.dart';
import '../../../reminders/reminder_coordinator.dart';
import '../../data/remote_appointment_repository.dart';
import '../../domain/appointment.dart';
import '../../domain/appointment_repository.dart';

const appointmentPageSize = 20;

final appointmentRepositoryProvider = Provider<AppointmentRepository>(
  (ref) => RemoteAppointmentRepository(ref.watch(protectedApiProvider)),
);

/// The Appointments tab: the next few visits and how many there are.
final appointmentOverviewProvider = FutureProvider.autoDispose<AppointmentPage>(
  (ref) => ref
      .watch(appointmentRepositoryProvider)
      .search(
        const AppointmentFilter(view: AppointmentView.upcoming),
        limit: 5,
      ),
  retry: noRetry,
);

/// One page of a filtered list, so only what is scrolled to gets loaded.
final appointmentPageProvider = FutureProvider.autoDispose
    .family<AppointmentPage, (AppointmentFilter, int)>(
      (ref, key) => ref
          .watch(appointmentRepositoryProvider)
          .search(
            key.$1,
            offset: key.$2 * appointmentPageSize,
            limit: appointmentPageSize,
          ),
      retry: noRetry,
    );

final specialitiesProvider = FutureProvider.autoDispose<List<String>>(
  (ref) => ref.watch(appointmentRepositoryProvider).specialities(),
  retry: noRetry,
);

final appointmentDetailsProvider = FutureProvider.autoDispose
    .family<Appointment, String>(
      (ref, id) => ref.watch(appointmentRepositoryProvider).get(id),
      retry: noRetry,
    );

class AppointmentActionState {
  const AppointmentActionState({this.isSaving = false, this.errorMessage});
  final bool isSaving;
  final String? errorMessage;
}

final appointmentActionsProvider =
    NotifierProvider<AppointmentActions, AppointmentActionState>(
      AppointmentActions.new,
    );

/// All appointment writes: one at a time (no double submissions), old alarms
/// removed at once, then every screen and the reminders are refreshed.
class AppointmentActions extends Notifier<AppointmentActionState> {
  @override
  AppointmentActionState build() => const AppointmentActionState();

  AppointmentRepository get _repo => ref.read(appointmentRepositoryProvider);

  void clearError() {
    if (state.errorMessage != null) state = const AppointmentActionState();
  }

  Future<bool> create(NewAppointment a) => _run(() => _repo.create(a));

  Future<bool> update(String id, NewAppointment a) =>
      _run(() => _repo.update(id, a), changed: id);

  Future<bool> setStatus(String id, AppointmentStatus status) =>
      _run(() => _repo.setStatus(id, status), changed: id);

  Future<bool> delete(String id) => _run(() => _repo.delete(id), changed: id);

  Future<bool> _run(
    Future<Object?> Function() operation, {
    String? changed,
  }) async {
    if (state.isSaving) return false;
    state = const AppointmentActionState(isSaving: true);
    try {
      await operation();
      // Cancel first: if the following sync fails, no stale alarm remains.
      if (changed != null) {
        ref.read(reminderCoordinatorProvider).cancelAppointment(changed);
      }
      ref.read(healthDataRefresherProvider)();
      state = const AppointmentActionState();
      return true;
    } catch (e) {
      state = AppointmentActionState(errorMessage: describeApiError(e));
      return false;
    }
  }
}

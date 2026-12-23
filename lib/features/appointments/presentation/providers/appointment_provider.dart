import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/no_retry.dart';

import '../../../authentication/presentation/providers/protected_api_provider.dart';
import '../../data/remote_appointment_repository.dart';
import '../../domain/appointment.dart';
import '../../domain/appointment_repository.dart';

final appointmentRepositoryProvider = Provider<AppointmentRepository>(
  (ref) => RemoteAppointmentRepository(ref.watch(protectedApiProvider)),
);

final upcomingAppointmentsProvider =
    FutureProvider.autoDispose<List<Appointment>>(
  (ref) => ref.watch(appointmentRepositoryProvider).upcoming(),
  retry: noRetry,
);

final appointmentDetailsProvider =
    FutureProvider.autoDispose.family<Appointment, String>(
  (ref, id) => ref.watch(appointmentRepositoryProvider).get(id),
  retry: noRetry,
);

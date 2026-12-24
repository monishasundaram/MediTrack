import 'appointment.dart';

abstract interface class AppointmentRepository {
  /// The next scheduled visits (used for reminders).
  Future<List<Appointment>> upcoming();
  Future<AppointmentPage> search(
    AppointmentFilter filter, {
    int offset = 0,
    int limit = 20,
  });
  Future<List<String>> specialities();
  Future<Appointment> get(String id);
  Future<Appointment> create(NewAppointment appointment);
  Future<Appointment> update(String id, NewAppointment appointment);
  Future<Appointment> setStatus(String id, AppointmentStatus status);
  Future<void> delete(String id);
}

import 'appointment.dart';

abstract interface class AppointmentRepository {
  Future<List<Appointment>> upcoming();
  Future<Appointment> get(String id);
  Future<Appointment> create(NewAppointment appointment);
  Future<void> delete(String id);
}

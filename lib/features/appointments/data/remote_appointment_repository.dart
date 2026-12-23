import '../../../core/network/protected_api.dart';
import '../domain/appointment.dart';
import '../domain/appointment_repository.dart';

class RemoteAppointmentRepository implements AppointmentRepository {
  RemoteAppointmentRepository(this._api);
  final ProtectedApi _api;

  @override
  Future<List<Appointment>> upcoming() async {
    final json = await _api.get('/api/appointments/upcoming');
    return [
      for (final e in json['items'] as List)
        Appointment.fromJson(Map<String, dynamic>.from(e as Map)),
    ];
  }

  @override
  Future<Appointment> get(String id) async =>
      Appointment.fromJson(await _api.get('/api/appointments/$id'));

  @override
  Future<Appointment> create(NewAppointment a) async =>
      Appointment.fromJson(await _api.post('/api/appointments', body: a.toJson()));

  @override
  Future<void> delete(String id) async {
    await _api.delete('/api/appointments/$id');
  }
}

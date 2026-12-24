import '../../../core/network/protected_api.dart';
import '../domain/appointment.dart';
import '../domain/appointment_repository.dart';

class RemoteAppointmentRepository implements AppointmentRepository {
  RemoteAppointmentRepository(this._api);
  final ProtectedApi _api;

  static List<Appointment> _items(Map<String, dynamic> json) => [
    for (final e in json['items'] as List)
      Appointment.fromJson(Map<String, dynamic>.from(e as Map)),
  ];

  @override
  Future<List<Appointment>> upcoming() async => _items(
    await _api.get('/api/appointments/upcoming', query: {'limit': 50}),
  );

  @override
  Future<AppointmentPage> search(
    AppointmentFilter filter, {
    int offset = 0,
    int limit = 20,
  }) async {
    final path = switch (filter.view) {
      AppointmentView.all => '/api/appointments',
      AppointmentView.upcoming => '/api/appointments/upcoming',
      AppointmentView.history => '/api/appointments/history',
    };
    final json = await _api.get(
      path,
      query: {...filter.toQuery(), 'limit': limit, 'offset': offset},
    );
    return AppointmentPage(items: _items(json), total: json['total'] as int);
  }

  @override
  Future<List<String>> specialities() async {
    final json = await _api.get('/api/appointments/specialities');
    return [for (final e in json['items'] as List) e as String];
  }

  @override
  Future<Appointment> get(String id) async =>
      Appointment.fromJson(await _api.get('/api/appointments/$id'));

  @override
  Future<Appointment> create(NewAppointment a) async => Appointment.fromJson(
    await _api.post('/api/appointments', body: a.toJson()),
  );

  @override
  Future<Appointment> update(String id, NewAppointment a) async =>
      Appointment.fromJson(
        await _api.patch('/api/appointments/$id', body: a.toUpdateJson()),
      );

  @override
  Future<Appointment> setStatus(String id, AppointmentStatus status) async =>
      Appointment.fromJson(
        await _api.patch(
          '/api/appointments/$id/status',
          body: {'status': status.name},
        ),
      );

  @override
  Future<void> delete(String id) async {
    await _api.delete('/api/appointments/$id');
  }
}

import '../../../core/network/protected_api.dart';
import '../domain/medication.dart';
import '../domain/medication_repository.dart';

class RemoteMedicationRepository implements MedicationRepository {
  RemoteMedicationRepository(this._api);
  final ProtectedApi _api;

  static Map<String, dynamic> _map(Object? e) =>
      Map<String, dynamic>.from(e as Map);

  @override
  Future<List<Medication>> list() async {
    final json = await _api.get('/api/medications');
    return [
      for (final e in json['items'] as List) Medication.fromJson(_map(e)),
    ];
  }

  @override
  Future<Medication> get(String id) async =>
      Medication.fromJson(await _api.get('/api/medications/$id'));

  @override
  Future<Medication> create(NewMedication m) async => Medication.fromJson(
    await _api.post('/api/medications', body: m.toJson()),
  );

  @override
  Future<Medication> update(String id, NewMedication m) async =>
      Medication.fromJson(
        await _api.patch('/api/medications/$id', body: m.toUpdateJson()),
      );

  @override
  Future<Medication> updateStock(String id, num stockQuantity) async =>
      Medication.fromJson(
        await _api.patch(
          '/api/medications/$id',
          body: {'stock_quantity': stockQuantity},
        ),
      );

  @override
  Future<void> delete(String id) async {
    await _api.delete('/api/medications/$id');
  }

  @override
  Future<DoseItem> setDoseStatus(String scheduleId, DoseStatus status) async =>
      DoseItem.fromJson(
        await _api.put(
          '/api/medications/doses/$scheduleId',
          body: {'status': status.name},
        ),
      );
}

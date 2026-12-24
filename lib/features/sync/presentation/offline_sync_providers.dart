import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../authentication/data/session_storage.dart';
import '../../authentication/presentation/providers/protected_api_provider.dart';
import '../../medications/data/remote_medication_repository.dart';
import '../../medications/domain/medication_repository.dart';
import '../../medications/domain/medication.dart';
import '../data/offline_operation_store.dart';
import '../domain/offline_sync_service.dart';

final offlineOperationStoreProvider = Provider<OfflineOperationStore>(
  (ref) => OfflineOperationStore(),
);
final offlineSyncServiceProvider = Provider<OfflineSyncService>(
  (ref) => OfflineSyncService(
    ref.watch(offlineOperationStoreProvider),
    ref.watch(protectedApiProvider),
  ),
);

class OfflineDoseQueuedException implements Exception {
  const OfflineDoseQueuedException();
}

class OfflineAwareMedicationRepository implements MedicationRepository {
  OfflineAwareMedicationRepository(
    this._remote,
    this._store,
    this._sessionStorage,
  );
  final RemoteMedicationRepository _remote;
  final OfflineOperationStore _store;
  final SessionStorage _sessionStorage;

  @override
  Future<DoseItem> setDoseStatus(String scheduleId, DoseStatus status) async {
    try {
      return await _remote.setDoseStatus(scheduleId, status);
    } on ApiException catch (error) {
      if (!error.isNetwork ||
          (status.name != 'taken' && status.name != 'skipped')) {
        rethrow;
      }
      final accountId = (await _sessionStorage.read())?.accountId;
      if (accountId == null || accountId.isEmpty) rethrow;
      await _store.enqueueDoseStatus(
        accountId: accountId,
        scheduleId: scheduleId,
        status: status.name,
      );
      throw const OfflineDoseQueuedException();
    }
  }

  @override
  Future<List<Medication>> list() => _remote.list();
  @override
  Future<Medication> get(String id) => _remote.get(id);
  @override
  Future<Medication> create(NewMedication medication) =>
      _remote.create(medication);
  @override
  Future<Medication> update(String id, NewMedication medication) =>
      _remote.update(id, medication);
  @override
  Future<Medication> updateStock(String id, num stockQuantity) =>
      _remote.updateStock(id, stockQuantity);
  @override
  Future<void> delete(String id) => _remote.delete(id);
}

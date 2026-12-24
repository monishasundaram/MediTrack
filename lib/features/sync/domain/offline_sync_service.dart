import '../../../core/network/protected_api.dart';
import '../data/offline_operation_store.dart';

class OfflineSyncResult {
  const OfflineSyncResult({
    required this.synced,
    required this.rejected,
    required this.pending,
  });
  final int synced;
  final int rejected;
  final int pending;
}

class OfflineSyncService {
  OfflineSyncService(this._store, this._api);
  final OfflineOperationStore _store;
  final ProtectedApi _api;
  bool _running = false;

  Future<OfflineSyncResult> sync(String accountId) async {
    if (_running) {
      return OfflineSyncResult(
        synced: 0,
        rejected: 0,
        pending: await _store.count(accountId),
      );
    }
    _running = true;
    var synced = 0;
    var rejected = 0;
    try {
      final operations = await _store.pending(accountId);
      for (var start = 0; start < operations.length; start += 50) {
        final batch = operations.skip(start).take(50).toList();
        final response = await _api.post(
          '/api/sync/push',
          body: {
            'operations': [
              for (final op in batch)
                {'operation_id': op.operationId, ...op.payload},
            ],
          },
        );
        final items = response['items'];
        if (items is! List) {
          throw const FormatException('Invalid sync response');
        }
        for (final raw in items) {
          if (raw is! Map) continue;
          final item = Map<String, dynamic>.from(raw);
          final id = item['operation_id'];
          if (id is! String) continue;
          switch (item['status']) {
            case 'synced':
              await _store.markSynced(id);
              synced++;
              break;
            case 'rejected':
            case 'conflict':
              await _store.markRejected(
                id,
                (item['code'] ?? 'rejected').toString(),
              );
              rejected++;
              break;
            default:
              await _store.markRetry(
                id,
                (item['code'] ?? 'temporary_failure').toString(),
              );
          }
        }
      }
    } finally {
      _running = false;
    }
    return OfflineSyncResult(
      synced: synced,
      rejected: rejected,
      pending: await _store.count(accountId),
    );
  }
}

import '../../../core/network/protected_api.dart';
import '../../../core/utils/date_format.dart';
import '../domain/stock.dart';
import '../domain/stock_repository.dart';

class RemoteStockRepository implements StockRepository {
  RemoteStockRepository(this._api);
  final ProtectedApi _api;

  static List<T> _items<T>(
    Map<String, dynamic> json,
    T Function(Map<String, dynamic>) parse,
  ) => [
    for (final e in json['items'] as List)
      parse(Map<String, dynamic>.from(e as Map)),
  ];

  @override
  Future<StockOverview> overview() async =>
      StockOverview.fromJson(await _api.get('/api/stock'));

  @override
  Future<StockDetail> details(String medicationId) async =>
      StockDetail.fromJson(await _api.get('/api/stock/$medicationId'));

  @override
  Future<void> update(String medicationId, StockChange change) async {
    await _api.patch('/api/stock/$medicationId', body: change.toJson());
  }

  @override
  Future<List<StockEntry>> history(String medicationId) async => _items(
    await _api.get('/api/stock/$medicationId/history', query: {'limit': 200}),
    StockEntry.fromJson,
  );

  @override
  Future<List<Refill>> refills(String medicationId) async => _items(
    await _api.get('/api/stock/$medicationId/refills'),
    Refill.fromJson,
  );

  @override
  Future<void> addRefill(
    String medicationId, {
    required num quantity,
    required DateTime date,
    String? notes,
  }) async {
    await _api.post(
      '/api/stock/$medicationId/refills',
      body: {
        'quantity': quantity,
        'refill_date': isoDate(date),
        'notes': notes,
      },
    );
  }

  @override
  Future<void> editRefill(
    String medicationId,
    String refillId, {
    required num quantity,
    required DateTime date,
    String? notes,
  }) async {
    await _api.patch(
      '/api/stock/$medicationId/refills/$refillId',
      body: {
        'quantity': quantity,
        'refill_date': isoDate(date),
        'notes': notes,
      },
    );
  }

  @override
  Future<void> deleteRefill(String medicationId, String refillId) async {
    await _api.delete('/api/stock/$medicationId/refills/$refillId');
  }

  @override
  Future<List<RefillAlert>> syncAlerts() async =>
      _items(await _api.post('/api/stock/alerts/sync'), RefillAlert.fromJson);
}

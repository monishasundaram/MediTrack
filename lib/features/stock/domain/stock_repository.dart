import 'stock.dart';

abstract interface class StockRepository {
  Future<StockOverview> overview();
  Future<StockDetail> details(String medicationId);
  Future<void> update(String medicationId, StockChange change);
  Future<List<StockEntry>> history(String medicationId);
  Future<List<Refill>> refills(String medicationId);
  Future<void> addRefill(
    String medicationId, {
    required num quantity,
    required DateTime date,
    String? notes,
  });
  Future<void> editRefill(
    String medicationId,
    String refillId, {
    required num quantity,
    required DateTime date,
    String? notes,
  });
  Future<void> deleteRefill(String medicationId, String refillId);

  /// Schedules alerts for newly low medicines and returns the pending ones.
  Future<List<RefillAlert>> syncAlerts();
}

import 'package:meditrack/features/stock/domain/stock.dart';
import 'package:meditrack/features/stock/domain/stock_repository.dart';

StockItem sampleStock({
  String id = 'm1',
  String name = 'Metformin',
  num quantity = 30,
  StockStatus status = StockStatus.ok,
  String estimate = 'ok',
  DateTime? runOut,
}) =>
    StockItem(
      medicationId: id,
      name: name,
      dosage: '500 mg',
      isActive: true,
      quantity: quantity,
      unit: 'tablets',
      unitsPerDose: 1,
      threshold: 5,
      status: status,
      deductsAutomatically: true,
      estimateStatus: estimate,
      dailyConsumption: 2,
      runOutDate: runOut,
      daysLeft: runOut == null ? null : 5,
      reminderEnabled: true,
    );

class FakeStockRepository implements StockRepository {
  List<StockItem> items = [sampleStock()];
  List<Refill> saved = [];
  List<RefillAlert> alerts = [];
  Object? writeError;
  Object? alertError;
  Future<void> Function()? writeGate;

  final List<(String, StockChange)> updates = [];
  final List<num> added = [];
  final List<String> deleted = [];
  int alertCalls = 0;

  Future<void> _write() async {
    await writeGate?.call();
    if (writeError != null) throw writeError!;
  }

  @override
  Future<StockOverview> overview() async => StockOverview(items: items);

  @override
  Future<StockDetail> details(String medicationId) async => StockDetail(
        item: items.firstWhere((i) => i.medicationId == medicationId),
        totalPurchased: 60,
        refillCount: saved.length,
      );

  @override
  Future<void> update(String medicationId, StockChange change) async {
    await _write();
    updates.add((medicationId, change));
  }

  @override
  Future<List<StockEntry>> history(String medicationId) async => [];

  @override
  Future<List<Refill>> refills(String medicationId) async => saved;

  @override
  Future<void> addRefill(String medicationId,
      {required num quantity, required DateTime date, String? notes}) async {
    await _write();
    added.add(quantity);
  }

  @override
  Future<void> editRefill(String medicationId, String refillId,
      {required num quantity, required DateTime date, String? notes}) async {
    await _write();
  }

  @override
  Future<void> deleteRefill(String medicationId, String refillId) async {
    await _write();
    deleted.add(refillId);
  }

  @override
  Future<List<RefillAlert>> syncAlerts() async {
    alertCalls++;
    if (alertError != null) throw alertError!;
    return alerts;
  }
}

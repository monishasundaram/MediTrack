import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/api_error_message.dart';
import '../../../../core/network/no_retry.dart';
import '../../../authentication/presentation/providers/protected_api_provider.dart';
import '../../../dashboard/presentation/providers/dashboard_provider.dart';
import '../../data/remote_stock_repository.dart';
import '../../domain/stock.dart';
import '../../domain/stock_repository.dart';

final stockRepositoryProvider = Provider<StockRepository>(
  (ref) => RemoteStockRepository(ref.watch(protectedApiProvider)),
);

final stockOverviewProvider = FutureProvider.autoDispose<StockOverview>(
  (ref) => ref.watch(stockRepositoryProvider).overview(),
  retry: noRetry,
);

final stockDetailProvider = FutureProvider.autoDispose
    .family<StockDetail, String>(
      (ref, id) => ref.watch(stockRepositoryProvider).details(id),
      retry: noRetry,
    );

final refillsProvider = FutureProvider.autoDispose.family<List<Refill>, String>(
  (ref, id) => ref.watch(stockRepositoryProvider).refills(id),
  retry: noRetry,
);

final stockHistoryProvider = FutureProvider.autoDispose
    .family<List<StockEntry>, String>(
      (ref, id) => ref.watch(stockRepositoryProvider).history(id),
      retry: noRetry,
    );

class StockActionState {
  const StockActionState({this.isSaving = false, this.errorMessage});
  final bool isSaving;
  final String? errorMessage;
}

final stockActionsProvider = NotifierProvider<StockActions, StockActionState>(
  StockActions.new,
);

/// All stock and refill writes: one request at a time (a double tap cannot
/// record a refill twice), readable errors, and a refresh of every screen.
class StockActions extends Notifier<StockActionState> {
  @override
  StockActionState build() => const StockActionState();

  StockRepository get _repo => ref.read(stockRepositoryProvider);

  void clearError() {
    if (state.errorMessage != null) state = const StockActionState();
  }

  Future<bool> updateStock(String id, StockChange change) =>
      _run(() => _repo.update(id, change));

  Future<bool> saveRefill(
    String id, {
    String? refillId,
    required num quantity,
    required DateTime date,
    String? notes,
  }) => _run(
    () => refillId == null
        ? _repo.addRefill(id, quantity: quantity, date: date, notes: notes)
        : _repo.editRefill(
            id,
            refillId,
            quantity: quantity,
            date: date,
            notes: notes,
          ),
  );

  Future<bool> deleteRefill(String id, String refillId) =>
      _run(() => _repo.deleteRefill(id, refillId));

  Future<bool> _run(Future<void> Function() operation) async {
    if (state.isSaving) return false;
    state = const StockActionState(isSaving: true);
    try {
      await operation();
      ref.read(healthDataRefresherProvider)();
      state = const StockActionState();
      return true;
    } catch (e) {
      state = StockActionState(errorMessage: describeApiError(e));
      return false;
    }
  }
}

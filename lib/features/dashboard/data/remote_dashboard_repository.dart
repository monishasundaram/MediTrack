import '../../../core/network/protected_api.dart';
import '../domain/dashboard_repository.dart';
import '../domain/dashboard_summary.dart';

class RemoteDashboardRepository implements DashboardRepository {
  RemoteDashboardRepository(this._api);
  final ProtectedApi _api;

  @override
  Future<DashboardSummary> summary() async =>
      DashboardSummary.fromJson(await _api.get('/api/dashboard/summary'));
}

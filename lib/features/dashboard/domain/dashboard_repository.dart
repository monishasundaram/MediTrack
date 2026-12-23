import 'dashboard_summary.dart';

abstract interface class DashboardRepository {
  Future<DashboardSummary> summary();
}

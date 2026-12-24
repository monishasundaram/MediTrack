import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/api_error_message.dart';
import '../../../../core/widgets/state_views.dart';
import '../../domain/dashboard_summary.dart';
import '../providers/dashboard_provider.dart';
import '../widgets/adherence_card.dart';
import '../widgets/ai_search_entry.dart';
import '../widgets/appointments_section.dart';
import '../widgets/dashboard_header.dart';
import '../widgets/health_overview_section.dart';
import '../widgets/low_stock_section.dart';
import '../widgets/today_schedule_section.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summary = ref.watch(dashboardSummaryProvider);

    return Scaffold(
      body: SafeArea(
        child: summary.when(
          // Keep showing the old data while a refresh is in flight.
          skipLoadingOnReload: true,
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => ErrorRetryView(
            message: describeApiError(e),
            onRetry: () => ref.invalidate(dashboardSummaryProvider),
          ),
          data: (s) => RefreshIndicator(
            onRefresh: () => ref.refresh(dashboardSummaryProvider.future),
            child: _DashboardContent(summary: s),
          ),
        ),
      ),
    );
  }
}

/// Order: header, AI search, today's progress, today's schedule, low stock
/// (only when needed), appointments, health overview.
/// There is deliberately no "Quick actions" block and no separate "next dose"
/// card: adding a medicine/appointment lives in each section's empty state and
/// in the Medicines / Appointments tabs.
class _DashboardContent extends StatelessWidget {
  const _DashboardContent({required this.summary});
  final DashboardSummary summary;

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
      children: [
        DashboardHeader(summary: summary),
        const SizedBox(height: 16),
        const AiSearchEntry(),
        const SizedBox(height: 16),
        AdherenceCard(adherence: summary.adherence),
        TodayScheduleSection(doses: summary.today),
        if (summary.lowStock.isNotEmpty || summary.nearestRunOut != null)
          LowStockSection(
            items: summary.lowStock,
            nearestRunOut: summary.nearestRunOut,
          ),
        AppointmentsSection(
          appointments: summary.appointments,
          total: summary.upcomingAppointmentCount,
        ),
        const HealthOverviewSection(),
      ],
    );
  }
}

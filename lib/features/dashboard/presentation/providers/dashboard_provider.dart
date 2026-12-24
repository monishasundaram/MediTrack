import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/no_retry.dart';

import '../../../appointments/presentation/providers/appointment_provider.dart';
import '../../../authentication/presentation/providers/protected_api_provider.dart';
import '../../../documents/presentation/providers/document_providers.dart';
import '../../../doses/presentation/providers/dose_providers.dart';
import '../../../reminders/reminder_coordinator.dart';
import '../../../stock/presentation/providers/stock_providers.dart';
import '../../../medications/presentation/providers/medication_provider.dart';
import '../../../notifications/presentation/providers/notification_provider.dart';
import '../../data/remote_dashboard_repository.dart';
import '../../domain/dashboard_repository.dart';
import '../../domain/dashboard_summary.dart';

final dashboardRepositoryProvider = Provider<DashboardRepository>(
  (ref) => RemoteDashboardRepository(ref.watch(protectedApiProvider)),
);

/// ONE request feeds the whole home screen. Auto-disposed so another account
/// signing in on the same device starts from a clean cache.
final dashboardSummaryProvider = FutureProvider.autoDispose<DashboardSummary>(
  (ref) => ref.watch(dashboardRepositoryProvider).summary(),
  retry: noRetry,
);

/// Invalidates every cache that shows medical data, so each screen refetches
/// once (lazily) instead of polling. Exposed as a provider so it works from
/// widgets (WidgetRef) and from notifiers (Ref) alike.
final healthDataRefresherProvider = Provider<void Function()>((ref) {
  return () {
    ref.invalidate(dashboardSummaryProvider);
    ref.invalidate(medicationsProvider);
    ref.invalidate(medicineDetailsProvider);
    ref.invalidate(appointmentOverviewProvider);
    ref.invalidate(appointmentPageProvider);
    ref.invalidate(specialitiesProvider);
    ref.invalidate(appointmentDetailsProvider);
    ref.invalidate(notificationFeedProvider);
    ref.invalidate(todayDosesProvider);
    ref.invalidate(doseHistoryProvider);
    ref.invalidate(adherenceHistoryProvider);
    ref.invalidate(doseDetailProvider);
    ref.invalidate(pausedMedicinesProvider);
    ref.invalidate(documentSummaryProvider);
    ref.invalidate(documentsProvider);
    ref.invalidate(stockOverviewProvider);
    ref.invalidate(stockDetailProvider);
    ref.invalidate(refillsProvider);
    ref.invalidate(stockHistoryProvider);
    ref.read(reminderCoordinatorProvider).sync();
  };
});

/// Call after anything that changes medical data.
void refreshHealthData(WidgetRef ref) =>
    ref.read(healthDataRefresherProvider)();

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meditrack/core/constants/app_strings.dart';
import 'package:meditrack/core/network/api_client.dart';
import 'package:meditrack/features/dashboard/presentation/providers/dashboard_provider.dart';
import 'package:meditrack/features/medications/domain/medication.dart';
import 'package:meditrack/features/medications/presentation/providers/medication_actions_provider.dart';
import 'package:meditrack/features/medications/presentation/providers/medication_provider.dart';

import 'fakes.dart';

const data = NewMedication(
  name: 'Metformin',
  dosage: '500 mg',
  form: MedicationForm.tablet,
  times: ['08:00'],
  stockQuantity: 10,
  lowStockThreshold: 5,
);

void main() {
  late FakeMedicationRepository meds;
  late FakeDashboardRepository dashboard;
  late ProviderContainer container;

  setUp(() {
    meds = FakeMedicationRepository();
    dashboard = FakeDashboardRepository((_) async => sampleSummary());
    container = ProviderContainer(overrides: [
      medicationRepositoryProvider.overrideWithValue(meds),
      dashboardRepositoryProvider.overrideWithValue(dashboard),
    ]);
    addTearDown(container.dispose);
  });

  MedicationActions actions() => container.read(medicationActionsProvider.notifier);

  /// Keeps the dashboard + list alive so refreshes are observable.
  Future<void> watchData() async {
    container.listen(dashboardSummaryProvider, (_, _) {});
    container.listen(medicationsProvider, (_, _) {});
    await container.read(dashboardSummaryProvider.future);
    await container.read(medicationsProvider.future);
  }

  test('create saves through the repository and refreshes dashboard + list',
      () async {
    await watchData();
    expect(dashboard.calls, 1);
    expect(meds.listCalls, 1);

    final ok = await actions().create(data);
    await pumpEventQueue();

    expect(ok, isTrue);
    expect(meds.created, hasLength(1));
    expect(dashboard.calls, 2); // dashboard medication summary refreshed
    expect(meds.listCalls, 2); // medication list refreshed
    expect(container.read(medicationActionsProvider).errorMessage, isNull);
    expect(container.read(medicationActionsProvider).isSaving, isFalse);
  });

  test('update and delete also refresh the dashboard', () async {
    await watchData();
    await actions().update('m1', data);
    await pumpEventQueue();
    expect(meds.updated.single.$1, 'm1');
    expect(dashboard.calls, 2);

    await actions().delete('m1');
    await pumpEventQueue();
    expect(meds.deleted, ['m1']);
    expect(dashboard.calls, 3);

    await actions().updateStock('m1', 50);
    await pumpEventQueue();
    expect(meds.stockUpdates, [('m1', 50)]);
    expect(dashboard.calls, 4);
  });

  test('a failed save reports a readable error and does not refresh', () async {
    await watchData();
    meds.writeError = const ApiException(isNetwork: true);

    final ok = await actions().create(data);
    await pumpEventQueue();

    expect(ok, isFalse);
    final state = container.read(medicationActionsProvider);
    expect(state.errorMessage, AppStrings.errNetwork);
    expect(state.isSaving, isFalse);
    expect(dashboard.calls, 1);
  });

  test('server validation / 404 errors become understandable messages', () async {
    meds.writeError = const ApiException(statusCode: 422, code: 'validation_error');
    await actions().create(data);
    expect(container.read(medicationActionsProvider).errorMessage,
        AppStrings.errInvalidInput);

    meds.writeError = const ApiException(statusCode: 500);
    await actions().update('m1', data);
    expect(container.read(medicationActionsProvider).errorMessage,
        AppStrings.errServer);

    actions().clearError();
    expect(container.read(medicationActionsProvider).errorMessage, isNull);
  });

  test('a second save while one is running is ignored', () async {
    final first = actions().create(data);
    final second = await actions().create(data);
    await first;
    expect(second, isFalse);
    expect(meds.created, hasLength(1));
  });
}

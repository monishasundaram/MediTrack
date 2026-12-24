import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meditrack/core/constants/health_strings.dart';
import 'package:meditrack/core/network/api_client.dart';
import 'package:meditrack/core/network/protected_api.dart';
import 'package:meditrack/core/router/app_router.dart';
import 'package:meditrack/core/utils/quantity.dart';
import 'package:meditrack/features/appointments/presentation/providers/appointment_provider.dart';
import 'package:meditrack/core/widgets/app_button.dart';
import 'package:meditrack/features/dashboard/presentation/providers/dashboard_provider.dart';
import 'package:meditrack/features/doses/presentation/providers/dose_providers.dart';
import 'package:meditrack/features/reminders/reminder_coordinator.dart';
import 'package:meditrack/features/reminders/reminder_plan.dart';
import 'package:meditrack/features/reminders/reminder_scheduler.dart';
import 'package:meditrack/features/stock/data/remote_stock_repository.dart';
import 'package:meditrack/features/stock/domain/stock.dart';
import 'package:meditrack/features/stock/presentation/providers/stock_providers.dart';
import 'package:meditrack/features/stock/presentation/screens/refill_form_screen.dart';
import 'package:meditrack/features/stock/presentation/screens/refill_history_screen.dart';
import 'package:meditrack/features/stock/presentation/screens/stock_details_screen.dart';
import 'package:meditrack/features/stock/presentation/screens/stock_overview_screen.dart';
import 'package:meditrack/features/stock/presentation/screens/update_stock_screen.dart';

import 'fakes.dart';
import 'phase3_test.dart' show FakeDoseRepository, FakeScheduler;
import 'stock_fakes.dart';

RefillAlert alert(DateTime at) => RefillAlert(
    medicationId: 'm1', name: 'Metformin', quantity: 3, unit: 'tablets', alertAt: at);

ProviderContainer container(FakeStockRepository stock, FakeScheduler scheduler) {
  final c = ProviderContainer(overrides: [
    stockRepositoryProvider.overrideWithValue(stock),
    appointmentRepositoryProvider.overrideWithValue(FakeAppointmentRepository()),
    doseRepositoryProvider.overrideWithValue(FakeDoseRepository()),
    reminderSchedulerProvider.overrideWithValue(scheduler),
    dashboardRepositoryProvider.overrideWithValue(
        FakeDashboardRepository((_) async => sampleSummary())),
  ]);
  addTearDown(c.dispose);
  return c;
}

Widget harness(FakeStockRepository stock, GoRouter router) {
  return ProviderScope(
    overrides: [
      stockRepositoryProvider.overrideWithValue(stock),
      doseRepositoryProvider.overrideWithValue(FakeDoseRepository()),
      reminderSchedulerProvider.overrideWithValue(FakeScheduler()),
    ],
    child: MaterialApp.router(routerConfig: router),
  );
}

/// Every screen is pushed on top of a start page, so "save then pop" works.
GoRouter testRouter() {
  Widget page(String name) => Scaffold(body: Text('page:$name'));
  return GoRouter(initialLocation: '/start', routes: [
    GoRoute(path: '/start', builder: (_, _) => page('start')),
    GoRoute(path: AppRoutes.stock, builder: (_, _) => const StockOverviewScreen()),
    GoRoute(
        path: AppRoutes.stockDetails,
        builder: (_, s) => StockDetailsScreen(medicineId: s.pathParameters['id']!)),
    GoRoute(
        path: AppRoutes.updateStock,
        builder: (_, s) => UpdateStockScreen(medicineId: s.pathParameters['id']!)),
    GoRoute(
        path: AppRoutes.refillForm,
        builder: (_, s) => RefillFormScreen(medicineId: s.pathParameters['id']!)),
    GoRoute(
        path: AppRoutes.stockHistory,
        builder: (_, s) => RefillHistoryScreen(medicineId: s.pathParameters['id']!)),
  ]);
}

Future<void> open(WidgetTester tester, FakeStockRepository stock, String path) async {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = const Size(400, 2600);
  addTearDown(tester.view.reset);
  final router = testRouter();
  await tester.pumpWidget(harness(stock, router));
  await tester.pumpAndSettle();
  router.push(path);
  await tester.pumpAndSettle();
}

void main() {
  test('quantities are formatted and parsed without surprises', () {
    expect([formatQty(30), formatQty(2.5), formatQty(100.0), formatQty(0)],
        ['30', '2.5', '100', '0']);
    expect(parseQty(' 2.25 '), 2.25);
    for (final bad in ['', '-1', '1.234', '1..2', 'abc', '100001']) {
      expect(parseQty(bad), isNull, reason: bad);
    }
  });

  test('a stock change sends only what was changed', () {
    expect(const StockChange(quantity: 12).toJson(), {'stock_quantity': 12});
    expect(const StockChange(clearReminderTime: true).toJson(),
        {'refill_reminder_time': null});
    expect(const StockChange(note: 'x').isEmpty, isTrue);
  });

  test('repository calls the stock routes', () async {
    final api = FakeApiClient(onSend: (_) => {'items': []});
    final repo = RemoteStockRepository(ProtectedApi(
      api: api,
      readToken: () async => 'tok',
      onUnauthorized: () async {},
      utcOffsetMinutes: () => 330,
    ));
    await repo.addRefill('m1', quantity: 10, date: DateTime(2026, 12, 9));
    await repo.deleteRefill('m1', 'r1');
    await repo.syncAlerts();
    expect(api.calls.map((c) => '${c.method} ${c.path}'), [
      'POST /api/stock/m1/refills',
      'DELETE /api/stock/m1/refills/r1',
      'POST /api/stock/alerts/sync',
    ]);
    expect(api.calls.first.body,
        {'quantity': 10, 'refill_date': '2026-12-09', 'notes': null});
    expect(api.calls.last.query?['utc_offset'], 330); // alert uses local time
  });

  group('refill reminders', () {
    final now = DateTime(2026, 12, 22, 9);

    test('one alarm per medicine, never in the past', () {
      final plan = planRefillReminders([alert(DateTime(2026, 12, 22, 18))], now);
      expect(plan.single.id, reminderId('m1', 'refill'));
      expect(plan.single.body, '3 tablets left. Time to refill.');
      expect(decodeRefillPayload(plan.single.payload), 'm1');
      expect(decodePayload(plan.single.payload), isNull);
      expect(planRefillReminders([alert(DateTime(2026, 12, 22, 8))], now), isEmpty);
    });

    test('syncing twice keeps one alarm and drops it when stock is fine', () async {
      final stock = FakeStockRepository()..alerts = [alert(DateTime(2099))];
      final scheduler = FakeScheduler();
      final coordinator =
          container(stock, scheduler).read(reminderCoordinatorProvider);
      await coordinator.sync();
      await coordinator.sync();
      expect(scheduler.alarms.keys, [reminderId('m1', 'refill')]);
      stock.alerts = []; // refilled
      await coordinator.sync();
      expect(scheduler.alarms, isEmpty);
    });
  });

  group('actions', () {
    test('a double tap records one refill', () async {
      final gate = Completer<void>();
      final stock = FakeStockRepository()..writeGate = () => gate.future;
      final c = container(stock, FakeScheduler());
      final sub = c.listen(stockActionsProvider, (_, _) {});
      addTearDown(sub.close);
      final actions = c.read(stockActionsProvider.notifier);
      final first =
          actions.saveRefill('m1', quantity: 5, date: DateTime(2026, 12, 1));
      final second =
          await actions.saveRefill('m1', quantity: 5, date: DateTime(2026, 12, 1));
      gate.complete();
      expect(await first, isTrue);
      expect(second, isFalse);
      expect(stock.added, [5]);
    });

    test('an API error becomes a readable message', () async {
      final stock = FakeStockRepository()
        ..writeError = const ApiException(statusCode: 409, code: 'refill_in_use');
      final c = container(stock, FakeScheduler());
      final sub = c.listen(stockActionsProvider, (_, _) {});
      addTearDown(sub.close);
      expect(await c.read(stockActionsProvider.notifier).deleteRefill('m1', 'r1'),
          isFalse);
      expect(c.read(stockActionsProvider).errorMessage, contains('already used'));
    });
  });

  group('screens', () {
    testWidgets('overview separates the low medicines', (tester) async {
      final stock = FakeStockRepository()
        ..items = [
          sampleStock(),
          sampleStock(id: 'm2', name: 'Vitamin D', quantity: 2, status: StockStatus.low),
        ];
      await open(tester, stock, AppRoutes.stock);
      expect(find.text(HealthStrings.runningLow(1)), findsOneWidget);
      expect(find.text(HealthStrings.lowStock), findsOneWidget);
      expect(find.text('2 tablets left'), findsOneWidget);
      await tester.tap(find.text('Vitamin D'));
      await tester.pumpAndSettle();
      expect(find.text(HealthStrings.stockDetails), findsOneWidget);
    });

    testWidgets('details never invents an estimate', (tester) async {
      final stock = FakeStockRepository()
        ..items = [sampleStock(estimate: 'covers_course')];
      await open(tester, stock, AppRoutes.stockDetailsPath('m1'));
      expect(find.text('Enough to finish the course'), findsOneWidget);
      expect(find.text('60 tablets'), findsOneWidget); // total purchased
    });

    testWidgets('add refill validates, then saves', (tester) async {
      final stock = FakeStockRepository();
      await open(tester, stock, AppRoutes.refillFormPath('m1'));
      final save = find.widgetWithText(AppButton, HealthStrings.saveRefill);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(find.text('Enter a number above 0.'), findsOneWidget);
      expect(stock.added, isEmpty);
      await tester.enterText(find.byType(TextFormField).first, '20');
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(stock.added, [20]);
      expect(find.text('page:start'), findsOneWidget);
    });

    testWidgets('update stock sends only the edited quantity', (tester) async {
      final stock = FakeStockRepository();
      await open(tester, stock, AppRoutes.updateStockPath('m1'));
      await tester.enterText(find.byType(TextFormField).first, '12.5');
      await tester.tap(find.widgetWithText(AppButton, HealthStrings.saveChanges));
      await tester.pumpAndSettle();
      expect(stock.updates.single.$2.toJson(), {'stock_quantity': 12.5});
    });

    testWidgets('deleting a refill asks first', (tester) async {
      final stock = FakeStockRepository()
        ..saved = [Refill(id: 'r1', quantity: 10, date: DateTime(2026, 12, 9))];
      await open(tester, stock, AppRoutes.stockHistoryPath('m1'));
      await tester.tap(find.byTooltip(HealthStrings.deleteRefill));
      await tester.pumpAndSettle();
      expect(stock.deleted, isEmpty);
      await tester.tap(find.text(HealthStrings.delete));
      await tester.pumpAndSettle();
      expect(stock.deleted, ['r1']);
    });
  });
}

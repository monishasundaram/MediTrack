import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meditrack/core/constants/app_strings.dart';
import 'package:meditrack/core/constants/health_strings.dart';
import 'package:meditrack/core/network/api_client.dart';
import 'package:meditrack/core/router/app_router.dart';
import 'package:meditrack/core/widgets/app_button.dart';
import 'package:meditrack/features/dashboard/presentation/providers/dashboard_provider.dart';
import 'package:meditrack/features/medications/presentation/providers/medication_provider.dart';
import 'package:meditrack/features/medications/presentation/screens/add_medicine_screen.dart';
import 'package:meditrack/features/medications/presentation/screens/edit_medicine_screen.dart';
import 'package:meditrack/features/medications/presentation/screens/medicine_details_screen.dart';
import 'package:meditrack/features/medications/presentation/screens/medicines_screen.dart';

import 'fakes.dart';

Widget harness(
  FakeMedicationRepository meds, {
  String initial = AppRoutes.medicines,
  FakeDashboardRepository? dashboard,
}) {
  final router = GoRouter(initialLocation: initial, routes: [
    GoRoute(path: AppRoutes.medicines, builder: (_, _) => const MedicinesScreen()),
    GoRoute(path: AppRoutes.addMedicine, builder: (_, _) => const AddMedicineScreen()),
    GoRoute(
        path: AppRoutes.medicineDetails,
        builder: (_, s) => MedicineDetailsScreen(medicineId: s.pathParameters['id']!)),
    GoRoute(
        path: AppRoutes.editMedicine,
        builder: (_, s) => EditMedicineScreen(medicineId: s.pathParameters['id']!)),
  ]);
  return ProviderScope(
    overrides: [
      medicationRepositoryProvider.overrideWithValue(meds),
      dashboardRepositoryProvider.overrideWithValue(
          dashboard ?? FakeDashboardRepository((_) async => sampleSummary())),
    ],
    child: MaterialApp.router(routerConfig: router),
  );
}

void tallPhone(WidgetTester tester) {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = const Size(400, 2600);
  addTearDown(tester.view.reset);
}

Finder saveButton(String label) => find.widgetWithText(AppButton, label);

void main() {
  group('Medication list', () {
    testWidgets('empty state when the user has no medicines', (tester) async {
      tallPhone(tester);
      await tester.pumpWidget(harness(FakeMedicationRepository()));
      await tester.pumpAndSettle();
      expect(find.text(HealthStrings.noMedicines), findsOneWidget);
    });

    testWidgets('shows only what the API returned', (tester) async {
      tallPhone(tester);
      final meds = FakeMedicationRepository(meds: [
        sampleMedication(id: 'a', name: 'Aspirin'),
        sampleMedication(id: 'b', name: 'Metformin', stock: 2),
      ]);
      await tester.pumpWidget(harness(meds));
      await tester.pumpAndSettle();
      expect(find.text('Aspirin'), findsOneWidget);
      expect(find.text('Metformin'), findsOneWidget);
      expect(find.text('Only 2 left'), findsOneWidget);
      expect(find.text(HealthStrings.noMedicines), findsNothing);
    });

    testWidgets('error state with retry', (tester) async {
      tallPhone(tester);
      final meds = FakeMedicationRepository(meds: [sampleMedication()])
        ..failListTimes = 1;
      await tester.pumpWidget(harness(meds));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.errNetwork), findsOneWidget);

      await tester.tap(find.text(HealthStrings.retry));
      await tester.pumpAndSettle();
      expect(find.text('Metformin'), findsOneWidget);
    });

    testWidgets('tapping a medicine opens its details', (tester) async {
      tallPhone(tester);
      await tester.pumpWidget(harness(
          FakeMedicationRepository(meds: [sampleMedication(name: 'Aspirin')])));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Aspirin'));
      await tester.pumpAndSettle();
      expect(find.text(HealthStrings.medicineDetails), findsOneWidget);
      expect(find.text('With food'), findsOneWidget);
    });
  });

  group('Add medicine', () {
    testWidgets('validates required fields and times', (tester) async {
      tallPhone(tester);
      final meds = FakeMedicationRepository();
      await tester.pumpWidget(harness(meds, initial: AppRoutes.addMedicine));
      await tester.pumpAndSettle();

      await tester.tap(saveButton(HealthStrings.saveMedicine));
      await tester.pumpAndSettle();
      expect(find.text('This field is required.'), findsNWidgets(2));
      expect(find.text('Add at least one daily time.'), findsOneWidget);
      expect(meds.created, isEmpty);
    });

    testWidgets('saves a new medicine through the API', (tester) async {
      tallPhone(tester);
      final meds = FakeMedicationRepository();
      await tester.pumpWidget(harness(meds));
      await tester.pumpAndSettle();
      // open the form from the list's empty-state button
      await tester.tap(find.text(HealthStrings.addMedicine).last);
      await tester.pumpAndSettle();

      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'Vitamin D');
      await tester.enterText(fields.at(1), '1000 IU');
      await tester.tap(find.text('Add time'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      await tester.tap(saveButton(HealthStrings.saveMedicine));
      await tester.pumpAndSettle();

      expect(meds.created, hasLength(1));
      expect(meds.created.single.name, 'Vitamin D');
      expect(meds.created.single.dosage, '1000 IU');
      expect(meds.created.single.times, ['08:00']);
      // returned to the list, which shows the saved item
      expect(find.text(HealthStrings.medicineAdded), findsOneWidget);
      expect(find.text('Vitamin D'), findsOneWidget);
    });

    testWidgets('API failure keeps the form and shows the reason', (tester) async {
      tallPhone(tester);
      final meds = FakeMedicationRepository()
        ..writeError = const ApiException(isNetwork: true);
      await tester.pumpWidget(harness(meds, initial: AppRoutes.addMedicine));
      await tester.pumpAndSettle();

      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'Vitamin D');
      await tester.enterText(fields.at(1), '1000 IU');
      await tester.tap(find.text('Add time'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.tap(saveButton(HealthStrings.saveMedicine));
      await tester.pumpAndSettle();

      expect(find.text(AppStrings.errNetwork), findsOneWidget);
      expect(find.text(HealthStrings.medicineAdded), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsNothing); // not stuck loading
      expect(find.widgetWithText(AppButton, HealthStrings.saveMedicine), findsOneWidget);
    });
  });

  group('Edit medicine', () {
    testWidgets('opens pre-filled with the saved values', (tester) async {
      tallPhone(tester);
      final meds = FakeMedicationRepository(meds: [
        sampleMedication(id: 'm1', name: 'Metformin', times: ['08:00', '20:00']),
      ]);
      await tester.pumpWidget(harness(meds, initial: '/medicines/m1/edit'));
      await tester.pumpAndSettle();

      expect(find.text(HealthStrings.editMedicine), findsOneWidget);
      expect(find.text('Metformin'), findsOneWidget); // name field
      expect(find.text('500 mg'), findsOneWidget);
      expect(find.text('8:00 AM'), findsOneWidget);
      expect(find.text('8:00 PM'), findsOneWidget);
      expect(find.text('With food'), findsOneWidget);
    });

    testWidgets('saving sends the changes to the API', (tester) async {
      tallPhone(tester);
      final meds = FakeMedicationRepository(
          meds: [sampleMedication(id: 'm1', name: 'Metformin')]);
      await tester.pumpWidget(harness(meds, initial: '/medicines/m1/edit'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField).at(0), 'Metformin XR');
      await tester.enterText(find.byType(TextFormField).at(4), ''); // clear instructions
      await tester.tap(saveButton(HealthStrings.saveChanges));
      await tester.pumpAndSettle();

      expect(meds.updated, hasLength(1));
      final (id, sent) = meds.updated.single;
      expect(id, 'm1');
      expect(sent.name, 'Metformin XR');
      expect(sent.times, ['08:00', '20:00']);
      expect(sent.toUpdateJson()['instructions'], isNull); // cleared on the server
      expect(meds.created, isEmpty);
    });

    testWidgets('a medicine removed elsewhere shows an error, not a crash',
        (tester) async {
      tallPhone(tester);
      final meds = FakeMedicationRepository(); // m9 does not exist
      await tester.pumpWidget(harness(meds, initial: '/medicines/m9/edit'));
      await tester.pumpAndSettle();
      expect(find.text(HealthStrings.retry), findsOneWidget);
    });
  });

  group('Details: edit & delete', () {
    testWidgets('Edit button opens the edit form', (tester) async {
      tallPhone(tester);
      final meds = FakeMedicationRepository(meds: [sampleMedication(id: 'm1')]);
      await tester.pumpWidget(harness(meds, initial: '/medicines/m1'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, HealthStrings.editMedicine));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(AppButton, HealthStrings.saveChanges), findsOneWidget);
    });

    testWidgets('delete asks for confirmation, then removes it', (tester) async {
      tallPhone(tester);
      final meds = FakeMedicationRepository(meds: [sampleMedication(id: 'm1')]);
      await tester.pumpWidget(harness(meds));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Metformin'));
      await tester.pumpAndSettle();

      await tester.tap(find.text(HealthStrings.deleteMedicine));
      await tester.pumpAndSettle();
      expect(meds.deleted, isEmpty); // not yet - confirmation first
      await tester.tap(find.text(HealthStrings.delete));
      await tester.pumpAndSettle();

      expect(meds.deleted, ['m1']);
      expect(find.text(HealthStrings.medicineDeleted), findsOneWidget);
      expect(find.text(HealthStrings.noMedicines), findsOneWidget); // list refreshed
    });

    testWidgets('cancelling the confirmation deletes nothing', (tester) async {
      tallPhone(tester);
      final meds = FakeMedicationRepository(meds: [sampleMedication(id: 'm1')]);
      await tester.pumpWidget(harness(meds, initial: '/medicines/m1'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(HealthStrings.deleteMedicine));
      await tester.pumpAndSettle();
      await tester.tap(find.text(HealthStrings.cancel));
      await tester.pumpAndSettle();
      expect(meds.deleted, isEmpty);
    });

    testWidgets('a failed delete shows the error and keeps the medicine',
        (tester) async {
      tallPhone(tester);
      final meds = FakeMedicationRepository(meds: [sampleMedication(id: 'm1')])
        ..writeError = const ApiException(statusCode: 500);
      await tester.pumpWidget(harness(meds, initial: '/medicines/m1'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(HealthStrings.deleteMedicine));
      await tester.pumpAndSettle();
      await tester.tap(find.text(HealthStrings.delete));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.errServer), findsOneWidget);
      expect(find.text(HealthStrings.medicineDetails), findsOneWidget);
    });
  });
}

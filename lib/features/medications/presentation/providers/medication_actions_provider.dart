import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/api_error_message.dart';
import '../../../dashboard/presentation/providers/dashboard_provider.dart';
import '../../domain/medication.dart';
import 'medication_provider.dart';

class MedicationActionState {
  const MedicationActionState({this.isSaving = false, this.errorMessage});
  final bool isSaving;
  final String? errorMessage;
}

final medicationActionsProvider =
    NotifierProvider<MedicationActions, MedicationActionState>(
      MedicationActions.new,
    );

/// All medicine WRITE operations (add / edit / stock / delete) go through here:
///  * one request at a time (blocks double-taps),
///  * a readable error message instead of raw exceptions,
///  * after success every screen that shows medicine data is refreshed,
///    including the Dashboard summary.
class MedicationActions extends Notifier<MedicationActionState> {
  @override
  MedicationActionState build() => const MedicationActionState();

  void clearError() {
    if (state.errorMessage != null) state = const MedicationActionState();
  }

  Future<bool> create(NewMedication m) =>
      _run(() => ref.read(medicationRepositoryProvider).create(m));

  Future<bool> update(String id, NewMedication m) =>
      _run(() => ref.read(medicationRepositoryProvider).update(id, m));

  Future<bool> updateStock(String id, num stock) =>
      _run(() => ref.read(medicationRepositoryProvider).updateStock(id, stock));

  Future<bool> delete(String id) =>
      _run(() => ref.read(medicationRepositoryProvider).delete(id));

  Future<bool> _run(Future<Object?> Function() operation) async {
    if (state.isSaving) return false;
    state = const MedicationActionState(isSaving: true);
    try {
      await operation();
      ref.read(healthDataRefresherProvider)();
      state = const MedicationActionState();
      return true;
    } catch (e) {
      state = MedicationActionState(errorMessage: describeApiError(e));
      return false;
    }
  }
}

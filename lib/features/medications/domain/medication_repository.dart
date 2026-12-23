import 'medication.dart';

abstract interface class MedicationRepository {
  Future<List<Medication>> list();
  Future<Medication> get(String id);
  Future<Medication> create(NewMedication medication);

  /// Edits an existing medicine (all form fields).
  Future<Medication> update(String id, NewMedication medication);

  Future<Medication> updateStock(String id, num stockQuantity);
  Future<void> delete(String id);

  /// Sets today's dose to taken / skipped / pending (undo).
  Future<DoseItem> setDoseStatus(String scheduleId, DoseStatus status);
}

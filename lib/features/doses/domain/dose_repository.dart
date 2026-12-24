import '../../medications/domain/medication.dart';
import 'adherence_history.dart';

/// Schedule, history and pause/resume calls. Marking a dose taken or skipped
/// stays in MedicationRepository.setDoseStatus.
abstract interface class DoseRepository {
  Future<List<DoseItem>> today();
  Future<List<DoseItem>> upcoming({required int hours});
  Future<List<DoseItem>> history({
    required DateTime start,
    required DateTime end,
  });
  Future<AdherenceHistory> adherence({required int days});
  Future<void> snooze(String scheduleId, int minutes);
  Future<List<Medication>> pausedMedicines();
  Future<void> setActive(String medicationId, bool active);
}

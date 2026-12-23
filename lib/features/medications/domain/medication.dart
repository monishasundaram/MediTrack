import '../../../core/utils/date_format.dart';

enum DoseStatus {
  pending,
  taken,
  skipped,
  missed;

  static DoseStatus parse(Object? v) => DoseStatus.values.firstWhere(
        (s) => s.name == v,
        orElse: () => DoseStatus.pending,
      );
}

enum MedicationForm {
  tablet,
  capsule,
  syrup,
  injection,
  drops,
  other;

  String get label => name[0].toUpperCase() + name.substring(1);

  static MedicationForm parse(Object? v) => MedicationForm.values.firstWhere(
        (f) => f.name == v,
        orElse: () => MedicationForm.other,
      );
}

/// One scheduled intake of a medicine today.
class DoseItem {
  const DoseItem({
    required this.scheduleId,
    required this.medicationId,
    required this.medicationName,
    required this.dosage,
    required this.form,
    required this.time,
    required this.status,
    this.scheduledDate,
    this.period,
    this.recordedAt,
    this.snoozedUntil,
    this.snoozeCount = 0,
  });

  final String scheduleId;
  final String medicationId;
  final String medicationName;
  final String dosage;
  final MedicationForm form;
  final String time; // "HH:MM"
  final DoseStatus status;
  final DateTime? scheduledDate;
  final String? period; // morning / afternoon / evening / night
  final DateTime? recordedAt; // UTC instant
  final DateTime? snoozedUntil; // UTC instant
  final int snoozeCount;

  static DateTime? _date(Object? v) => v == null ? null : DateTime.parse(v as String);

  factory DoseItem.fromJson(Map<String, dynamic> j) => DoseItem(
        scheduleId: j['schedule_id'] as String,
        medicationId: j['medication_id'] as String,
        medicationName: j['medication_name'] as String,
        dosage: j['dosage'] as String,
        form: MedicationForm.parse(j['form']),
        time: j['time'] as String,
        status: DoseStatus.parse(j['status']),
        scheduledDate: _date(j['scheduled_date']),
        period: j['period'] as String?,
        recordedAt: _date(j['recorded_at']),
        snoozedUntil: _date(j['snoozed_until']),
        snoozeCount: j['snooze_count'] as int? ?? 0,
      );
}

class Medication {
  const Medication({
    required this.id,
    required this.name,
    required this.dosage,
    required this.form,
    required this.times,
    required this.stockQuantity,
    required this.lowStockThreshold,
    required this.startDate,
    this.instructions,
    this.endDate,
    this.stockUnit = 'units',
    this.unitsPerDose = 1,
  });

  final String id;
  final String name;
  final String dosage;
  final MedicationForm form;
  final String? instructions;
  final List<String> times; // "HH:MM"
  final num stockQuantity;
  final num lowStockThreshold;
  final String stockUnit;
  final num unitsPerDose;
  final DateTime startDate;
  final DateTime? endDate;

  bool get isLowStock => stockQuantity <= lowStockThreshold;

  factory Medication.fromJson(Map<String, dynamic> j) => Medication(
        id: j['id'] as String,
        name: j['name'] as String,
        dosage: j['dosage'] as String,
        form: MedicationForm.parse(j['form']),
        instructions: j['instructions'] as String?,
        times: [
          for (final s in (j['schedules'] as List))
            (s as Map)['time_of_day'] as String,
        ],
        stockQuantity: j['stock_quantity'] as num,
        lowStockThreshold: j['low_stock_threshold'] as num,
        stockUnit: j['stock_unit'] as String? ?? 'units',
        unitsPerDose: j['units_per_dose'] as num? ?? 1,
        startDate: DateTime.parse(j['start_date'] as String),
        endDate: j['end_date'] == null
            ? null
            : DateTime.parse(j['end_date'] as String),
      );
}

class NewMedication {
  const NewMedication({
    required this.name,
    required this.dosage,
    required this.form,
    required this.times,
    required this.stockQuantity,
    required this.lowStockThreshold,
    this.instructions,
    this.endDate,
    this.stockUnit,
    this.unitsPerDose,
    this.keepStock = false,
  });

  final String name;
  final String dosage;
  final MedicationForm form;
  final List<String> times;
  final num stockQuantity;
  final num lowStockThreshold;
  final String? stockUnit; // null: the server follows the form
  final num? unitsPerDose;

  /// Editing without touching the stock field: do not send it, so a dose
  /// recorded in the meantime is not overwritten.
  final bool keepStock;
  final String? instructions;
  final DateTime? endDate;

  Map<String, dynamic> toJson() => {
        'name': name,
        'dosage': dosage,
        'form': form.name,
        'times': times,
        'stock_quantity': stockQuantity,
        'low_stock_threshold': lowStockThreshold,
        'stock_unit': ?stockUnit,
        'units_per_dose': ?unitsPerDose,
        if (instructions != null && instructions!.isNotEmpty)
          'instructions': instructions,
        if (endDate != null) 'end_date': isoDate(endDate!),
      };

  /// Body for PATCH (edit). Optional fields are sent as explicit nulls when
  /// empty so that clearing them in the form clears them on the server too.
  Map<String, dynamic> toUpdateJson() => {
        'name': name,
        'dosage': dosage,
        'form': form.name,
        'times': times,
        if (!keepStock) 'stock_quantity': stockQuantity,
        'low_stock_threshold': lowStockThreshold,
        'stock_unit': ?stockUnit,
        'units_per_dose': ?unitsPerDose,
        'instructions':
            (instructions == null || instructions!.isEmpty) ? null : instructions,
        'end_date': endDate == null ? null : isoDate(endDate!),
      };
}

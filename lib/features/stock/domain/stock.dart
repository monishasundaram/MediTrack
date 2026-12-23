/// Stock and refill data as the server calculates it. The app never works out
/// consumption or run-out dates itself.
enum StockStatus {
  out,
  nearlyFinished,
  low,
  ok;

  static StockStatus parse(Object? v) => switch (v) {
        'out' => out,
        'nearly_finished' => nearlyFinished,
        'low' => low,
        _ => ok,
      };

  String get label => switch (this) {
        out => 'Out of stock',
        nearlyFinished => 'Nearly finished',
        low => 'Low',
        ok => 'In stock',
      };
}

const stockUnits = ['tablets', 'capsules', 'ml', 'drops', 'bottles', 'units'];

DateTime? _date(Object? v) => v == null ? null : DateTime.parse(v as String);

class NearestRunOut {
  const NearestRunOut({required this.medicationId, required this.name, required this.date});
  final String medicationId;
  final String name;
  final DateTime date;

  factory NearestRunOut.fromJson(Map<String, dynamic> j) => NearestRunOut(
        medicationId: j['medication_id'] as String,
        name: j['name'] as String,
        date: DateTime.parse(j['run_out_date'] as String),
      );
}

class StockItem {
  const StockItem({
    required this.medicationId,
    required this.name,
    required this.dosage,
    required this.isActive,
    required this.quantity,
    required this.unit,
    required this.unitsPerDose,
    required this.threshold,
    required this.status,
    required this.deductsAutomatically,
    required this.estimateStatus,
    required this.reminderEnabled,
    this.dailyConsumption,
    this.runOutDate,
    this.daysLeft,
    this.reminderTime,
  });

  final String medicationId;
  final String name;
  final String dosage;
  final bool isActive;
  final num quantity;
  final String unit;
  final num unitsPerDose;
  final num threshold;
  final StockStatus status;
  final bool deductsAutomatically;

  /// ok, covers_course, long, not_tracked, paused, ended or no_schedule.
  final String estimateStatus;
  final num? dailyConsumption;
  final DateTime? runOutDate;
  final int? daysLeft;
  final bool reminderEnabled;
  final String? reminderTime; // "HH:MM"

  bool get needsAttention => isActive && status != StockStatus.ok;

  factory StockItem.fromJson(Map<String, dynamic> j) => StockItem(
        medicationId: j['medication_id'] as String,
        name: j['name'] as String,
        dosage: j['dosage'] as String,
        isActive: j['is_active'] as bool,
        quantity: j['stock_quantity'] as num,
        unit: j['stock_unit'] as String,
        unitsPerDose: j['units_per_dose'] as num,
        threshold: j['low_stock_threshold'] as num,
        status: StockStatus.parse(j['status']),
        deductsAutomatically: j['deducts_automatically'] as bool,
        estimateStatus: j['estimate_status'] as String,
        dailyConsumption: j['daily_consumption'] as num?,
        runOutDate: _date(j['run_out_date']),
        daysLeft: j['days_left'] as int?,
        reminderEnabled: j['refill_reminder_enabled'] as bool,
        reminderTime: j['refill_reminder_time'] as String?,
      );
}

class StockDetail {
  const StockDetail({
    required this.item,
    required this.totalPurchased,
    required this.refillCount,
    this.lastUpdatedAt,
  });

  final StockItem item;
  final num totalPurchased; // opening stock + recorded refills
  final int refillCount;
  final DateTime? lastUpdatedAt; // UTC instant

  factory StockDetail.fromJson(Map<String, dynamic> j) => StockDetail(
        item: StockItem.fromJson(j),
        totalPurchased: j['total_purchased'] as num,
        refillCount: j['refill_count'] as int,
        lastUpdatedAt: _date(j['last_updated_at']),
      );
}

class StockOverview {
  const StockOverview({required this.items, this.nearestRunOut});
  final List<StockItem> items;
  final NearestRunOut? nearestRunOut;

  factory StockOverview.fromJson(Map<String, dynamic> j) => StockOverview(
        items: [
          for (final e in j['items'] as List)
            StockItem.fromJson(Map<String, dynamic>.from(e as Map)),
        ],
        nearestRunOut: j['nearest_run_out'] == null
            ? null
            : NearestRunOut.fromJson(
                Map<String, dynamic>.from(j['nearest_run_out'] as Map)),
      );
}

/// Only the fields that are set are sent, so an untouched quantity can never
/// overwrite a dose that was recorded in the meantime.
class StockChange {
  const StockChange({
    this.quantity,
    this.note,
    this.threshold,
    this.unit,
    this.unitsPerDose,
    this.reminderEnabled,
    this.reminderTime,
    this.clearReminderTime = false,
  });

  final num? quantity;
  final String? note;
  final num? threshold;
  final String? unit;
  final num? unitsPerDose;
  final bool? reminderEnabled;
  final String? reminderTime;
  final bool clearReminderTime;

  bool get isEmpty =>
      quantity == null &&
      threshold == null &&
      unit == null &&
      unitsPerDose == null &&
      reminderEnabled == null &&
      reminderTime == null &&
      !clearReminderTime;

  Map<String, dynamic> toJson() => {
        'stock_quantity': ?quantity,
        if (note != null && note!.isNotEmpty) 'note': note,
        'low_stock_threshold': ?threshold,
        'stock_unit': ?unit,
        'units_per_dose': ?unitsPerDose,
        'refill_reminder_enabled': ?reminderEnabled,
        if (reminderTime != null || clearReminderTime)
          'refill_reminder_time': reminderTime,
      };
}

class Refill {
  const Refill({required this.id, required this.quantity, required this.date, this.notes});
  final String id;
  final num quantity;
  final DateTime date;
  final String? notes;

  factory Refill.fromJson(Map<String, dynamic> j) => Refill(
        id: j['id'] as String,
        quantity: j['quantity'] as num,
        date: DateTime.parse(j['refill_date'] as String),
        notes: j['notes'] as String?,
      );
}

class StockEntry {
  const StockEntry({
    required this.id,
    required this.kind,
    required this.change,
    required this.balanceAfter,
    required this.createdAt,
    this.note,
  });

  final String id;
  final String kind;
  final num change;
  final num balanceAfter;
  final DateTime createdAt; // UTC instant
  final String? note;

  String get label => switch (kind) {
        'opening' => 'Opening stock',
        'dose' => 'Dose taken',
        'dose_reversal' => 'Dose undone',
        'refill' => 'Refill',
        'refill_edit' => 'Refill edited',
        'refill_delete' => 'Refill deleted',
        _ => 'Manual correction',
      };

  factory StockEntry.fromJson(Map<String, dynamic> j) => StockEntry(
        id: j['id'] as String,
        kind: j['kind'] as String,
        change: j['change'] as num,
        balanceAfter: j['balance_after'] as num,
        createdAt: DateTime.parse(j['created_at'] as String),
        note: j['note'] as String?,
      );
}

class RefillAlert {
  const RefillAlert({
    required this.medicationId,
    required this.name,
    required this.quantity,
    required this.unit,
    required this.alertAt,
  });

  final String medicationId;
  final String name;
  final num quantity;
  final String unit;
  final DateTime alertAt; // UTC instant

  factory RefillAlert.fromJson(Map<String, dynamic> j) => RefillAlert(
        medicationId: j['medication_id'] as String,
        name: j['name'] as String,
        quantity: j['stock_quantity'] as num,
        unit: j['stock_unit'] as String,
        alertAt: DateTime.parse(j['alert_at'] as String),
      );
}

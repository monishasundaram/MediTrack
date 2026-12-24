import '../../appointments/domain/appointment.dart';
import '../../medications/domain/medication.dart';
import '../../stock/domain/stock.dart';

class Adherence {
  const Adherence({
    required this.total,
    required this.taken,
    required this.skipped,
    required this.missed,
    required this.pending,
    required this.percent,
  });

  final int total;
  final int taken;
  final int skipped;
  final int missed;
  final int pending;
  final int percent;

  factory Adherence.fromJson(Map<String, dynamic> j) => Adherence(
        total: j['total'] as int,
        taken: j['taken'] as int,
        skipped: j['skipped'] as int,
        missed: j['missed'] as int,
        pending: j['pending'] as int,
        percent: j['percent'] as int,
      );
}

class LowStockItem {
  const LowStockItem({
    required this.medicationId,
    required this.name,
    required this.dosage,
    required this.stockQuantity,
    required this.lowStockThreshold,
    this.runOutDate,
  });

  final String medicationId;
  final String name;
  final String dosage;
  final num stockQuantity;
  final num lowStockThreshold;
  final DateTime? runOutDate;

  factory LowStockItem.fromJson(Map<String, dynamic> j) => LowStockItem(
        medicationId: j['medication_id'] as String,
        name: j['name'] as String,
        dosage: j['dosage'] as String,
        stockQuantity: j['stock_quantity'] as num,
        lowStockThreshold: j['low_stock_threshold'] as num,
        runOutDate: j['run_out_date'] == null
            ? null
            : DateTime.parse(j['run_out_date'] as String),
      );
}

class DashboardSummary {
  const DashboardSummary({
    required this.userName,
    required this.date,
    required this.adherence,
    required this.nextDose,
    required this.today,
    required this.lowStock,
    required this.appointments,
    required this.unreadNotifications,
    this.nearestRunOut,
    this.upcomingAppointmentCount = 0,
  });

  final String userName;
  final DateTime date;
  final Adherence adherence;
  final DoseItem? nextDose;
  final List<DoseItem> today;
  final List<LowStockItem> lowStock;
  final NearestRunOut? nearestRunOut;
  final int upcomingAppointmentCount;
  final List<Appointment> appointments;
  final int unreadNotifications;

  factory DashboardSummary.fromJson(Map<String, dynamic> j) {
    Map<String, dynamic> m(Object? e) => Map<String, dynamic>.from(e as Map);
    return DashboardSummary(
      userName: m(j['user'])['full_name'] as String,
      date: DateTime.parse(j['date'] as String),
      adherence: Adherence.fromJson(m(j['adherence'])),
      nextDose: j['next_dose'] == null ? null : DoseItem.fromJson(m(j['next_dose'])),
      today: [for (final e in j['today'] as List) DoseItem.fromJson(m(e))],
      lowStock: [for (final e in j['low_stock'] as List) LowStockItem.fromJson(m(e))],
      nearestRunOut: j['nearest_run_out'] == null
          ? null
          : NearestRunOut.fromJson(m(j['nearest_run_out'])),
      appointments: [
        for (final e in j['upcoming_appointments'] as List) Appointment.fromJson(m(e)),
      ],
      unreadNotifications: j['unread_notifications'] as int,
      upcomingAppointmentCount: j['upcoming_appointment_count'] as int? ?? 0,
    );
  }
}

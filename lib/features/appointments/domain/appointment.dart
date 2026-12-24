enum AppointmentType {
  general('general', 'General consultation'),
  followUp('follow_up', 'Follow-up'),
  dental('dental', 'Dental'),
  eye('eye', 'Eye checkup'),
  labTest('lab_test', 'Laboratory test'),
  specialist('specialist', 'Specialist consultation'),
  other('other', 'Other');

  const AppointmentType(this.wire, this.label);
  final String wire;
  final String label;

  static AppointmentType parse(Object? v) =>
      values.firstWhere((t) => t.wire == v, orElse: () => other);
}

enum AppointmentStatus {
  scheduled('Scheduled'),
  completed('Completed'),
  cancelled('Cancelled');

  const AppointmentStatus(this.label);
  final String label;

  static AppointmentStatus parse(Object? v) =>
      values.firstWhere((s) => s.name == v, orElse: () => scheduled);
}

/// Reminder choices, in minutes before the visit.
const reminderChoices = <int, String>{
  1440: '24 hours before',
  60: '1 hour before',
  30: '30 minutes before',
};

class Appointment {
  const Appointment({
    required this.id,
    required this.title,
    required this.startsAt,
    this.doctorName,
    this.location,
    this.notes,
    this.speciality,
    this.reason,
    this.type = AppointmentType.other,
    this.status = AppointmentStatus.scheduled,
    this.contactNumber,
    this.reminderMinutes = const [],
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String title;
  final DateTime startsAt; // local time
  final String? doctorName;
  final String? location; // hospital or clinic
  final String? notes;
  final String? speciality;
  final String? reason;
  final AppointmentType type;
  final AppointmentStatus status;
  final String? contactNumber;
  final List<int> reminderMinutes;
  final DateTime? createdAt; // local time
  final DateTime? updatedAt; // local time

  static DateTime? _local(Object? v) =>
      v == null ? null : DateTime.parse(v as String).toLocal();

  factory Appointment.fromJson(Map<String, dynamic> j) => Appointment(
        id: j['id'] as String,
        title: j['title'] as String,
        doctorName: j['doctor_name'] as String?,
        location: j['location'] as String?,
        notes: j['notes'] as String?,
        speciality: j['speciality'] as String?,
        reason: j['reason'] as String?,
        type: AppointmentType.parse(j['appointment_type']),
        status: AppointmentStatus.parse(j['status']),
        contactNumber: j['contact_number'] as String?,
        reminderMinutes: [
          for (final m in (j['reminder_minutes'] as List? ?? const [])) m as int,
        ],
        startsAt: DateTime.parse(j['starts_at'] as String).toLocal(),
        createdAt: _local(j['created_at']),
        updatedAt: _local(j['updated_at']),
      );
}

/// The form's values, for both creating and editing.
class NewAppointment {
  const NewAppointment({
    required this.title,
    required this.startsAt,
    this.doctorName,
    this.location,
    this.notes,
    this.speciality,
    this.reason,
    this.type = AppointmentType.general,
    this.contactNumber,
    this.reminderMinutes = const [],
    this.keepTime = false,
  });

  final String title;
  final DateTime startsAt; // local time
  final String? doctorName;
  final String? location;
  final String? notes;
  final String? speciality;
  final String? reason;
  final AppointmentType type;
  final String? contactNumber;
  final List<int> reminderMinutes;

  /// Editing without changing date or time: do not send it, so a past visit
  /// can still be annotated.
  final bool keepTime;

  static String? _orNull(String? v) => (v == null || v.isEmpty) ? null : v;

  Map<String, dynamic> toJson() => {
        'title': title,
        // Sent in UTC with a "Z" so the server always has an unambiguous time.
        'starts_at': startsAt.toUtc().toIso8601String(),
        'doctor_name': doctorName,
        'location': location,
        'speciality': speciality,
        'reason': reason,
        'appointment_type': type.wire,
        'notes': _orNull(notes),
        'contact_number': _orNull(contactNumber),
        'reminder_minutes': reminderMinutes,
      };

  Map<String, dynamic> toUpdateJson() =>
      toJson()..removeWhere((key, _) => keepTime && key == 'starts_at');
}

enum AppointmentView { all, upcoming, history }

/// What the list screens ask the server for. Filtering happens server-side.
class AppointmentFilter {
  const AppointmentFilter({
    this.view = AppointmentView.all,
    this.status,
    this.type,
    this.speciality,
    this.doctor = '',
    this.from,
    this.to,
  });

  final AppointmentView view;
  final AppointmentStatus? status;
  final AppointmentType? type;
  final String? speciality;
  final String doctor;
  final DateTime? from;
  final DateTime? to;

  bool get isFiltering =>
      status != null ||
      type != null ||
      speciality != null ||
      doctor.isNotEmpty ||
      from != null;

  static String _day(DateTime d) => d.toIso8601String().substring(0, 10);

  Map<String, dynamic> toQuery() => {
        'status': ?status?.name,
        'type': ?type?.wire,
        'speciality': ?speciality,
        if (doctor.isNotEmpty) 'doctor': doctor,
        if (from != null) 'date_from': _day(from!),
        if (to != null) 'date_to': _day(to!),
      };

  @override
  bool operator ==(Object other) =>
      other is AppointmentFilter &&
      other.view == view &&
      other.status == status &&
      other.type == type &&
      other.speciality == speciality &&
      other.doctor == doctor &&
      other.from == from &&
      other.to == to;

  @override
  int get hashCode =>
      Object.hash(view, status, type, speciality, doctor, from, to);
}

class AppointmentPage {
  const AppointmentPage({required this.items, required this.total});
  final List<Appointment> items;
  final int total;
}

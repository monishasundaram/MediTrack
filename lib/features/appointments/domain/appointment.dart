class Appointment {
  const Appointment({
    required this.id,
    required this.title,
    required this.startsAt,
    this.doctorName,
    this.location,
    this.notes,
  });

  final String id;
  final String title;
  final DateTime startsAt; // local time
  final String? doctorName;
  final String? location;
  final String? notes;

  factory Appointment.fromJson(Map<String, dynamic> j) => Appointment(
        id: j['id'] as String,
        title: j['title'] as String,
        doctorName: j['doctor_name'] as String?,
        location: j['location'] as String?,
        notes: j['notes'] as String?,
        startsAt: DateTime.parse(j['starts_at'] as String).toLocal(),
      );
}

class NewAppointment {
  const NewAppointment({
    required this.title,
    required this.startsAt,
    this.doctorName,
    this.location,
    this.notes,
  });

  final String title;
  final DateTime startsAt; // local time
  final String? doctorName;
  final String? location;
  final String? notes;

  Map<String, dynamic> toJson() => {
        'title': title,
        // Sent in UTC with a "Z" so the server always has an unambiguous time.
        'starts_at': startsAt.toUtc().toIso8601String(),
        if (doctorName != null && doctorName!.isNotEmpty) 'doctor_name': doctorName,
        if (location != null && location!.isNotEmpty) 'location': location,
        if (notes != null && notes!.isNotEmpty) 'notes': notes,
      };
}

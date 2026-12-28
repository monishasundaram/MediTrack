import 'dart:math';

import '../../../core/utils/date_format.dart';

class EmergencyContact {
  const EmergencyContact({
    required this.id,
    required this.name,
    required this.phone,
    this.relationship,
    this.isPrimary = false,
    this.receivesAlerts = true,
  });

  /// Empty for a contact that has not been saved yet.
  final String id;
  final String name;
  final String phone;
  final String? relationship;
  final bool isPrimary;
  final bool receivesAlerts;

  factory EmergencyContact.fromJson(Map<String, dynamic> j) => EmergencyContact(
    id: j['id'] as String,
    name: j['contact_name'] as String,
    phone: j['phone_number'] as String,
    relationship: j['relationship'] as String?,
    isPrimary: j['is_primary'] as bool,
    receivesAlerts: j['is_active'] as bool,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'contact_name': name,
    'phone_number': phone,
    'relationship': relationship,
    'is_primary': isPrimary,
    'is_active': receivesAlerts,
  };

  EmergencyContact asPrimary() => EmergencyContact(
    id: id,
    name: name,
    phone: phone,
    relationship: relationship,
    isPrimary: true,
    receivesAlerts: receivesAlerts,
  );
}

class LocationFix {
  const LocationFix({
    required this.latitude,
    required this.longitude,
    required this.timestamp,
    this.isLastKnown = false,
  });

  final double latitude;
  final double longitude;
  final DateTime timestamp;
  final bool isLastKnown;

  String get coordinates =>
      '${latitude.toStringAsFixed(5)}, ${longitude.toStringAsFixed(5)}';

  String get mapsLink =>
      'https://www.google.com/maps?q='
      '${latitude.toStringAsFixed(6)},${longitude.toStringAsFixed(6)}';
}

enum LocationProblem {
  denied('Location permission was not given.'),
  deniedForever('Location permission is blocked for MediTrack.'),
  serviceOff('Location (GPS) is turned off.'),
  timeout('Finding your location took too long.'),
  unavailable('Your location is not available.');

  const LocationProblem(this.message);
  final String message;
}

/// A fix, a problem, or both (an older fix used after a timeout).
class LocationResult {
  const LocationResult({this.fix, this.problem});
  final LocationFix? fix;
  final LocationProblem? problem;
}

enum AlertType {
  sms('sms', 'Emergency SMS'),
  call('call', 'Emergency call'),
  locationShare('location_share', 'Location share');

  const AlertType(this.code, this.label);
  final String code;
  final String label;

  static AlertType parse(String code) =>
      values.firstWhere((v) => v.code == code, orElse: () => sms);
}

/// None of these means a message was delivered or a call connected.
enum AlertStatus {
  prepared('prepared', 'Prepared'),
  userConfirmed('user_confirmed', 'Confirmed by you'),
  smsComposerOpened('sms_composer_opened', 'SMS app opened'),
  callDialerOpened('call_dialer_opened', 'Dialer opened'),
  cancelled('cancelled', 'Cancelled'),
  failed('failed', 'Failed');

  const AlertStatus(this.code, this.label);
  final String code;
  final String label;

  static AlertStatus parse(String code) =>
      values.firstWhere((v) => v.code == code, orElse: () => prepared);
}

class Recipient {
  const Recipient(this.name, this.phone);
  final String name;
  final String phone;

  Map<String, dynamic> toJson() => {'name': name, 'phone': phone};
}

class AlertRecord {
  const AlertRecord({
    required this.id,
    required this.type,
    required this.status,
    required this.message,
    required this.createdAt,
    this.recipients = const [],
    this.fix,
    this.failureReason,
  });

  final String id;
  final AlertType type;
  final AlertStatus status;
  final String message;
  final DateTime createdAt;
  final List<Recipient> recipients;
  final LocationFix? fix;
  final String? failureReason;

  factory AlertRecord.fromJson(Map<String, dynamic> j) {
    final lat = j['latitude'] as num?;
    final lon = j['longitude'] as num?;
    final at = j['location_timestamp'] as String?;
    return AlertRecord(
      id: j['id'] as String,
      type: AlertType.parse(j['alert_type'] as String),
      status: AlertStatus.parse(j['status'] as String),
      message: j['message'] as String,
      createdAt: DateTime.parse(j['created_at'] as String).toLocal(),
      recipients: [
        for (final r in (j['recipients'] as List? ?? const []))
          Recipient((r as Map)['name'] as String, r['phone'] as String),
      ],
      fix: lat == null || lon == null
          ? null
          : LocationFix(
              latitude: lat.toDouble(),
              longitude: lon.toDouble(),
              timestamp: DateTime.parse(
                at ?? j['created_at'] as String,
              ).toLocal(),
            ),
      failureReason: j['failure_reason'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'alert_type': type.code,
    'status': status.code,
    'message': message,
    'created_at': createdAt.toUtc().toIso8601String(),
    'recipients': [for (final r in recipients) r.toJson()],
    'latitude': fix?.latitude,
    'longitude': fix?.longitude,
    'location_timestamp': fix?.timestamp.toUtc().toIso8601String(),
    'failure_reason': failureReason,
  };
}

/// Plain ASCII on purpose: one special character makes SMS segments shorter.
String buildEmergencyMessage(
  AlertType type, {
  String senderName = '',
  LocationFix? fix,
}) {
  final name = senderName.trim();
  final where = fix == null
      ? 'My location is not available.'
      : fix.isLastKnown
      ? 'My last known location (${formatClock(fix.timestamp.hour, fix.timestamp.minute)}): ${fix.mapsLink}'
      : 'My current location: ${fix.mapsLink}';
  final opening = type == AlertType.locationShare
      ? (name.isEmpty
            ? 'I am sharing my location with you.'
            : 'This is $name, sharing my location with you.')
      : 'EMERGENCY ALERT - ${name.isEmpty ? '' : 'This is $name. '}'
            'I may need immediate assistance. Please contact me as soon as possible.';
  return '$opening $where This alert was generated through MediTrack.';
}

Uri telUri(String number) => Uri(scheme: 'tel', path: number);

/// Built by hand: [Uri.queryParameters] would turn spaces into "+".
Uri smsUri(List<String> numbers, String body) =>
    Uri.parse('sms:${numbers.join(',')}?body=${Uri.encodeComponent(body)}');

String normalizePhone(String value) =>
    value.replaceAll(RegExp(r'[\s\-().]'), '');

String? validateContactPhone(String? value) =>
    RegExp(r'^\+?[0-9]{10,15}$').hasMatch(normalizePhone(value ?? ''))
    ? null
    : 'Enter a valid phone number (10-15 digits).';

String? validateContactName(String? value) =>
    (value ?? '').trim().length < 2 ? 'Enter the contact\'s name.' : null;

/// Random version 4 UUID, so a re-sent history record is stored only once.
String newAlertId() {
  final random = Random.secure();
  final bytes = List<int>.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
      '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}

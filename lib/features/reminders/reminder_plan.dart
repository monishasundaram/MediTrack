import 'dart:convert';

import '../../core/utils/date_format.dart';
import '../../core/utils/quantity.dart';
import '../medications/domain/medication.dart';
import '../stock/domain/stock.dart';

/// Android allows about 500 pending alarms per app; stay well below that.
const maxReminders = 200;

class Reminder {
  const Reminder({
    required this.id,
    required this.at,
    required this.title,
    required this.body,
    required this.payload,
  });

  final int id;
  final DateTime at; // phone's local time
  final String title;
  final String body;
  final String payload;
}

/// Same dose on the same day always gets the same id, so scheduling it again
/// replaces the old alarm instead of adding a second one. (FNV-1a, because
/// String.hashCode may change between app runs.)
int reminderId(String scheduleId, String date) {
  var hash = 0x811c9dc5;
  for (final unit in '$scheduleId|$date'.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x01000193) & 0xFFFFFFFF;
  }
  return hash & 0x7FFFFFFF;
}

String encodePayload(String scheduleId, String date) =>
    jsonEncode({'s': scheduleId, 'd': date});

({String scheduleId, String date})? decodePayload(String? payload) {
  if (payload == null) return null;
  try {
    final j = jsonDecode(payload);
    if (j is Map && j['s'] is String && j['d'] is String) {
      return (scheduleId: j['s'] as String, date: j['d'] as String);
    }
  } on FormatException {
    // not one of ours
  }
  return null;
}

String encodeRefillPayload(String medicationId) =>
    jsonEncode({'m': medicationId});

/// The medicine id of a tapped refill alert, or null for anything else.
String? decodeRefillPayload(String? payload) {
  if (payload == null) return null;
  try {
    final j = jsonDecode(payload);
    if (j is Map && j['m'] is String) return j['m'] as String;
  } on FormatException {
    // not one of ours
  }
  return null;
}

/// One alarm per low medicine, at the instant the server scheduled. The id
/// depends only on the medicine, so it can never be doubled.
List<Reminder> planRefillReminders(List<RefillAlert> alerts, DateTime now) => [
      for (final a in alerts)
        if (a.alertAt.toLocal().isAfter(now))
          Reminder(
            id: reminderId(a.medicationId, 'refill'),
            at: a.alertAt.toLocal(),
            title: 'Refill reminder: ${a.name}',
            body: '${formatQty(a.quantity)} ${a.unit} left. Time to refill.',
            payload: encodeRefillPayload(a.medicationId),
          ),
    ];

/// Turns the server's pending doses into alarms. Nothing here chooses a time:
/// it is the saved time, or the later time the user snoozed to.
List<Reminder> planReminders(List<DoseItem> doses, DateTime now) {
  final byId = <int, Reminder>{};
  for (final d in doses) {
    final day = d.scheduledDate;
    final parts = d.time.split(':');
    if (day == null || parts.length < 2 || d.status != DoseStatus.pending) {
      continue;
    }
    final hour = int.parse(parts[0]);
    final minute = int.parse(parts[1]);
    var at = DateTime(day.year, day.month, day.day, hour, minute);
    final snoozed = d.snoozedUntil?.toLocal();
    final isSnoozed = snoozed != null && snoozed.isAfter(at);
    if (isSnoozed) at = snoozed;
    if (!at.isAfter(now)) continue;

    final date = isoDate(day);
    final id = reminderId(d.scheduleId, date);
    byId[id] = Reminder(
      id: id,
      at: at,
      title: 'Medicine reminder: ${d.medicationName}',
      body: '${d.dosage} · scheduled for ${formatClock(hour, minute)}'
          '${isSnoozed ? ' (snoozed)' : ''}',
      payload: encodePayload(d.scheduleId, date),
    );
  }
  final all = byId.values.toList()..sort((a, b) => a.at.compareTo(b.at));
  return all.take(maxReminders).toList();
}

const _weekdays = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];
const _months = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

String formatLongDate(DateTime d) =>
    '${_weekdays[d.weekday - 1]}, ${d.day} ${_months[d.month - 1]}';

String formatShortDate(DateTime d) =>
    '${_weekdays[d.weekday - 1].substring(0, 3)}, ${d.day} ${_months[d.month - 1].substring(0, 3)}';

String formatFullDate(DateTime d) =>
    '${d.day} ${_months[d.month - 1].substring(0, 3)} ${d.year}';

String formatClock(int hour, int minute) {
  final h12 = hour % 12 == 0 ? 12 : hour % 12;
  final period = hour < 12 ? 'AM' : 'PM';
  return '$h12:${minute.toString().padLeft(2, '0')} $period';
}

/// "08:00" -> "8:00 AM"
String formatHhmm(String hhmm) {
  final parts = hhmm.split(':');
  if (parts.length < 2) return hhmm;
  return formatClock(int.tryParse(parts[0]) ?? 0, int.tryParse(parts[1]) ?? 0);
}

String formatDateTime(DateTime d) =>
    '${formatShortDate(d)} · ${formatClock(d.hour, d.minute)}';

String twoDigits(int n) => n.toString().padLeft(2, '0');

/// yyyy-mm-dd for API payloads.
String isoDate(DateTime d) =>
    '${d.year}-${twoDigits(d.month)}-${twoDigits(d.day)}';

String greetingFor(DateTime now) {
  if (now.hour < 12) return 'Good morning';
  if (now.hour < 17) return 'Good afternoon';
  return 'Good evening';
}

String firstName(String fullName) {
  final t = fullName.trim();
  return t.isEmpty ? '' : t.split(RegExp(r'\s+')).first;
}

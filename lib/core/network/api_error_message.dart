import '../constants/app_strings.dart';
import 'api_client.dart';

/// Turns any error into text that is safe and understandable for the user.
String describeApiError(Object error) {
  if (error is ApiException) {
    if (error.code == 'not_configured') return AppStrings.errNotConfigured;
    if (error.isNetwork) return AppStrings.errNetwork;
    final dose = switch (error.code) {
      'dose_already_recorded' =>
        'This dose is already marked as taken or skipped.',
      'dose_missed' =>
        'This dose is past its reminder window and cannot be snoozed.',
      'not_scheduled_today' => 'This medicine is not scheduled for today.',
      'snooze_too_late' =>
        'A reminder can only be snoozed within the same day.',
      'unsupported_file_type' => 'Only PDF, JPG and PNG files are allowed.',
      'file_content_mismatch' =>
        'This file is damaged or is not really that type.',
      'empty_file' => 'The file is empty.',
      'file_too_large' => 'The file is larger than 10 MB.',
      'file_missing' =>
        'The stored file is missing. Delete this entry and upload it again.',
      'storage_unavailable' => 'The file could not be reached. Try again.',
      'refill_in_use' =>
        'Part of this refill is already used. Correct the current stock first.',
      'stock_limit' => 'Stock cannot be more than 100000.',
      'duplicate_appointment' => 'This appointment has already been saved.',
      'appointment_not_due' =>
        'A visit can be marked completed only on or after its day.',
      _ => null,
    };
    if (dose != null) return dose;
    final s = error.statusCode ?? 0;
    if (s == 404) {
      return 'We could not find that item. It may have been removed.';
    }
    if (s == 422 || s == 400) return AppStrings.errInvalidInput;
    if (s == 429) return AppStrings.errTooManyRequests;
    if (s >= 500) return AppStrings.errServer;
  }
  return AppStrings.errUnknown;
}

/// The one place that defines emergency numbers and limits.
abstract final class EmergencyConfig {
  /// India's single emergency number.
  static const emergencyNumber = '112';
  static const emergencyServiceName = 'Emergency services';

  static const locationTimeout = Duration(seconds: 12);

  /// An older last-known position is not worth sending.
  static const maxLastKnownAge = Duration(hours: 1);
}

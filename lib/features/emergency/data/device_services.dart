import 'dart:async';

import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/constants/emergency_config.dart';
import '../domain/emergency.dart';

/// Opens the phone's dialer or SMS app. Returns false if nothing can.
Future<bool> openOnDevice(Uri uri) =>
    launchUrl(uri, mode: LaunchMode.externalApplication);

abstract interface class LocationService {
  /// One foreground reading, asking for permission if needed. Never throws.
  Future<LocationResult> current();

  /// Opens the settings screen that fixes [problem].
  Future<void> openSettings(LocationProblem problem);
}

class GeolocatorLocationService implements LocationService {
  @override
  Future<LocationResult> current() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        return const LocationResult(problem: LocationProblem.serviceOff);
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.deniedForever) {
        return const LocationResult(problem: LocationProblem.deniedForever);
      }
      if (permission == LocationPermission.denied) {
        return const LocationResult(problem: LocationProblem.denied);
      }
      try {
        final position = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: EmergencyConfig.locationTimeout,
          ),
        );
        return LocationResult(fix: _fix(position));
      } on TimeoutException {
        return await _lastKnown();
      }
    } catch (_) {
      return const LocationResult(problem: LocationProblem.unavailable);
    }
  }

  Future<LocationResult> _lastKnown() async {
    final position = await Geolocator.getLastKnownPosition();
    final fresh =
        position != null &&
        DateTime.now().difference(position.timestamp) <
            EmergencyConfig.maxLastKnownAge;
    return LocationResult(
      fix: fresh ? _fix(position, lastKnown: true) : null,
      problem: LocationProblem.timeout,
    );
  }

  LocationFix _fix(Position p, {bool lastKnown = false}) => LocationFix(
    latitude: p.latitude,
    longitude: p.longitude,
    timestamp: p.timestamp.toLocal(),
    isLastKnown: lastKnown,
  );

  @override
  Future<void> openSettings(LocationProblem problem) async {
    if (problem == LocationProblem.serviceOff) {
      await Geolocator.openLocationSettings();
    } else {
      await Geolocator.openAppSettings();
    }
  }
}

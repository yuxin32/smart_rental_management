import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

/// A one-off reading, held locally until the user confirms and saves the form.
class DeviceLocation {
  const DeviceLocation(this.latitude, this.longitude, this.accuracyMetres);

  final double latitude, longitude, accuracyMetres;

  bool get isValid =>
      latitude.isFinite &&
      longitude.isFinite &&
      latitude.abs() <= 90 &&
      longitude.abs() <= 180 &&
      accuracyMetres.isFinite &&
      accuracyMetres >= 0;

  // The existing backend accepts selected-pin URLs. Creating this URL makes
  // no Maps request and does not expose the private Provider origin to Owners.
  String get pinLink =>
      'https://www.google.com/maps?q=${latitude.toStringAsFixed(6)},${longitude.toStringAsFixed(6)}';
}

enum LocationFailure { permission, blocked, servicesOff, timeout, unavailable }

class DeviceLocationException implements Exception {
  const DeviceLocationException(this.reason);
  final LocationFailure reason;

  String get message => switch (reason) {
    LocationFailure.permission =>
      'Location access was not allowed. Allow access to try again, or enter a map pin.',
    LocationFailure.blocked =>
      'Allow location in your app or browser settings, then try again. You can also enter a map pin.',
    LocationFailure.servicesOff =>
      'Turn on Location on your device, then try again. You can also enter a map pin.',
    LocationFailure.timeout =>
      'Could not find your location in time. Move near a window and try again, or enter a map pin.',
    LocationFailure.unavailable =>
      'Could not get your location. Check device location settings and try again, or enter a map pin. On web, use HTTPS or localhost.',
  };
}

class DeviceLocationService {
  const DeviceLocationService();

  Future<DeviceLocation> read() async {
    try {
      // Web getCurrentPosition performs its own permission prompt. A browser
      // without the Permissions API can report denied even when GPS can work.
      if (!kIsWeb) {
        if (!await Geolocator.isLocationServiceEnabled()) {
          throw const DeviceLocationException(LocationFailure.servicesOff);
        }
        var permission = await Geolocator.checkPermission();
        if (permission == LocationPermission.denied) {
          permission = await Geolocator.requestPermission();
        }
        if (permission == LocationPermission.deniedForever) {
          throw const DeviceLocationException(LocationFailure.blocked);
        }
        if (permission != LocationPermission.whileInUse &&
            permission != LocationPermission.always) {
          throw const DeviceLocationException(LocationFailure.permission);
        }
      }
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 20),
        ),
      );
      final result = DeviceLocation(
        position.latitude,
        position.longitude,
        position.accuracy,
      );
      if (!result.isValid) {
        throw const DeviceLocationException(LocationFailure.unavailable);
      }
      return result;
    } on DeviceLocationException {
      rethrow;
    } on PermissionDeniedException {
      throw const DeviceLocationException(LocationFailure.permission);
    } on LocationServiceDisabledException {
      throw const DeviceLocationException(LocationFailure.servicesOff);
    } on TimeoutException {
      throw const DeviceLocationException(LocationFailure.timeout);
    } catch (_) {
      // Do not surface platform details or coordinates in error messages/logs.
      throw const DeviceLocationException(LocationFailure.unavailable);
    }
  }
}

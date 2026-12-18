import 'dart:convert';

import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Result returned by [LocationService.fetchLocation].
class LocationResult {
  final double lat;
  final double lng;
  final String cityName;

  const LocationResult({
    required this.lat,
    required this.lng,
    required this.cityName,
  });
}

/// Shared service for GPS-based location fetching with reverse geocoding.
///
/// Usage:
/// ```dart
/// final result = await LocationService.fetchLocation();
/// if (result != null) { ... }
/// ```
///
/// When the device cannot give a position (permission denied, GPS off, no
/// fix), the last successful result is returned instead, so prayer times and
/// scheduled adhan alerts survive a failed lookup. Returns null only when no
/// location has ever been obtained.
/// Returns a [LocationResult] with a coordinate-based [cityName] fallback when
/// reverse geocoding fails.
class LocationService {
  LocationService._();

  static const _cacheKey = 'last_gps_location';

  /// Requests location permission, gets the device position, and reverse-geocodes
  /// it into a human-readable city name.
  ///
  /// Falls back to the last successful result when no position can be
  /// obtained; returns null only if there is none.
  static Future<LocationResult?> fetchLocation() async {
    final result = await _fetchFromDevice();
    if (result == null) return _readCache();
    await _writeCache(result);
    return result;
  }

  static Future<LocationResult?> _fetchFromDevice() async {
    try {
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return null;
      }

      Position? position = await Geolocator.getLastKnownPosition();
      position ??= await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.low,
          timeLimit: Duration(seconds: 10),
        ),
      );

      final cityName = await _resolveCityName(position);
      return LocationResult(
        lat: position.latitude,
        lng: position.longitude,
        cityName: cityName,
      );
    } catch (_) {
      return null;
    }
  }

  static Future<LocationResult?> _readCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_cacheKey);
      if (raw == null) return null;
      final json = jsonDecode(raw) as Map<String, dynamic>;
      return LocationResult(
        lat: (json['lat'] as num).toDouble(),
        lng: (json['lng'] as num).toDouble(),
        cityName: json['cityName'] as String,
      );
    } catch (_) {
      return null;
    }
  }

  static Future<void> _writeCache(LocationResult result) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _cacheKey,
        jsonEncode({
          'lat': result.lat,
          'lng': result.lng,
          'cityName': result.cityName,
        }),
      );
    } catch (_) {
      // A failed cache write only loses the offline fallback.
    }
  }

  /// Reverse-geocodes [position] into a city/country string.
  /// Falls back to a lat/lng coordinate string if geocoding fails.
  static Future<String> _resolveCityName(Position position) async {
    try {
      final placemarks = await placemarkFromCoordinates(
        position.latitude,
        position.longitude,
      );
      if (placemarks.isNotEmpty) {
        final place = placemarks.first;
        final area = (place.subAdministrativeArea?.isNotEmpty == true)
            ? place.subAdministrativeArea!
            : (place.locality?.isNotEmpty == true)
                ? place.locality!
                : place.administrativeArea ?? '';
        final countryCode = place.isoCountryCode ?? place.country ?? '';
        return '$area, $countryCode';
      }
    } catch (_) {
      // Fall through to coordinate fallback
    }
    return '${position.latitude.toStringAsFixed(2)}, '
        '${position.longitude.toStringAsFixed(2)}';
  }
}

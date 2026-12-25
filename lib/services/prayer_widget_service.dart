import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../utils/prayer_utils.dart';

typedef WidgetLocation = ({
  String city,
  double latitude,
  double longitude,
  String method,
  String madhab,
  DateTime day,
});

/// Use the same calculator as Prayer, even when notifications are disabled.
/// A year of local dates lets Android advance without starting Flutter or GPS.
/// Each day lists Fajr, Dhuhr, Asr, Maghrib and Isha, then sunrise, which
/// the widget uses to tell dawn from morning. Sunrise comes last so older
/// widget code keeps reading the five prayers at the same positions.
String buildWidgetSchedule(WidgetLocation input) {
  final days = <String, List<int?>>{};
  for (var offset = 0; offset <= 366; offset++) {
    final date =
        DateTime(input.day.year, input.day.month, input.day.day + offset);
    final times = buildPrayerTimes(
      latitude: input.latitude,
      longitude: input.longitude,
      date: date,
      calculationMethod: input.method,
      madhab: input.madhab,
    );
    days[date.toIso8601String().substring(0, 10)] = [
      for (final time in [
        times.fajr,
        times.dhuhr,
        times.asr,
        times.maghrib,
        times.isha,
        times.sunrise,
      ])
        time?.millisecondsSinceEpoch,
    ];
  }
  return jsonEncode({'city': input.city, 'days': days});
}

class PrayerWidgetService {
  static const _channel = MethodChannel('qibli/prayer_widget');
  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static WidgetLocation? _current;
  static WidgetLocation? _published;

  static Future<void> update(WidgetLocation? location) async {
    if (!supported) return;
    _current = location;
    try {
      if (location == null) {
        _published = null;
        await _channel.invokeMethod<void>('update');
      } else if (location != _published &&
          await _channel.invokeMethod<bool>('hasWidgets') == true) {
        await _publish(location);
      }
    } catch (error) {
      debugPrint('Widget update failed: $error');
    }
  }

  static Future<void> _publish(WidgetLocation location) async {
    if (location != _current || location == _published) return;
    final schedule = await compute(buildWidgetSchedule, location);
    if (location != _current) return;
    await _channel.invokeMethod<void>('update', schedule);
    _published = location;
  }

  /// A true result means the launcher accepted the request. The user still
  /// decides whether to add the widget in Android's confirmation dialog.
  static Future<bool> requestPin({int columns = 4}) async {
    if (!supported) return false;
    try {
      final location = _current;
      if (location != null) await _publish(location);
      return await _channel.invokeMethod<bool>('pin', columns) ?? false;
    } catch (error) {
      debugPrint('Widget pin failed: $error');
      return false;
    }
  }
}

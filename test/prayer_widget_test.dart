import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qibli/services/prayer_widget_service.dart';
import 'package:qibli/utils/prayer_utils.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('qibli/prayer_widget');
  final messenger = binding.defaultBinaryMessenger;
  final jakarta = (
    city: 'Jakarta, ID',
    latitude: -6.2,
    longitude: 106.8,
    method: 'Egyptian',
    madhab: 'Hanafi',
    day: DateTime(2028, 2, 28),
  );

  test('widget uses the Prayer calculator on leap days and across years', () {
    final schedule = jsonDecode(buildWidgetSchedule(jakarta)) as Map;
    expect(schedule['city'], jakarta.city);
    final days = schedule['days'] as Map;
    expect(days.length, 367);
    for (final date in [DateTime(2028, 2, 29), DateTime(2029, 1, 1)]) {
      final data = buildPrayerTimes(
        latitude: jakarta.latitude,
        longitude: jakarta.longitude,
        date: date,
        calculationMethod: jakarta.method,
        madhab: jakarta.madhab,
      );
      expect(days[date.toIso8601String().substring(0, 10)], [
        data.fajr!.millisecondsSinceEpoch,
        data.dhuhr!.millisecondsSinceEpoch,
        data.asr!.millisecondsSinceEpoch,
        data.maghrib!.millisecondsSinceEpoch,
        data.isha!.millisecondsSinceEpoch,
        data.sunrise!.millisecondsSinceEpoch,
      ]);
    }
  });

  test('first pin publishes the current location, later syncs skip duplicates',
      () async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return call.method == 'pin' ? true : null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await PrayerWidgetService.update(jakarta);
    expect(calls.single.method, 'hasWidgets');
    expect(await PrayerWidgetService.requestPin(), isTrue);
    await PrayerWidgetService.update(jakarta);
    expect(calls.map((c) => c.method), ['hasWidgets', 'update', 'pin']);
    expect(jsonDecode(calls[1].arguments as String)['city'], jakarta.city);
    await PrayerWidgetService.update(null);
    expect(calls.last.method, 'update');
    expect(calls.last.arguments, isNull);
  });

  test('launcher rejection falls back to manual installation', () async {
    messenger.setMockMethodCallHandler(channel, (call) async => false);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    expect(await PrayerWidgetService.requestPin(), isFalse);
  });
}

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:timezone/data/latest.dart' as tz_data;

import '../providers/settings_provider.dart';

@pragma('vm:entry-point')
void _onBackgroundNotificationResponse(NotificationResponse details) {}

class NotificationService {
  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  static const _channelSoundId = 'prayer_sound';
  static const _adhan = MethodChannel('qibli/adhan_alarms');
  static bool get _android =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static const Map<String, int> _prayerIds = {
    'fajr': 0,
    'dhuhr': 1,
    'asr': 2,
    'maghrib': 3,
    'isha': 4,
  };

  static const Map<String, String> _prayerNames = {
    'fajr': 'Fajr',
    'dhuhr': 'Dhuhr',
    'asr': 'Asr',
    'maghrib': 'Maghrib',
    'isha': 'Isha',
  };

  static Future<void> init() async {
    tz_data.initializeTimeZones();

    const androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');
    const initSettings = InitializationSettings(android: androidSettings);
    await _plugin.initialize(
      initSettings,
      onDidReceiveNotificationResponse: (details) {},
      onDidReceiveBackgroundNotificationResponse:
          _onBackgroundNotificationResponse,
    );

    // Standard notification sound channel.
    const soundChannel = AndroidNotificationChannel(
      _channelSoundId,
      'Prayer Time',
      description: 'Prayer time notifications with default sound',
      importance: Importance.high,
      playSound: true,
    );

    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (android == null) return;
    await android.createNotificationChannel(soundChannel);
    await _deleteLegacyAdhanChannels(android);
  }

  /// Builds before the native adhan player used one sounding channel per
  /// adhan recording. AdhanService now plays through its own silent
  /// "prayer_adhan_playback" channel, so drop the old ones; otherwise
  /// Android's notification settings list duplicate "Prayer Adhan" entries.
  /// Deleting a channel that doesn't exist does nothing.
  static Future<void> _deleteLegacyAdhanChannels(
    AndroidFlutterLocalNotificationsPlugin android,
  ) async {
    final legacy = [
      'prayer_adhan',
      for (final sound in adhanSounds) 'prayer_adhan_${sound['key']}',
    ];
    for (final id in legacy) {
      try {
        await android.deleteNotificationChannel(id);
      } catch (error) {
        debugPrint('Could not delete channel $id: $error');
      }
    }
  }

  static Future<bool> _canScheduleExactAlarms() async {
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    return await android?.canScheduleExactNotifications() ?? false;
  }

  /// Schedule prayer notifications for the next N days.
  /// [dayTimesList] index 0 = today, 1 = tomorrow, etc.
  static Future<void> schedulePrayers({
    required List<Map<String, DateTime?>> dayTimesList,
    required Map<String, BellMode> bellState,
    required bool notificationsEnabled,
    required String adhanSound,
  }) async {
    if (!notificationsEnabled) return cancelAll();

    // Cancel previously scheduled plugin alerts, including adhan alerts from
    // older versions. Only ordinary bells use notification sounds now.
    await _plugin.cancelAll();
    final now = DateTime.now();
    final adhans = <Map<String, Object>>[];
    final alerts = <({int id, String title, DateTime time})>[];
    for (final (day, times) in dayTimesList.indexed) {
      for (final key in _prayerIds.keys) {
        final time = times[key];
        final mode = bellState[key] ?? BellMode.notif;
        if (mode == BellMode.off || time == null || !time.isAfter(now)) {
          continue;
        }
        final title = _prayerNames[key]!;
        if (_android && mode == BellMode.adhan) {
          adhans.add({
            'at': time.millisecondsSinceEpoch,
            'title': title,
            'sound': adhanSound
          });
        } else {
          alerts
              .add((id: _prayerIds[key]! + day * 10, title: title, time: time));
        }
      }
    }

    if (_android) {
      // An empty schedule also clears any previously enabled adhan alarms.
      await _adhan.invokeMethod<void>('replace', jsonEncode(adhans));
    }
    if (alerts.isEmpty) return;
    final canExact = await _canScheduleExactAlarms();
    for (final alert in alerts) {
      await _plugin.zonedSchedule(
        alert.id,
        alert.title,
        "It's time for ${alert.title} prayer",
        tz.TZDateTime.from(alert.time, tz.local),
        const NotificationDetails(
          android: AndroidNotificationDetails(
            _channelSoundId,
            'Prayer Time',
            channelDescription: 'Prayer time notifications with default sound',
            importance: Importance.high,
            priority: Priority.high,
          ),
        ),
        androidScheduleMode: canExact
            ? AndroidScheduleMode.exactAllowWhileIdle
            : AndroidScheduleMode.inexact,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
      );
    }
  }

  static Future<void> cancelAll() async {
    if (_android) await _adhan.invokeMethod<void>('cancelAll');
    await _plugin.cancelAll();
  }

  /// Schedule a test notification N seconds from now.
  static Future<void> fireTestNotification({int delaySeconds = 5}) async {
    final tzTime = tz.TZDateTime.from(
      DateTime.now().add(Duration(seconds: delaySeconds)),
      tz.local,
    );
    final canExact = await _canScheduleExactAlarms();
    final scheduleMode = canExact
        ? AndroidScheduleMode.exactAllowWhileIdle
        : AndroidScheduleMode.inexact;
    await _plugin.zonedSchedule(
      990,
      'Test Notification',
      'Notification test fired successfully',
      tzTime,
      const NotificationDetails(
        android: AndroidNotificationDetails(
          _channelSoundId,
          'Prayer Time',
          channelDescription: 'Prayer time notifications with default sound',
          importance: Importance.high,
          priority: Priority.high,
          playSound: true,
        ),
      ),
      androidScheduleMode: scheduleMode,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
    );
  }

  /// Schedule a test adhan notification N seconds from now.
  static Future<void> fireTestAdhan({
    int delaySeconds = 5,
    required String adhanSound,
  }) async {
    if (!_android) return;
    await _adhan.invokeMethod<void>('test', {
      'delaySeconds': delaySeconds,
      'sound': adhanSound,
    });
  }

  /// Request notification permission (Android 13+) and, once, exact alarm
  /// permission (Android 14+ denies it by default, so adhan would fire late).
  static Future<bool> requestPermission() async {
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (android == null) return false;
    final granted = await android.requestNotificationsPermission() ?? false;

    final prefs = await SharedPreferences.getInstance();
    const askedKey = 'exact_alarm_asked';
    if (granted &&
        !(prefs.getBool(askedKey) ?? false) &&
        !(await _canScheduleExactAlarms())) {
      await prefs.setBool(askedKey, true);
      await android.requestExactAlarmsPermission();
    }
    return granted;
  }
}

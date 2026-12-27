import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:qibli/main.dart';
import 'package:qibli/providers/settings_provider.dart';
import 'package:qibli/providers/theme_provider.dart';
import 'package:qibli/screens/calendar_screen.dart';
import 'package:qibli/screens/prayer_screen.dart';
import 'package:qibli/screens/qibla_screen.dart';
import 'package:qibli/screens/quran_screen.dart';
import 'package:qibli/screens/settings_screen.dart';
import 'package:qibli/services/notification_service.dart';
import 'package:qibli/services/prayer_widget_service.dart';
import 'package:qibli/services/quran_service.dart';
import 'package:qibli/widgets/location_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tz;

const _dakar = ManualLocation(
  city: 'Dakar',
  country: 'SN',
  lat: 14.72,
  lng: -17.47,
);

// Supply a bundled font for each requested variant so widget tests run offline.
Future<void> _loadTestFonts() async {
  final font = await rootBundle.load('fonts/MaterialIcons-Regular.otf');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMessageHandler('flutter/assets', (data) async {
    final key = utf8.decode(data!.buffer.asUint8List());
    if (key == 'AssetManifest.bin') {
      return const StandardMessageCodec().encodeMessage({
        for (final family in ['Inter', 'Nunito'])
          for (final weight in [
            'Light',
            'Regular',
            'Medium',
            'SemiBold',
            'Bold'
          ])
            '$family-$weight.ttf': <dynamic>[],
      });
    }
    return key.endsWith('.ttf') ? font : null;
  });
  try {
    for (final weight in [
      FontWeight.w300,
      FontWeight.w400,
      FontWeight.w500,
      FontWeight.w600,
      FontWeight.w700
    ]) {
      GoogleFonts.inter(fontWeight: weight);
      GoogleFonts.nunito(fontWeight: weight);
    }
    await GoogleFonts.pendingFonts();
  } finally {
    messenger.setMockMessageHandler('flutter/assets', null);
  }
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = binding.defaultBinaryMessenger;
  const notifications =
      MethodChannel('dexterous.com/flutter/local_notifications');
  const adhanAlarms = MethodChannel('qibli/adhan_alarms');
  late List<MethodCall> adhanCalls;
  late SettingsProvider settings;
  late ThemeProvider themes;
  late List<MethodCall> calls;
  Completer<void>? pendingCancel;
  bool canScheduleExact = true;

  setUpAll(() async {
    tz.initializeTimeZones();
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    await _loadTestFonts();
  });

  Future<void> prepareScreen() async {
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await binding.setSurfaceSize(const Size(980, 1200));
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    settings = SettingsProvider()..updateManualLocation(_dakar);
    themes = ThemeProvider();
    calls = [];
    adhanCalls = [];
    messenger.setMockMethodCallHandler(adhanAlarms, (call) async {
      adhanCalls.add(call);
      return null;
    });
    pendingCancel = null;
    canScheduleExact = true;
    messenger.setMockMethodCallHandler(notifications, (call) async {
      calls.add(call);
      if (call.method == 'cancelAll') await pendingCancel?.future;
      if (call.method == 'canScheduleExactNotifications') {
        return canScheduleExact;
      }
      if (call.method == 'initialize') return true;
      return null;
    });
  });

  Widget app(Widget child) => MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: settings),
          ChangeNotifierProvider.value(value: themes),
        ],
        child: MaterialApp(home: child),
      );

  int cancellations() =>
      calls.where((call) => call.method == 'cancelAll').length;
  Iterable<Map> schedules() => calls
      .where((call) => call.method == 'zonedSchedule')
      .map((call) => call.arguments as Map);

  void mockPreviewPlayer() {
    // Settings also initializes its adhan preview player.
    for (final name in ['audioplayers.global', 'audioplayers.global/events']) {
      messenger.setMockMethodCallHandler(
          MethodChannel('xyz.luan/$name'), (call) async => null);
    }
    messenger.setMockMethodCallHandler(
        const MethodChannel('xyz.luan/audioplayers'), (call) async {
      if (call.method == 'create') {
        final id = call.arguments['playerId'];
        messenger.setMockMethodCallHandler(
            MethodChannel('xyz.luan/audioplayers/events/$id'),
            (call) async => null);
      }
      return null;
    });
  }

  testWidgets('a newer build marks Settings and opens the GitHub release',
      (tester) async {
    await prepareScreen();
    mockPreviewPlayer();
    SharedPreferences.setMockInitialValues({
      'release_checked_at': DateTime.now().millisecondsSinceEpoch,
      'release_latest_build': 8,
    });
    final methods = <String>[];
    messenger.setMockMethodCallHandler(const MethodChannel('qibli/releases'),
        (call) async {
      methods.add(call.method);
      if (call.method == 'installed') return {'version': '1.0.0', 'build': 7};
      return true;
    });
    await tester.pumpWidget(app(const AppShell()));
    await tester.pump();
    await tester.pump();
    final badges = tester.widgetList<Badge>(find.byType(Badge));
    expect(badges.where((badge) => badge.isLabelVisible), hasLength(1));
    await tester.tap(find.text('Settings'));
    await tester.pump();
    expect(find.text('1.0.0 (build 7)'), findsOneWidget);
    await tester.tap(find.text('Update available · Build #8'));
    await tester.pump();
    expect(methods, ['installed', 'open']);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Add Widget requests pinning and explains the launcher fallback',
      (tester) async {
    await prepareScreen();
    const channel = MethodChannel('qibli/prayer_widget');
    // A previously mounted PrayerScreen can leave a location in memory.
    messenger.setMockMethodCallHandler(channel, (call) async => null);
    await PrayerWidgetService.update(null);
    final requests = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      requests.add(call);
      return call.arguments != 4;
    });
    mockPreviewPlayer();
    await tester.pumpWidget(app(const SettingsScreen()));
    await tester.ensureVisible(find.text('Add Widget'));
    await tester.tap(find.text('Add Widget'));
    await tester.pumpAndSettle();
    expect(requests, isEmpty);
    await tester.tap(find.text('3×2 · Compact'));
    await tester.pumpAndSettle();
    expect(requests.single.method, 'pin');
    expect(requests.single.arguments, 3);
    expect(find.textContaining('long-press'), findsNothing);

    await tester.tap(find.text('Add Widget'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('5×2 · Extra Wide'));
    await tester.pumpAndSettle();
    expect(requests.last.method, 'pin');
    expect(requests.last.arguments, 5);
    expect(find.textContaining('long-press'), findsNothing);

    await tester.tap(find.text('Add Widget'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('4×2 · Wide'));
    await tester.pumpAndSettle();
    expect(requests.last.method, 'pin');
    expect(requests.last.arguments, 4);
    expect(find.textContaining('Prayer Times 4×2'), findsOneWidget);
    expect(find.textContaining('long-press'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('selected day updates on method and madhab changes',
      (tester) async {
    await prepareScreen();
    await tester.pumpWidget(app(const PrayerScreen()));
    await tester.tap(find.byIcon(Icons.chevron_right));
    await tester.pump();

    String timeFor(String name) {
      final row = find.ancestor(
        of: find.descendant(
            of: find.byType(ListView), matching: find.text(name)),
        matching: find.byType(Row),
      );
      return tester
          .widget<Text>(find.descendant(
            of: row,
            matching: find.textContaining(RegExp(r'^\d\d:\d\d$')),
          ))
          .data!;
    }

    final fajr = timeFor('Fajr');
    settings.updateCalculationMethod('Egyptian');
    await tester.pump();
    expect(timeFor('Fajr'), isNot(fajr));
    final asr = timeFor('Asr');
    settings.updateMadhab('Hanafi');
    await tester.pump();
    expect(timeFor('Asr'), isNot(asr));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('scheduling is serialized and applies the latest settings once',
      (tester) async {
    await prepareScreen();
    pendingCancel = Completer<void>();
    await tester.pumpWidget(app(const PrayerScreen()));
    await tester.pump();
    expect(cancellations(), 1);
    settings.updateBell('fajr', BellMode.adhan);
    settings.updateAdhanSound('aqsa');
    settings.updateCalculationMethod('Egyptian');
    await tester.pump();
    expect(cancellations(), 1);
    pendingCancel!.complete();
    await tester.pump();
    expect(cancellations(), 2);
    final adhans = jsonDecode(adhanCalls.last.arguments as String) as List;
    expect(adhans, isNotEmpty);
    expect(
        adhans.every(
            (alarm) => alarm['title'] == 'Fajr' && alarm['sound'] == 'aqsa'),
        isTrue);
    final activeAlerts = calls.reversed
        .takeWhile((call) => call.method != 'cancelAll')
        .where((call) => call.method == 'zonedSchedule');
    expect(activeAlerts, isNotEmpty);
    expect(
        activeAlerts.any((call) => call.arguments['title'] == 'Fajr'), isFalse);

    settings.updateHijriOffset(1);
    settings.updateBell('fajr', BellMode.adhan);
    settings.updateCalculationMethod('Egyptian');
    await tester.tap(find.byIcon(Icons.chevron_right));
    await tester.pump();
    expect(cancellations(), 2);
    settings.updateManualLocation(const ManualLocation(
      city: 'Paris',
      country: 'FR',
      lat: 48.85,
      lng: 2.35,
    ));
    await tester.pump();
    await tester.pump();
    expect(find.text('PARIS, FR'), findsOneWidget);
    expect(cancellations(), 3);
    final count = schedules().length;
    settings.updateNotificationsEnabled(false);
    await tester.pump();
    expect(cancellations(), 4);
    expect(adhanCalls.last.method, 'cancelAll');
    expect(schedules().length, count);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('failed GPS falls back to the last known location',
      (tester) async {
    await prepareScreen();
    // No geolocator plugin in tests, so every device lookup fails.
    SharedPreferences.setMockInitialValues({
      'last_gps_location': jsonEncode({
        'lat': _dakar.lat,
        'lng': _dakar.lng,
        'cityName': 'Dakar, SN',
      }),
    });
    settings = SettingsProvider();
    await tester.pumpWidget(app(const PrayerScreen()));
    // Platform channel replies arrive outside the fake clock.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump();
    expect(find.text('DAKAR, SN'), findsOneWidget);
    expect(schedules(), isNotEmpty);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('failed GPS without a fallback keeps scheduled alerts',
      (tester) async {
    await prepareScreen();
    SharedPreferences.setMockInitialValues({});
    settings = SettingsProvider();
    await tester.pumpWidget(app(const PrayerScreen()));
    // Platform channel replies arrive outside the fake clock.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump();
    expect(find.text('SET LOCATION IN SETTINGS'), findsOneWidget);
    expect(cancellations(), 0);
    expect(schedules(), isEmpty);
    await tester.pumpWidget(const SizedBox());
  });

  test('adhan uses independent playback, regular bells keep Android sounds',
      () async {
    final now = DateTime.now();
    final dhuhr = now.add(const Duration(hours: 1));
    final isha = now.add(const Duration(hours: 8));
    final days = [
      {
        'fajr': now.subtract(const Duration(minutes: 5)),
        'dhuhr': dhuhr,
        'asr': now.add(const Duration(hours: 3)),
        'maghrib': now.add(const Duration(hours: 6)),
        'isha': isha,
      }
    ];
    canScheduleExact = false;
    await NotificationService.schedulePrayers(
      dayTimesList: days,
      bellState: {
        'fajr': BellMode.adhan,
        'dhuhr': BellMode.adhan,
        'asr': BellMode.off,
        'maghrib': BellMode.notif,
        'isha': BellMode.adhan,
      },
      notificationsEnabled: true,
      adhanSound: 'makkah',
    );
    expect(adhanCalls.single.method, 'replace');
    expect(jsonDecode(adhanCalls.single.arguments as String), [
      {'at': dhuhr.millisecondsSinceEpoch, 'title': 'Dhuhr', 'sound': 'makkah'},
      {'at': isha.millisecondsSinceEpoch, 'title': 'Isha', 'sound': 'makkah'},
    ]);
    expect(schedules().single['title'], 'Maghrib');
    final normal = schedules().single['platformSpecifics'];
    expect(normal['channelId'], 'prayer_sound');
    expect(normal['scheduleMode'], 'inexact');

    await NotificationService.schedulePrayers(
      dayTimesList: days,
      bellState: {},
      notificationsEnabled: true,
      adhanSound: 'makkah',
    );
    expect(adhanCalls.last.method, 'replace');
    expect(jsonDecode(adhanCalls.last.arguments as String), isEmpty);
  });

  test('init removes the old per-sound adhan channels', () async {
    await NotificationService.init();
    final deleted = calls
        .where((call) => call.method == 'deleteNotificationChannel')
        .map((call) => call.arguments)
        .toSet();
    expect(deleted, {
      'prayer_adhan',
      for (final sound in adhanSounds) 'prayer_adhan_${sound['key']}',
    });
    // The channels still in use are created, never deleted.
    expect(deleted, isNot(contains('prayer_sound')));
    expect(deleted, isNot(contains('prayer_adhan_playback')));
  });

  test('test adhan follows the selected sound without replacing prayer alarms',
      () async {
    await NotificationService.fireTestNotification();
    final normal = schedules().single['platformSpecifics'];
    expect(normal['channelId'], 'prayer_sound');
    expect(normal['scheduleMode'], 'exactAllowWhileIdle');
    for (final sound in adhanSounds) {
      final key = sound['key']!;
      await NotificationService.fireTestAdhan(adhanSound: key);
      expect(adhanCalls.last.method, 'test');
      expect(adhanCalls.last.arguments, {'delaySeconds': 5, 'sound': key});
    }
    expect(schedules().length, 1);
  });

  testWidgets(
      'clock pauses in background and ticks without rebuilding the header',
      (tester) async {
    await prepareScreen();
    await tester.pumpWidget(app(const PrayerScreen()));
    await tester.pump();
    final clock = tester
        .widgetList<ValueListenableBuilder<DateTime>>(
          find.byType(ValueListenableBuilder<DateTime>),
        )
        .first
        .valueListenable;
    final header = tester.widget(find.text('Prayer Times'));
    final first = clock.value;
    await tester.pump(const Duration(seconds: 1));
    expect(tester.widget(find.text('Prayer Times')), same(header));
    expect(clock.value, isNot(first));
    binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    final paused = clock.value;
    await tester.pump(const Duration(seconds: 5));
    expect(clock.value, paused);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(clock.value, isNot(paused));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('calendar shows Hijri mode and cancels its midnight timer',
      (tester) async {
    await prepareScreen();
    await tester.pumpWidget(app(const CalendarScreen()));
    await tester.tap(find.text('Hijri'));
    await tester.pump();
    expect(find.textContaining('1448'), findsWidgets);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    // Disposing must cancel the midnight timer, or the test fails on it.
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('compass and gyro listen only on the active foreground tab',
      (tester) async {
    await prepareScreen();
    final events = <String>[];
    for (final name in [
      'hemanthraj/flutter_compass',
      'dev.fluttercommunity.plus/sensors/gyroscope'
    ]) {
      messenger.setMockMethodCallHandler(MethodChannel(name), (call) async {
        events.add('${name.split("/").last}.${call.method}');
        return null;
      });
    }
    messenger.setMockMethodCallHandler(
      const MethodChannel('dev.fluttercommunity.plus/sensors/method'),
      (call) async => null,
    );
    Future<void> active(bool enabled) async {
      await tester.pumpWidget(app(QiblaScreen(isActive: enabled)));
      await tester.pump();
    }

    await active(false);
    expect(events, isEmpty);
    await active(true);
    const start = ['flutter_compass.listen', 'gyroscope.listen'];
    const stop = ['flutter_compass.cancel', 'gyroscope.cancel'];
    expect(events, start);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expect(events, [...start, ...stop]);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await active(false);
    expect(events, [...start, ...stop, ...start, ...stop]);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(events.length, 8);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Quran opens a juz, switches to pages and remembers where reading stopped',
      (tester) async {
    await prepareScreen();
    QuranService.reset();
    final quran = (await tester.runAsync(QuranService.load))!;
    await tester.pumpWidget(app(const QuranScreen()));
    // The cached future completed in real async, so its listeners run there.
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    expect(find.text('START READING'), findsOneWidget);
    expect(find.text('Al-Baqarah'), findsOneWidget);

    await tester.tap(find.text('Juz'));
    await tester.pump();
    expect(find.text('Al-Baqarah 142 · Page 22'), findsOneWidget);
    await tester.tap(find.text('Juz 2'));
    await tester.pumpAndSettle();

    final translation = quran.surahs[1].ayahs[141].translation;
    expect(find.text('·  JUZ 2'), findsOneWidget);
    expect(find.text(translation), findsOneWidget);

    // The reading settings open from the bottom, with a preview.
    await tester.tap(find.byTooltip('Reading settings'));
    await tester.pumpAndSettle();
    expect(find.text('PREVIEW'), findsOneWidget);
    expect(find.text('100%'), findsOneWidget);
    expect(find.text(translation), findsNWidgets(2));

    // The reader can take its own colors, apart from the app theme.
    expect(settings.quranReadingTheme, 'app');
    await tester.tap(find.text('Sepia'));
    await tester.pumpAndSettle();
    expect(settings.quranReadingTheme, 'sepia');
    final reader = tester.widget<Scaffold>(find.byType(Scaffold).last);
    expect(reader.backgroundColor, const Color(0xFFF4ECD8));

    // Tajweed colors are off until switched on, then explained.
    expect(find.text('Qalqalah'), findsNothing);
    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();
    expect(settings.quranTajweed, isTrue);
    expect(find.text('Qalqalah'), findsOneWidget);

    await tester.tap(find.byType(Switch).last);
    await tester.pumpAndSettle();
    expect(settings.quranTranslation, isFalse);
    expect(find.text(translation), findsNothing);

    await tester.drag(find.byType(Slider), const Offset(400, 0));
    await tester.pumpAndSettle();
    expect(settings.quranTextScale, 1.6);
    expect(find.text('160%'), findsOneWidget);
    settings.updateQuranTextScale(1);

    // Page mode opens the mushaf page that holds the same ayah.
    await tester.tap(find.text('Page'));
    await tester.pumpAndSettle();
    expect(settings.quranPageMode, isTrue);
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    expect(find.text('PREVIEW'), findsNothing);
    expect(find.text('22'), findsOneWidget);
    // Ayah markers are drawn, so find the page's last one by its label.
    expect(
      find.byWidgetPredicate(
        (widget) => widget is Semantics && widget.properties.label == 'Ayah 142',
      ),
      findsOneWidget,
    );

    // Like a mushaf, the next page comes in from the left.
    await tester.fling(find.byType(PageView), const Offset(600, 0), 2000);
    await tester.pumpAndSettle();
    expect(find.text('23'), findsOneWidget);
    final page23 = quran.pageStarts[22];

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(QuranService.lastRead.value, page23);
    expect(find.text('LAST READ'), findsOneWidget);
    expect(find.text('Ayah ${page23.ayah} · Juz 2 · Page 23'), findsOneWidget);
  });

  testWidgets('picker filters the bundled city data and returns coordinates',
      (tester) async {
    await prepareScreen();
    ManualLocation? selected;
    await tester.pumpWidget(app(Scaffold(
      body: LocationPicker(
        appTheme: themes.theme,
        onSelect: (value) => selected = value,
        onDismiss: () {},
      ),
    )));
    await tester.enterText(find.byType(TextField), 'jakar');
    // Allow the real asset loader and background isolate to finish.
    for (var i = 0; i < 100 && find.text('Jakarta').evaluate().isEmpty; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }
    await tester.tap(find.text('Jakarta'));
    expect(selected?.country, 'Indonesia');
    expect(selected?.lat, closeTo(-6.2, 0.2));
    expect(selected?.lng, closeTo(106.8, 0.2));
  });
}

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../constants/theme.dart';
import '../providers/settings_provider.dart';
import '../providers/theme_provider.dart';
import '../services/location_service.dart';
import '../services/notification_service.dart';
import '../services/prayer_widget_service.dart';
import '../utils/hijri_utils.dart';
import '../utils/prayer_utils.dart';
import '../widgets/animated_sheet.dart';
import '../widgets/app_widgets.dart';

// ─── Prayer list definition ───────────────────────────────────────────────────

class _PrayerEntry {
  final String key;
  final String name;
  final IconData icon;
  final bool noAlert;
  const _PrayerEntry({
    required this.key,
    required this.name,
    required this.icon,
    this.noAlert = false,
  });
}

const List<_PrayerEntry> _prayerEntries = [
  _PrayerEntry(
    key: 'imsak',
    name: 'Imsak',
    icon: Icons.access_time_outlined,
    noAlert: true,
  ),
  _PrayerEntry(
    key: 'fajr',
    name: 'Fajr',
    icon: Icons.nightlight_outlined,
  ),
  _PrayerEntry(
    key: 'sunrise',
    name: 'Sunrise',
    icon: Icons.wb_sunny_outlined,
    noAlert: true,
  ),
  _PrayerEntry(
    key: 'dhuhr',
    name: 'Dhuhr',
    icon: Icons.wb_sunny_outlined,
  ),
  _PrayerEntry(
    key: 'asr',
    name: 'Asr',
    icon: Icons.wb_cloudy_outlined,
  ),
  _PrayerEntry(
    key: 'maghrib',
    name: 'Maghrib',
    icon: Icons.wb_twilight_outlined,
  ),
  _PrayerEntry(
    key: 'isha',
    name: 'Isha',
    icon: Icons.nightlight_outlined,
  ),
];

// Bell option descriptor — uses BellMode values.
class _BellOption {
  final BellMode value;
  final String label;
  final String desc;
  final IconData icon;
  const _BellOption({
    required this.value,
    required this.label,
    required this.desc,
    required this.icon,
  });
}

const List<_BellOption> _bellOptions = [
  _BellOption(
    value: BellMode.off,
    label: 'Off',
    desc: 'No notification',
    icon: Icons.notifications_off_outlined,
  ),
  _BellOption(
    value: BellMode.notif,
    label: 'Notification',
    desc: 'Alert with default sound',
    icon: Icons.notifications_outlined,
  ),
  _BellOption(
    value: BellMode.adhan,
    label: 'Adhan',
    desc: 'Alert + adhan sound',
    icon: Icons.volume_up_outlined,
  ),
];

// ─── Helpers ──────────────────────────────────────────────────────────────────

String _formatTime(DateTime? dateTime) {
  if (dateTime == null) return '--:--';
  final hour   = dateTime.hour.toString().padLeft(2, '0');
  final minute = dateTime.minute.toString().padLeft(2, '0');
  return '$hour:$minute';
}

String _formatCountdown(Duration duration) {
  if (duration.isNegative) return '00:00:00';
  final hours   = duration.inHours.toString().padLeft(2, '0');
  final minutes = (duration.inMinutes % 60).toString().padLeft(2, '0');
  final seconds = (duration.inSeconds % 60).toString().padLeft(2, '0');
  return '$hours:$minutes:$seconds';
}

String _formatGregorianShort(DateTime date) {
  const monthLabels = ['', 'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${date.day} ${monthLabels[date.month]} ${date.year}';
}

String _weekdayName(int weekday) {
  const names = ['', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
  return names[weekday];
}

const _monthFullNames = ['', 'January', 'February', 'March', 'April', 'May', 'June',
    'July', 'August', 'September', 'October', 'November', 'December'];

// ─── Screen ───────────────────────────────────────────────────────────────────

class PrayerScreen extends StatefulWidget {
  final Future<void>? permissionsReady;

  const PrayerScreen({
    super.key,
    this.permissionsReady,
  });

  @override
  State<PrayerScreen> createState() => _PrayerScreenState();
}

class _PrayerScreenState extends State<PrayerScreen>
    with WidgetsBindingObserver {
  late final SettingsProvider _settings;
  late String _calculationMethod;
  late String _madhab;
  ManualLocation? _manualLocation;
  int _locationRequest = 0;

  bool _scheduling = false;
  bool _schedulePending = false;
  late String _adhanSound;
  late bool _notificationsEnabled;
  late Map<String, BellMode> _bellState;

  double? _latitude;
  double? _longitude;
  String _cityName = 'Locating...';
  PrayerData? _selectedDayPrayerData;
  PrayerData? _todayPrayerData;
  PrayerData? _tomorrowPrayerData;
  final _clock = ValueNotifier(DateTime.now());
  DateTime get _now => _clock.value;
  Timer? _clockTimer;
  late DateTime _selectedDate;
  String? _openBellModalKey;
  bool _isRefreshing = false;

  bool get _isViewingToday => DateUtils.isSameDay(_selectedDate, _now);

  // Rounded: across a DST change two midnights are 23 or 25 hours apart.
  int get _dayOffset =>
      (_selectedDate.difference(DateUtils.dateOnly(_now)).inHours / 24).round();

  @override
  void initState() {
    super.initState();
    _selectedDate = DateUtils.dateOnly(_now);
    _settings = context.read<SettingsProvider>();
    _readSettings();
    _settings.addListener(_onSettingsChanged);
    WidgetsBinding.instance.addObserver(this);
    _syncClock();
    _fetchLocation();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _syncClock();
    // A widget can also be added through the launcher while Qibli is paused.
    if (state == AppLifecycleState.resumed && !_isRefreshing) _syncWidget();
  }

  void _syncClock() {
    _clockTimer?.cancel();
    if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      return;
    }
    _tick();
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  void _tick() {
    final previous = _now;
    final now = DateTime.now();
    _clock.value = now;
    if (!DateUtils.isSameDay(previous, now)) {
      if (DateUtils.isSameDay(_selectedDate, previous)) {
        _selectedDate = DateUtils.dateOnly(now);
      }
      _rebuildPrayerTimes();
      return;
    }
    // The list and window badge only change at a prayer boundary.
    for (final entry in _prayerEntries) {
      final time = getPrayerTime(_todayPrayerData, entry.key);
      if (time != null && time.isAfter(previous) != time.isAfter(now)) {
        setState(() {});
        break;
      }
    }
  }

  void _readSettings() {
    _manualLocation = _settings.manualLocation;
    _calculationMethod = _settings.calculationMethod;
    _madhab = _settings.madhab;
    _adhanSound = _settings.adhanSound;
    _notificationsEnabled = _settings.notificationsEnabled;
    _bellState = _settings.bellState;
  }

  void _onSettingsChanged() {
    final locationChanged = _manualLocation != _settings.manualLocation;
    final calculationChanged = _calculationMethod != _settings.calculationMethod ||
        _madhab != _settings.madhab;
    final alertsChanged = _adhanSound != _settings.adhanSound ||
        _notificationsEnabled != _settings.notificationsEnabled ||
        !mapEquals(_bellState, _settings.bellState);
    _readSettings();

    if (alertsChanged || calculationChanged) _schedulePending = true;
    if (locationChanged) {
      _fetchLocation();
      return;
    }
    if (calculationChanged) _rebuildPrayerTimes();
    if (_schedulePending) _scheduleNotifications();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _settings.removeListener(_onSettingsChanged);
    _clockTimer?.cancel();
    _clock.dispose();
    super.dispose();
  }

  // ─── Location & prayer time loading ──────────────────────────────────────

  Future<void> _fetchLocation() async {
    final request = ++_locationRequest;
    final manual = _manualLocation;
    LocationResult? result;
    if (manual == null) {
      setState(() => _isRefreshing = true);
      await widget.permissionsReady;
      if (!mounted || request != _locationRequest) return;
      result = await LocationService.fetchLocation();
      if (!mounted || request != _locationRequest) return;
    } else {
      result = LocationResult(
        lat: manual.lat,
        lng: manual.lng,
        cityName: '${manual.city}, ${manual.country}',
      );
    }

    final changed = _latitude != result?.lat || _longitude != result?.lng;
    _latitude = result?.lat;
    _longitude = result?.lng;
    _cityName = result?.cityName ?? 'Set location in Settings';
    _isRefreshing = false;
    _rebuildPrayerTimes();
    if (changed || _schedulePending) _scheduleNotifications();
  }

  PrayerData? _timesFor(DateTime date) {
    if (_latitude == null || _longitude == null) return null;
    return buildPrayerTimes(
      latitude: _latitude!,
      longitude: _longitude!,
      date: date,
      calculationMethod: _calculationMethod,
      madhab: _madhab,
    );
  }

  void _rebuildPrayerTimes() {
    setState(() {
      _todayPrayerData = _timesFor(_now);
      _tomorrowPrayerData = _timesFor(DateUtils.addDaysToDate(_now, 1));
      _selectedDayPrayerData =
          _isViewingToday ? _todayPrayerData : _timesFor(_selectedDate);
    });
    _syncWidget();
  }

  void _syncWidget() {
    final lat = _latitude;
    final lng = _longitude;
    unawaited(PrayerWidgetService.update(lat == null || lng == null
        ? null
        : (
            city: _cityName,
            latitude: lat,
            longitude: lng,
            method: _calculationMethod,
            madhab: _madhab,
            day: DateUtils.dateOnly(_now),
          )));
  }

  void _goToPreviousDay() {
    if (_dayOffset <= -7) return;
    _selectedDate = DateUtils.addDaysToDate(_selectedDate, -1);
    _rebuildSelectedDay();
  }

  void _goToNextDay() {
    if (_dayOffset >= 7) return;
    _selectedDate = DateUtils.addDaysToDate(_selectedDate, 1);
    _rebuildSelectedDay();
  }

  void _goToToday() {
    _selectedDate = DateUtils.dateOnly(_now);
    _rebuildSelectedDay();
  }

  void _rebuildSelectedDay() {
    setState(() => _selectedDayPrayerData = _timesFor(_selectedDate));
  }

  // ─── Notification scheduling ──────────────────────────────────────────────

  Future<void> _scheduleNotifications() async {
    if (kIsWeb) {
      _schedulePending = false;
      return;
    }
    _schedulePending = true;
    if (_scheduling) return;
    _scheduling = true;
    try {
      await widget.permissionsReady;
      // Coalesce changes during an in-flight schedule into one fresh pass.
      while (mounted && _schedulePending) {
        if (_isRefreshing && _notificationsEnabled) return;
        _schedulePending = false;
        try {
          await _applySchedule();
        } catch (error) {
          debugPrint('Prayer scheduling failed: $error');
        }
      }
    } finally {
      _scheduling = false;
    }
  }

  Future<void> _applySchedule() async {
    if (!_notificationsEnabled) {
      await NotificationService.cancelAll();
      return;
    }
    // Without coordinates there is nothing new to schedule; keep the alerts
    // already scheduled from the last known location.
    if (_todayPrayerData == null) return;

    const prayerKeys = ['fajr', 'dhuhr', 'asr', 'maghrib', 'isha'];
    const scheduleDays = kReleaseMode ? 30 : 3;
    final today = DateTime.now();
    final dayTimesList = <Map<String, DateTime?>>[];
    for (var offset = 0; offset < scheduleDays; offset++) {
      final data = _timesFor(DateUtils.addDaysToDate(today, offset));
      dayTimesList.add({
        for (final key in prayerKeys) key: getPrayerTime(data, key),
      });
    }
    await NotificationService.schedulePrayers(
      dayTimesList: dayTimesList,
      bellState: _bellState,
      notificationsEnabled: _notificationsEnabled,
      adhanSound: _adhanSound,
    );
  }

  // ─── Next prayer calculation ──────────────────────────────────────────────

  ({_PrayerEntry? entry, DateTime? time}) _getNextPrayer() {
    final todayData = _todayPrayerData;
    if (todayData == null) return (entry: null, time: null);
    for (final prayerEntry in _prayerEntries) {
      if (prayerEntry.noAlert) continue;
      final prayerTime = getPrayerTime(todayData, prayerEntry.key);
      if (prayerTime != null && prayerTime.isAfter(_now)) {
        return (entry: prayerEntry, time: prayerTime);
      }
    }
    // All today's prayers have passed — show tomorrow's Fajr.
    final tomorrowFajr = _tomorrowPrayerData?.fajr;
    if (tomorrowFajr != null) {
      return (entry: _prayerEntries[1], time: tomorrowFajr);
    }
    return (entry: null, time: null);
  }

  // ─── Build ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final appTheme = context.watch<ThemeProvider>().theme;
    final hijriOffset = context.select<SettingsProvider, int>(
      (s) => s.hijriOffset,
    );
    final bellState = context.select<SettingsProvider, Map<String, BellMode>>(
      (s) => s.bellState,
    );
    final nextPrayer = _getNextPrayer();
    final currentWindowLabel = _isViewingToday
        ? getCurrentPrayerWindow(_todayPrayerData, _now)
        : null;

    return Scaffold(
      backgroundColor: appTheme.bg1,
      body: SafeArea(
        child: Stack(
          children: [
            Column(
              children: [
                _buildHeader(appTheme),
                _buildHeroCard(
                  appTheme,
                  nextPrayer.entry,
                  nextPrayer.time,
                  hijriOffset,
                ),
                _buildDateNav(appTheme, hijriOffset),
                if (currentWindowLabel != null) ...[
                  const SizedBox(height: 4),
                  _buildWindowBadge(appTheme, currentWindowLabel),
                  const SizedBox(height: AppSpacing.sm),
                ],
                Expanded(
                  child: _buildPrayerList(appTheme, bellState, nextPrayer.entry),
                ),
              ],
            ),
            if (_openBellModalKey != null)
              AnimatedSheet(
                key: ValueKey(_openBellModalKey),
                onDismiss: () => setState(() => _openBellModalKey = null),
                builder: (close) => _BellModal(
                  prayerKey: _openBellModalKey!,
                  prayerName: _prayerEntries
                      .firstWhere((e) => e.key == _openBellModalKey)
                      .name,
                  currentValue: bellState[_openBellModalKey!] ?? BellMode.notif,
                  appTheme: appTheme,
                  onSelect: (value) {
                    _settings.updateBell(_openBellModalKey!, value);
                    close();
                  },
                  onDismiss: close,
                ),
              ),
          ],
        ),
      ),
    );
  }

  // ─── Sub-widgets ──────────────────────────────────────────────────────────

  Widget _buildHeader(AppTheme appTheme) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.md),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            'Prayer Times',
            style: GoogleFonts.inter(fontSize: 20, fontWeight: FontWeight.w700, color: appTheme.text),
          ),
          Row(
            children: [
              _isRefreshing
                  ? SizedBox(
                      width: 13,
                      height: 13,
                      child: CircularProgressIndicator(strokeWidth: 1.5, color: appTheme.textMute),
                    )
                  : Icon(Icons.location_on_outlined, size: 13, color: appTheme.textMute),
              const SizedBox(width: 4),
              Text(
                _cityName.toUpperCase(),
                style: GoogleFonts.inter(
                  fontSize: 12, fontWeight: FontWeight.w500,
                  color: appTheme.textMute, letterSpacing: 1,
                ),
              ),
              const SizedBox(width: 2),
              GestureDetector(
                onTap: _isRefreshing ? null : _fetchLocation,
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(
                    Icons.refresh,
                    size: 14,
                    color: _isRefreshing ? appTheme.bg3 : appTheme.textMute,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildHeroCard(
    AppTheme appTheme,
    _PrayerEntry? nextEntry,
    DateTime? nextTime,
    int hijriOffset,
  ) {
    return Container(
      margin: const EdgeInsets.fromLTRB(AppSpacing.lg, 0, AppSpacing.lg, AppSpacing.md),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: appTheme.cardGradient,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: appTheme.cardBorder),
        boxShadow: [
          BoxShadow(
            color: appTheme.shadow.withValues(alpha: appTheme.cardShadowOpacity),
            blurRadius: appTheme.cardShadowRadius,
            offset: Offset(0, appTheme.cardShadowOffsetY),
          ),
        ],
      ),
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _LiveTime(
                clock: _clock,
                label: _formatTime,
                style: GoogleFonts.inter(
                  fontSize: 44, fontWeight: FontWeight.w300,
                  color: appTheme.text, height: 1.1,
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    _formatGregorianShort(_now),
                    style: GoogleFonts.inter(
                      fontSize: 11, fontWeight: FontWeight.w500,
                      color: appTheme.textDim, letterSpacing: 0.5,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    formatHijriDate(_now, offset: hijriOffset),
                    style: GoogleFonts.inter(
                      fontSize: 11, fontWeight: FontWeight.w500,
                      color: appTheme.textMute, letterSpacing: 0.5,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'NEXT PRAYER',
            style: GoogleFonts.inter(
              fontSize: 11, fontWeight: FontWeight.w500,
              color: appTheme.accent, letterSpacing: 1.5,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(
                nextEntry?.name ?? '--',
                style: GoogleFonts.nunito(
                  fontSize: 28, fontWeight: FontWeight.w600, color: appTheme.text,
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    'UNTIL',
                    style: GoogleFonts.inter(
                      fontSize: 11, fontWeight: FontWeight.w500,
                      color: appTheme.accent, letterSpacing: 1,
                    ),
                  ),
                  _LiveTime(
                    clock: _clock,
                    label: (now) => _formatCountdown(
                      nextTime?.difference(now) ?? Duration.zero,
                    ),
                    style: GoogleFonts.nunito(
                      fontSize: 28, fontWeight: FontWeight.w600, color: appTheme.text,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDateNav(AppTheme appTheme, int hijriOffset) {
    final dateLabel = _isViewingToday
        ? 'Today · ${_weekdayName(_selectedDate.weekday)}, ${_selectedDate.day} ${_monthFullNames[_selectedDate.month]}'
        : '${_weekdayName(_selectedDate.weekday)}, ${_selectedDate.day} ${_monthFullNames[_selectedDate.month]}';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.sm),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          GestureDetector(
            onTap: _goToPreviousDay,
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Icon(
                Icons.chevron_left,
                size: 18,
                color: _dayOffset <= -7 ? appTheme.bg3 : appTheme.textMute,
              ),
            ),
          ),
          Column(
            children: [
              Text(
                dateLabel,
                style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w500, color: appTheme.text),
              ),
              const SizedBox(height: 2),
              Text(
                formatHijriDate(_selectedDate, offset: hijriOffset),
                style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w500, color: appTheme.textMute),
              ),
              if (!_isViewingToday) ...[
                const SizedBox(height: 4),
                BorderIconButton(
                  appTheme: appTheme,
                  label: 'Back to Today',
                  onTap: _goToToday,
                  fontSize: 11,
                  letterSpacing: 0.5,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                ),
              ],
            ],
          ),
          GestureDetector(
            onTap: _goToNextDay,
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Icon(
                Icons.chevron_right,
                size: 18,
                color: _dayOffset >= 7 ? appTheme.bg3 : appTheme.textMute,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWindowBadge(AppTheme appTheme, String label) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      child: Row(
        children: [
          Container(
            width: 6, height: 6,
            decoration: BoxDecoration(color: appTheme.accent, borderRadius: BorderRadius.circular(3)),
          ),
          const SizedBox(width: 6),
          Text(
            '$label time',
            style: GoogleFonts.inter(
              fontSize: 12, fontWeight: FontWeight.w500,
              color: appTheme.accent, letterSpacing: 0.5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPrayerList(
    AppTheme appTheme,
    Map<String, BellMode> bellState,
    _PrayerEntry? nextEntry,
  ) {
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(AppSpacing.lg, 0, AppSpacing.lg, AppSpacing.xl),
      itemCount: _prayerEntries.length + (kDebugMode ? 2 : 0),
      itemBuilder: (context, index) {
        if (kDebugMode && index >= _prayerEntries.length) {
          final isAdhan = index == _prayerEntries.length + 1;
          return _TestAlert(
            clock: _clock,
            appTheme: appTheme,
            label: isAdhan ? 'Test Adhan (5s)' : 'Test Notification (5s)',
            onTap: () {
              if (isAdhan) {
                NotificationService.fireTestAdhan(
                  delaySeconds: 5,
                  adhanSound: _adhanSound,
                );
              } else {
                NotificationService.fireTestNotification(delaySeconds: 5);
              }
            },
          );
        }
        final prayerEntry = _prayerEntries[index];
        final prayerTime = getPrayerTime(_selectedDayPrayerData, prayerEntry.key);
        final isNext = _isViewingToday && nextEntry?.key == prayerEntry.key;
        final isPassed = _isViewingToday && prayerTime != null && !prayerTime.isAfter(_now);
        final currentBell = bellState[prayerEntry.key] ??
            (prayerEntry.noAlert ? BellMode.off : BellMode.notif);

        final IconData bellIcon;
        final Color bellColor;
        if (currentBell == BellMode.adhan) {
          bellIcon = Icons.volume_up_outlined;
          bellColor = appTheme.accent;
        } else if (currentBell == BellMode.off) {
          bellIcon = Icons.notifications_off_outlined;
          bellColor = isNext ? appTheme.textMute : appTheme.lineStrong;
        } else {
          bellIcon = Icons.notifications_outlined;
          bellColor = isNext ? appTheme.accent : appTheme.textMute;
        }

        return Container(
          margin: const EdgeInsets.only(bottom: 4),
          decoration: BoxDecoration(
            color: isNext ? appTheme.rowActiveBg : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Stack(
            children: [
              if (isNext)
                Positioned(
                  left: 0, top: 0, bottom: 0,
                  child: Container(
                    width: 3,
                    decoration: BoxDecoration(
                      color: appTheme.accent,
                      borderRadius: const BorderRadius.only(
                        topLeft: Radius.circular(12),
                        bottomLeft: Radius.circular(12),
                      ),
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: 14),
                child: Row(
                  children: [
                    SizedBox(
                      width: 28,
                      child: Icon(
                        prayerEntry.icon,
                        size: 18,
                        color: isNext ? appTheme.accent : appTheme.textMute,
                      ),
                    ),
                    Expanded(
                      child: Text(
                        prayerEntry.name,
                        style: GoogleFonts.inter(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: isPassed
                              ? appTheme.textMute
                              : isNext
                                  ? appTheme.text
                                  : prayerEntry.noAlert
                                      ? appTheme.textMute
                                      : appTheme.textDim,
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(right: AppSpacing.md),
                      child: Text(
                        _formatTime(prayerTime),
                        style: GoogleFonts.nunito(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: isPassed
                              ? appTheme.textMute
                              : isNext
                                  ? appTheme.accentSoft
                                  : appTheme.textMute,
                        ),
                      ),
                    ),
                    if (!prayerEntry.noAlert)
                      GestureDetector(
                        onTap: () => setState(() => _openBellModalKey = prayerEntry.key),
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: Icon(bellIcon, size: 16, color: bellColor),
                        ),
                      )
                    else
                      const SizedBox(width: 24),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _LiveTime extends StatelessWidget {
  final ValueListenable<DateTime> clock;
  final String Function(DateTime) label;
  final TextStyle style;

  const _LiveTime({
    required this.clock,
    required this.label,
    required this.style,
  });

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<DateTime>(
      valueListenable: clock,
      builder: (context, now, child) => Text(
        label(now),
        style: style,
      ),
    );
  }
}

class _TestAlert extends StatefulWidget {
  final ValueListenable<DateTime> clock;
  final AppTheme appTheme;
  final String label;
  final VoidCallback onTap;

  const _TestAlert({
    required this.clock,
    required this.appTheme,
    required this.label,
    required this.onTap,
  });

  @override
  State<_TestAlert> createState() => _TestAlertState();
}

class _TestAlertState extends State<_TestAlert> {
  late DateTime _deadline;
  int? _countdown;

  void _startTest() {
    _deadline = DateTime.now().add(const Duration(seconds: 5));
    widget.clock.addListener(_updateCountdown);
    setState(() => _countdown = 5);
    widget.onTap();
  }

  void _updateCountdown() {
    final remaining = _deadline.difference(widget.clock.value);
    final seconds = (remaining.inMilliseconds / 1000).ceil();
    if (seconds <= 0) widget.clock.removeListener(_updateCountdown);
    setState(() => _countdown = seconds > 0 ? seconds : null);
  }

  @override
  void dispose() {
    widget.clock.removeListener(_updateCountdown);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final appTheme = widget.appTheme;
    final countdown = _countdown;
    return GestureDetector(
      onTap: countdown == null ? _startTest : null,
      child: Container(
        margin: const EdgeInsets.only(bottom: 4),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: 14,
        ),
        decoration: BoxDecoration(
          color: appTheme.bg2,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: appTheme.line),
        ),
        child: Row(
          children: [
            Icon(
              Icons.notifications_active_outlined,
              size: 18,
              color: countdown != null ? appTheme.accent : appTheme.textMute,
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Text(
                widget.label,
                style: GoogleFonts.inter(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: appTheme.textDim,
                ),
              ),
            ),
            Text(
              countdown != null ? '${countdown}s...' : 'Tap',
              style: GoogleFonts.inter(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: countdown != null ? appTheme.accent : appTheme.textMute,
              ),
            ),
          ],
        ),
      ),
    );
  }

}

// ─── Bell bottom sheet modal ──────────────────────────────────────────────────

class _BellModal extends StatelessWidget {
  final String prayerKey;
  final String prayerName;
  final BellMode currentValue;
  final AppTheme appTheme;
  final void Function(BellMode value) onSelect;
  final VoidCallback onDismiss;

  const _BellModal({
    required this.prayerKey,
    required this.prayerName,
    required this.currentValue,
    required this.appTheme,
    required this.onSelect,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: appTheme.bg2,
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(20),
          topRight: Radius.circular(20),
        ),
        border: Border(top: BorderSide(color: appTheme.line)),
      ),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.lg,
        32,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: Text(
              '$prayerName · Notification',
              style: GoogleFonts.inter(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: appTheme.text,
                letterSpacing: 0.3,
              ),
            ),
          ),
          ..._bellOptions.map((option) {
            final isActive = currentValue == option.value;
            return GestureDetector(
              onTap: () => onSelect(option.value),
              child: Container(
                margin: const EdgeInsets.only(bottom: 4),
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: isActive ? appTheme.bg3 : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Icon(
                      option.icon,
                      size: 20,
                      color: isActive ? appTheme.accent : appTheme.textDim,
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            option.label,
                            style: GoogleFonts.inter(
                              fontSize: 15,
                              fontWeight: FontWeight.w500,
                              color: isActive ? appTheme.accent : appTheme.text,
                            ),
                          ),
                          Text(
                            option.desc,
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              color: appTheme.textMute,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (isActive)
                      Icon(
                        Icons.check,
                        size: 16,
                        color: appTheme.accent,
                      ),
                  ],
                ),
              ),
            );
          }),
        ],
      ),
    );
  }
}

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

typedef ReleaseStatus = ({String version, int build, int? update});

class ReleaseService {
  static const _channel = MethodChannel('qibli/releases');
  static final _endpoint =
      Uri.https('api.github.com', '/repos/iqbalf-a/qibli/releases/latest');
  static const _checkedKey = 'release_checked_at';
  static const _latestKey = 'release_latest_build';

  /// How long a check's answer is reused. Short, so a new build is offered
  /// within the hour; GitHub allows 60 unauthenticated requests an hour.
  static const cacheFor = Duration(hours: 1);

  /// The workflow publishes build-N tags. Android's split APK versionCode
  /// includes a CPU-specific offset, so compare the original build numbers.
  static int? parseBuild(String body) {
    final data = jsonDecode(body);
    if (data is! Map || data['draft'] != false || data['prerelease'] != false) {
      return null;
    }
    final tag = data['tag_name'];
    final assets = data['assets'];
    if (tag is! String || assets is! List) return null;
    final number = RegExp(r'^build-([1-9][0-9]*)$').firstMatch(tag)?.group(1);
    if (number == null) return null;
    final hasApk = assets.any((asset) =>
        asset is Map &&
        asset['state'] == 'uploaded' &&
        asset['name'] is String &&
        (asset['name'] as String).endsWith('.apk'));
    return hasApk ? int.tryParse(number) : null;
  }

  Future<ReleaseStatus?> check() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
    final info = await _channel.invokeMapMethod<String, dynamic>('installed');
    if (info == null) return null;
    final installed = info['build'] as int;
    final latest = await _latestBuild();
    return (
      version: info['version'] as String,
      build: installed,
      update: latest != null && latest > installed ? latest : null,
    );
  }

  Future<int?> _latestBuild() async {
    final prefs = await SharedPreferences.getInstance();
    final now = DateTime.now().millisecondsSinceEpoch;
    final age = now - (prefs.getInt(_checkedKey) ?? 0);
    final cached = prefs.getInt(_latestKey);
    if (age >= 0 && age < cacheFor.inMilliseconds) {
      return cached;
    }

    final client = http.Client();
    try {
      final response = await client.get(
        _endpoint,
        headers: {
          'Accept': 'application/vnd.github+json',
          'User-Agent': 'Qibli-Android'
        },
      ).timeout(const Duration(seconds: 6));
      if (response.statusCode == 404) {
        // GitHub returns 404 when there are only pre-releases.
        await prefs.remove(_latestKey);
        await prefs.setInt(_checkedKey, now);
        return null;
      }
      if (response.statusCode != 200) return cached;
      final latest = parseBuild(response.body);
      if (latest == null) return null;
      await prefs.setInt(_latestKey, latest);
      await prefs.setInt(_checkedKey, now);
      return latest;
    } on Exception {
      // Network errors must not interrupt the prayer screen.
      return cached;
    } finally {
      client.close();
    }
  }

  static Future<bool> openRelease() async {
    try {
      return await _channel.invokeMethod<bool>('open') ?? false;
    } on PlatformException {
      return false;
    }
  }
}

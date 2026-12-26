import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:qibli/services/release_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const channel = MethodChannel('qibli/releases');
  final release = {
    'tag_name': 'build-10',
    'draft': false,
    'prerelease': false,
    'assets': [
      {'name': 'qibli-1.0.0-build10-arm64.apk', 'state': 'uploaded'},
    ],
  };
  late int installed;
  late String version;
  late int requests;
  late http.Response response;

  Future<ReleaseStatus?> check() => http.runWithClient(
        ReleaseService().check,
        () => MockClient((request) async {
          requests++;
          expect(request.url.toString(),
              'https://api.github.com/repos/iqbalf-a/qibli/releases/latest');
          return response;
        }),
      );

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    installed = 9;
    version = '1.0.0';
    requests = 0;
    response = http.Response(jsonEncode(release), 200);
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'installed');
      return {'version': version, 'build': installed};
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('same app version, newer build shows until installed, even with cache',
      () async {
    expect(await check(), (version: '1.0.0', build: 9, update: 10));
    installed = 10;
    expect((await check())!.update, isNull);
    installed = 11;
    expect((await check())!.update, isNull);
    expect(requests, 1);
  });

  test('a build published after the last check is offered within the hour',
      () async {
    installed = 17;
    final old = {...release, 'tag_name': 'build-15'};
    response = http.Response(jsonEncode(old), 200);
    expect((await check())!.update, isNull);

    response = http.Response(jsonEncode({...release, 'tag_name': 'build-21'}), 200);
    expect((await check())!.update, isNull, reason: 'cached answer');
    final prefs = await SharedPreferences.getInstance();
    final checked = prefs.getInt('release_checked_at')!;
    await prefs.setInt(
      'release_checked_at',
      checked - ReleaseService.cacheFor.inMilliseconds,
    );
    expect((await check())!.update, 21);
    expect(requests, 2);
  });

  test('1.1.0 is offered only after promotion and clears on upgrade', () async {
    installed = 14;
    final next = {
      ...release,
      'tag_name': 'build-15',
      'assets': [
        {'name': 'qibli-1.1.0-build15-arm64.apk', 'state': 'uploaded'},
      ],
    };
    response = http.Response(jsonEncode({...next, 'prerelease': true}), 200);
    expect((await check())!.update, isNull);
    response = http.Response(jsonEncode(next), 200);
    expect(await check(), (version: '1.0.0', build: 14, update: 15));

    version = '1.1.0';
    installed = 15;
    expect(await check(), (version: '1.1.0', build: 15, update: null));
    expect(requests, 2);
  });

  test('ignores drafts, test builds, unexpected tags and missing APKs',
      () async {
    for (final patch in [
      {'draft': true},
      {'prerelease': true},
      {'tag_name': 'build-11-rc'},
      {'assets': []},
      {
        'assets': [
          {'name': 'draft.apk', 'state': 'starter'}
        ]
      },
      {
        'assets': [
          {'name': 'source.zip', 'state': 'uploaded'}
        ]
      },
    ]) {
      response = http.Response(jsonEncode({...release, ...patch}), 200);
      expect((await check())!.update, isNull);
    }
  });

  test('network errors and malformed responses do not create notices',
      () async {
    for (final status in [403, 500, 200, 404]) {
      response = http.Response('unavailable', status);
      expect((await check())!.update, isNull);
    }
  });

  test('an expired cache refreshes and a withdrawn release clears it',
      () async {
    final yesterday = DateTime.now().subtract(const Duration(hours: 25));
    SharedPreferences.setMockInitialValues({
      'release_checked_at': yesterday.millisecondsSinceEpoch,
      'release_latest_build': 12,
    });
    response = http.Response('offline', 503);
    expect((await check())!.update, 12);
    response = http.Response('no release', 404);
    expect((await check())!.update, isNull);
    expect((await check())!.update, isNull);
    expect(requests, 2);
  });
}

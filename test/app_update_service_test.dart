import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:renai_campus/core/app_state.dart';
import 'package:renai_campus/core/ui/app_update_dialog.dart';
import 'package:renai_campus/data/app_update_service.dart';
import 'package:renai_campus/features/settings/settings_screen.dart';
import 'package:renai_campus/features/shell/home_shell.dart';
import 'package:renai_campus/theme/app_theme.dart';
import 'package:renai_campus/theme/palette.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response _jsonUtf8(Object data, {int statusCode = 200}) => http.Response(
  jsonEncode(data),
  statusCode,
  headers: const {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppVersionReader.resetCacheForTesting();
    HomeShell.resetSessionUpdateCheckForTesting();
    debugAppUpdateUrlLauncherOverride = null;
  });

  tearDown(() {
    debugAppUpdateUrlLauncherOverride = null;
  });

  group('AppUpdateService', () {
    test('reports updateAvailable when latestBuildNumber > currentBuildNumber', () async {
      final prefs = await SharedPreferences.getInstance();
      final client = MockClient((request) async {
        expect(request.url, AppUpdateService.defaultEndpoints.first);
        return _jsonUtf8({
          'latestVersion': '1.1.0',
          'latestBuildNumber': 2,
          'minSupportedBuildNumber': 1,
          'releaseNotes': ['修复课表解析', '支持检查更新'],
          'downloadUrl':
              'https://github.com/YOim1Ya2/renai-campus/releases/latest',
          'updatedAt': '2026-12-30',
        });
      });
      final service = AppUpdateService(
        client: client,
        prefs: prefs,
        versionProvider: () async =>
            const AppVersionInfo(versionName: '1.0.0', buildNumber: 1),
      );

      final result = await service.checkForUpdate();
      expect(result.status, AppUpdateStatus.updateAvailable);
      expect(result.hasUpdate, isTrue);
      expect(result.remoteInfo?.latestVersion, '1.1.0');
      expect(result.remoteInfo?.latestBuildNumber, 2);
      expect(result.remoteInfo?.releaseNotes, ['修复课表解析', '支持检查更新']);
      expect(result.sourceUri, AppUpdateService.defaultEndpoints.first);
    });

    test('parses plain string releaseNotes and treats equal or older builds as upToDate', () async {
      final prefs = await SharedPreferences.getInstance();
      for (final remoteBuild in [2, 1]) {
        final client = MockClient(
          (_) async => _jsonUtf8({
            'latestVersion': '1.0.0',
            'latestBuildNumber': remoteBuild,
            'releaseNotes': '第一条说明\n第二条说明',
            'downloadUrl':
                'https://github.com/YOim1Ya2/renai-campus/releases/latest',
          }),
        );
        final service = AppUpdateService(
          client: client,
          prefs: prefs,
          versionProvider: () async =>
              const AppVersionInfo(versionName: '1.0.1', buildNumber: 2),
        );

        final result = await service.checkForUpdate();
        expect(result.status, AppUpdateStatus.upToDate);
        expect(result.hasUpdate, isFalse);
        expect(result.remoteInfo?.releaseNotes, ['第一条说明', '第二条说明']);
      }
    });

    test('falls back to secondary endpoint when primary fails or times out', () async {
      final prefs = await SharedPreferences.getInstance();
      final requested = <Uri>[];
      final client = MockClient((request) async {
        requested.add(request.url);
        if (request.url == AppUpdateService.defaultEndpoints.first) {
          await Future<void>.delayed(const Duration(milliseconds: 80));
          return _jsonUtf8({}, statusCode: 503);
        }
        return _jsonUtf8({
          'latestVersion': '1.2.0',
          'latestBuildNumber': 3,
          'releaseNotes': ['备用源返回成功'],
          'downloadUrl':
              'https://github.com/YOim1Ya2/renai-campus/releases/latest',
        });
      });

      final service = AppUpdateService(
        client: client,
        prefs: prefs,
        timeout: const Duration(milliseconds: 25),
        versionProvider: () async =>
            const AppVersionInfo(versionName: '1.0.0', buildNumber: 1),
      );

      final result = await service.checkForUpdate();
      expect(requested, AppUpdateService.defaultEndpoints);
      expect(result.status, AppUpdateStatus.updateAvailable);
      expect(result.remoteInfo?.latestBuildNumber, 3);
      expect(result.sourceUri, AppUpdateService.defaultEndpoints[1]);
    });

    test('safely handles 404, invalid JSON, and non-https downloadUrl', () async {
      final prefs = await SharedPreferences.getInstance();

      // 1) All 404
      final notFoundService = AppUpdateService(
        client: MockClient((_) async => http.Response('Not Found', 404)),
        prefs: prefs,
        versionProvider: () async => AppVersionInfo.fallback,
      );
      expect(
        (await notFoundService.checkForUpdate()).status,
        AppUpdateStatus.unavailable,
      );

      // 2) Invalid JSON
      final badJsonService = AppUpdateService(
        client: MockClient((_) async => http.Response('<html>error</html>', 200)),
        prefs: prefs,
        versionProvider: () async => AppVersionInfo.fallback,
      );
      expect(
        (await badJsonService.checkForUpdate()).status,
        AppUpdateStatus.unavailable,
      );

      // 3) Non-https downloadUrl rejected
      for (final badUrl in [
        'http://github.com/YOim1Ya2/renai-campus/releases/latest',
        'javascript:alert(1)',
        'intent://example',
        'https://',
        '',
      ]) {
        final badUrlService = AppUpdateService(
          client: MockClient(
            (_) async => _jsonUtf8({
              'latestVersion': '2.0.0',
              'latestBuildNumber': 9,
              'releaseNotes': ['test'],
              'downloadUrl': badUrl,
            }),
          ),
          prefs: prefs,
          versionProvider: () async => AppVersionInfo.fallback,
        );
        final res = await badUrlService.checkForUpdate();
        expect(res.status, AppUpdateStatus.unavailable, reason: 'badUrl=$badUrl');
        expect(res.hasUpdate, isFalse);
      }
    });

    test('ignoreBuildNumber suppresses silent check only, never manual check', () async {
      final prefs = await SharedPreferences.getInstance();
      final client = MockClient(
        (_) async => _jsonUtf8({
          'latestVersion': '1.1.0',
          'latestBuildNumber': 2,
          'releaseNotes': ['v1.1.0'],
          'downloadUrl':
              'https://github.com/YOim1Ya2/renai-campus/releases/latest',
        }),
      );
      final service = AppUpdateService(
        client: client,
        prefs: prefs,
        versionProvider: () async =>
            const AppVersionInfo(versionName: '1.0.0', buildNumber: 1),
      );

      await service.ignoreBuildNumber(2);
      expect(await service.getIgnoredBuildNumber(), 2);

      // Silent startup check is suppressed for ignored build 2.
      final silentResult = await service.checkForUpdate(silent: true);
      expect(silentResult.status, AppUpdateStatus.ignored);
      expect(silentResult.hasUpdate, isFalse);

      // Manual check from Settings still reports the update.
      final manualResult = await service.checkForUpdate(silent: false);
      expect(manualResult.status, AppUpdateStatus.updateAvailable);
      expect(manualResult.hasUpdate, isTrue);

      // A newer build (3) is NOT suppressed in silent mode.
      final newerService = AppUpdateService(
        client: MockClient(
          (_) async => _jsonUtf8({
            'latestVersion': '1.2.0',
            'latestBuildNumber': 3,
            'releaseNotes': ['v1.2.0'],
            'downloadUrl':
                'https://github.com/YOim1Ya2/renai-campus/releases/latest',
          }),
        ),
        prefs: prefs,
        versionProvider: () async =>
            const AppVersionInfo(versionName: '1.0.0', buildNumber: 1),
      );
      final newerSilent = await newerService.checkForUpdate(silent: true);
      expect(newerSilent.status, AppUpdateStatus.updateAvailable);
      expect(newerSilent.hasUpdate, isTrue);
    });

    test('resolveDefaultEndpoints prepends valid HTTPS override and ignores invalid values', () {
      final baseline = AppUpdateService.resolveDefaultEndpoints();
      expect(baseline, AppUpdateService.defaultEndpoints);
      expect(baseline.length, 2);

      const override =
          'https://raw.githubusercontent.com/YOim1Ya2/renai-campus/integration/renai-campus/version.json';
      final withOverride = AppUpdateService.resolveDefaultEndpoints(
        overrideUrl: '  $override  ',
      );
      expect(withOverride.first, Uri.parse(override));
      expect(withOverride.sublist(1), baseline);

      // Deduplicates when override matches an existing default endpoint.
      final deduped = AppUpdateService.resolveDefaultEndpoints(
        overrideUrl: baseline.last.toString(),
      );
      expect(deduped.first, baseline.last);
      expect(deduped.length, baseline.length);

      // Non-https, empty, or malformed overrides keep default endpoints unchanged.
      for (final invalid in [
        '',
        '   ',
        'http://example.com/version.json',
        'javascript:alert(1)',
        'https://',
        'not a url',
      ]) {
        expect(
          AppUpdateService.resolveDefaultEndpoints(overrideUrl: invalid),
          baseline,
          reason: 'invalid=$invalid',
        );
      }
    });
  });

  group('Update UI integration', () {
    testWidgets('SettingsScreen manual check opens update dialog and launches browser', (t) async {
      final prefs = await SharedPreferences.getInstance();
      final state = AppState(prefs);
      addTearDown(state.dispose);

      Uri? launched;
      debugAppUpdateUrlLauncherOverride = (uri) async {
        launched = uri;
        return true;
      };

      final service = AppUpdateService(
        client: MockClient(
          (_) async => _jsonUtf8({
            'latestVersion': '1.1.0',
            'latestBuildNumber': 2,
            'releaseNotes': ['新增静态版本检查'],
            'downloadUrl':
                'https://github.com/YOim1Ya2/renai-campus/releases/latest',
            'updatedAt': '2026-12-30',
          }),
        ),
        prefs: prefs,
        versionProvider: () async =>
            const AppVersionInfo(versionName: '1.0.0', buildNumber: 1),
      );

      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 844);
      addTearDown(t.view.reset);

      await t.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(AppPalette.warmPaper.name),
          home: Scaffold(
            body: SettingsScreen(state: state, updateService: service),
          ),
        ),
      );
      await t.pumpAndSettle();

      final row = find.byKey(const ValueKey('settings-check-update'));
      await t.scrollUntilVisible(
        row,
        240,
        scrollable: find
            .descendant(
              of: find.byType(SettingsScreen),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await t.pumpAndSettle();

      expect(find.text('检查更新'), findsOneWidget);
      expect(find.text('v1.0.0'), findsOneWidget);

      await t.tap(row);
      await t.pumpAndSettle();

      expect(find.byKey(const ValueKey('app-update-dialog-card')), findsOneWidget);
      expect(find.text('发现新版本 v1.1.0'), findsOneWidget);
      expect(find.text('新增静态版本检查'), findsOneWidget);
      expect(find.byKey(const ValueKey('app-update-ignore')), findsNothing);

      await t.tap(find.byKey(const ValueKey('app-update-download')));
      await t.pumpAndSettle();

      expect(
        launched,
        Uri.parse('https://github.com/YOim1Ya2/renai-campus/releases/latest'),
      );
    });

    testWidgets('SettingsScreen shows friendly hints for up-to-date and 404', (t) async {
      final prefs = await SharedPreferences.getInstance();
      final state = AppState(prefs);
      addTearDown(state.dispose);

      var statusCode = 200;
      final service = AppUpdateService(
        client: MockClient((_) async {
          if (statusCode != 200) return http.Response('Not Found', statusCode);
          return _jsonUtf8({
            'latestVersion': '1.0.0',
            'latestBuildNumber': 1,
            'releaseNotes': ['基线'],
            'downloadUrl':
                'https://github.com/YOim1Ya2/renai-campus/releases/latest',
          });
        }),
        prefs: prefs,
        versionProvider: () async =>
            const AppVersionInfo(versionName: '1.0.0', buildNumber: 1),
      );

      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 844);
      addTearDown(t.view.reset);

      await t.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(AppPalette.warmPaper.name),
          home: Scaffold(
            body: SettingsScreen(state: state, updateService: service),
          ),
        ),
      );
      await t.pumpAndSettle();

      final row = find.byKey(const ValueKey('settings-check-update'));
      await t.scrollUntilVisible(
        row,
        240,
        scrollable: find
            .descendant(
              of: find.byType(SettingsScreen),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await t.pumpAndSettle();

      await t.tap(row);
      await t.pumpAndSettle();
      expect(find.text('当前已是最新版本'), findsOneWidget);

      statusCode = 404;
      ScaffoldMessenger.of(t.element(row)).clearSnackBars();
      await t.pumpAndSettle();

      await t.tap(row);
      await t.pumpAndSettle();
      expect(find.text('暂未获取到版本信息，请稍后再试'), findsOneWidget);
    });

    testWidgets('HomeShell silent startup check ignores 404 silently and supports ignoring a new build', (t) async {
      final prefs = await SharedPreferences.getInstance();
      final state = AppState(prefs);
      addTearDown(state.dispose);

      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 844);
      addTearDown(t.view.reset);

      // 1) 404 stays completely silent
      final notFoundService = AppUpdateService(
        client: MockClient((_) async => http.Response('Not Found', 404)),
        prefs: prefs,
        versionProvider: () async => AppVersionInfo.fallback,
      );
      await t.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(AppPalette.warmPaper.name),
          home: HomeShell(
            state: state,
            updateService: notFoundService,
            silentUpdateCheckDelay: const Duration(milliseconds: 50),
          ),
        ),
      );
      await t.pump(const Duration(milliseconds: 100));
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('app-update-dialog-card')), findsNothing);
      expect(find.byType(SnackBar), findsNothing);

      // 2) New build shows dialog with ignore option; tapping ignore saves build
      HomeShell.resetSessionUpdateCheckForTesting();
      final updateService = AppUpdateService(
        client: MockClient(
          (_) async => _jsonUtf8({
            'latestVersion': '1.2.0',
            'latestBuildNumber': 3,
            'releaseNotes': ['重要修复'],
            'downloadUrl':
                'https://github.com/YOim1Ya2/renai-campus/releases/latest',
          }),
        ),
        prefs: prefs,
        versionProvider: () async => AppVersionInfo.fallback,
      );
      await t.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(AppPalette.warmPaper.name),
          home: HomeShell(
            key: const ValueKey('home-shell-new-build'),
            state: state,
            updateService: updateService,
            silentUpdateCheckDelay: const Duration(milliseconds: 50),
          ),
        ),
      );
      await t.pump(const Duration(milliseconds: 100));
      await t.pumpAndSettle();

      expect(find.byKey(const ValueKey('app-update-dialog-card')), findsOneWidget);
      expect(find.text('发现新版本 v1.2.0'), findsOneWidget);
      expect(find.byKey(const ValueKey('app-update-ignore')), findsOneWidget);

      await t.tap(find.byKey(const ValueKey('app-update-ignore')));
      await t.pumpAndSettle();

      expect(find.byKey(const ValueKey('app-update-dialog-card')), findsNothing);
      expect(await updateService.getIgnoredBuildNumber(), 3);
    });
  });

  group('version.json in-app update metadata parsing', () {
    test('remains backward-compatible with legacy version.json lacking new fields', () {
      final info = AppUpdateInfo.tryParseJson(
        jsonEncode({
          'latestVersion': '1.0.1',
          'latestBuildNumber': 2,
          'minSupportedBuildNumber': 1,
          'releaseNotes': ['兼容旧版字段'],
          'downloadUrl':
              'https://github.com/YOim1Ya2/renai-campus/releases/latest',
          'updatedAt': '2026-12-30',
        }),
      );

      expect(info, isNotNull);
      expect(info!.apkDownloadUrls, isEmpty);
      expect(info.hasInAppDownloadUrls, isFalse);
      expect(info.apkSha256, isNull);
      expect(info.apkSizeBytes, isNull);
    });

    test('parses new fields and filters non-HTTPS / duplicate APK URLs', () {
      final info = AppUpdateInfo.tryParseJson(
        jsonEncode({
          'latestVersion': '1.2.0',
          'latestBuildNumber': 4,
          'minSupportedBuildNumber': 1,
          'releaseNotes': ['支持应用内更新'],
          'downloadUrl':
              'https://github.com/YOim1Ya2/renai-campus/releases/latest',
          'apkDownloadUrls': [
            'https://dl.example.com/renai-v1.2.0.apk',
            'http://insecure.example.com/renai.apk',
            'javascript:alert(1)',
            'file:///sdcard/a.apk',
            '   ',
            'https://dl.example.com/renai-v1.2.0.apk',
            'https://github.com/YOim1Ya2/renai-campus/releases/download/v1.2.0/app.apk',
          ],
          'apkSha256':
              '  ABCDEF0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF0123456789  ',
          'apkSizeBytes': 29464985,
          'updatedAt': '2027-01-02',
        }),
      );

      expect(info, isNotNull);
      expect(info!.hasInAppDownloadUrls, isTrue);
      expect(info.apkDownloadUrls, [
        'https://dl.example.com/renai-v1.2.0.apk',
        'https://github.com/YOim1Ya2/renai-campus/releases/download/v1.2.0/app.apk',
      ]);
      expect(
        info.apkSha256,
        'abcdef0123456789abcdef0123456789abcdef0123456789abcdef0123456789',
      );
      expect(info.apkSizeBytes, 29464985);
    });

    test('treats blank apkSha256 and non-positive apkSizeBytes as null', () {
      final info = AppUpdateInfo.tryParseJson(
        jsonEncode({
          'latestVersion': '1.0.0',
          'latestBuildNumber': 1,
          'releaseNotes': const <String>[],
          'downloadUrl':
              'https://github.com/YOim1Ya2/renai-campus/releases/latest',
          'apkDownloadUrls': const <String>[],
          'apkSha256': '   ',
          'apkSizeBytes': 0,
        }),
      );

      expect(info, isNotNull);
      expect(info!.apkDownloadUrls, isEmpty);
      expect(info.apkSha256, isNull);
      expect(info.apkSizeBytes, isNull);
    });
  });

  group('AppUpdateDownloader', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('renai_updater_test_');
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('falls back to secondary mirror, uses apkSizeBytes fallback, and renames .part to .apk', () async {
      final staleApk = File('${tempDir.path}${Platform.pathSeparator}old.apk')
        ..writeAsBytesSync([1, 2, 3]);
      final stalePart = File(
        '${tempDir.path}${Platform.pathSeparator}old.apk.part',
      )..writeAsBytesSync([4, 5]);

      final payload = List<int>.generate(1024, (i) => i % 256);
      final expectedHash = 'a' * 64;
      final platform = _FakeUpdaterPlatform(
        cacheDir: tempDir.path,
        sha256Resolver: (path) async => expectedHash.toUpperCase(),
      );

      final requested = <Uri>[];
      final client = MockClient.streaming((request, _) async {
        requested.add(request.url);
        if (request.url.host == 'mirror1.example.com') {
          return http.StreamedResponse(const Stream.empty(), 503);
        }
        // Omit Content-Length to verify fallback to info.apkSizeBytes.
        return http.StreamedResponse(
          Stream.fromIterable([payload.sublist(0, 400), payload.sublist(400)]),
          200,
        );
      });

      final downloader = AppUpdateDownloader(
        platform: platform,
        client: client,
      );
      final info = AppUpdateInfo(
        latestVersion: '1.2.0',
        latestBuildNumber: 5,
        minSupportedBuildNumber: 1,
        releaseNotes: const ['优化体验'],
        downloadUrl: 'https://github.com/YOim1Ya2/renai-campus/releases/latest',
        apkDownloadUrls: const [
          'https://mirror1.example.com/app.apk',
          'https://mirror2.example.com/app.apk',
        ],
        apkSha256: expectedHash,
        apkSizeBytes: payload.length,
      );

      final progressEvents = <AppUpdateDownloadProgress>[];
      final result = await downloader.download(
        info,
        onProgress: progressEvents.add,
      );

      expect(staleApk.existsSync(), isFalse);
      expect(stalePart.existsSync(), isFalse);
      expect(requested.length, 2);
      expect(result.isReady, isTrue);
      expect(result.sourceUri, Uri.parse('https://mirror2.example.com/app.apk'));
      expect(result.filePath, endsWith('update_v5.apk'));
      expect(File(result.filePath!).readAsBytesSync(), payload);
      expect(
        File('${tempDir.path}${Platform.pathSeparator}update_v5.apk.part')
            .existsSync(),
        isFalse,
      );
      expect(
        progressEvents.any(
          (p) =>
              p.phase == AppUpdateDownloadPhase.downloading &&
              p.sourceIndex == 1 &&
              p.totalBytes == payload.length &&
              p.receivedBytes == payload.length,
        ),
        isTrue,
      );
      expect(
        progressEvents.any((p) => p.phase == AppUpdateDownloadPhase.verifying),
        isTrue,
      );
    });

    test('deletes corrupted .part on SHA-256 mismatch and retries next mirror until all fail', () async {
      final goodHash = '1' * 64;
      final badHash = '0' * 64;
      final hashesComputed = <String>[];
      final platform = _FakeUpdaterPlatform(
        cacheDir: tempDir.path,
        sha256Resolver: (path) async {
          hashesComputed.add(path);
          return badHash;
        },
      );

      final requested = <Uri>[];
      final client = MockClient.streaming((request, _) async {
        requested.add(request.url);
        return http.StreamedResponse(
          Stream.value(utf8.encode('corrupted-apk-${request.url.host}')),
          200,
        );
      });

      final downloader = AppUpdateDownloader(
        platform: platform,
        client: client,
      );
      final info = AppUpdateInfo(
        latestVersion: '1.3.0',
        latestBuildNumber: 6,
        minSupportedBuildNumber: 1,
        releaseNotes: const ['安全校验测试'],
        downloadUrl: 'https://github.com/YOim1Ya2/renai-campus/releases/latest',
        apkDownloadUrls: const [
          'https://mirror1.example.com/app.apk',
          'https://mirror2.example.com/app.apk',
        ],
        apkSha256: goodHash,
      );

      final result = await downloader.download(info);
      expect(result.outcome, AppUpdateDownloadOutcome.failed);
      expect(result.isReady, isFalse);
      expect(result.errorMessage, contains('SHA-256'));
      expect(requested.length, 2);
      expect(hashesComputed.length, 2);
      // No residual .part or .apk files remain.
      expect(tempDir.listSync(), isEmpty);
    });

    test('handles cancellation cleanly and removes partial download file', () async {
      final platform = _FakeUpdaterPlatform(cacheDir: tempDir.path);
      final streamController = StreamController<List<int>>();
      final firstChunkWritten = Completer<void>();

      final client = MockClient.streaming((request, _) async {
        return http.StreamedResponse(
          streamController.stream,
          200,
          contentLength: 10000,
        );
      });

      final downloader = AppUpdateDownloader(
        platform: platform,
        client: client,
      );
      final token = AppUpdateCancelToken();
      final info = const AppUpdateInfo(
        latestVersion: '1.4.0',
        latestBuildNumber: 7,
        minSupportedBuildNumber: 1,
        releaseNotes: ['取消测试'],
        downloadUrl: 'https://github.com/YOim1Ya2/renai-campus/releases/latest',
        apkDownloadUrls: ['https://mirror1.example.com/app.apk'],
      );

      final future = downloader.download(
        info,
        cancelToken: token,
        onProgress: (p) {
          if (p.receivedBytes > 0 && !firstChunkWritten.isCompleted) {
            firstChunkWritten.complete();
          }
        },
      );

      streamController.add(List<int>.filled(256, 42));
      await firstChunkWritten.future;
      token.cancel();

      final result = await future;
      await streamController.close();

      expect(result.outcome, AppUpdateDownloadOutcome.cancelled);
      expect(result.isReady, isFalse);
      expect(tempDir.listSync(), isEmpty);
    });

    test('returns unsupported without invoking native methods on non-Android', () async {
      final platform = _FakeUpdaterPlatform(
        isSupported: false,
        cacheDir: tempDir.path,
      );
      final downloader = AppUpdateDownloader(platform: platform);
      final info = const AppUpdateInfo(
        latestVersion: '1.4.0',
        latestBuildNumber: 7,
        minSupportedBuildNumber: 1,
        releaseNotes: ['平台隔离'],
        downloadUrl: 'https://github.com/YOim1Ya2/renai-campus/releases/latest',
        apkDownloadUrls: ['https://mirror1.example.com/app.apk'],
      );

      final result = await downloader.download(info);
      expect(result.outcome, AppUpdateDownloadOutcome.unsupported);
      expect(platform.cacheDirRequests, 0);
    });

    test('silent update check triggers residual file cleanup', () async {
      final stale = File('${tempDir.path}${Platform.pathSeparator}stale.part')
        ..writeAsBytesSync([9, 9, 9]);
      final platform = _FakeUpdaterPlatform(cacheDir: tempDir.path);
      final downloader = AppUpdateDownloader(platform: platform);
      final prefs = await SharedPreferences.getInstance();
      final service = AppUpdateService(
        client: MockClient((_) async => http.Response('Not Found', 404)),
        prefs: prefs,
        downloader: downloader,
        versionProvider: () async => AppVersionInfo.fallback,
      );

      await service.checkForUpdate(silent: true);
      // Let unawaited cleanup complete.
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(stale.existsSync(), isFalse);
    });
  });

  group('In-app update dialog flow', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('renai_dialog_test_');
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    testWidgets('shows in-app update button, guides unknown-sources permission, and auto-installs on resume', (t) async {
      final expectedHash = 'b' * 64;
      final platform = _FakeUpdaterPlatform(
        cacheDir: tempDir.path,
        canInstall: false,
        sha256Resolver: (_) async => expectedHash,
      );
      final client = MockClient.streaming(
        (_, _) async => http.StreamedResponse(
          Stream.value(List<int>.filled(2048, 7)),
          200,
          contentLength: 2048,
        ),
      );
      final downloader = AppUpdateDownloader(platform: platform, client: client);
      final info = AppUpdateInfo(
        latestVersion: '1.5.0',
        latestBuildNumber: 8,
        minSupportedBuildNumber: 1,
        releaseNotes: const ['支持应用内覆盖更新'],
        downloadUrl: 'https://github.com/YOim1Ya2/renai-campus/releases/latest',
        apkDownloadUrls: const ['https://mirror1.example.com/renai.apk'],
        apkSha256: expectedHash,
        apkSizeBytes: 2048,
      );

      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 844);
      addTearDown(t.view.reset);

      await t.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(AppPalette.warmPaper.name),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () {
                  unawaited(
                    showAppUpdateDialog(
                      context,
                      info: info,
                      currentVersion: AppVersionInfo.fallback,
                      downloader: downloader,
                    ),
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );

      await t.tap(find.text('open'));
      await t.pumpAndSettle();

      expect(find.text('立即更新（应用内下载）'), findsOneWidget);
      expect(find.text('浏览器下载'), findsOneWidget);

      // Start in-app download -> completes & verifies -> permission missing.
      await t.tap(find.byKey(const ValueKey('app-update-in-app-download')));
      await _pumpUntilFound(
        t,
        find.byKey(const ValueKey('app-update-permission-panel')),
      );

      expect(find.byKey(const ValueKey('app-update-permission-panel')), findsOneWidget);
      expect(find.text('去开启权限'), findsOneWidget);
      expect(platform.installedPaths, isEmpty);

      // Tap "去开启权限".
      await t.tap(find.byKey(const ValueKey('app-update-open-settings')));
      await t.pumpAndSettle();
      expect(platform.openSettingsCalls, 1);

      // Simulate user granting permission and returning to the app.
      platform.canInstall = true;
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pumpAndSettle();

      expect(platform.installedPaths.length, 1);
      expect(platform.installedPaths.first, endsWith('update_v8.apk'));
      expect(find.byKey(const ValueKey('app-update-installer-panel')), findsOneWidget);
    });

    testWidgets('highlights browser fallback button when in-app download fails', (t) async {
      Uri? launched;
      debugAppUpdateUrlLauncherOverride = (uri) async {
        launched = uri;
        return true;
      };

      final platform = _FakeUpdaterPlatform(cacheDir: tempDir.path);
      final client = MockClient.streaming(
        (_, _) async => http.StreamedResponse(const Stream.empty(), 502),
      );
      final downloader = AppUpdateDownloader(platform: platform, client: client);
      const info = AppUpdateInfo(
        latestVersion: '1.5.0',
        latestBuildNumber: 8,
        minSupportedBuildNumber: 1,
        releaseNotes: ['异常兜底测试'],
        downloadUrl: 'https://github.com/YOim1Ya2/renai-campus/releases/latest',
        apkDownloadUrls: ['https://mirror1.example.com/renai.apk'],
      );

      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 844);
      addTearDown(t.view.reset);

      await t.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(AppPalette.warmPaper.name),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () {
                  unawaited(
                    showAppUpdateDialog(
                      context,
                      info: info,
                      currentVersion: AppVersionInfo.fallback,
                      downloader: downloader,
                    ),
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );

      await t.tap(find.text('open'));
      await t.pumpAndSettle();

      await t.tap(find.byKey(const ValueKey('app-update-in-app-download')));
      await _pumpUntilFound(
        t,
        find.byKey(const ValueKey('app-update-error-panel')),
      );

      expect(find.byKey(const ValueKey('app-update-error-panel')), findsOneWidget);
      expect(find.text('改用浏览器下载'), findsOneWidget);

      await t.tap(find.byKey(const ValueKey('app-update-browser-fallback')));
      await t.pumpAndSettle();

      expect(
        launched,
        Uri.parse('https://github.com/YOim1Ya2/renai-campus/releases/latest'),
      );
    });

    testWidgets('keeps original browser-only dialog on non-Android even with apkDownloadUrls', (t) async {
      final platform = _FakeUpdaterPlatform(
        isSupported: false,
        cacheDir: tempDir.path,
      );
      final downloader = AppUpdateDownloader(platform: platform);
      const info = AppUpdateInfo(
        latestVersion: '1.5.0',
        latestBuildNumber: 8,
        minSupportedBuildNumber: 1,
        releaseNotes: ['非 Android 保持外跳'],
        downloadUrl: 'https://github.com/YOim1Ya2/renai-campus/releases/latest',
        apkDownloadUrls: ['https://mirror1.example.com/renai.apk'],
      );

      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 844);
      addTearDown(t.view.reset);

      await t.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(AppPalette.warmPaper.name),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () {
                  unawaited(
                    showAppUpdateDialog(
                      context,
                      info: info,
                      currentVersion: AppVersionInfo.fallback,
                      downloader: downloader,
                    ),
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );

      await t.tap(find.text('open'));
      await t.pumpAndSettle();

      expect(find.byKey(const ValueKey('app-update-download')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('app-update-in-app-download')),
        findsNothing,
      );
    });
  });
}

Future<void> _pumpUntilFound(WidgetTester t, Finder finder) async {
  for (var i = 0; i < 40; i++) {
    await t.pump(const Duration(milliseconds: 20));
    if (finder.evaluate().isNotEmpty) return;
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 15)),
    );
  }
  await t.pump();
}

class _FakeUpdaterPlatform implements AppUpdaterPlatform {
  _FakeUpdaterPlatform({
    this.isSupported = true,
    required this.cacheDir,
    this.canInstall = true,
    this.sha256Resolver,
  });

  @override
  final bool isSupported;
  final String cacheDir;
  bool canInstall;
  final Future<String?> Function(String filePath)? sha256Resolver;

  int cacheDirRequests = 0;
  int openSettingsCalls = 0;
  final List<String> installedPaths = [];

  @override
  Future<String?> getUpdateCacheDir() async {
    cacheDirRequests++;
    return cacheDir;
  }

  @override
  Future<String?> computeFileSha256(String filePath) async {
    if (sha256Resolver != null) {
      return sha256Resolver!(filePath);
    }
    return null;
  }

  @override
  Future<bool> canRequestPackageInstalls() async => canInstall;

  @override
  Future<bool> openUnknownSourcesSettings() async {
    openSettingsCalls++;
    return true;
  }

  @override
  Future<bool> installApk(String filePath) async {
    installedPaths.add(filePath);
    return true;
  }
}

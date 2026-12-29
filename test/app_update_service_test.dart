import 'dart:async';
import 'dart:convert';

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
}

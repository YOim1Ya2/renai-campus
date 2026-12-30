import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renai_campus/core/app_state.dart';
import 'package:renai_campus/core/reminders/class_reminder_service.dart';
import 'package:renai_campus/features/settings/class_reminder_screen.dart';
import 'package:renai_campus/features/settings/settings_screen.dart';
import 'package:renai_campus/theme/app_theme.dart';
import 'package:renai_campus/theme/palette.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeClassReminderService extends ClassReminderService {
  _FakeClassReminderService({required this.status});

  ClassReminderStatus status;
  bool grantPermissionResult = true;
  TestNotificationResult testResult = TestNotificationResult.sent;

  int getStatusCalls = 0;
  int updateCalls = 0;
  int testCalls = 0;
  int permissionRequestCalls = 0;
  int openNotificationSettingsCalls = 0;
  int batteryOptCalls = 0;

  @override
  Future<ClassReminderStatus> getStatus() async {
    getStatusCalls++;
    return status;
  }

  @override
  Future<ClassReminderStatus?> updateSettings({
    bool? enabled,
    int? leadMinutes,
    ClassReminderAlertMode? alertMode,
  }) async {
    updateCalls++;
    status = ClassReminderStatus(
      enabled: enabled ?? status.enabled,
      leadMinutes: leadMinutes ?? status.leadMinutes,
      alertMode: alertMode ?? status.alertMode,
      notificationsEnabled: status.notificationsEnabled,
      isIgnoringBatteryOptimizations: status.isIgnoringBatteryOptimizations,
      nextReminder: status.nextReminder == null
          ? null
          : NextClassReminder(
              courseName: status.nextReminder!.courseName,
              triggerAtMillis: status.nextReminder!.triggerAtMillis,
              triggerText:
                  '今天 07:${(60 - (leadMinutes ?? status.leadMinutes)).toString().padLeft(2, '0')}',
              classTime: status.nextReminder!.classTime,
              room: status.nextReminder!.room,
            ),
    );
    return status;
  }

  @override
  Future<TestNotificationResult> sendTestNotification() async {
    testCalls++;
    return testResult;
  }

  @override
  Future<bool> requestNotificationPermission() async {
    permissionRequestCalls++;
    if (grantPermissionResult) {
      status = ClassReminderStatus(
        enabled: status.enabled,
        leadMinutes: status.leadMinutes,
        alertMode: status.alertMode,
        notificationsEnabled: true,
        isIgnoringBatteryOptimizations: status.isIgnoringBatteryOptimizations,
        nextReminder: status.nextReminder,
      );
    }
    return grantPermissionResult;
  }

  @override
  Future<bool> openNotificationSettings() async {
    openNotificationSettingsCalls++;
    return true;
  }

  @override
  Future<bool> requestIgnoreBatteryOptimizations() async {
    batteryOptCalls++;
    return true;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('ClassReminderService bridges renai_campus/class_reminder channel', () async {
    final calls = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(ClassReminderService.channel, (call) async {
          calls.add(call.method);
          switch (call.method) {
            case 'getStatus':
              return {
                'enabled': true,
                'leadMinutes': 10,
                'alertMode': 'vibrate_only',
                'notificationsEnabled': true,
                'isIgnoringBatteryOptimizations': false,
                'nextReminder': {
                  'courseName': '高等数学',
                  'triggerAtMillis': 1700000000000,
                  'triggerText': '今天 07:50',
                  'classTime': '08:00-09:35',
                  'room': '教学楼 A201',
                  'concurrentCount': 1,
                },
              };
            case 'updateSettings':
              return {
                'enabled': true,
                'leadMinutes': 20,
                'alertMode': 'silent',
                'notificationsEnabled': true,
                'isIgnoringBatteryOptimizations': false,
                'nextReminder': null,
              };
            case 'reschedule':
              return true;
            case 'sendTestNotification':
              throw PlatformException(code: 'notifications_disabled');
            case 'requestNotificationPermission':
              return true;
            case 'openNotificationSettings':
              return true;
            case 'requestIgnoreBatteryOptimizations':
              return true;
          }
          return null;
        });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(ClassReminderService.channel, null);
    });

    const service = ClassReminderService();
    final status = await service.getStatus();
    expect(status.enabled, isTrue);
    expect(status.leadMinutes, 10);
    expect(status.alertMode, ClassReminderAlertMode.vibrateOnly);
    expect(status.nextReminder?.previewHeadline, '今天 07:50 提醒 · 高等数学 · 教学楼 A201');

    final updated = await service.updateSettings(
      leadMinutes: 20,
      alertMode: ClassReminderAlertMode.silent,
    );
    expect(updated?.leadMinutes, 20);
    expect(updated?.alertMode, ClassReminderAlertMode.silent);

    expect(await service.reschedule(), isTrue);
    expect(
      await service.sendTestNotification(),
      TestNotificationResult.notificationsDisabled,
    );
    expect(await service.requestNotificationPermission(), isTrue);
    expect(await service.openNotificationSettings(), isTrue);
    expect(await service.requestIgnoreBatteryOptimizations(), isTrue);
    expect(calls, [
      'getStatus',
      'updateSettings',
      'reschedule',
      'sendTestNotification',
      'requestNotificationPermission',
      'openNotificationSettings',
      'requestIgnoreBatteryOptimizations',
    ]);
  });

  test('ClassReminderService degrades cleanly on iOS without channel calls', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    const service = ClassReminderService();
    final status = await service.getStatus();
    expect(status.supported, isFalse);
    expect(await service.updateSettings(enabled: true), isNull);
    expect(await service.reschedule(), isFalse);
    expect(await service.sendTestNotification(), TestNotificationResult.unsupported);
    expect(await service.requestNotificationPermission(), isFalse);
    expect(await service.openNotificationSettings(), isFalse);
    expect(await service.requestIgnoreBatteryOptimizations(), isFalse);
  });

  testWidgets(
    'ClassReminderScreen renders light/dark & large text and handles controls + lifecycle refresh',
    (t) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final state = AppState(prefs);
      addTearDown(state.dispose);

      final fakeService = _FakeClassReminderService(
        status: const ClassReminderStatus(
          enabled: false,
          leadMinutes: 15,
          alertMode: ClassReminderAlertMode.soundVibrate,
          notificationsEnabled: false,
          isIgnoringBatteryOptimizations: false,
          nextReminder: NextClassReminder(
            courseName: '高等数学',
            triggerAtMillis: 1700000000000,
            triggerText: '今天 07:45',
            classTime: '08:00-09:35',
            room: '教学楼 A201',
          ),
        ),
      );

      for (final (dark, palette, textScale) in [
        (false, AppPalette.warmPaper, 1.0),
        (true, AppPalette.warmPaper, 1.0),
        (false, AppPalette.sky, 1.35),
      ]) {
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = const Size(360, 820);
        addTearDown(t.view.reset);

        await t.pumpWidget(
          MediaQuery(
            data: MediaQueryData(
              size: const Size(360, 820),
              textScaler: TextScaler.linear(textScale),
            ),
            child: MaterialApp(
              theme: dark
                  ? AppTheme.dark(palette.name)
                  : AppTheme.light(palette.name),
              home: ClassReminderScreen(
                key: ValueKey('$dark-${palette.name}-$textScale'),
                state: state,
                service: fakeService,
              ),
            ),
          ),
        );
        await t.pumpAndSettle();

        expect(find.text('上课提醒'), findsOneWidget);
        expect(find.text('提醒配置'), findsOneWidget);
        expect(find.text('测试与权限'), findsOneWidget);
        expect(find.text('后台保活'), findsOneWidget);
        expect(find.text('纯原生本地定时 · 顶部横幅直达课表'), findsNothing);
        expect(t.takeException(), isNull);
      }

      // Interactive flow: turn on switch -> requests notification permission first -> enables.
      await t.tap(find.byKey(const ValueKey('class-reminder-enabled-switch')));
      await t.pumpAndSettle();
      expect(fakeService.permissionRequestCalls, 1);
      expect(fakeService.updateCalls, 1);
      expect(fakeService.status.enabled, isTrue);

      // Change lead time to 10 minutes -> updates preview ticket immediately.
      await t.tap(find.byKey(const ValueKey('lead-minute-10')));
      await t.pumpAndSettle();
      expect(fakeService.status.leadMinutes, 10);
      expect(find.text('今天 07:50 提醒'), findsOneWidget);
      expect(find.text('高等数学'), findsOneWidget);
      expect(find.text('教学楼 A201 · 08:00-09:35'), findsOneWidget);
      expect(find.text('提前 10 分钟'), findsOneWidget);

      // Change alert mode to silent.
      await t.tap(find.byKey(const ValueKey('alert-mode-silent')));
      await t.pumpAndSettle();
      expect(fakeService.status.alertMode, ClassReminderAlertMode.silent);

      // Tap send test notification.
      final testBtn = find.byKey(const ValueKey('class-reminder-test-button'));
      await t.ensureVisible(testBtn);
      await t.pumpAndSettle();
      await t.tap(testBtn);
      await t.pumpAndSettle();
      expect(fakeService.testCalls, 1);
      expect(find.text('测试通知已发送，请留意屏幕顶部横幅'), findsOneWidget);

      // Dismiss the toast snackbar so it does not cover the bottom row on compact single-screen layout.
      ScaffoldMessenger.of(t.element(testBtn)).clearSnackBars();
      await t.pumpAndSettle();

      // Tap battery optimization row.
      final batteryBtn = find.byKey(
        const ValueKey('class-reminder-battery-optimization'),
      );
      await t.ensureVisible(batteryBtn);
      await t.pumpAndSettle();
      await t.tap(batteryBtn);
      await t.pumpAndSettle();
      expect(fakeService.batteryOptCalls, 1);

      // Resuming app lifecycle refreshes status automatically.
      final callsBeforeResume = fakeService.getStatusCalls;
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pumpAndSettle();
      expect(fakeService.getStatusCalls, greaterThan(callsBeforeResume));
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('SettingsScreen entry opens ClassReminderScreen', (t) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final state = AppState(prefs);
    addTearDown(state.dispose);

    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(390, 844);
    addTearDown(t.view.reset);

    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(AppPalette.warmPaper.name),
        home: Scaffold(body: SettingsScreen(state: state)),
      ),
    );
    await t.pumpAndSettle();

    final entry = find.byKey(const ValueKey('settings-class-reminder'));
    expect(entry, findsOneWidget);
    expect(find.text('上课提醒'), findsOneWidget);
    await t.ensureVisible(entry);
    await t.pumpAndSettle();
    await t.tap(entry);
    await t.pumpAndSettle();

    expect(find.byType(ClassReminderScreen), findsOneWidget);
    expect(find.text('提醒配置'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renai_campus/core/platform/app_icon_bridge.dart';
import 'package:renai_campus/core/platform/assist_bridge.dart';
import 'package:renai_campus/core/platform/express_module_bridge.dart';
import 'package:renai_campus/core/platform/external_app_launcher.dart';
import 'package:renai_campus/core/platform/timetable_tools_bridge.dart';
import 'package:renai_campus/core/widgets/widget_data.dart';
import 'package:renai_campus/features/water/water_code.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('iOS non-Android MethodChannel isolation', () {
    setUp(() {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    });

    tearDown(() {
      debugDefaultTargetPlatformOverride = null;
    });

    test('AssistBridge fails with unsupported without calling native', () async {
      const bridge = AssistBridge();
      await expectLater(
        bridge.getStatus(),
        throwsA(AssistException.unsupported),
      );
      await expectLater(
        bridge.getInstalledApps(),
        throwsA(AssistException.unsupported),
      );
      await expectLater(
        bridge.setAdSkipEnabled(true),
        throwsA(AssistException.unsupported),
      );
    });

    test('ExpressModuleBridge returns false on iOS', () async {
      const bridge = MethodChannelExpressModuleBridge();
      expect(await bridge.openExpress(tab: 1, platform: 'pdd'), isFalse);
    });

    test('ExternalAppLauncher degrades safely on iOS', () async {
      const launcher = MethodChannelExternalAppLauncher();
      expect(
        await launcher.launchPackage(yixiaoyuanPackageName),
        LaunchResult.failed,
      );
      expect(await launcher.openAppMarket(yixiaoyuanPackageName), isFalse);
    });

    test('WaterCodeBridge degrades safely on iOS', () async {
      expect(await WaterCodeBridge.states.toList(), isEmpty);
      expect(await WaterCodeBridge.getDiagnostics(), isEmpty);
      expect(await WaterCodeBridge.startSession(), isFalse);
      expect(await WaterCodeBridge.stopSession(), isFalse);
      expect(await WaterCodeBridge.refresh(), isFalse);
      expect(await WaterCodeBridge.openRawWebView(), isFalse);
      expect(await WaterCodeBridge.triggerAction('acquire'), isFalse);
      await expectLater(
        WaterCodeBridge.getSavedUrl(),
        throwsA(isA<MissingPluginException>()),
      );
    });

    test('WidgetPublisher short-circuits cleanly on iOS', () async {
      const publisher = WidgetPublisher();
      await publisher.publishSchedule(
        null,
        semesterStart: null,
        now: DateTime(2026, 9, 10),
      );
      await publisher.refreshWidget();
      expect(await publisher.getScheduleWidgetCount(), 0);
      expect(await publisher.openAppDetailsSettings(), isFalse);
      expect(await publisher.requestPinSchedule(), WidgetPinResult.unsupported);
      expect(await publisher.pinSchedule(), isFalse);
    });

    test('TimetableToolsBridge degrades safely on iOS', () async {
      const bridge = MethodChannelTimetableToolsBridge();
      expect(bridge.supportsNativeFileActions, isFalse);
      expect(await bridge.pickBackgroundImage(), isNull);
      expect(await bridge.deleteBackgroundImage('/tmp/a.jpg'), isFalse);
      expect(
        await bridge.exportScheduleFile(filename: 'a.json', content: '{}'),
        isFalse,
      );
      expect(
        await bridge.shareScheduleFile(filename: 'a.json', content: '{}'),
        isFalse,
      );
      expect(await bridge.shareScheduleText(text: 'code'), isFalse);
      expect(
        await bridge.saveScheduleImage(
          filename: 'a.png',
          bytes: Uint8List.fromList([1, 2, 3]),
        ),
        isFalse,
      );
      expect(
        await bridge.shareScheduleImage(
          filename: 'a.png',
          bytes: Uint8List.fromList([1, 2, 3]),
        ),
        isFalse,
      );
      expect(await bridge.pickScheduleFile(), isNull);
    });

    test('AppIconBridge degrades safely on iOS', () async {
      const bridge = MethodChannelAppIconBridge();
      expect(bridge.supportsNativeIconSwitch, isFalse);
      expect(await bridge.getCurrentIcon(), AppIconPreset.defaultIcon);
      expect(await bridge.setAppIcon(AppIconPreset.classic), isFalse);
      expect(await bridge.pickImageForShortcut(), isNull);
      final shortcutOutcome = await bridge.createCustomShortcut(
        imagePath: '/tmp/icon.png',
        label: '仁爱校园',
      );
      expect(shortcutOutcome.ok, isFalse);
      expect(shortcutOutcome.reason, CustomShortcutPinReason.unsupported);
    });
  });
}

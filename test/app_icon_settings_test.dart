import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renai_campus/core/app_state.dart';
import 'package:renai_campus/core/models/schedule_data.dart';
import 'package:renai_campus/core/platform/app_icon_bridge.dart';
import 'package:renai_campus/core/widgets/widget_data.dart';
import 'package:renai_campus/features/settings/app_icon_settings_screen.dart';
import 'package:renai_campus/features/settings/settings_screen.dart';
import 'package:renai_campus/theme/app_theme.dart';
import 'package:renai_campus/theme/palette.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeAppIconBridge implements AppIconBridge {
  _FakeAppIconBridge({
    this.supportsNativeIconSwitch = true,
    this.currentPreset = AppIconPreset.defaultIcon,
    this.pickedPath,
  });

  @override
  bool supportsNativeIconSwitch;

  AppIconPreset currentPreset;
  bool setResult = true;
  String? pickedPath;
  CustomShortcutPinOutcome pinOutcome =
      const CustomShortcutPinOutcome.requested();

  final List<AppIconPreset> setCalls = [];
  int pickCalls = 0;
  final List<(String, String?)> createCalls = [];

  @override
  Future<AppIconPreset> getCurrentIcon() async => currentPreset;

  @override
  Future<bool> setAppIcon(AppIconPreset preset) async {
    setCalls.add(preset);
    if (setResult) {
      currentPreset = preset;
    }
    return setResult;
  }

  @override
  Future<String?> pickImageForShortcut() async {
    pickCalls++;
    return pickedPath;
  }

  @override
  Future<CustomShortcutPinOutcome> createCustomShortcut({
    required String imagePath,
    String? label,
  }) async {
    createCalls.add((imagePath, label));
    return pinOutcome;
  }
}

class _FakeWidgetPublisher extends WidgetPublisher {
  int openSettingsCalls = 0;

  @override
  Future<int> getScheduleWidgetCount() async => 0;

  @override
  Future<void> publishSchedule(
    ScheduleData? schedule, {
    required DateTime? semesterStart,
    required DateTime now,
  }) async {}

  @override
  Future<bool> openAppDetailsSettings() async {
    openSettingsCalls++;
    return true;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AppIconPreset & CustomShortcutPinOutcome mapping', () {
    test('maps default, classic, preset_2, preset_3 and falls back safely', () {
      expect(AppIconPreset.fromKey('default'), AppIconPreset.defaultIcon);
      expect(AppIconPreset.fromKey('classic'), AppIconPreset.classic);
      expect(AppIconPreset.fromKey('preset_2'), AppIconPreset.preset2);
      expect(AppIconPreset.fromKey('preset_3'), AppIconPreset.preset3);
      expect(AppIconPreset.fromKey(' classic '), AppIconPreset.classic);

      expect(AppIconPreset.fromKey(null), AppIconPreset.defaultIcon);
      expect(AppIconPreset.fromKey(''), AppIconPreset.defaultIcon);
      expect(AppIconPreset.fromKey('   '), AppIconPreset.defaultIcon);
      expect(AppIconPreset.fromKey('preset_1'), AppIconPreset.defaultIcon);
      expect(AppIconPreset.fromKey('unknown'), AppIconPreset.defaultIcon);
    });

    test('exposes exact asset paths and display labels in display order', () {
      expect(AppIconPreset.values, const [
        AppIconPreset.defaultIcon,
        AppIconPreset.classic,
        AppIconPreset.preset2,
        AppIconPreset.preset3,
      ]);
      expect(AppIconPreset.defaultIcon.label, '默认图标');
      expect(
        AppIconPreset.defaultIcon.assetPath,
        'assets/icons/app_icons/preset_1.png',
      );
      expect(AppIconPreset.classic.label, '经典图标');
      expect(
        AppIconPreset.classic.assetPath,
        'assets/icons/app_icons/classic.png',
      );
      expect(AppIconPreset.preset2.label, '预设二');
      expect(
        AppIconPreset.preset2.assetPath,
        'assets/icons/app_icons/preset_2.png',
      );
      expect(AppIconPreset.preset3.label, '预设三');
      expect(
        AppIconPreset.preset3.assetPath,
        'assets/icons/app_icons/preset_3.png',
      );
    });

    test('parses structured native shortcut outcomes and legacy codes', () {
      final ok = CustomShortcutPinOutcome.fromNative({
        'ok': true,
        'reason': 'requested',
        'message': '',
      });
      expect(ok.ok, isTrue);
      expect(ok.reason, CustomShortcutPinReason.requested);
      expect(ok.displayMessage, contains('桌面最后一页'));

      final rejected = CustomShortcutPinOutcome.fromNative({
        'ok': false,
        'reason': 'rejected',
        'message': '系统桌面拒绝了快捷方式添加请求',
      });
      expect(rejected.ok, isFalse);
      expect(rejected.reason, CustomShortcutPinReason.rejected);
      expect(rejected.displayMessage, '系统桌面拒绝了快捷方式添加请求');

      final decodeFailed = CustomShortcutPinOutcome.fromNative({
        'ok': false,
        'reason': 'decode_failed',
      });
      expect(decodeFailed.ok, isFalse);
      expect(decodeFailed.reason, CustomShortcutPinReason.decodeFailed);

      final unsupported = CustomShortcutPinOutcome.fromNative('unsupported');
      expect(unsupported.ok, isFalse);
      expect(unsupported.reason, CustomShortcutPinReason.unsupported);

      final fallback = CustomShortcutPinOutcome.fromNative(null);
      expect(fallback.ok, isFalse);
      expect(fallback.reason, CustomShortcutPinReason.failed);
    });
  });

  group('MethodChannelAppIconBridge on Android', () {
    const channel = MethodChannel(MethodChannelAppIconBridge.channelName);

    setUp(() {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
    });

    tearDown(() {
      debugDefaultTargetPlatformOverride = null;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    test('communicates over renai_campus/app_icon with fallback guards', () async {
      final calls = <MethodCall>[];
      var mockCurrentKey = 'classic';
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call);
            switch (call.method) {
              case 'getCurrentIcon':
                return mockCurrentKey;
              case 'setAppIcon':
                final key = (call.arguments as Map)['iconKey'] as String?;
                mockCurrentKey = key ?? 'default';
                return true;
              case 'pickImageForShortcut':
                return ' /cache/custom_app_icons/shortcut_1.png ';
              case 'createCustomShortcut':
                return {'ok': true, 'reason': 'requested', 'message': ''};
            }
            return null;
          });

      const bridge = MethodChannelAppIconBridge();
      expect(bridge.supportsNativeIconSwitch, isTrue);
      expect(await bridge.getCurrentIcon(), AppIconPreset.classic);

      expect(await bridge.setAppIcon(AppIconPreset.preset2), isTrue);
      expect(await bridge.getCurrentIcon(), AppIconPreset.preset2);

      mockCurrentKey = 'invalid_value';
      expect(await bridge.getCurrentIcon(), AppIconPreset.defaultIcon);

      expect(
        await bridge.pickImageForShortcut(),
        '/cache/custom_app_icons/shortcut_1.png',
      );
      final pinOutcome = await bridge.createCustomShortcut(
        imagePath: '/cache/custom_app_icons/shortcut_1.png',
        label: '我的仁爱',
      );
      expect(pinOutcome.ok, isTrue);
      expect(pinOutcome.reason, CustomShortcutPinReason.requested);

      final emptyOutcome = await bridge.createCustomShortcut(imagePath: '   ');
      expect(emptyOutcome.ok, isFalse);
      expect(emptyOutcome.reason, CustomShortcutPinReason.decodeFailed);
      expect(
        calls.map((c) => c.method),
        containsAll([
          'getCurrentIcon',
          'setAppIcon',
          'pickImageForShortcut',
          'createCustomShortcut',
        ]),
      );
    });

    test('recovers safely on MissingPluginException', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);

      const bridge = MethodChannelAppIconBridge();
      expect(await bridge.getCurrentIcon(), AppIconPreset.defaultIcon);
      expect(await bridge.setAppIcon(AppIconPreset.preset3), isFalse);
      expect(await bridge.pickImageForShortcut(), isNull);
      final missingOutcome = await bridge.createCustomShortcut(
        imagePath: '/tmp/x.png',
      );
      expect(missingOutcome.ok, isFalse);
      expect(missingOutcome.reason, CustomShortcutPinReason.unsupported);
    });
  });

  group('AppIconSettingsScreen', () {
    Future<(AppState, _FakeWidgetPublisher)> buildState() async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final publisher = _FakeWidgetPublisher();
      final state = AppState(prefs, widgets: publisher);
      return (state, publisher);
    }

    testWidgets(
      'renders 2x2 built-in presets and custom photo section cleanly across themes',
      (t) async {
        final (state, _) = await buildState();
        addTearDown(state.dispose);
        final bridge = _FakeAppIconBridge(
          currentPreset: AppIconPreset.defaultIcon,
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
                home: AppIconSettingsScreen(
                  key: ValueKey('$dark-${palette.name}-$textScale'),
                  state: state,
                  bridge: bridge,
                ),
              ),
            ),
          );
          await t.pumpAndSettle();

          expect(find.text('桌面图标'), findsOneWidget);
          expect(find.text('默认图标'), findsOneWidget);
          expect(find.text('经典图标'), findsOneWidget);
          expect(find.text('预设二'), findsOneWidget);
          expect(find.text('预设三'), findsOneWidget);
          expect(
            find.byKey(const ValueKey('app-icon-selected-default')),
            findsOneWidget,
          );
          expect(find.byKey(const ValueKey('custom-icon-preview-tap')), findsOneWidget);
          expect(find.byKey(const ValueKey('custom-icon-pick-button')), findsOneWidget);
          expect(find.byKey(const ValueKey('custom-icon-pin-button')), findsOneWidget);
          expect(t.takeException(), isNull);
        }
      },
    );

    testWidgets(
      'confirms before switching built-in preset and supports custom shortcut flow',
      (t) async {
        final (state, publisher) = await buildState();
        addTearDown(state.dispose);
        final bridge = _FakeAppIconBridge(
          currentPreset: AppIconPreset.defaultIcon,
          pickedPath: '/nonexistent/preview.png',
        );

        t.view.devicePixelRatio = 1;
        t.view.physicalSize = const Size(390, 844);
        addTearDown(t.view.reset);

        await t.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(AppPalette.warmPaper.name),
            home: AppIconSettingsScreen(state: state, bridge: bridge),
          ),
        );
        await t.pumpAndSettle();

        // Tap classic -> confirmation dialog appears.
        await t.tap(find.byKey(const ValueKey('app-icon-preset-classic')));
        await t.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('app-icon-switch-confirm-card')),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('app-icon-switch-confirm-card')),
            matching: find.text('更换主图标后桌面需等待 2~5 秒刷新，应用可能自动退回桌面。'),
          ),
          findsOneWidget,
        );

        // Cancel -> does not invoke setAppIcon.
        await t.tap(find.byKey(const ValueKey('app-icon-switch-confirm-cancel')));
        await t.pumpAndSettle();
        expect(bridge.setCalls, isEmpty);
        expect(
          find.byKey(const ValueKey('app-icon-selected-default')),
          findsOneWidget,
        );

        // Confirm -> switches to classic.
        await t.tap(find.byKey(const ValueKey('app-icon-preset-classic')));
        await t.pumpAndSettle();
        await t.tap(find.byKey(const ValueKey('app-icon-switch-confirm-submit')));
        await t.pumpAndSettle();
        expect(bridge.setCalls, [AppIconPreset.classic]);
        expect(
          find.byKey(const ValueKey('app-icon-selected-classic')),
          findsOneWidget,
        );

        // Tapping the live preview tile directly opens the photo picker too.
        final previewTap = find.byKey(const ValueKey('custom-icon-preview-tap'));
        await t.ensureVisible(previewTap);
        await t.pumpAndSettle();
        await t.tap(previewTap);
        await t.pumpAndSettle();
        expect(bridge.pickCalls, 1);

        // Secondary pick button also triggers photo picker.
        final pickBtn = find.byKey(const ValueKey('custom-icon-pick-button'));
        await t.ensureVisible(pickBtn);
        await t.pumpAndSettle();
        await t.tap(pickBtn);
        await t.pumpAndSettle();
        expect(bridge.pickCalls, 2);

        await t.enterText(
          find.byKey(const ValueKey('custom-icon-label-field')),
          '仁爱课表',
        );
        await t.pumpAndSettle();
        expect(
          t
              .widget<Text>(
                find.byKey(const ValueKey('custom-icon-preview-label')),
              )
              .data,
          '仁爱课表',
        );

        final pinBtn = find.byKey(const ValueKey('custom-icon-pin-button'));
        await t.ensureVisible(pinBtn);
        await t.pumpAndSettle();
        await t.tap(pinBtn);
        await t.pumpAndSettle();
        expect(bridge.createCalls, [('/nonexistent/preview.png', '仁爱课表')]);
        expect(
          find.byKey(const ValueKey('custom-icon-pin-feedback')),
          findsOneWidget,
        );
        expect(find.textContaining('请前往桌面最后一页查看'), findsOneWidget);

        // Failure outcome surfaces explicit reason rather than failing silently.
        bridge.pinOutcome = const CustomShortcutPinOutcome(
          ok: false,
          reason: CustomShortcutPinReason.rejected,
          message: '系统桌面拒绝了添加请求（桌面布局已锁定）',
        );
        await t.tap(pinBtn);
        await t.pumpAndSettle();
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('custom-icon-pin-feedback')),
            matching: find.text('系统桌面拒绝了添加请求（桌面布局已锁定）'),
          ),
          findsOneWidget,
        );

        final permRow = find.byKey(const ValueKey('app-icon-open-permissions'));
        await t.ensureVisible(permRow);
        await t.pumpAndSettle();
        await t.tap(permRow);
        await t.pumpAndSettle();
        expect(publisher.openSettingsCalls, 1);
        expect(t.takeException(), isNull);
      },
    );

    testWidgets(
      'collapses custom photo section into Shortcuts tip on iOS',
      (t) async {
        final (state, _) = await buildState();
        addTearDown(state.dispose);
        final bridge = _FakeAppIconBridge(supportsNativeIconSwitch: false);

        t.view.devicePixelRatio = 1;
        t.view.physicalSize = const Size(390, 844);
        addTearDown(t.view.reset);

        await t.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(AppPalette.warmPaper.name),
            home: AppIconSettingsScreen(state: state, bridge: bridge),
          ),
        );
        await t.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('ios-shortcuts-icon-tip')),
          findsOneWidget,
        );
        expect(find.textContaining('快捷指令'), findsWidgets);
        expect(find.byKey(const ValueKey('custom-icon-pick-button')), findsNothing);
        expect(t.takeException(), isNull);
      },
    );

    testWidgets('SettingsScreen entry navigates to AppIconSettingsScreen', (
      t,
    ) async {
      final (state, _) = await buildState();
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

      final entry = find.byKey(const ValueKey('settings-app-icon'));
      await t.scrollUntilVisible(
        entry,
        200,
        scrollable: find
            .descendant(
              of: find.byType(SettingsScreen),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await t.pumpAndSettle();
      await t.tap(entry);
      await t.pumpAndSettle();

      expect(find.byType(AppIconSettingsScreen), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  });
}

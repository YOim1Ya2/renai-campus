import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renai_campus/core/app_state.dart';
import 'package:renai_campus/core/models/course.dart';
import 'package:renai_campus/core/models/schedule_data.dart';
import 'package:renai_campus/core/slots.dart';
import 'package:renai_campus/core/widgets/widget_data.dart';
import 'package:renai_campus/features/settings/desktop_widgets_screen.dart';
import 'package:renai_campus/features/settings/settings_screen.dart';
import 'package:renai_campus/theme/app_theme.dart';
import 'package:renai_campus/theme/palette.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeWidgetPublisher extends WidgetPublisher {
  _FakeWidgetPublisher({
    this.count = 0,
    this.pinResult = WidgetPinResult.requested,
  });

  int count;
  WidgetPinResult pinResult;
  bool openSettingsResult = true;

  int countCalls = 0;
  int pinCalls = 0;
  int refreshCalls = 0;
  int publishCalls = 0;
  int openSettingsCalls = 0;

  @override
  Future<int> getScheduleWidgetCount() async {
    countCalls++;
    return count;
  }

  @override
  Future<WidgetPinResult> requestPinSchedule() async {
    pinCalls++;
    return pinResult;
  }

  @override
  Future<void> publishSchedule(
    ScheduleData? schedule, {
    required DateTime? semesterStart,
    required DateTime now,
  }) async {
    publishCalls++;
  }

  @override
  Future<void> refreshWidget() async {
    refreshCalls++;
  }

  @override
  Future<bool> openAppDetailsSettings() async {
    openSettingsCalls++;
    return openSettingsResult;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<(AppState, _FakeWidgetPublisher)> buildState({
    int count = 0,
    WidgetPinResult pinResult = WidgetPinResult.requested,
    ScheduleData? schedule,
  }) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final publisher = _FakeWidgetPublisher(count: count, pinResult: pinResult);
    final state = AppState(
      prefs,
      clock: () => DateTime(2026, 9, 9, 9, 0), // Wednesday, week 1
      widgets: publisher,
    );
    if (schedule != null) {
      state.schedule = schedule;
    }
    return (state, publisher);
  }

  testWidgets(
    'DesktopWidgetsScreen renders light/dark and large text without overflow',
    (t) async {
      final (state, publisher) = await buildState(count: 2);
      addTearDown(state.dispose);

      for (final (dark, palette, textScale) in [
        (false, AppPalette.warmPaper, 1.0),
        (true, AppPalette.warmPaper, 1.0),
        (false, AppPalette.sky, 1.4),
        (true, AppPalette.mono, 1.4),
      ]) {
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = const Size(360, 780);
        addTearDown(t.view.reset);

        await t.pumpWidget(
          MediaQuery(
            data: MediaQueryData(
              size: const Size(360, 780),
              textScaler: TextScaler.linear(textScale),
            ),
            child: MaterialApp(
              theme: dark
                  ? AppTheme.dark(palette.name)
                  : AppTheme.light(palette.name),
              home: DesktopWidgetsScreen(
                key: ValueKey('$dark-${palette.name}-$textScale'),
                state: state,
              ),
            ),
          ),
        );
        await t.pumpAndSettle();

        expect(find.text('桌面小组件'), findsOneWidget);
        expect(find.text('可用组件'), findsOneWidget);
        expect(find.text('今日课表'), findsOneWidget);
        expect(find.text('支持 4×2 / 4×1 缩放'), findsOneWidget);
        expect(find.text('桌面已添加 2 个'), findsOneWidget);
        expect(find.text('添加引导'), findsOneWidget);
        expect(find.text('方法一：长按桌面手动添加（推荐）'), findsOneWidget);
        expect(find.text('方法二：开启「桌面快捷方式」权限'), findsOneWidget);
        expect(find.text('使用与更新说明'), findsOneWidget);
        expect(t.takeException(), isNull);
      }

      expect(publisher.countCalls, greaterThanOrEqualTo(4));
    },
  );

  testWidgets(
    'DesktopWidgetsScreen triggers pin, refresh, permission settings, and resume count reload',
    (t) async {
      final schedule = ScheduleData(
        semester: '2026-2027-1',
        timeModeId: 'default',
        weekdays: ScheduleData.weekdayNames,
        slots: defaultTimetableSlots,
        notes: const [],
        fetchedAt: DateTime(2026, 9, 7, 8, 0),
        courses: const [
          Course(
            name: '软件工程',
            room: '三教402',
            day: 3,
            sections: [1, 2],
            weeks: [1, 2],
            timeLabel: '第1-2节',
            timeRange: '08:00-09:35',
          ),
        ],
      );
      final (state, publisher) = await buildState(
        count: 0,
        pinResult: WidgetPinResult.requested,
        schedule: schedule,
      );
      addTearDown(state.dispose);

      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 844);
      addTearDown(t.view.reset);

      await t.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(AppPalette.warmPaper.name),
          home: DesktopWidgetsScreen(state: state),
        ),
      );
      await t.pumpAndSettle();

      // Real schedule preview renders instead of sample placeholder.
      expect(find.text('软件工程'), findsOneWidget);
      expect(find.text('三教402'), findsOneWidget);
      expect(find.text('未添加'), findsOneWidget);

      // Pin button invokes requestPinSchedule and shows inline guidance.
      await t.tap(find.byKey(const ValueKey('desktop-widget-pin-button')));
      await t.pumpAndSettle();
      expect(publisher.pinCalls, 1);
      expect(
        find.byKey(const ValueKey('desktop-widget-pin-feedback')),
        findsOneWidget,
      );
      expect(find.textContaining('已发送添加请求'), findsOneWidget);

      // Refresh button republishes and refreshes widget.
      await t.tap(find.byKey(const ValueKey('desktop-widget-refresh-button')));
      await t.pumpAndSettle();
      expect(publisher.publishCalls, 1);
      expect(publisher.refreshCalls, 1);

      // Permission row invokes openAppDetailsSettings.
      final permFinder = find.byKey(
        const ValueKey('desktop-widget-open-permissions'),
      );
      await t.ensureVisible(permFinder);
      await t.pumpAndSettle();
      await t.tap(permFinder);
      await t.pumpAndSettle();
      expect(publisher.openSettingsCalls, 1);

      // Returning from launcher/settings refreshes installed widget count.
      publisher.count = 1;
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pumpAndSettle();
      expect(find.text('桌面已添加 1 个'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('SettingsScreen entry navigates to DesktopWidgetsScreen', (
    t,
  ) async {
    final (state, _) = await buildState(count: 1);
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

    final entry = find.byKey(const ValueKey('pin-schedule-widget'));
    expect(entry, findsOneWidget);
    expect(find.text('桌面小组件'), findsOneWidget);
    await t.ensureVisible(entry);
    await t.pumpAndSettle();
    await t.tap(entry);
    await t.pumpAndSettle();

    expect(find.byType(DesktopWidgetsScreen), findsOneWidget);
    expect(find.text('可用组件'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  test('WidgetPublisher bridges count and app details over newclass/native', () async {
    const channel = MethodChannel('newclass/native');
    var opened = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          switch (call.method) {
            case 'getScheduleWidgetCount':
              return 3;
            case 'openAppDetailsSettings':
              opened = true;
              return true;
          }
          return null;
        });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    const publisher = WidgetPublisher();
    expect(await publisher.getScheduleWidgetCount(), 3);
    expect(await publisher.openAppDetailsSettings(), isTrue);
    expect(opened, isTrue);
  });
}

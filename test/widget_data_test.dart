import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renai_campus/app.dart';
import 'package:renai_campus/core/app_state.dart';
import 'package:renai_campus/core/models/course.dart';
import 'package:renai_campus/core/models/schedule_data.dart';
import 'package:renai_campus/core/slots.dart';
import 'package:renai_campus/core/ui/fade_indexed_stack.dart';
import 'package:renai_campus/core/widgets/widget_data.dart';
import 'package:renai_campus/data/tjrac_models.dart';
import 'package:renai_campus/features/schedule/week_grid_layout.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _RecordingPublisher extends WidgetPublisher {
  int publishCalls = 0;
  int refreshCalls = 0;
  Map<String, dynamic>? lastPayload;

  @override
  Future<void> publishSchedule(
    ScheduleData? schedule, {
    required DateTime? semesterStart,
    required DateTime now,
  }) async {
    publishCalls++;
    lastPayload = ScheduleWidgetData.build(
      schedule: schedule,
      semesterStart: semesterStart,
      now: now,
    );
  }

  @override
  Future<void> refreshWidget() async {
    refreshCalls++;
  }
}

class _SignedInState extends AppState {
  _SignedInState(super.prefs, {super.widgets});

  @override
  bool get hasSession => true;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ScheduleWidgetData.build', () {
    test('returns unsynced when schedule is null', () {
      final result = ScheduleWidgetData.build(
        schedule: null,
        semesterStart: null,
        now: DateTime(2026, 9, 10),
      );
      expect(result, {'state': 'unsynced'});
    });

    test('includes timeRange, colorValue, and preserves all legacy fields', () {
      final fetchedAt = DateTime(2026, 9, 7, 8, 0);
      final schedule = ScheduleData(
        semester: '2026-2027-1',
        timeModeId: 'default',
        weekdays: ScheduleData.weekdayNames,
        slots: defaultTimetableSlots,
        notes: const [],
        fetchedAt: fetchedAt,
        weekCount: 18,
        courses: const [
          Course(
            name: '高等数学',
            teacher: '张老师',
            room: '二教201',
            day: 1,
            sections: [1, 2],
            weeks: [1, 2, 3],
            timeLabel: '第1-2节',
            timeRange: '08:00-09:35',
            colorValue: 0xFF15803D,
          ),
          Course(
            name: '大学英语',
            teacher: '李老师',
            room: '一教305',
            day: 3,
            sections: [3, 4],
            weeks: [],
            timeLabel: '第3-4节',
            timeRange: '',
          ),
        ],
      );

      final data = ScheduleWidgetData.build(
        schedule: schedule,
        semesterStart: DateTime(2026, 9, 7),
        now: DateTime(2026, 9, 14),
      );

      expect(data['state'], 'synced');
      expect(data['semester'], '2026-2027-1');
      expect(data['semesterStart'], '2026-09-07');
      expect(data['week'], 2);
      expect(data['maxWeek'], 18);
      expect(data['fetchedAt'], fetchedAt.millisecondsSinceEpoch);

      final courses = (data['courses'] as List).cast<Map<String, dynamic>>();
      expect(courses, hasLength(2));

      expect(courses[0], {
        'name': '高等数学',
        'room': '二教201',
        'teacher': '张老师',
        'day': 1,
        'start': 1,
        'end': 2,
        'section': '第1-2节',
        'time': '08:00',
        'timeRange': '08:00-09:35',
        'weeks': [1, 2, 3],
        'colorValue': 0xFF15803D,
      });

      expect(courses[1]['time'], '第3-4节');
      expect(courses[1]['timeRange'], '第3-4节');
      expect(courses[1].containsKey('colorValue'), isFalse);
    });

    test('course hash matches reference values used in Kotlin unit tests', () {
      int indexFor(String name) => coursePalette.indexOf(colorsForCourse(name));
      expect(indexFor('高等数学'), isIn(List.generate(8, (i) => i)));
      // Cross-check deterministic UTF-16 polynomial hash against Kotlin helper.
      int manualHash(String name) {
        var h = 0;
        for (final unit in name.trim().codeUnits) {
          h = (h * 31 + unit) & 0x7fffffff;
        }
        return h % coursePalette.length;
      }

      for (final sample in ['高等数学', '大学英语', '数据结构与算法', 'Linear Algebra']) {
        expect(indexFor(sample), manualHash(sample));
      }
    });
  });

  group('WidgetPublisher.requestPinSchedule', () {
    const channel = MethodChannel('newclass/native');

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    test('maps native pin statuses accurately', () async {
      String? response = 'requested';
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            if (call.method == 'requestPinScheduleWidget') return response;
            return null;
          });

      const publisher = WidgetPublisher();
      expect(await publisher.requestPinSchedule(), WidgetPinResult.requested);
      expect(await publisher.pinSchedule(), isTrue);

      response = 'unsupported';
      expect(await publisher.requestPinSchedule(), WidgetPinResult.unsupported);
      expect(await publisher.pinSchedule(), isFalse);

      response = 'failed';
      expect(await publisher.requestPinSchedule(), WidgetPinResult.failed);
      expect(await publisher.pinSchedule(), isFalse);
    });
  });

  group('AppState widget sync hooks', () {
    test('load publishes cached schedule and setThemeMode refreshes widget', () async {
      final schedule = ScheduleData(
        semester: '2026-2027-1',
        timeModeId: 'default',
        weekdays: ScheduleData.weekdayNames,
        slots: defaultTimetableSlots,
        fetchedAt: DateTime(2026, 9, 7, 8, 0),
        courses: const [
          Course(
            name: '高等数学',
            day: 1,
            sections: [1, 2],
            weeks: [1, 2],
            timeLabel: '第1-2节',
            timeRange: '08:00-09:35',
          ),
        ],
        notes: const [],
      );
      final meta = CacheMeta(
        termKey: '2026-2027-1',
        termLabel: '2026-2027 第1学期',
        allTerms: false,
        notice: null,
        fetchedAt: DateTime(2026, 9, 7, 8, 0),
      );
      SharedPreferences.setMockInitialValues({
        AppState.scheduleCacheKey: jsonEncode({
          'data': schedule.toJson(),
          'meta': meta.toJson(),
        }),
      });
      FlutterSecureStorage.setMockInitialValues({});

      final prefs = await SharedPreferences.getInstance();
      final publisher = _RecordingPublisher();
      final state = AppState(
        prefs,
        secure: const FlutterSecureStorage(),
        clock: () => DateTime(2026, 9, 7, 9, 0),
        widgets: publisher,
      );

      await state.load();
      expect(publisher.publishCalls, 1);
      expect(publisher.lastPayload?['state'], 'synced');

      await state.setThemeMode(AppThemeMode.dark);
      expect(publisher.refreshCalls, 1);
    });
  });

  group('HomeShell native schedule route handoff', () {
    const channel = MethodChannel('newclass/native');

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    testWidgets('cold-start consumePendingRoute switches to Timetable tab', (t) async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            if (call.method == 'consumePendingRoute') return 'schedule';
            return null;
          });
      SharedPreferences.setMockInitialValues({});
      final state = _SignedInState(
        await SharedPreferences.getInstance(),
        widgets: const WidgetPublisher(enabled: false),
      );
      addTearDown(state.dispose);

      await t.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: RenaiApp(state: state),
        ),
      );
      await t.pumpAndSettle();

      final stack = t.widget<FadeIndexedStack>(find.byType(FadeIndexedStack));
      expect(stack.index, 1);
    });

    testWidgets('hot-start openRoute switches to Timetable tab', (t) async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            if (call.method == 'consumePendingRoute') return null;
            return null;
          });
      SharedPreferences.setMockInitialValues({});
      final state = _SignedInState(
        await SharedPreferences.getInstance(),
        widgets: const WidgetPublisher(enabled: false),
      );
      addTearDown(state.dispose);

      await t.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: RenaiApp(state: state),
        ),
      );
      await t.pumpAndSettle();

      expect(
        t.widget<FadeIndexedStack>(find.byType(FadeIndexedStack)).index,
        0,
      );

      final codec = const StandardMethodCodec();
      final payload = codec.encodeMethodCall(
        const MethodCall('openRoute', 'schedule'),
      );
      await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage('newclass/native', payload, (_) {});
      await t.pumpAndSettle();

      expect(
        t.widget<FadeIndexedStack>(find.byType(FadeIndexedStack)).index,
        1,
      );
    });
  });
}

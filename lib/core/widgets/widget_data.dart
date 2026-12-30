import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:home_widget/home_widget.dart';

import '../models/course.dart';
import '../models/schedule_data.dart';
import '../reminders/class_reminder_service.dart';

enum WidgetPinResult { requested, unsupported, failed }

class ScheduleWidgetData {
  const ScheduleWidgetData._();

  static Map<String, dynamic> build({
    required ScheduleData? schedule,
    required DateTime? semesterStart,
    required DateTime now,
  }) {
    if (schedule == null) return {'state': 'unsynced'};
    final start =
        semesterStart ?? SemesterCalendar.defaultStart(schedule.semester);
    final week = SemesterCalendar(start).weekAt(now);
    return {
      'state': 'synced',
      'semester': schedule.semester,
      'semesterStart': SemesterCalendar.dateKey(start),
      'week': week,
      'maxWeek': schedule.maxWeek,
      'fetchedAt': schedule.fetchedAt.millisecondsSinceEpoch,
      'courses': [
        for (final Course course in schedule.courses)
          {
            'name': course.name,
            'room': course.room,
            'teacher': course.teacher,
            'day': course.day,
            'start': course.startSection,
            'end': course.endSection,
            'section': course.timeLabel,
            'time': _widgetTime(course),
            'timeRange': _widgetTimeRange(course),
            'weeks': course.weeks,
            if (course.colorValue != null) 'colorValue': course.colorValue,
          },
      ],
    };
  }

  static String _widgetTime(Course course) {
    final parts = course.timeRange.split('-');
    if (parts.length == 2 && parts[0].trim().isNotEmpty) return parts[0].trim();
    return course.timeLabel;
  }

  static String _widgetTimeRange(Course course) {
    final full = course.timeRange.trim();
    if (full.isNotEmpty) return full;
    return _widgetTime(course);
  }
}

class WidgetPublisher {
  const WidgetPublisher({
    this.enabled = true,
    this.classReminder = const ClassReminderService(),
  });
  final bool enabled;
  final ClassReminderService classReminder;
  static const scheduleKey = 'today_schedule_json';
  static const scheduleProvider =
      'io.github.yoim1ya2.renaicampus.widget.TodayScheduleWidgetProvider';
  static const nativeChannel = MethodChannel('newclass/native');

  Future<void> publishSchedule(
    ScheduleData? schedule, {
    required DateTime? semesterStart,
    required DateTime now,
  }) async {
    if (!enabled ||
        kIsWeb ||
        defaultTargetPlatform != TargetPlatform.android) {
      return;
    }
    var saved = false;
    try {
      final data = ScheduleWidgetData.build(
        schedule: schedule,
        semesterStart: semesterStart,
        now: now,
      );
      await HomeWidget.saveWidgetData<String>(scheduleKey, jsonEncode(data));
      saved = true;
      await HomeWidget.updateWidget(qualifiedAndroidName: scheduleProvider);
    } catch (error) {
      if (kDebugMode) {
        debugPrint(
          'WidgetPublisher.publishSchedule skipped (${error.runtimeType})',
        );
      }
    }
    if (saved) {
      try {
        await classReminder.reschedule();
      } catch (_) {
        // Class reminder sync must never disrupt widget or schedule flow.
      }
    }
  }

  Future<void> refreshWidget() async {
    if (!enabled ||
        kIsWeb ||
        defaultTargetPlatform != TargetPlatform.android) {
      return;
    }
    try {
      await nativeChannel.invokeMethod<bool>('refreshScheduleWidget');
    } on MissingPluginException {
      try {
        await HomeWidget.updateWidget(qualifiedAndroidName: scheduleProvider);
      } catch (error) {
        if (kDebugMode) {
          debugPrint(
            'WidgetPublisher.refreshWidget fallback skipped (${error.runtimeType})',
          );
        }
      }
    } catch (error) {
      if (kDebugMode) {
        debugPrint(
          'WidgetPublisher.refreshWidget skipped (${error.runtimeType})',
        );
      }
    }
  }

  Future<void> refreshScheduleWidget() => refreshWidget();

  Future<int> getScheduleWidgetCount() async {
    if (!enabled ||
        kIsWeb ||
        defaultTargetPlatform != TargetPlatform.android) {
      return 0;
    }
    try {
      final count = await nativeChannel.invokeMethod<int>(
        'getScheduleWidgetCount',
      );
      return (count ?? 0).clamp(0, 999);
    } catch (error) {
      if (kDebugMode) {
        debugPrint(
          'WidgetPublisher.getScheduleWidgetCount failed (${error.runtimeType})',
        );
      }
      return 0;
    }
  }

  Future<bool> openAppDetailsSettings() async {
    if (!enabled ||
        kIsWeb ||
        defaultTargetPlatform != TargetPlatform.android) {
      return false;
    }
    try {
      return await nativeChannel.invokeMethod<bool>('openAppDetailsSettings') ??
          false;
    } catch (error) {
      if (kDebugMode) {
        debugPrint(
          'WidgetPublisher.openAppDetailsSettings failed (${error.runtimeType})',
        );
      }
      return false;
    }
  }

  Future<WidgetPinResult> requestPinSchedule() async {
    if (!enabled ||
        kIsWeb ||
        defaultTargetPlatform != TargetPlatform.android) {
      return WidgetPinResult.unsupported;
    }
    try {
      final status = await nativeChannel.invokeMethod<String>(
        'requestPinScheduleWidget',
      );
      return switch (status) {
        'requested' => WidgetPinResult.requested,
        'unsupported' => WidgetPinResult.unsupported,
        _ => WidgetPinResult.failed,
      };
    } catch (error) {
      if (kDebugMode) {
        debugPrint(
          'WidgetPublisher.requestPinSchedule failed (${error.runtimeType})',
        );
      }
      return WidgetPinResult.failed;
    }
  }

  Future<bool> pinSchedule() async =>
      (await requestPinSchedule()) == WidgetPinResult.requested;
}

import 'dart:convert';

import 'package:home_widget/home_widget.dart';

import '../models/course.dart';
import '../models/schedule_data.dart';

class ScheduleWidgetData {
  const ScheduleWidgetData._();

  static Map<String, dynamic> build({
    required ScheduleData? schedule,
    required DateTime? semesterStart,
    required DateTime now,
  }) {
    if (schedule == null) return {'state': 'unsynced'};
    final start = semesterStart ?? SemesterCalendar.defaultStart(schedule.semester);
    final week = SemesterCalendar.weekForDate(now, start);
    return {
      'state': 'synced',
      'semester': schedule.semester,
      'semesterStart':
          '${start.year.toString().padLeft(4, '0')}-${start.month.toString().padLeft(2, '0')}-${start.day.toString().padLeft(2, '0')}',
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
            'weeks': course.weeks,
          },
      ],
    };
  }

  static String _widgetTime(Course course) {
    final parts = course.timeRange.split('-');
    if (parts.length == 2 && parts[0].trim().isNotEmpty) return parts[0].trim();
    return course.timeLabel;
  }
}

class WidgetPublisher {
  const WidgetPublisher({this.enabled = true});
  final bool enabled;
  static const scheduleKey = 'today_schedule_json';
  static const scheduleProvider = 'io.github.yoim1ya2.renaicampus.widget.TodayScheduleWidgetProvider';

  Future<void> publishSchedule(ScheduleData schedule) async {
    if (!enabled) return;
    try {
      final data = ScheduleWidgetData.build(
        schedule: schedule,
        semesterStart: SemesterCalendar.defaultStart(schedule.semester),
        now: DateTime.now(),
      );
      await HomeWidget.saveWidgetData<String>(scheduleKey, jsonEncode(data));
      await HomeWidget.updateWidget(qualifiedAndroidName: scheduleProvider);
    } catch (_) {
      // Widget host is optional and must never break a successful refresh.
    }
  }

  Future<bool> pinSchedule() async {
    if (!enabled) return false;
    try {
      final supported = await HomeWidget.isRequestPinWidgetSupported() ?? false;
      if (!supported) return false;
      await HomeWidget.requestPinWidget(qualifiedAndroidName: scheduleProvider);
      return true;
    } catch (_) {
      return false;
    }
  }
}

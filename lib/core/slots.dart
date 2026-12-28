import 'dart:convert';

import '../core/models/schedule_data.dart';

/// Default Tianjin Renai College timetable times (periods 1-11 from the
/// school schedule, with period 12 kept for legacy 11-12 section courses).
/// Every row can be adjusted on the settings page.
const defaultTimetableSlots = <ScheduleSlot>[
  ScheduleSlot(label: '第1节', sections: [1], timeRange: '08:00-08:45'),
  ScheduleSlot(label: '第2节', sections: [2], timeRange: '08:50-09:35'),
  ScheduleSlot(label: '第3节', sections: [3], timeRange: '09:50-10:35'),
  ScheduleSlot(label: '第4节', sections: [4], timeRange: '10:35-11:20'),
  ScheduleSlot(label: '第5节', sections: [5], timeRange: '14:00-14:45'),
  ScheduleSlot(label: '第6节', sections: [6], timeRange: '14:50-15:35'),
  ScheduleSlot(label: '第7节', sections: [7], timeRange: '15:45-16:30'),
  ScheduleSlot(label: '第8节', sections: [8], timeRange: '16:35-17:20'),
  ScheduleSlot(label: '第9节', sections: [9], timeRange: '18:30-19:15'),
  ScheduleSlot(label: '第10节', sections: [10], timeRange: '19:30-20:15'),
  ScheduleSlot(label: '第11节', sections: [11], timeRange: '20:30-21:15'),
  ScheduleSlot(label: '第12节', sections: [12], timeRange: '21:15-22:00'),
];

List<ScheduleSlot> parseSlots(Object? raw) {
  if (raw is! String || raw.isEmpty) return defaultTimetableSlots;
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! List) return defaultTimetableSlots;
    final result = <ScheduleSlot>[];
    for (final item in decoded) {
      if (item is Map) {
        final slot = ScheduleSlot.fromJson(Map<String, dynamic>.from(item));
        if (slot.sections.isNotEmpty && _validRange(slot.timeRange)) {
          result.add(slot);
        }
      }
    }
    final bySection = {for (final slot in result) slot.sections.first: slot};
    return [
      for (var i = 1; i <= 12; i++)
        bySection[i] ??
            defaultTimetableSlots.firstWhere((s) => s.sections.first == i),
    ];
  } catch (_) {
    return defaultTimetableSlots;
  }
}

bool _validRange(String value) =>
    RegExp(r'^\d{2}:\d{2}-\d{2}:\d{2}$').hasMatch(value);
